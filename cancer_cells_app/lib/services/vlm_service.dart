import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show compute;
import 'package:http/http.dart' as http;

import '../config/app_config.dart';
import '../models/prediction_result.dart';
import 'image_processor.dart';

/// Error with a message that is safe to show directly to the user.
class VlmException implements Exception {
  const VlmException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Builds the chat-completions URL from a user-supplied base URL.
///
/// Accepts `.../v1`, the full `.../v1/chat/completions` URL, and the NVIDIA
/// host with no path at all (adds the missing `/v1` automatically).
String buildChatCompletionsEndpoint(String baseUrl) {
  var base = baseUrl.trim().replaceAll(RegExp(r'/+$'), '');
  if (base.endsWith('/chat/completions')) return base;
  final uri = Uri.tryParse(base);
  if (uri != null &&
      uri.host == 'integrate.api.nvidia.com' &&
      (uri.path.isEmpty || uri.path == '/')) {
    base = '$base/v1';
  }
  return '$base/chat/completions';
}

class VlmAnalysis {
  const VlmAnalysis({
    required this.result,
    required this.imageWidth,
    required this.imageHeight,
  });

  final PredictionResult result;
  final int imageWidth;
  final int imageHeight;
}

/// Calls an NVIDIA-hosted vision-language model through the OpenAI-compatible
/// `POST {baseUrl}/chat/completions` endpoint.
class VlmService {
  VlmService({
    http.Client? client,
    this.timeout = const Duration(seconds: 120),
  }) : _client = client ?? http.Client();

  final http.Client _client;
  final Duration timeout;

  static const String _systemPrompt =
      'You are a careful medical imaging assistant that reviews brain MRI '
      'scans for the presence of a tumor. You give concise, cautious '
      'observations and never claim to replace a radiologist or clinician.';

  static const String _userPrompt =
      'Analyze this brain MRI image and decide whether a brain tumor is '
      'present. Look for abnormal masses, tissue distortion, edema or midline '
      'shift. Respond with ONLY a single JSON object (no markdown, no code '
      'fences, no extra text) using exactly these keys:\n'
      '{"has_tumor": true or false, "label": "Tumor Present" or "No Tumor", '
      '"confidence": number from 0 to 100, "summary": "one short sentence", '
      '"findings": "2-4 sentences describing what you observe and any '
      'caveats"}\n'
      'If the image is not a brain MRI or is unclear, still pick the most '
      'likely label, lower the confidence, and say so in findings.';

  Future<VlmAnalysis> analyzeImage({
    required Uint8List imageBytes,
    required String filename,
    required String apiKey,
    required String model,
    required String baseUrl,
  }) async {
    final key = apiKey.trim();
    if (key.isEmpty) {
      throw const VlmException(
        'No NVIDIA API key configured. Open Profile → NVIDIA VLM API and '
        'paste your key (starts with nvapi-), or set NVIDIA_API_KEY in '
        'the .env file (see README).',
      );
    }

    final modelId =
        model.trim().isEmpty ? AppConfig.nvidiaDefaultModel : model.trim();
    final endpoint = buildChatCompletionsEndpoint(baseUrl);
    final uri = Uri.tryParse(endpoint);
    if (uri == null || !uri.hasScheme || uri.host.isEmpty) {
      throw VlmException('Invalid NVIDIA API base URL: "$baseUrl".');
    }

    final stopwatch = Stopwatch()..start();

    final PreparedImage prepared;
    try {
      prepared = await compute(prepareImageForVlm, imageBytes);
    } on FormatException catch (e) {
      throw VlmException(e.message);
    } catch (e) {
      throw VlmException('Could not read the selected image: $e');
    }

    final dataUrl = 'data:image/jpeg;base64,${base64Encode(prepared.jpegBytes)}';
    final payload = <String, dynamic>{
      'model': modelId,
      'messages': [
        {
          'role': 'system',
          'content': _systemPrompt,
        },
        {
          'role': 'user',
          'content': [
            {'type': 'text', 'text': _userPrompt},
            {
              'type': 'image_url',
              'image_url': {'url': dataUrl},
            },
          ],
        },
      ],
      'temperature': 0.1,
      'top_p': 0.9,
      'max_tokens': 700,
      'stream': false,
    };

    http.Response response;
    try {
      response = await _client
          .post(
            uri,
            headers: {
              'Authorization': 'Bearer $key',
              'Content-Type': 'application/json',
              'Accept': 'application/json',
            },
            body: jsonEncode(payload),
          )
          .timeout(timeout);
    } on TimeoutException {
      throw VlmException(
        'The NVIDIA VLM request timed out after ${timeout.inSeconds}s. '
        'Please try again.',
      );
    } on SocketException {
      throw const VlmException(
        'Could not reach the NVIDIA API. Check your internet connection.',
      );
    } on http.ClientException catch (e) {
      throw VlmException(
        'Network error while contacting the NVIDIA API: ${e.message}',
      );
    }

    if (response.statusCode != 200) {
      throw VlmException(_describeHttpError(response));
    }

    Map<String, dynamic> decoded;
    try {
      decoded = jsonDecode(response.body) as Map<String, dynamic>;
    } catch (_) {
      throw const VlmException(
        'The NVIDIA API returned an unexpected response.',
      );
    }

    final content = _extractContent(decoded);
    if (content.trim().isEmpty) {
      throw const VlmException('The NVIDIA VLM returned an empty response.');
    }

    final result = parseVlmContent(
      content,
      model: modelId,
      latencyMs: stopwatch.elapsedMilliseconds,
    );
    return VlmAnalysis(
      result: result,
      imageWidth: prepared.width,
      imageHeight: prepared.height,
    );
  }

  void dispose() => _client.close();
}

// ── Response parsing (public so it can be unit-tested) ──────────────────────

/// Turns the raw assistant message from the VLM into a [PredictionResult].
///
/// Handles strict JSON, JSON wrapped in markdown fences or prose, and plain
/// text answers (keyword + percentage heuristics).
PredictionResult parseVlmContent(
  String content, {
  required String model,
  required int latencyMs,
}) {
  final cleaned = _stripCodeFences(content).trim();

  Map<String, dynamic>? json = _tryParseJsonObject(cleaned);
  if (json == null) {
    final start = cleaned.indexOf('{');
    final end = cleaned.lastIndexOf('}');
    if (start >= 0 && end > start) {
      json = _tryParseJsonObject(cleaned.substring(start, end + 1));
    }
  }

  if (json != null) {
    return _resultFromJson(
      json,
      rawText: cleaned,
      model: model,
      latencyMs: latencyMs,
    );
  }
  return _resultFromText(cleaned, model: model, latencyMs: latencyMs);
}

String _extractContent(Map<String, dynamic> decoded) {
  final choices = decoded['choices'];
  if (choices is! List || choices.isEmpty) return '';
  final first = choices.first;
  if (first is! Map) return '';
  final message = first['message'];
  if (message is! Map) return '';
  final content = message['content'];
  if (content is String) return content;
  if (content is List) {
    final buffer = StringBuffer();
    for (final part in content) {
      if (part is String) {
        buffer.write(part);
      } else if (part is Map && part['text'] is String) {
        buffer.write(part['text']);
      }
    }
    return buffer.toString();
  }
  return '';
}

String _describeHttpError(http.Response response) {
  String detail = '';
  try {
    final body = jsonDecode(response.body);
    if (body is Map) {
      final error = body['error'];
      if (error is Map) {
        detail = (error['message'] ?? '').toString();
      } else if (error is String) {
        detail = error;
      } else {
        detail = (body['detail'] ?? body['message'] ?? '').toString();
      }
    }
  } catch (_) {
    // Non-JSON error body — ignore.
  }
  detail = detail.trim();
  if (detail.length > 240) {
    detail = '${detail.substring(0, 240)}…';
  }
  final suffix = detail.isEmpty ? '' : ' Details: $detail';

  switch (response.statusCode) {
    case 401:
    case 403:
      return 'NVIDIA API rejected the API key (HTTP ${response.statusCode}). '
          'Check the key in Profile → NVIDIA VLM API.$suffix';
    case 404:
      return 'Model or endpoint not found (HTTP 404). Check the model name '
          'and that the base URL ends with /v1 (e.g. '
          'https://integrate.api.nvidia.com/v1) in Profile → NVIDIA VLM API.'
          '$suffix';
    case 429:
      return 'NVIDIA API rate limit reached (HTTP 429). Wait a moment and '
          'try again.$suffix';
    default:
      if (response.statusCode >= 500) {
        return 'NVIDIA API is temporarily unavailable '
            '(HTTP ${response.statusCode}). Try again shortly.$suffix';
      }
      return 'NVIDIA API request failed (HTTP ${response.statusCode}).$suffix';
  }
}

String _stripCodeFences(String text) {
  var result = text.trim();
  final fence = RegExp(r'^```[a-zA-Z0-9_-]*\s*');
  if (fence.hasMatch(result)) {
    result = result.replaceFirst(fence, '');
  }
  if (result.endsWith('```')) {
    result = result.substring(0, result.length - 3);
  }
  return result.trim();
}

Map<String, dynamic>? _tryParseJsonObject(String text) {
  try {
    final decoded = jsonDecode(text);
    if (decoded is Map) return decoded.cast<String, dynamic>();
  } catch (_) {
    // Not valid JSON.
  }
  return null;
}

PredictionResult _resultFromJson(
  Map<String, dynamic> json, {
  required String rawText,
  required String model,
  required int latencyMs,
}) {
  bool? hasTumor;

  final rawBool = json['has_tumor'] ??
      json['hasTumor'] ??
      json['tumor'] ??
      json['tumor_present'];
  if (rawBool is bool) {
    hasTumor = rawBool;
  } else if (rawBool is String) {
    hasTumor = _parseBoolString(rawBool);
  } else if (rawBool is num) {
    hasTumor = rawBool != 0;
  }

  final labelText = (json['label'] ??
          json['classification'] ??
          json['prediction'] ??
          '')
      .toString()
      .trim();
  if (hasTumor == null && labelText.isNotEmpty) {
    hasTumor = _detectHasTumorFromText(labelText);
  }
  hasTumor ??= _detectHasTumorFromText(rawText);
  if (hasTumor == null) {
    throw const VlmException(
      'Could not determine whether a tumor is present from the model response.',
    );
  }

  double confidence = _parseConfidence(
    json['confidence'] ??
        json['probability'] ??
        json['confidence_percent'] ??
        json['score'],
  );
  if (confidence <= 0) {
    confidence = _extractPercent(rawText) ?? 0;
  }
  confidence = confidence.clamp(0.0, 100.0);

  final summary = (json['summary'] ?? json['explanation'] ?? '')
      .toString()
      .trim();
  var findings = (json['findings'] ?? json['details'] ?? json['description'] ?? '')
      .toString()
      .trim();
  if (findings.isEmpty && !rawText.startsWith('{')) {
    findings = rawText;
  }

  return PredictionResult(
    hasTumor: hasTumor,
    label: hasTumor ? 'Tumor Present' : 'No Tumor',
    confidence: confidence,
    summary: summary.isNotEmpty ? summary : _summaryFor(hasTumor),
    findings: findings,
    model: model,
    latencyMs: latencyMs,
  );
}

PredictionResult _resultFromText(
  String text, {
  required String model,
  required int latencyMs,
}) {
  final hasTumor = _detectHasTumorFromText(text);
  if (hasTumor == null) {
    throw const VlmException(
      'The model response could not be interpreted. Try again or switch the '
      'VLM model in Profile → NVIDIA VLM API.',
    );
  }
  final confidence = (_extractPercent(text) ?? 0).clamp(0.0, 100.0);
  final sentences = text
      .split(RegExp(r'[.!?]\s+'))
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)
      .toList();
  final summary =
      sentences.isNotEmpty ? sentences.first : _summaryFor(hasTumor);

  return PredictionResult(
    hasTumor: hasTumor,
    label: hasTumor ? 'Tumor Present' : 'No Tumor',
    confidence: confidence,
    summary: summary,
    findings: text.trim(),
    model: model,
    latencyMs: latencyMs,
  );
}

bool? _parseBoolString(String value) {
  final lower = value.trim().toLowerCase();
  if (['true', 'yes', '1', 'present', 'positive'].contains(lower)) return true;
  if (['false', 'no', '0', 'absent', 'negative'].contains(lower)) return false;
  return null;
}

bool? _detectHasTumorFromText(String text) {
  final lower = text.toLowerCase();
  final noTumor = RegExp(
    r'no\s+tumou?r|tumou?r\s+(is\s+)?(not\s+(present|detected|visible|seen|identified)|absent)|'
    r'without\s+(a\s+|any\s+)?tumou?r|negative\s+for\s+tumou?r|'
    r'no\s+(evidence|signs?)\s+of\s+(a\s+)?tumou?r|normal\s+(brain\s+)?mri',
  );
  final tumor = RegExp(
    r'tumou?r\s+(is\s+)?(present|detected|visible|seen|identified)|'
    r'has\s+(a\s+)?tumou?r|shows?\s+(a\s+|signs?\s+of\s+)?tumou?r|'
    r'positive\s+for\s+tumou?r|malignant',
  );
  if (noTumor.hasMatch(lower)) return false;
  if (tumor.hasMatch(lower)) return true;

  // Fallback: the word "tumor" appears — inspect its immediate context.
  final idx = lower.indexOf('tumor');
  final idx2 = lower.indexOf('tumour');
  final pos = idx >= 0 ? idx : idx2;
  if (pos >= 0) {
    final start = math.max(0, pos - 35);
    final end = math.min(lower.length, pos + 45);
    final window = lower.substring(start, end);
    if (RegExp(r'\b(no|not|without|absent|negative|unlikely|none)\b')
        .hasMatch(window)) {
      return false;
    }
    return true;
  }
  return null;
}

double _parseConfidence(dynamic value) {
  if (value is num) {
    double v = value.toDouble();
    if (v > 0 && v <= 1) v *= 100;
    return v;
  }
  if (value is String) {
    final match = RegExp(r'(\d+(?:\.\d+)?)').firstMatch(value);
    if (match != null) {
      double v = double.parse(match.group(1)!);
      if (!value.contains('%') && v > 0 && v <= 1) v *= 100;
      return v;
    }
  }
  return 0;
}

double? _extractPercent(String text) {
  final match = RegExp(r'(\d{1,3}(?:\.\d+)?)\s*%').firstMatch(text);
  if (match == null) return null;
  return double.tryParse(match.group(1)!);
}

String _summaryFor(bool hasTumor) => hasTumor
    ? 'Abnormal tissue density identified. Clinical correlation and further '
        'evaluation are recommended.'
    : 'No significant abnormality detected. Routine follow-up as per '
        'institutional protocol.';
