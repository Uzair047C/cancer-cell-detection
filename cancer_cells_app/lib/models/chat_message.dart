import 'chat_attachment.dart';

/// One turn in the medAI Assistant conversation.
class ChatMessage {
  const ChatMessage({
    required this.role,
    required this.text,
    required this.createdAt,
    this.attachment,
  });

  /// `user` or `assistant`.
  final String role;
  final String text;
  final DateTime createdAt;

  /// Optional image or PDF attached to a user message.
  final ChatAttachment? attachment;

  bool get isUser => role == 'user';
}
