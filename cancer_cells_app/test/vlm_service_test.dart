import 'dart:convert';
import 'dart:typed_data';

import 'package:cancer_cells_app/services/vlm_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image/image.dart' as img;

Uint8List _makeTestImage() {
  final image = img.Image(width: 64, height: 64);
  for (int y = 0; y < 64; y++) {
    for (int x = 0; x < 64; x++) {
      image.setPixelRgb(x, y, 120, 130, 140);
    }
  }
  return img.encodePng(image);
}

void main() {
  group('buildChatCompletionsEndpoint', () {
    test('appends the path to a /v1 base URL', () {
      expect(
        buildChatCompletionsEndpoint('https://integrate.api.nvidia.com/v1'),
        'https://integrate.api.nvidia.com/v1/chat/completions',
      );
      expect(
        buildChatCompletionsEndpoint('https://integrate.api.nvidia.com/v1/'),
        'https://integrate.api.nvidia.com/v1/chat/completions',
      );
    });

    test('keeps a URL that already ends with /chat/completions', () {
      expect(
        buildChatCompletionsEndpoint(
            'https://integrate.api.nvidia.com/v1/chat/completions'),
        'https://integrate.api.nvidia.com/v1/chat/completions',
      );
      expect(
        buildChatCompletionsEndpoint(
            'https://integrate.api.nvidia.com/v1/chat/completions/'),
        'https://integrate.api.nvidia.com/v1/chat/completions',
      );
    });

    test('adds /v1 when the NVIDIA host has no path', () {
      expect(
        buildChatCompletionsEndpoint('https://integrate.api.nvidia.com'),
        'https://integrate.api.nvidia.com/v1/chat/completions',
      );
      expect(
        buildChatCompletionsEndpoint('https://integrate.api.nvidia.com/'),
        'https://integrate.api.nvidia.com/v1/chat/completions',
      );
    });

    test('does not invent a path for other hosts', () {
      expect(
        buildChatCompletionsEndpoint('https://api.example.com/openai/v1'),
        'https://api.example.com/openai/v1/chat/completions',
      );
    });
  });

  test('sends an OpenAI-compatible vision request and parses the result',
      () async {
    late Map<String, dynamic> sentBody;
    late Map<String, String> sentHeaders;
    late Uri sentUri;

    final client = MockClient((request) async {
      sentUri = request.url;
      sentHeaders = request.headers;
      sentBody = jsonDecode(request.body) as Map<String, dynamic>;
      return http.Response(
        jsonEncode({
          'choices': [
            {
              'message': {
                'role': 'assistant',
                'content': '{"has_tumor": true, "label": "Tumor Present", '
                    '"confidence": 88, "summary": "Mass detected.", '
                    '"findings": "A lesion is visible."}',
              },
            },
          ],
        }),
        200,
        headers: {'content-type': 'application/json'},
      );
    });

    final service = VlmService(client: client);
    final analysis = await service.analyzeImage(
      imageBytes: _makeTestImage(),
      filename: 'scan.png',
      apiKey: 'nvapi-test-key',
      model: 'meta/llama-3.2-11b-vision-instruct',
      baseUrl: 'https://integrate.api.nvidia.com/v1/',
    );

    expect(sentUri.toString(),
        'https://integrate.api.nvidia.com/v1/chat/completions');
    expect(sentHeaders['Authorization'], 'Bearer nvapi-test-key');
    expect(sentHeaders['Content-Type'], startsWith('application/json'));
    expect(sentBody['model'], 'meta/llama-3.2-11b-vision-instruct');
    expect(sentBody['stream'], false);

    final messages = sentBody['messages'] as List<dynamic>;
    final userContent =
        (messages.last as Map<String, dynamic>)['content'] as List<dynamic>;
    final imagePart = userContent
        .cast<Map<String, dynamic>>()
        .firstWhere((part) => part['type'] == 'image_url');
    final url = (imagePart['image_url'] as Map<String, dynamic>)['url'] as String;
    expect(url, startsWith('data:image/jpeg;base64,'));

    expect(analysis.imageWidth, 64);
    expect(analysis.imageHeight, 64);
    expect(analysis.result.hasTumor, isTrue);
    expect(analysis.result.label, 'Tumor Present');
    expect(analysis.result.confidence, 88);
    expect(analysis.result.summary, 'Mass detected.');
    expect(analysis.result.model, 'meta/llama-3.2-11b-vision-instruct');
  });

  test('accepts a base URL that already ends with /chat/completions',
      () async {
    late Uri sentUri;
    final client = MockClient((request) async {
      sentUri = request.url;
      return http.Response(
        jsonEncode({
          'choices': [
            {
              'message': {
                'content': '{"has_tumor": false, "confidence": 80}',
              },
            },
          ],
        }),
        200,
      );
    });
    final service = VlmService(client: client);

    await service.analyzeImage(
      imageBytes: _makeTestImage(),
      filename: 'scan.png',
      apiKey: 'nvapi-test-key',
      model: 'test/model',
      baseUrl: 'https://example.test/v1/chat/completions/',
    );

    expect(sentUri.toString(), 'https://example.test/v1/chat/completions');
  });

  test('maps 401 responses to an actionable VlmException', () async {
    final client = MockClient(
      (_) async => http.Response(
        jsonEncode({
          'error': {'message': 'Invalid API key'}
        }),
        401,
      ),
    );
    final service = VlmService(client: client);

    await expectLater(
      service.analyzeImage(
        imageBytes: _makeTestImage(),
        filename: 'scan.png',
        apiKey: 'bad-key',
        model: 'test/model',
        baseUrl: 'https://example.test/v1',
      ),
      throwsA(
        isA<VlmException>().having(
          (e) => e.message,
          'message',
          allOf(contains('rejected the API key'), contains('Invalid API key')),
        ),
      ),
    );
  });

  test('rejects an empty API key without calling the network', () async {
    var called = false;
    final client = MockClient((_) async {
      called = true;
      return http.Response('{}', 200);
    });
    final service = VlmService(client: client);

    await expectLater(
      service.analyzeImage(
        imageBytes: _makeTestImage(),
        filename: 'scan.png',
        apiKey: '   ',
        model: 'test/model',
        baseUrl: 'https://example.test/v1',
      ),
      throwsA(
        isA<VlmException>().having(
          (e) => e.message,
          'message',
          contains('No NVIDIA API key configured'),
        ),
      ),
    );
    expect(called, isFalse);
  });

  test('reports invalid image bytes as VlmException', () async {
    final client = MockClient((_) async => http.Response('{}', 200));
    final service = VlmService(client: client);

    await expectLater(
      service.analyzeImage(
        imageBytes: Uint8List.fromList([1, 2, 3]),
        filename: 'bad.bin',
        apiKey: 'nvapi-test',
        model: 'test/model',
        baseUrl: 'https://example.test/v1',
      ),
      throwsA(isA<VlmException>()),
    );
  });
}
