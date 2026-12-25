import 'dart:typed_data';

enum ChatAttachmentKind { image, pdf }

/// A file attached to a chat message.
class ChatAttachment {
  const ChatAttachment({
    required this.name,
    required this.kind,
    required this.bytes,
    this.extractedText,
  });

  final String name;
  final ChatAttachmentKind kind;
  final Uint8List bytes;

  /// Text extracted from a PDF, when available.
  final String? extractedText;

  bool get isImage => kind == ChatAttachmentKind.image;
  bool get isPdf => kind == ChatAttachmentKind.pdf;

  String get mimeType {
    if (isPdf) return 'application/pdf';
    final lower = name.toLowerCase();
    if (lower.endsWith('.png')) return 'image/png';
    if (lower.endsWith('.webp')) return 'image/webp';
    if (lower.endsWith('.gif')) return 'image/gif';
    if (lower.endsWith('.bmp')) return 'image/bmp';
    if (lower.endsWith('.tif') || lower.endsWith('.tiff')) {
      return 'image/tiff';
    }
    return 'image/jpeg';
  }
}
