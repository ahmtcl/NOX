import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// What a phone can be told about; the names are those of the server.
enum PushKind { messages, turns, matches, reveals }

/// The phone's side: permission, address and taps.
abstract interface class PushMessaging {
  Future<bool> allowed();

  /// Shows the question of the system, if it still wants to ask.
  Future<bool> request();
  Future<String?> token();
  Stream<String> get tokens;
  Future<void> forgetToken();

  /// Which list a tapped notification wants to open.
  Stream<String?> get opened;
  Future<String?> openedAtStart();

  /// The answer to our own question; null while it was never asked. Older
  /// phones allow every app from the start, so the system alone cannot tell.
  Future<bool?> agreed();
  Future<void> setAgreed(bool agreed);
}

abstract interface class PushSettings {
  Future<void> register(String token, String language);
  Stream<Set<PushKind>> watchOff(String uid);
  Future<void> set(String uid, PushKind kind, bool on);
}

class FirebasePushMessaging implements PushMessaging {
  static const _agreed = 'notifications_agreed';
  FirebaseMessaging get _messaging => FirebaseMessaging.instance;
  static bool _granted(NotificationSettings settings) =>
      settings.authorizationStatus == AuthorizationStatus.authorized ||
      settings.authorizationStatus == AuthorizationStatus.provisional;
  static String? _open(RemoteMessage? message) {
    final open = message?.data['open'];
    return open is String ? open : null;
  }

  @override
  Future<bool> allowed() async =>
      _granted(await _messaging.getNotificationSettings());
  @override
  Future<bool> request() async =>
      _granted(await _messaging.requestPermission());
  @override
  Future<String?> token() => _messaging.getToken();
  @override
  Stream<String> get tokens => _messaging.onTokenRefresh;
  @override
  Future<void> forgetToken() => _messaging.deleteToken();
  @override
  Stream<String?> get opened => FirebaseMessaging.onMessageOpenedApp.map(_open);
  @override
  Future<String?> openedAtStart() async =>
      _open(await _messaging.getInitialMessage());
  @override
  Future<bool?> agreed() async =>
      (await SharedPreferences.getInstance()).getBool(_agreed);
  @override
  Future<void> setAgreed(bool agreed) async =>
      (await SharedPreferences.getInstance()).setBool(_agreed, agreed);
}

class FirestorePushSettings implements PushSettings {
  DocumentReference<Map<String, dynamic>> _doc(String uid) =>
      FirebaseFirestore.instance.doc('notificationSettings/$uid');

  @override
  Future<void> register(String token, String language) async {
    await FirebaseFunctions.instanceFor(region: 'europe-west1')
        .httpsCallable('registerDevice')
        .call<Object?>({'token': token, 'language': language});
  }

  @override
  Stream<Set<PushKind>> watchOff(String uid) =>
      _doc(uid).snapshots().map((doc) => {
            for (final kind in PushKind.values)
              if (doc.data()?[kind.name] == false) kind
          });

  @override
  Future<void> set(String uid, PushKind kind, bool on) =>
      _doc(uid).set({kind.name: on}, SetOptions(merge: true));
}
