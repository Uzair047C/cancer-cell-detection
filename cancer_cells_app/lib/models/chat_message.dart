/// One turn in the medAI Assistant conversation.
class ChatMessage {
  const ChatMessage({
    required this.role,
    required this.text,
    required this.createdAt,
  });

  /// `user` or `assistant`.
  final String role;
  final String text;
  final DateTime createdAt;

  bool get isUser => role == 'user';
}
