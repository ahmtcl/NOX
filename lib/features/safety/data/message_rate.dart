import 'package:cloud_firestore/cloud_firestore.dart';

/// Writes one message. Both chats send through the same counter.
typedef MessageWriter = Future<void> Function(String uid,
    DocumentReference<Map<String, dynamic>> message, Map<String, dynamic> data);

class MessageTooFast implements Exception {
  const MessageTooFast();
}

/// Counts a member's messages next to the message itself. The rules refuse a
/// message without its count, and a new count before a minute has passed.
class MessageRate {
  MessageRate(this._firestore);

  /// Keep in sync with `messageRates` in firestore.rules.
  static const limit = 20;

  /// Long after the minute a refusal has another reason, such as a block.
  static const _stale = Duration(minutes: 5);
  final FirebaseFirestore _firestore;

  Future<void> write(
      String uid,
      DocumentReference<Map<String, dynamic>> message,
      Map<String, dynamic> data) async {
    final rate = _firestore.collection('messageRates').doc(uid);
    DateTime? full;
    try {
      await _firestore.runTransaction<void>((transaction) async {
        final old = (await transaction.get(rate)).data();
        final count = old?['count'] as int? ?? limit;
        final since = old?['since'] as Timestamp?;
        // Only the server knows the time: ask for a new minute and let the
        // rules decide.
        final fresh = since == null || count >= limit;
        full = fresh ? since?.toDate() : null;
        transaction.set(rate, <String, dynamic>{
          'since': fresh ? FieldValue.serverTimestamp() : since,
          'count': fresh ? 1 : count + 1,
          'message': '${message.parent.parent!.id}/${message.id}',
        });
        transaction.set(message, data);
      });
    } on FirebaseException catch (error) {
      final since = full;
      if (error.code == 'permission-denied' &&
          since != null &&
          DateTime.now().difference(since) < _stale) {
        throw const MessageTooFast();
      }
      rethrow;
    }
  }
}
