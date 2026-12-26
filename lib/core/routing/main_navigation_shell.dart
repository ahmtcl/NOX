import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/auth/application/auth_controller.dart';
import '../../features/auth/domain/auth_user.dart';
import '../../features/inbox/application/inbox_controller.dart';
import '../../features/inbox/presentation/unread_mark.dart';
import '../localization/app_localizations.dart';
import '../theme/nox_theme.dart';

const mainTabPaths = [
  '/home',
  '/discovery/room',
  '/matches',
  '/premium',
  '/profile'
];

class MainNavigationShell extends ConsumerWidget {
  const MainNavigationShell(
      {super.key, required this.location, required this.child});
  final String location;
  final Widget child;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authControllerProvider);
    if (auth.status != AuthStatus.authenticated) {
      return const Scaffold(
          backgroundColor: NoxPalette.ground,
          body: Center(child: CircularProgressIndicator()));
    }
    final selected = mainTabPaths.indexOf(location);
    final unread = ref.watch(unreadChatsProvider);
    int news(int tab) => mainTabPaths[tab] == '/discovery/room' ? unread : 0;
    const labels = [
      'Keşfet',
      'Sohbet Odası',
      'Eşleşmeler',
      'Premium',
      'Profil'
    ];
    const icons = [
      Icons.explore_outlined,
      Icons.forum_outlined,
      Icons.favorite_border,
      Icons.workspace_premium_outlined,
      Icons.person_outline
    ];
    const activeIcons = [
      Icons.explore,
      Icons.forum,
      Icons.favorite,
      Icons.workspace_premium,
      Icons.person
    ];
    return PopScope(
        canPop: selected == 0,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop && selected != 0) context.go('/home');
        },
        child: Scaffold(
            backgroundColor: NoxPalette.ground,
            body: KeyedSubtree(key: ValueKey(auth.user!.id), child: child),
            bottomNavigationBar: MediaQuery.withClampedTextScaling(
                maxScaleFactor: 1.2,
                child: Material(
                    key: const ValueKey('main-bottom-navigation'),
                    color: NoxPalette.ground,
                    child: SafeArea(
                        top: false,
                        child: Padding(
                            padding: const EdgeInsets.symmetric(
                                vertical: 8, horizontal: 4),
                            child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  for (var i = 0; i < labels.length; i++)
                                    Expanded(
                                        // Long names get room for full size.
                                        flex: labels[i].length < 10 ? 5 : 6,
                                        child: Semantics(
                                            label: news(i) == 0
                                                ? labels[i]
                                                : '${labels[i]}, ${AppLocalizations.of(context).unreadChats(news(i))}',
                                            selected: i == selected,
                                            button: true,
                                            child: InkWell(
                                                borderRadius:
                                                    BorderRadius.circular(18),
                                                onTap: () {
                                                  if (i != selected)
                                                    context.go(mainTabPaths[i]);
                                                },
                                                child: Padding(
                                                    padding: const EdgeInsets
                                                        .symmetric(
                                                        horizontal: 2,
                                                        vertical: 8),
                                                    child: ExcludeSemantics(
                                                        child: Column(
                                                            mainAxisSize:
                                                                MainAxisSize
                                                                    .min,
                                                            children: [
                                                          Stack(
                                                              clipBehavior:
                                                                  Clip.none,
                                                              children: [
                                                                _TabIcon(
                                                                    i == selected
                                                                        ? activeIcons[
                                                                            i]
                                                                        : icons[
                                                                            i],
                                                                    active: i ==
                                                                        selected),
                                                                Positioned(
                                                                    top: -4,
                                                                    right: 0,
                                                                    child: UnreadMark(
                                                                        news(
                                                                            i))),
                                                              ]),
                                                          const SizedBox(
                                                              height: 4),
                                                          FittedBox(
                                                              fit: BoxFit
                                                                  .scaleDown,
                                                              child: Text(
                                                                  labels[i],
                                                                  style: NoxType.style(
                                                                      i == selected
                                                                          ? 800
                                                                          : 600,
                                                                      size: 12,
                                                                      color: i ==
                                                                              selected
                                                                          ? NoxPalette
                                                                              .text
                                                                          : NoxPalette
                                                                              .muted))),
                                                        ])))))),
                                ])))))));
  }
}

class _TabIcon extends StatelessWidget {
  const _TabIcon(this.icon, {required this.active});
  final IconData icon;
  final bool active;
  @override
  Widget build(BuildContext context) => AnimatedContainer(
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 180),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      decoration: ShapeDecoration(
          color: active ? Colors.white : Colors.white.withValues(alpha: 0),
          shape: const StadiumBorder()),
      child: Icon(icon,
          size: 22, color: active ? NoxPalette.ground : NoxPalette.muted));
}
