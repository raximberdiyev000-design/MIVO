import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/auth/otp_screen.dart';
import '../../features/auth/phone_screen.dart';
import '../../features/auth/setup_required_screen.dart';
import '../../features/chats/chats_screen.dart';
import '../../features/chats/new_chat_screen.dart';
import '../../features/contacts/contacts_screen.dart';
import '../../features/home/home_shell.dart';
import '../../features/messages/chat_screen.dart';
import '../../features/onboarding/onboarding_screen.dart';
import '../../features/profile/profile_form_screen.dart';
import '../../features/groups/create_group_screen.dart';
import '../../features/groups/group_info_screen.dart';
import '../../features/groups/user_picker_screen.dart';
import '../../features/profile/user_profile_screen.dart';
import '../../features/settings/blocked_users_screen.dart';
import '../../features/settings/settings_detail_screen.dart';
import '../../features/settings/settings_screen.dart';
import '../../features/splash/splash_screen.dart';
import '../config/app_config.dart';
import '../repositories/profile_repository.dart';
import '../services/supabase_providers.dart';

abstract class Routes {
  static const splash = '/splash';
  static const onboarding = '/onboarding';
  static const setupRequired = '/setup-required';
  static const phone = '/phone';
  static const otp = '/otp';
  static const profileSetup = '/profile-setup';
  static const editProfile = '/edit-profile';
  static const chats = '/chats';
  static const contacts = '/contacts';
  static const settings = '/settings';
  static const newChat = '/new-chat';
  static const newGroup = '/new-group';
  static const pickUsers = '/pick-users';
  static const blocked = '/blocked-users';
  static const settingsDetail = '/settings-detail/:section';
  static String settingsSection(String s) => '/settings-detail/$s';
  static String chat(String id) => '/chat/$id';
  static String user(String id) => '/user/$id';
  static String groupInfo(String id) => '/group/$id';
}

final _rootKey = GlobalKey<NavigatorState>(debugLabel: 'root');

final routerProvider = Provider<GoRouter>((ref) {
  // Re-evaluate redirects whenever auth or the profile changes.
  final refresh = ValueNotifier<int>(0);
  ref.listen(sessionProvider, (_, __) => refresh.value++);
  ref.listen(myProfileProvider, (_, __) => refresh.value++);
  ref.onDispose(refresh.dispose);

  String? redirect(BuildContext context, GoRouterState state) {
    final loc = state.matchedLocation;
    if (loc == Routes.splash || loc == Routes.onboarding) return null;

    if (!AppConfig.isSupabaseConfigured) {
      return loc == Routes.setupRequired ? null : Routes.setupRequired;
    }

    final session = ref.read(sessionProvider);
    if (session == null) {
      return (loc == Routes.phone || loc == Routes.otp) ? null : Routes.phone;
    }

    final profile = ref.read(myProfileProvider);
    if (profile.isLoading && !profile.hasValue) return null;

    final p = profile.valueOrNull;
    final needsSetup = profile.hasValue && (p == null || !p.isComplete);
    if (needsSetup) {
      return loc == Routes.profileSetup ? null : Routes.profileSetup;
    }

    const entryRoutes = {
      Routes.phone,
      Routes.otp,
      Routes.profileSetup,
      Routes.setupRequired,
    };
    if (entryRoutes.contains(loc)) return Routes.chats;
    return null;
  }

  return GoRouter(
    navigatorKey: _rootKey,
    initialLocation: Routes.splash,
    refreshListenable: refresh,
    redirect: redirect,
    routes: [
      GoRoute(path: Routes.splash, builder: (_, __) => const SplashScreen()),
      GoRoute(
        path: Routes.onboarding,
        pageBuilder: (_, state) => CustomTransitionPage(
          key: state.pageKey,
          child: const OnboardingScreen(),
          transitionsBuilder: (_, anim, __, child) =>
              FadeTransition(opacity: anim, child: child),
        ),
      ),
      GoRoute(
        path: Routes.setupRequired,
        builder: (_, __) => const SetupRequiredScreen(),
      ),
      GoRoute(path: Routes.phone, builder: (_, __) => const PhoneScreen()),
      GoRoute(
        path: Routes.otp,
        builder: (_, state) => OtpScreen(phone: state.extra as String?),
      ),
      GoRoute(
        path: Routes.profileSetup,
        builder: (_, __) => const ProfileFormScreen(isSetup: true),
      ),
      GoRoute(
        path: Routes.editProfile,
        builder: (_, __) => const ProfileFormScreen(isSetup: false),
      ),
      GoRoute(path: Routes.newChat, builder: (_, __) => const NewChatScreen()),
      GoRoute(
        path: '/chat/:id',
        builder: (_, state) => ChatScreen(chatId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/user/:id',
        builder: (_, state) =>
            UserProfileScreen(userId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/group/:id',
        builder: (_, state) =>
            GroupInfoScreen(chatId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: Routes.newGroup,
        builder: (_, __) => const CreateGroupScreen(),
      ),
      GoRoute(
        path: Routes.pickUsers,
        builder: (_, state) =>
            UserPickerScreen(excludeIds: (state.extra as Set<String>?) ?? const {}),
      ),
      GoRoute(
        path: Routes.blocked,
        builder: (_, __) => const BlockedUsersScreen(),
      ),
      GoRoute(
        path: Routes.settingsDetail,
        builder: (_, state) =>
            SettingsDetailScreen(section: state.pathParameters['section']!),
      ),
      StatefulShellRoute.indexedStack(
        builder: (_, __, shell) => HomeShell(shell: shell),
        branches: [
          StatefulShellBranch(routes: [
            GoRoute(
                path: Routes.chats, builder: (_, __) => const ChatsScreen()),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
                path: Routes.contacts,
                builder: (_, __) => const ContactsScreen()),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
                path: Routes.settings,
                builder: (_, __) => const SettingsScreen()),
          ]),
        ],
      ),
    ],
  );
});
