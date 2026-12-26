import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_controller.dart';
import '../application/inbox_controller.dart';

/// Wraps a page of one conversation: whatever arrives while it is really on
/// the screen counts as seen.
class MarkSeen extends ConsumerStatefulWidget {
  const MarkSeen({super.key, required this.sessionId, required this.child});
  final String sessionId;
  final Widget child;

  @override
  ConsumerState<MarkSeen> createState() => _MarkSeenState();
}

class _MarkSeenState extends ConsumerState<MarkSeen> {
  late final AppLifecycleListener _lifecycle;
  var _busy = false;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: () => setState(() {}));
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _mark() async {
    final uid = ref.read(authControllerProvider).user?.id;
    if (_busy || uid == null) return;
    _busy = true;
    try {
      await ref.read(inboxRepositoryProvider).markSeen(uid, widget.sessionId);
    } catch (_) {
      // The mark stays and the next look tries again.
    } finally {
      _busy = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final unread = ref.watch(inboxEntryProvider(widget.sessionId)
        .select((entry) => entry?.unread ?? 0));
    final state = WidgetsBinding.instance.lifecycleState;
    if (unread > 0 &&
        (ModalRoute.of(context)?.isCurrent ?? true) &&
        (state == null || state == AppLifecycleState.resumed)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_mark());
      });
    }
    return widget.child;
  }
}
