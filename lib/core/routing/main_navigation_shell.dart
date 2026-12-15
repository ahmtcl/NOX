import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/auth/application/auth_controller.dart';
import '../../features/auth/domain/auth_user.dart';
import '../../features/splash/presentation/welcome_page.dart';

const mainTabPaths = ['/home', '/discovery/room', '/matches', '/profile'];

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
          backgroundColor: WelcomePage.cream,
          body: Center(child: CircularProgressIndicator()));
    }
    final selected = mainTabPaths.indexOf(location);
    const labels = ['Keşfet', 'Keşif Odası', 'Eşleşmeler', 'Profil'];
    const icons = [
      Icons.explore_outlined,
      Icons.forum_outlined,
      Icons.favorite_border,
      Icons.person_outline
    ];
    const activeIcons = [
      Icons.explore,
      Icons.forum,
      Icons.favorite,
      Icons.person
    ];
    return PopScope(
        canPop: selected == 0,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop && selected != 0) context.go('/home');
        },
        child: Scaffold(
            backgroundColor: WelcomePage.cream,
            body: KeyedSubtree(key: ValueKey(auth.user!.id), child: child),
            bottomNavigationBar: Material(
                key: const ValueKey('main-bottom-navigation'),
                color: WelcomePage.cream,
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(24)),
                child: SafeArea(
                    top: false,
                    child: Padding(
                        padding: const EdgeInsets.symmetric(
                            vertical: 8, horizontal: 4),
                        child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              for (var i = 0; i < 4; i++)
                                Expanded(
                                    child: Semantics(
                                        label: labels[i],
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
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                        horizontal: 2,
                                                        vertical: 8),
                                                child: ExcludeSemantics(
                                                    child: Column(
                                                        mainAxisSize:
                                                            MainAxisSize.min,
                                                        children: [
                                                      Icon(
                                                          i == selected
                                                              ? activeIcons[i]
                                                              : icons[i],
                                                          color:
                                                              WelcomePage.navy,
                                                          size: 22),
                                                      const SizedBox(height: 5),
                                                      Text(labels[i],
                                                          textAlign:
                                                              TextAlign.center,
                                                          style: TextStyle(
                                                              color: WelcomePage
                                                                  .navy,
                                                              fontSize: 11,
                                                              fontWeight: i ==
                                                                      selected
                                                                  ? FontWeight
                                                                      .w600
                                                                  : FontWeight
                                                                      .w400)),
                                                    ])))))),
                            ]))))));
  }
}
