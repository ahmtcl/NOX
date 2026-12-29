import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/auth/application/auth_controller.dart';
import '../widgets/broken_view.dart';
import '../../features/auth/domain/auth_user.dart';
import '../../features/auth/presentation/forgot_password_page.dart';
import '../../features/auth/presentation/login_page.dart';
import '../../features/auth/presentation/legal_page.dart';
import '../../features/profile/presentation/profile_setup_page.dart';
import '../../features/profile/presentation/personal_profile_page.dart';
import '../../features/profile/presentation/profile_edit_page.dart';
import '../../features/profile/presentation/account_settings_page.dart';
import '../../features/profile/presentation/discovery_preferences_page.dart';
import '../../features/profile/application/profile_completion_provider.dart';
import '../../features/discovery/presentation/discovery_page.dart';
import '../../features/discovery/presentation/incoming_interests_page.dart';
import '../../features/discovery/presentation/discovery_filter_page.dart';
import '../../features/discovery/presentation/three_questions_page.dart';
import '../../features/discovery/presentation/discovery_room_page.dart';
import '../../features/discovery/presentation/hidden_chat_page.dart';
import '../../features/discovery/presentation/photo_reveal_page.dart';
import '../../features/match/presentation/match_page.dart';
import '../../features/auth/presentation/register_page.dart';
import '../../features/auth/presentation/verify_email_page.dart';
import '../../features/chat/presentation/chat_page.dart';
import '../../features/onboarding/presentation/onboarding_page.dart';
import '../../features/splash/presentation/splash_page.dart';
import '../../features/splash/presentation/welcome_page.dart';
import '../../features/notifications/presentation/notification_settings_page.dart';
import '../../features/onboarding/application/onboarding_providers.dart';
import '../../features/premium/presentation/premium_page.dart';
import '../../features/moderation/presentation/photo_review_page.dart';
import '../../features/moderation/presentation/selfie_review_page.dart';
import '../../features/moderation/presentation/report_case_page.dart';
import '../../features/inbox/presentation/mark_seen.dart';
import '../../features/moderation/presentation/members_page.dart';
import '../../features/moderation/presentation/reports_page.dart';
import '../../features/standing/application/standing_controller.dart';
import '../../features/standing/presentation/standing_page.dart';
import '../../features/verification/presentation/verification_page.dart';
import '../../features/visibility/presentation/visibility_page.dart';
import 'main_navigation_shell.dart';

final _routerRefreshProvider = Provider<_RouterRefresh>((ref) {
  final refresh = _RouterRefresh();
  ref.listen<AuthState>(authControllerProvider, (_, __) => refresh.notify());
  ref.listen<AsyncValue<bool>>(
      profileCompletionProvider, (_, __) => refresh.notify());
  ref.listen(standingNoticeProvider, (_, __) => refresh.notify());
  ref.onDispose(refresh.dispose);
  return refresh;
});

final appRouterProvider = Provider<GoRouter>((ref) {
  final refresh = ref.watch(_routerRefreshProvider);
  // The refresh listener updates guards without replacing the navigator.
  ref.read(profileCompletionProvider);
  return GoRouter(
    initialLocation: '/',
    refreshListenable: refresh,
    errorBuilder: (_, __) => const BrokenView(),
    redirect: (context, state) async {
      final auth = ref.read(authControllerProvider);
      final location = state.matchedLocation;
      final isAuthRoute = location.startsWith('/auth');
      final isProtected = location.startsWith('/profile') ||
          location.startsWith('/settings') ||
          location == '/home' ||
          location == '/discovery/interests' ||
          location == '/discovery/filters' ||
          location == '/discovery/room' ||
          location.startsWith('/discovery/sessions/') ||
          location == '/matches' ||
          location == '/premium' ||
          location == '/standing' ||
          location == '/chat';
      final profileCompleted =
          ref.read(profileCompletionProvider).valueOrNull == true;
      if (auth.status == AuthStatus.loading ||
          location == '/' ||
          location == '/onboarding') return null;
      if (auth.status == AuthStatus.unauthenticated ||
          auth.status == AuthStatus.error) {
        if (location == '/welcome' &&
            !await ref.read(onboardingCompletionStoreProvider).isCompleted()) {
          return '/onboarding';
        }
        return location == '/auth'
            ? '/welcome'
            : isProtected
                ? '/auth/login'
                : null;
      }
      if (auth.status == AuthStatus.verificationRequired)
        return location == '/auth/verify-email' ? null : '/auth/verify-email';
      // A warning to read or a closed account comes before everything else.
      if (ref.read(standingNoticeProvider) != null) {
        return location == '/standing' || location.startsWith('/legal')
            ? null
            : '/standing';
      }
      if (location == '/standing') return '/home';
      if (auth.status == AuthStatus.authenticated &&
          mainTabPaths.contains(location)) {
        try {
          if (!await ref.read(onboardingCompletionStoreProvider).isCompleted())
            return '/onboarding';
        } catch (_) {
          return '/onboarding';
        }
        // Recheck after asynchronous stores to avoid accepting a stale account.
        final current = ref.read(authControllerProvider);
        if (current.status != AuthStatus.authenticated ||
            current.user?.id != auth.user?.id) return '/auth/login';
        if (!await ref.read(profileCompletionProvider.future))
          return '/profile/setup';
        final resolved = ref.read(authControllerProvider);
        if (resolved.status != AuthStatus.authenticated ||
            resolved.user?.id != auth.user?.id) return '/auth/login';
      }
      if (auth.status == AuthStatus.authenticated &&
          (isAuthRoute ||
              location == '/welcome' ||
              location == '/profile/setup')) {
        return profileCompleted ? '/home' : '/profile/setup';
      }
      return null;
    },
    routes: [
      GoRoute(path: '/', builder: (context, state) => const SplashPage()),
      GoRoute(
          path: '/discovery/sessions/:sessionId/reveal',
          builder: (_, state) => MarkSeen(
              sessionId: state.pathParameters['sessionId']!,
              child: PhotoRevealPage(
                  sessionId: state.pathParameters['sessionId']!,
                  userAUid: state.uri.queryParameters['userA'] ?? '',
                  userBUid: state.uri.queryParameters['userB'] ?? ''))),
      GoRoute(
          path: '/discovery/sessions/:sessionId/hidden-chat',
          builder: (_, state) => MarkSeen(
              sessionId: state.pathParameters['sessionId']!,
              child: HiddenChatPage(
                  sessionId: state.pathParameters['sessionId']!,
                  userAUid: state.uri.queryParameters['userA'] ?? '',
                  userBUid: state.uri.queryParameters['userB'] ?? ''))),
      GoRoute(
          path: '/discovery/sessions/:sessionId/questions',
          builder: (_, state) => MarkSeen(
              sessionId: state.pathParameters['sessionId']!,
              child: ThreeQuestionsPage(
                  sessionId: state.pathParameters['sessionId']!,
                  userAUid: state.uri.queryParameters['userA'] ?? '',
                  userBUid: state.uri.queryParameters['userB'] ?? ''))),
      GoRoute(path: '/welcome', builder: (_, __) => const WelcomePage()),
      GoRoute(
          path: '/onboarding',
          builder: (context, state) => const OnboardingPage()),
      GoRoute(path: '/auth', redirect: (_, __) => '/auth/login'),
      GoRoute(
          path: '/auth/login', builder: (context, state) => const LoginPage()),
      GoRoute(
          path: '/auth/register',
          builder: (context, state) => const RegisterPage()),
      GoRoute(
          path: '/auth/forgot-password',
          builder: (context, state) => const ForgotPasswordPage()),
      GoRoute(
          path: '/auth/verify-email',
          builder: (context, state) => const VerifyEmailPage()),
      GoRoute(
          path: '/profile/setup',
          builder: (context, state) => const ProfileSetupPage()),
      GoRoute(
          path: '/profile/edit', builder: (_, __) => const ProfileEditPage()),
      GoRoute(
          path: '/settings', builder: (_, __) => const AccountSettingsPage()),
      GoRoute(
          path: '/settings/discovery',
          builder: (_, __) => const DiscoveryPreferencesPage()),
      GoRoute(
          path: '/settings/privacy',
          builder: (_, __) => const PrivacySettingsPage()),
      GoRoute(
          path: '/settings/photos',
          builder: (_, __) => const PhotoReviewPage()),
      GoRoute(
          path: '/settings/selfies',
          builder: (_, __) => const SelfieReviewPage()),
      GoRoute(
          path: '/settings/reports', builder: (_, __) => const ReportsPage()),
      GoRoute(
          path: '/settings/visibility',
          builder: (_, __) => const VisibilityPage()),
      GoRoute(
          path: '/settings/notifications',
          builder: (_, __) => const NotificationSettingsPage()),
      GoRoute(
          path: '/settings/members', builder: (_, __) => const MembersPage()),
      GoRoute(
          path: '/settings/reports/:uid',
          builder: (_, state) =>
              ReportCasePage(uid: state.pathParameters['uid']!)),
      GoRoute(path: '/standing', builder: (_, __) => const StandingPage()),
      GoRoute(
          path: '/profile/verify',
          builder: (_, __) => const VerificationPage()),
      ShellRoute(
        builder: (_, state, child) =>
            MainNavigationShell(location: state.uri.path, child: child),
        routes: [
          GoRoute(path: '/home', builder: (_, __) => const DiscoveryPage()),
          GoRoute(
              path: '/discovery/room',
              builder: (_, __) => const DiscoveryRoomPage()),
          GoRoute(path: '/matches', builder: (_, __) => const MatchPage()),
          GoRoute(path: '/premium', builder: (_, __) => const PremiumPage()),
          GoRoute(
              path: '/profile',
              builder: (_, __) => const PersonalProfilePage()),
        ],
      ),
      GoRoute(
          path: '/discovery/interests',
          builder: (_, __) => const IncomingInterestsPage()),
      GoRoute(
          path: '/discovery/filters',
          builder: (_, __) => const DiscoveryFilterPage()),
      GoRoute(
        path: '/chat',
        redirect: (_, state) =>
            state.extra is ChatRouteArgs ? null : '/matches',
        builder: (_, state) => ChatPage(args: state.extra! as ChatRouteArgs),
      ),
      GoRoute(
          path: '/legal/privacy',
          builder: (context, state) => const LegalPage(isPrivacy: true)),
      GoRoute(
          path: '/legal/terms',
          builder: (context, state) => const LegalPage(isPrivacy: false)),
    ],
  );
});

class _RouterRefresh extends ChangeNotifier {
  void notify() => notifyListeners();
}
