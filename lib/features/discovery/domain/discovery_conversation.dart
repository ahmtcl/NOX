class DiscoveryConversation {
  DiscoveryConversation({
    required this.id,
    required this.sessionId,
    required this.userAUid,
    required this.userBUid,
    this.createdAt,
    this.updatedAt,
  }) {
    if (id != idFor(sessionId) ||
        sessionId.trim().isEmpty ||
        userAUid.trim().isEmpty ||
        userBUid.trim().isEmpty ||
        userAUid.compareTo(userBUid) >= 0) {
      throw ArgumentError('invalid discovery conversation');
    }
  }

  final String id;
  final String sessionId;
  final String userAUid;
  final String userBUid;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  static String idFor(String sessionId) {
    if (sessionId.trim().isEmpty) throw ArgumentError('invalid session ID');
    return 'discovery_$sessionId';
  }
}
