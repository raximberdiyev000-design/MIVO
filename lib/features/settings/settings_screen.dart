import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/config/app_config.dart';
import '../../core/navigation/app_router.dart';
import '../../core/repositories/auth_repository.dart';
import '../../core/repositories/profile_repository.dart';
import '../../core/services/push_service.dart';
import '../../core/theme/app_theme.dart';
import 'settings_detail_screen.dart';
import '../../core/theme/theme_controller.dart';
import '../../core/utils/errors.dart';
import '../../core/widgets/app_logo.dart';
import '../../core/widgets/user_avatar.dart';

/// Asosiy sozlamalar: profil kartasi, bo'limlar (settings_detail_screen.dart),
/// ko'rinish (mavzu va aksent rang), chiqish va hisobni o'chirish.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  Future<void> _logout(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Log out?'),
        content: const Text('You can sign back in with your phone number.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Cancel')),
          TextButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Log out')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ref.read(pushServiceProvider).unregister();
      await ref.read(authRepositoryProvider).signOut();
    } catch (e) {
      if (context.mounted) _snack(context, describeError(e));
    }
  }

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Delete account?'),
        content: const Text(
            'This permanently deletes your profile and the messages you sent. '
            'It cannot be undone.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Cancel')),
          TextButton(
              onPressed: () => Navigator.pop(c, true),
              child: Text('Delete',
                  style: TextStyle(color: Theme.of(c).colorScheme.error))),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ref.read(authRepositoryProvider).deleteAccount();
    } catch (e) {
      if (context.mounted) {
        _snack(context,
            'Could not delete account: ${describeError(e)} (is the delete-account function deployed?)');
      }
    }
  }

  void _snack(BuildContext context, String msg) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final mode = ref.watch(themeModeProvider);
    final accent = ref.watch(accentColorProvider);
    final profile = ref.watch(myProfileProvider).valueOrNull;

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          if (profile != null)
            Card(
              color: theme.colorScheme.surfaceContainerHighest
                  .withValues(alpha: 0.5),
              child: ListTile(
                contentPadding: const EdgeInsets.all(14),
                leading: UserAvatar(
                    name: profile.title,
                    avatarPath: profile.avatarPath,
                    radius: 28),
                title: Text(profile.title, style: theme.textTheme.titleMedium),
                subtitle: Text('@${profile.username ?? ''}'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => context.push(Routes.editProfile),
              ),
            ),
          const SizedBox(height: 12),
          for (final s in const [
            ('account', Icons.person_outline_rounded),
            ('privacy', Icons.lock_outline_rounded),
            ('notifications', Icons.notifications_none_rounded),
            ('chat', Icons.chat_bubble_outline_rounded),
            ('language', Icons.language_rounded),
            ('storage', Icons.storage_rounded),
            ('help', Icons.help_outline_rounded),
            ('about', Icons.info_outline_rounded),
          ])
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(s.$2),
              title: Text(SettingsDetailScreen.titles[s.$1]!),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => context.push(Routes.settingsSection(s.$1)),
            ),
          const SizedBox(height: 12),
          Text('Appearance', style: theme.textTheme.titleMedium),
          const SizedBox(height: 12),
          SegmentedButton<ThemeMode>(
            segments: const [
              ButtonSegment(
                  value: ThemeMode.system,
                  label: Text('System'),
                  icon: Icon(Icons.phone_android_rounded)),
              ButtonSegment(
                  value: ThemeMode.light,
                  label: Text('Light'),
                  icon: Icon(Icons.light_mode_rounded)),
              ButtonSegment(
                  value: ThemeMode.dark,
                  label: Text('Dark'),
                  icon: Icon(Icons.dark_mode_rounded)),
            ],
            selected: {mode},
            onSelectionChanged: (s) =>
                ref.read(themeModeProvider.notifier).set(s.first),
          ),
          const SizedBox(height: 24),
          Text('Accent color', style: theme.textTheme.titleMedium),
          const SizedBox(height: 12),
          Wrap(
            spacing: 14,
            runSpacing: 14,
            children: [
              for (final c in AppTheme.accentOptions)
                GestureDetector(
                  onTap: () => ref.read(accentColorProvider.notifier).set(c),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: c,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: c.toARGB32() == accent.toARGB32()
                            ? theme.colorScheme.onSurface
                            : Colors.transparent,
                        width: 3,
                      ),
                    ),
                    child: c.toARGB32() == accent.toARGB32()
                        ? const Icon(Icons.check, color: Colors.white)
                        : null,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 32),
          Text('Account', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.logout_rounded),
            title: const Text('Log out'),
            onTap: () => _logout(context, ref),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.delete_forever_rounded,
                color: theme.colorScheme.error),
            title: Text('Delete account',
                style: TextStyle(color: theme.colorScheme.error)),
            onTap: () => _delete(context, ref),
          ),
          const SizedBox(height: 32),
          Center(
            child: Column(
              children: [
                const AppLogo(size: 56),
                const SizedBox(height: 10),
                Text(AppConfig.appName, style: theme.textTheme.titleMedium),
                Text('Version 0.1.0',
                    style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
