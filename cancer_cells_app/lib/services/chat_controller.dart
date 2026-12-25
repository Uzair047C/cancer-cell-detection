import 'package:flutter/foundation.dart';

import '../models/chat_attachment.dart';
import '../models/chat_message.dart';
import 'local_assistant.dart';
import 'nvidia_service.dart';

/// Holds the medAI Assistant conversation for the current session.
///
/// When an NVIDIA API key is configured, messages are sent to the hosted
/// model; otherwise (or if the request fails) the built-in [LocalAssistant]
/// answers offline so the app remains usable.
class ChatController extends ChangeNotifier {
  ChatController({this.nvidia});

  final NvidiaService? nvidia;
  final List<ChatMessage> _messages = [];
  String? _context;
  String? _ownerId;
  bool _sending = false;
  String? _lastError;
  int _requestId = 0;

  List<ChatMessage> get messages => List.unmodifiable(_messages);

  /// Summary of the scan currently being discussed (shown as a context bar).
  String? get context => _context;

  bool get isEmpty => _messages.isEmpty;

  /// True when the online NVIDIA assistant is configured.
  bool get isOnline => nvidia?.isConfigured ?? false;

  /// True while waiting for the online assistant's reply.
  bool get isSending => _sending;

  /// Last online-assistant error, if the reply fell back to offline mode.
  String? get lastError => _lastError;

  /// Clears the conversation when a different user signs in.
  void setOwner(String ownerId) {
    if (_ownerId == ownerId) return;
    final hadContent =
        _messages.isNotEmpty || _context != null || _lastError != null;
    _ownerId = ownerId;
    _requestId++;
    _sending = false;
    _messages.clear();
    _context = null;
    _lastError = null;
    if (hadContent) {
      Future<void>.microtask(notifyListeners);
    }
  }

  void setContext(String? context) {
    final trimmed = context?.trim();
    _context = (trimmed == null || trimmed.isEmpty) ? null : trimmed;
    notifyListeners();
  }

  void clearContext() {
    if (_context == null) return;
    _context = null;
    notifyListeners();
  }

  void clear() {
    if (_messages.isEmpty &&
        _context == null &&
        _lastError == null &&
        !_sending) {
      return;
    }
    _requestId++;
    _sending = false;
    _messages.clear();
    _context = null;
    _lastError = null;
    notifyListeners();
  }

  /// Adds the user's question and the assistant's reply.
  ///
  /// Offline replies are produced synchronously; online replies are awaited
  /// from the NVIDIA API. If the online call fails, the error is surfaced via
  /// [lastError] and a local fallback answer is added instead.
  Future<void> send(String text, {ChatAttachment? attachment}) async {
    final question = text.trim();
    if ((question.isEmpty && attachment == null) || _sending) return;

    final prompt = question.isNotEmpty
        ? question
        : attachment!.isImage
            ? 'Please analyze this image.'
            : 'Please summarize this PDF document.';

    final now = DateTime.now();
    _messages.add(
      ChatMessage(
        role: 'user',
        text: prompt,
        createdAt: now,
        attachment: attachment,
      ),
    );
    _lastError = null;

    final service = nvidia;
    if (service == null || !service.isConfigured) {
      final answer = _offlineReply(prompt, attachment);
      _messages.add(
        ChatMessage(role: 'assistant', text: answer, createdAt: DateTime.now()),
      );
      notifyListeners();
      return;
    }

    _sending = true;
    notifyListeners();
    final requestId = ++_requestId;

    try {
      final history = _messages.sublist(0, _messages.length - 1);
      final answer = await service.chat(
        userMessage: prompt,
        scanContext: _context,
        history: history,
        attachment: attachment,
      );
      if (requestId != _requestId) return;
      _messages.add(
        ChatMessage(role: 'assistant', text: answer, createdAt: DateTime.now()),
      );
    } catch (e) {
      if (requestId != _requestId) return;
      _lastError =
          e is NvidiaException ? e.message : 'Online assistant failed: $e';
      final answer = _offlineReply(prompt, attachment);
      _messages.add(
        ChatMessage(role: 'assistant', text: answer, createdAt: DateTime.now()),
      );
    } finally {
      if (requestId == _requestId) {
        _sending = false;
        notifyListeners();
      }
    }
  }

  String _offlineReply(String question, ChatAttachment? attachment) {
    if (attachment != null) {
      return 'I can analyze attached images and PDFs with the online NVIDIA '
          'assistant, but I could not reach it. Check your connection and try '
          'again.';
    }
    return LocalAssistant.reply(question, scanContext: _context);
  }
}
