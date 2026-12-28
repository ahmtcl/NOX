import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/routing/app_router.dart';
import '../../auth/application/auth_controller.dart';
import '../../auth/domain/auth_user.dart';
import '../../profile/application/profile_completion_provider.dart';
import '../../standing/application/standing_controller.dart';
import '../data/push_messaging.dart';

final pushMessagingProvider =
    Provider<PushMessaging>((ref) => FirebasePushMessaging());
final pushSettingsProvider =
    Provider<PushSettings>((ref) => FirestorePushSettings());

/// [ask] while the member has neither agreed nor said "not now".
enum PushAccess { granted, ask, off }

final pushAccessProvider =
    AsyncNotifierProvider<PushAccessController, PushAccess>(
        PushAccessController.new);

class PushAccessController extends AsyncNotifier<PushAccess> {
  @override
  Future<PushAccess> build() async {
    final phone = ref.watch(pushMessagingProvider);
    return switch (await phone.agreed()) {
      null => PushAccess.ask,
      false => PushAccess.off,
      true => await phone.allowed() ? PushAccess.granted : PushAccess.off,
    };
  }

  Future<bool> request() async {
    final phone = ref.read(pushMessagingProvider);
    var granted = false;
    try {
      granted = await phone.request();
      await phone.setAgreed(true);
    } catch (_) {
      // A phone without the service simply stays silent.
    }
    state = AsyncData(granted ? PushAccess.granted : PushAccess.off);
    return granted;
  }

  Future<void> notNow() async {
    state = const AsyncData(PushAccess.off);
    try {
      await ref.read(pushMessagingProvider).setAgreed(false);
    } catch (_) {
      // It is asked once more next time.
    }
  }

  /// The permission can change in the settings of the phone.
  Future<void> refresh() async {
    try {
      final phone = ref.read(pushMessagingProvider);
      if (await phone.agreed() != true) return;
      state = AsyncData(
          await phone.allowed() ? PushAccess.granted : PushAccess.off);
    } catch (_) {
      // Keep what was known.
    }
  }
}

/// Kinds the member switched off; everything is on by default.
final pushOffProvider = StreamProvider.autoDispose<Set<PushKind>>((ref) {
  final uid = ref.watch(authControllerProvider.select((s) => s.user?.id));
  return uid == null
      ? Stream.value(const {})
      : ref.watch(pushSettingsProvider).watchOff(uid);
});

/// Runs as long as the app: keeps the address of this phone with the account
/// that is signed in, and follows a tapped notification.
final pushServiceProvider = Provider<void>((ref) {
  final phone = ref.watch(pushMessagingProvider);
  final cancel = <StreamSubscription<Object?>>[];
  String? registered, pending;
  var closed = false;
  // One after the other: a sign-out must not erase the next member's address.
  var queue = Future<void>.value();
  void next(Future<void> Function() work) => queue = queue.then((_) => work());

  String? member() {
    final auth = ref.read(authControllerProvider);
    return auth.status == AuthStatus.authenticated ? auth.user?.id : null;
  }

  Future<void> register([String? fresh]) async {
    final uid = member();
    if (uid == null ||
        ref.read(accountRestrictedProvider) ||
        ref.read(pushAccessProvider).valueOrNull != PushAccess.granted) return;
    try {
      final token = fresh ?? await phone.token();
      if (closed || token == null || member() != uid) return;
      final key = '$uid $token';
      if (registered == key) return;
      registered = key;
      try {
        await ref.read(pushSettingsProvider).register(token, 'tr');
      } catch (_) {
        if (registered == key) registered = null;
        rethrow;
      }
    } catch (_) {
      // Tried again at the next start.
    }
  }

  Future<void> forget() async {
    if (member() != null ||
        ref.read(pushAccessProvider).valueOrNull != PushAccess.granted) return;
    registered = null;
    try {
      await phone.forgetToken();
    } catch (_) {
      // The next account on this phone takes the address over.
    }
  }

  final router = ref.read(appRouterProvider);
  void follow() {
    final path = pending;
    if (path == null ||
        closed ||
        member() == null ||
        ref.read(profileCompletionProvider).valueOrNull != true) return;
    // The opening screen goes on by itself; wait until it has.
    final here = router.routerDelegate.currentConfiguration;
    if (here.isEmpty || here.uri.path == '/') return;
    pending = null;
    Future.microtask(() {
      if (!closed) router.go(path);
    });
  }

  void open(String? list) {
    pending = switch (list) {
      'room' => '/discovery/room',
      'matches' => '/matches',
      _ => pending,
    };
    follow();
  }

  ref.listen(authControllerProvider, (_, auth) {
    if (auth.status == AuthStatus.authenticated) {
      next(register);
      follow();
    } else if (auth.status == AuthStatus.unauthenticated) {
      next(forget);
    }
  });
  ref.listen(pushAccessProvider, (_, __) => next(register),
      fireImmediately: true);
  ref.listen(accountRestrictedProvider, (_, __) => next(register));
  ref.listen(profileCompletionProvider, (_, __) => follow());
  router.routerDelegate.addListener(follow);
  ref.onDispose(() {
    closed = true;
    router.routerDelegate.removeListener(follow);
    for (final subscription in cancel) {
      subscription.cancel();
    }
  });
  try {
    cancel
      ..add(phone.tokens
          .listen((token) => next(() => register(token)), onError: (_) {}))
      ..add(phone.opened.listen(open, onError: (_) {}));
    unawaited(phone.openedAtStart().then(open, onError: (_) {}));
  } catch (_) {
    // No messaging on this device.
  }
});
