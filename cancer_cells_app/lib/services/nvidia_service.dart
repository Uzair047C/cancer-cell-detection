import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config/app_config.dart';
import '../models/chat_attachment.dart';
import '../models/chat_message.dart';

/// Error raised when the NVIDIA inference API cannot be reached or returns an
/// invalid response.
class NvidiaException implements Exception {
  const NvidiaException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Client for NVIDIA's OpenAI-compatible chat-completions endpoint.
///
/// Configuration comes from `.env`:
///   NVIDIA_API_BASE_URL=https://integrate.api.nvidia.com/v1
///   NVIDIA_API_KEY=nvapi-...
///   NVIDIA_MODEL=nvidia/nemotron-3.5-super-vl-120b-a12b
class NvidiaService {
  NvidiaService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  /// Whether a base URL and API key are present in `.env`.
  bool get isConfigured => AppConfig.isNvidiaConfigured;

  /// Sends the conversation to the NVIDIA API and returns the assistant's
  /// reply text.
  Future<String> chat({
    required String userMessage,
    String? scanContext,
    List<ChatMessage> history = const [],
    ChatAttachment? attachment,
  }) async {
    if (!isConfigured) {
      throw const NvidiaException(
        'NVIDIA API is not configured. Add NVIDIA_API_KEY to .env and rebuild.',
      );
    }

    final baseUrl = AppConfig.nvidiaApiBaseUrl.replaceAll(RegExp(r'/+$'), '');
    final uri = Uri.parse('$baseUrl/chat/completions');

    final messages = <Map<String, dynamic>>[
      {'role': 'system', 'content': _systemPrompt(scanContext)},
      for (final message in history)
        if (message.text.trim().isNotEmpty)
          {'role': message.role, 'content': message.text},
      {'role': 'user', 'content': _userContent(userMessage, attachment)},
    ];

    late http.Response response;
    try {
      response = await _client
          .post(
            uri,
            headers: {
              'Authorization': 'Bearer ${AppConfig.nvidiaApiKey}',
              'Content-Type': 'application/json',
              'Accept': 'application/json',
            },
            body: jsonEncode({
              'model': AppConfig.nvidiaModel,
              'messages': messages,
              'temperature': 0.6,
              'top_p': 0.95,
              'max_tokens': 1024,
              'stream': false,
              'chat_template_kwargs': {'enable_thinking': false},
            }),
          )
          .timeout(const Duration(seconds: 90));
    } on TimeoutException {
      throw const NvidiaException(
        'The online assistant timed out. Check your connection and try again.',
      );
    } catch (e) {
      throw NvidiaException('Could not reach the online assistant: $e');
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      final detail = _errorDetail(response.body);
      throw NvidiaException(
        'Online assistant returned HTTP ${response.statusCode}'
        '${detail.isEmpty ? '' : ': $detail'}',
      );
    }

    try {
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final choices = data['choices'] as List<dynamic>?;
      final first = (choices != null && choices.isNotEmpty)
          ? choices.first as Map<String, dynamic>
          : null;
      final message = first?['message'] as Map<String, dynamic>?;
      final content = _cleanReply(message?['content'] as String?);
      if (content.isNotEmpty) return content;
      final reasoning = _cleanReply(message?['reasoning_content'] as String?);
      if (reasoning.isNotEmpty) return reasoning;
      throw const NvidiaException(
        'The online assistant returned an empty reply.',
      );
    } on NvidiaException {
      rethrow;
    } catch (e) {
      throw NvidiaException(
        'Could not parse the online assistant response: $e',
      );
    }
  }

  Object _userContent(String userMessage, ChatAttachment? attachment) {
    if (attachment == null) return userMessage;

    if (attachment.isPdf) {
      final buffer = StringBuffer(userMessage.trim());
      if (buffer.isNotEmpty) buffer.write('\n\n');
      final extracted = attachment.extractedText?.trim() ?? '';
      buffer.write('Attached PDF: ${attachment.name}\n');
      if (extracted.isEmpty) {
        buffer.write(
          'The PDF text could not be extracted (it may be a scanned document). '
          'Explain that you could not read its contents and ask the user to '
          'upload the relevant page as an image if needed.',
        );
      } else {
        buffer.write('Extracted PDF text:\n$extracted');
      }
      return buffer.toString();
    }

    final text = userMessage.trim().isEmpty
        ? 'Please analyze this image.'
        : userMessage.trim();
    return <Map<String, dynamic>>[
      {'type': 'text', 'text': text},
      {
        'type': 'image_url',
        'image_url': {
          'url':
              'data:${attachment.mimeType};base64,${base64Encode(attachment.bytes)}',
        },
      },
    ];
  }

  String _cleanReply(String? raw) {
    if (raw == null) return '';
    // Turn markdown bullets into a plain bullet and remove all asterisks so
    // replies render cleanly in the chat bubble.
    var cleaned = raw.replaceAll(RegExp(r'^\s*\*\s+', multiLine: true), '• ');
    cleaned = cleaned.replaceAll('*', '');
    return cleaned.trim();
  }

  String _systemPrompt(String? scanContext) {
    final buffer = StringBuffer(
      'You are medAI Assistant, the AI assistant inside a medical imaging app. '
      'You help users understand their scan results, the on-device brain-tumor '
      'classifier, and general brain MRI / medical imaging questions. '
      'You can receive images and extracted PDF text as attachments. '
      'You are not a doctor and must not diagnose. Always recommend that the '
      'user discuss results with a qualified clinician. Be concise, clear, and '
      'empathetic. Do not use markdown asterisks in your replies. '
      'Whenever you discuss a scan result or report, include a concise summary '
      'of the difference between "Tumor Present" and "No Tumor": '
      'Tumor Present means the classifier estimated a tumor probability above '
      '50% and flagged abnormal tissue density; No Tumor means a probability of '
      '50% or less with no significant abnormality detected. Both are screening '
      'signals, not diagnoses.',
    );
    if (scanContext != null && scanContext.trim().isNotEmpty) {
      buffer.write(
        '\n\nCurrent scan context (use this when answering questions about the '
        'user\'s scan):\n${scanContext.trim()}',
      );
    }
    return buffer.toString();
  }

  String _errorDetail(String body) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic>) {
        final error = decoded['error'];
        if (error is Map<String, dynamic>) {
          final message = error['message'];
          if (message is String && message.trim().isNotEmpty) {
            return message.trim();
          }
        }
        final detail = decoded['detail'] ?? decoded['message'];
        if (detail is String && detail.trim().isNotEmpty) {
          return detail.trim();
        }
      }
    } catch (_) {
      // Body wasn't JSON — fall back to the raw text below.
    }
    final trimmed = body.trim();
    return trimmed.length > 300 ? '${trimmed.substring(0, 300)}…' : trimmed;
  }

  void dispose() {
    _client.close();
  }
}
