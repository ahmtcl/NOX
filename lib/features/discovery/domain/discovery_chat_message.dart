class DiscoveryChatMessage {
  DiscoveryChatMessage({
    required this.id,
    required this.conversationId,
    required this.senderUid,
    required String text,
    this.createdAt,
  }) : text = text.trim() {
    if (id.trim().isEmpty ||
        conversationId.trim().isEmpty ||
        senderUid.trim().isEmpty ||
        this.text.isEmpty ||
        this.text.length > maxLength) {
      throw ArgumentError('invalid discovery chat message');
    }
  }

  static const maxLength = 1000;

  final String id;
  final String conversationId;
  final String senderUid;
  final String text;
  final DateTime? createdAt;
}
