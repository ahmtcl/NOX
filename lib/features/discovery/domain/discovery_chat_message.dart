class DiscoveryChatMessage {
  DiscoveryChatMessage({
    required this.id,
    required this.conversationId,
    required this.senderUid,
    String text = '',
    this.voice,
    this.createdAt,
  }) : text = text.trim() {
    if (id.trim().isEmpty ||
        conversationId.trim().isEmpty ||
        senderUid.trim().isEmpty ||
        this.text.isEmpty == (voice == null) ||
        (voice != null && voice! < 1) ||
        this.text.length > maxLength) {
      throw ArgumentError('invalid discovery chat message');
    }
  }

  static const maxLength = 1000;

  final String id;
  final String conversationId;
  final String senderUid;
  final String text;

  /// Length in seconds of a spoken message, which has no text.
  final int? voice;
  final DateTime? createdAt;
}
