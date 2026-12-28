import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/localization/app_localizations.dart';
import '../../../core/theme/nox_theme.dart';
import '../../../core/widgets/nox_ui.dart';
import '../../auth/application/auth_controller.dart';
import '../../profile/presentation/personal_profile_page.dart';
import '../application/push_controller.dart';
import '../data/push_messaging.dart';

class NotificationSettingsPage extends ConsumerStatefulWidget {
  const NotificationSettingsPage({super.key});

  @override
  ConsumerState<NotificationSettingsPage> createState() =>
      _NotificationSettingsPageState();
}

class _NotificationSettingsPageState
    extends ConsumerState<NotificationSettingsPage> {
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
        onResume: () => ref.read(pushAccessProvider.notifier).refresh());
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _allow() async {
    final l = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    if (!await ref.read(pushAccessProvider.notifier).request()) {
      messenger.showSnackBar(SnackBar(content: Text(l.pushBlocked)));
    }
  }

  Future<void> _set(PushKind kind, bool on) async {
    final uid = ref.read(authControllerProvider).user?.id;
    if (uid == null) return;
    final l = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(pushSettingsProvider).set(uid, kind, on);
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(l.pushSaveFailed)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final access = ref.watch(pushAccessProvider).valueOrNull;
    final off = ref.watch(pushOffProvider);
    const muted = TextStyle(color: NoxPalette.muted, height: 1.4);
    return PersonalProfileFrame(title: l.pushTitle, children: [
      if (access != null && access != PushAccess.granted) ...[
        NoxCard(
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
              Text(l.pushClosed, style: muted),
              const SizedBox(height: 12),
              FilledButton(onPressed: _allow, child: Text(l.pushAllow)),
            ])),
        const SizedBox(height: 16),
      ],
      ...off.when(
          loading: () => [const Center(child: CircularProgressIndicator())],
          error: (_, __) => [
                Text(l.pushLoadFailed),
                TextButton(
                    onPressed: () => ref.invalidate(pushOffProvider),
                    child: Text(l.matchesRetry)),
              ],
          data: (off) => [
                NoxCard(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Column(children: [
                      for (final kind in PushKind.values)
                        SwitchListTile(
                            title: Text(l.pushKind(kind)),
                            subtitle: Text(l.pushKindBody(kind)),
                            value: !off.contains(kind),
                            onChanged: (on) => _set(kind, on)),
                    ])),
              ]),
      const SizedBox(height: 16),
      Text(l.pushPrivacy, style: muted),
    ]);
  }
}
