import 'package:cloud_firestore/cloud_firestore.dart';

import '../../discovery/domain/discovery_session.dart';

/// Where one conversation stands for this member; written by the server.
class InboxEntry {
  const InboxEntry(this.sessionId,
      {required this.status,
      this.index = 0,
      this.turn = false,
      this.opened = false,
      this.unread = 0,
      this.text,
      this.voice,
      this.mine = false,
      required this.at});
  final String sessionId;
  final DiscoverySessionStatus status;
  final int index;

  /// The next step is this member's.
  final bool turn;

  /// Both answers to the current question can be read.
  final bool opened;

  /// What happened since the member last looked.
  final int unread;

  /// Beginning of the last message, and whether the member wrote it.
  final String? text;

  /// Its length in seconds, when it was spoken.
  final int? voice;
  final bool mine;
  final DateTime at;

  /// Null for a record this version does not understand.
  static InboxEntry? fromFirestore(String id, Map<String, dynamic> data) {
    final status = DiscoverySessionStatus.values.asNameMap()[data['status']];
    final at = data['at'];
    if (status == null || at is! Timestamp) return null;
    final index = data['index'], unread = data['unread'], text = data['text'];
    return InboxEntry(id,
        status: status,
        index: index is int ? index : 0,
        turn: data['turn'] == true,
        opened: data['opened'] == true,
        unread: unread is int && unread > 0 ? unread : 0,
        text: text is String ? text : null,
        voice: data['voice'] is int ? data['voice'] as int : null,
        mine: data['mine'] == true,
        at: at.toDate());
  }
}

abstract interface class InboxRepository {
  Stream<List<InboxEntry>> watch(String uid);
  Future<void> markSeen(String uid, String sessionId);
}

class FirestoreInboxRepository implements InboxRepository {
  CollectionReference<Map<String, dynamic>> _chats(String uid) =>
      FirebaseFirestore.instance.collection('inbox/$uid/chats');

  @override
  Stream<List<InboxEntry>> watch(String uid) => _chats(uid)
      .orderBy('at', descending: true)
      .limit(100)
      .snapshots()
      .map((page) => [
            for (final doc in page.docs)
              if (InboxEntry.fromFirestore(doc.id, doc.data())
                  case final entry?)
                entry
          ]);

  @override
  Future<void> markSeen(String uid, String sessionId) =>
      _chats(uid).doc(sessionId).update({'unread': 0});
}
