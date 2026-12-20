import 'package:cancer_cells_app/services/chat_controller.dart';
import 'package:cancer_cells_app/services/local_assistant.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('LocalAssistant', () {
    test('answers how the model works', () {
      final reply = LocalAssistant.reply('How does the detection model work?');
      expect(reply, contains('128 × 128 RGB'));
      expect(reply, contains('convolution'));
    });

    test('answers what Tumor Present means', () {
      final reply =
          LocalAssistant.reply('What does "Tumor Present" mean?');
      expect(reply, contains('probability above 50%'));
      expect(reply, contains('not a diagnosis'));
    });

    test('uses scan context for scan questions', () {
      final reply = LocalAssistant.reply(
        'Explain my scan',
        scanContext: 'File: x.jpg, Classification: No Tumor, '
            'Confidence: 98.0%, Model: m',
      );
      expect(reply, contains('Here is your scan summary'));
      expect(reply, contains('No Tumor'));
    });

    test('explains processed images', () {
      final reply =
          LocalAssistant.reply('What do the processed images show?');
      expect(reply, contains('CLAHE'));
      expect(reply, contains('Canny'));
      expect(reply, contains('Contours'));
    });

    test('answers privacy questions', () {
      final reply = LocalAssistant.reply('Is my data private?');
      expect(reply, contains('never leaves the phone'));
    });

    test('falls back for unknown questions', () {
      expect(LocalAssistant.reply('asdf qwerty'), contains('offline guide'));
    });
  });

  group('ChatController', () {
    test('adds the user message and an assistant reply', () {
      final chat = ChatController();
      chat.send('Hello');
      expect(chat.messages, hasLength(2));
      expect(chat.messages[0].isUser, isTrue);
      expect(chat.messages[1].isUser, isFalse);
      expect(chat.messages[1].text, isNotEmpty);
    });

    test('ignores empty messages', () {
      final chat = ChatController();
      chat.send('   ');
      expect(chat.messages, isEmpty);
    });

    test('clears conversation and context', () {
      final chat = ChatController()
        ..setContext('ctx')
        ..send('hi');
      expect(chat.context, 'ctx');
      chat.clear();
      expect(chat.messages, isEmpty);
      expect(chat.context, isNull);
    });

    test('setOwner clears the conversation when the user changes', () {
      final chat = ChatController()
        ..setOwner('u1')
        ..send('hi');
      expect(chat.messages, hasLength(2));
      chat.setOwner('u2');
      expect(chat.messages, isEmpty);
    });
  });
}
