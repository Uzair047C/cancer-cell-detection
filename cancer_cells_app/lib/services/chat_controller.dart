import 'package:flutter/foundation.dart';

import '../models/chat_message.dart';
import 'local_assistant.dart';

/// Holds the medAI Assistant conversation for the current session.
class ChatController extends ChangeNotifier {
  final List<ChatMessage> _messages = [];
  String? _context;
  String? _ownerId;

  List<ChatMessage> get messages => List.unmodifiable(_messages);

  /// Summary of the scan currently being discussed (shown as a context bar).
  String? get context => _context;

  bool get isEmpty => _messages.isEmpty;

  /// Clears the conversation when a different user signs in.
  void setOwner(String ownerId) {
    if (_ownerId == ownerId) return;
    final hadContent = _messages.isNotEmpty || _context != null;
    _ownerId = ownerId;
    _messages.clear();
    _context = null;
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
    if (_messages.isEmpty && _context == null) return;
    _messages.clear();
    _context = null;
    notifyListeners();
  }

  /// Adds the user's question and the assistant's reply.
  void send(String text) {
    final question = text.trim();
    if (question.isEmpty) return;
    final now = DateTime.now();
    _messages.add(ChatMessage(role: 'user', text: question, createdAt: now));
    final answer = LocalAssistant.reply(question, scanContext: _context);
    _messages.add(
      ChatMessage(role: 'assistant', text: answer, createdAt: DateTime.now()),
    );
    notifyListeners();
  }
}
