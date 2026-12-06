import 'package:flutter/material.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../core/config/app_config.dart';
import '../../core/models/extras.dart';
import '../../core/navigation/app_router.dart';
import '../../core/repositories/settings_repository.dart';
import '../../core/services/push_service.dart';
import '../../core/services/supabase_providers.dart';
import '../../core/theme/theme_controller.dart';
import '../../core/utils/errors.dart';
import '../../core/widgets/app_logo.dart';
import '../../core/widgets/empty_state.dart';

/// Sozlamalarning barcha ichki bo'limlari: account, privacy, notifications,
/// chat, language, storage, help, about.
class SettingsDetailScreen extends ConsumerWidget {
  const SettingsDetailScreen({super.key, required this.section});
  final String section;

  static const titles = {
    'account': 'Account',
    'privacy': 'Privacy and security',
    'notifications': 'Notifications',
    'chat': 'Chat settings',
    'language': 'Language',
    'storage': 'Storage and data',
    'help': 'Help',
    'about': 'About',
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final title = titles[section];
    return Scaffold(
      appBar: AppBar(title: Text(title ?? 'Settings')),
      body: switch (section) {
        'account' => const _AccountSection(),
        'privacy' => const _PrivacySection(),
        'notifications' => const _NotificationsSection(),
        'chat' => const _ChatSection(),
        'language' => const _LanguageSection(),
        'storage' => const _StorageSection(),
        'help' => const _HelpSection(),
        'about' => const _AboutSection(),
        _ => const EmptyState(
            icon: Icons.help_outline_rounded, title: 'Unknown section'),
      },
    );
  }
}

void _snack(BuildContext c, String m) {
  if (!c.mounted) return;
  ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(m)));
}

/// Sozlamani saqlaydi; xatoda xabar ko'rsatadi (qiymat avtomatik qaytariladi).
Future<void> _save(BuildContext context, WidgetRef ref,
    UserSettings Function(UserSettings) change) async {
  try {
    await ref.read(userSettingsProvider.notifier).update(change);
  } catch (e) {
    _snack(context, describeError(e));
  }
}

// ---------------------------------------------------------------- Account

class _AccountSection extends ConsumerWidget {
  const _AccountSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final phone = ref.watch(sessionProvider)?.user.phone;
    return ListView(
      children: [
        ListTile(
          leading: const Icon(Icons.phone_rounded),
          title: const Text('Phone number'),
          subtitle: Text(
              (phone == null || phone.isEmpty) ? 'Not available' : '+$phone'),
        ),
        ListTile(
          leading: const Icon(Icons.edit_rounded),
          title: const Text('Edit profile'),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () => context.push(Routes.editProfile),
        ),
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Text(
            'Your phone number is private. Other users cannot see it; they find you by username or name.',
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------- Privacy

class _PrivacySection extends ConsumerWidget {
  const _PrivacySection();

  static const _labels = {
    'everyone': 'Everyone',
    'contacts': 'My contacts',
    'nobody': 'Nobody',
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(userSettingsProvider);
    return async.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => EmptyState(
        icon: Icons.cloud_off_rounded,
        title: 'Could not load settings',
        message: describeError(e),
        actionLabel: 'Retry',
        onAction: () => ref.invalidate(userSettingsProvider),
      ),
      data: (s) => ListView(
        children: [
          SwitchListTile(
            secondary: const Icon(Icons.circle_rounded),
            title: const Text('Show online status'),
            subtitle: const Text(
                'When off, others cannot see when you are online or your last seen time.'),
            value: s.showOnline,
            onChanged: (v) =>
                _save(context, ref, (x) => x.copyWith(showOnline: v)),
          ),
          ListTile(
            leading: const Icon(Icons.account_circle_rounded),
            title: const Text('Who can see my profile photo'),
            subtitle: Text(_labels[s.photoVisibility] ?? 'Everyone'),
            onTap: () async {
              final v = await showModalBottomSheet<String>(
                context: context,
                showDragHandle: true,
                builder: (c) => SafeArea(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    for (final e in _labels.entries)
                      RadioListTile<String>(
                        value: e.key,
                        groupValue: s.photoVisibility,
                        title: Text(e.value),
                        onChanged: (v) => Navigator.pop(c, v),
                      ),
                  ]),
                ),
              );
              if (v != null && context.mounted) {
                await _save(context, ref, (x) => x.copyWith(photoVisibility: v));
              }
            },
          ),
          ListTile(
            leading: const Icon(Icons.block_rounded),
            title: const Text('Blocked users'),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => context.push(Routes.blocked),
          ),
          const Divider(),
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text(
              'Security note: MIVO protects messages in transit (TLS) and on the server with access rules, '
              'but messages are not end-to-end encrypted.',
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------- Notifications

class _NotificationsSection extends ConsumerWidget {
  const _NotificationsSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(userSettingsProvider);
    final push = ref.watch(pushStatusProvider);
    final statusText = switch (push) {
      PushStatus.active => 'Push notifications are active on this device.',
      PushStatus.denied =>
        'Notification permission was denied. Enable it in Android settings.',
      PushStatus.unavailable =>
        'Push is not configured in this build (Firebase config missing).',
      PushStatus.notStarted => 'Starting...',
    };
    return async.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => EmptyState(
        icon: Icons.cloud_off_rounded,
        title: 'Could not load settings',
        message: describeError(e),
        actionLabel: 'Retry',
        onAction: () => ref.invalidate(userSettingsProvider),
      ),
      data: (s) => ListView(
        children: [
          ListTile(
            leading: Icon(push == PushStatus.active
                ? Icons.notifications_active_rounded
                : Icons.notifications_off_rounded),
            title: const Text('Device status'),
            subtitle: Text(statusText),
          ),
          SwitchListTile(
            secondary: const Icon(Icons.notifications_rounded),
            title: const Text('Message notifications'),
            value: s.notificationsEnabled,
            onChanged: (v) =>
                _save(context, ref, (x) => x.copyWith(notificationsEnabled: v)),
          ),
          SwitchListTile(
            secondary: const Icon(Icons.visibility_rounded),
            title: const Text('Show message preview'),
            subtitle: const Text('When off, notifications say only "New message".'),
            value: s.pushPreview,
            onChanged: s.notificationsEnabled
                ? (v) => _save(context, ref, (x) => x.copyWith(pushPreview: v))
                : null,
          ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------------- Chat

class _ChatSection extends ConsumerWidget {
  const _ChatSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scale = ref.watch(textScaleProvider);
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text('Text size', style: Theme.of(context).textTheme.titleMedium),
        Slider(
          value: scale,
          min: 0.85,
          max: 1.3,
          divisions: 9,
          label: '${(scale * 100).round()}%',
          onChanged: (v) => ref.read(textScaleProvider.notifier).set(v),
        ),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(16),
          ),
          child: const Text('This is how message text will look.'),
        ),
        const SizedBox(height: 16),
        TextButton(
          onPressed: () => ref.read(textScaleProvider.notifier).set(1.0),
          child: const Text('Reset to default'),
        ),
      ],
    );
  }
}

// --------------------------------------------------------------- Language

class _LanguageSection extends ConsumerWidget {
  const _LanguageSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Hozircha faqat inglizcha interfeys mavjud; boshqalari tarjima tayyor
    // bo'lgach yoqiladi. Soxta tanlov ko'rsatilmaydi.
    return ListView(
      children: const [
        RadioListTile<String>(
          value: 'en',
          groupValue: 'en',
          onChanged: null,
          title: Text('English'),
          subtitle: Text('Current'),
        ),
        ListTile(
          enabled: false,
          leading: Icon(Icons.translate_rounded),
          title: Text('O\'zbekcha'),
          subtitle: Text('Coming soon'),
        ),
        ListTile(
          enabled: false,
          leading: Icon(Icons.translate_rounded),
          title: Text('Русский'),
          subtitle: Text('Coming soon'),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------- Storage

class _StorageSection extends StatefulWidget {
  const _StorageSection();

  @override
  State<_StorageSection> createState() => _StorageSectionState();
}

class _StorageSectionState extends State<_StorageSection> {
  bool _clearing = false;

  Future<void> _clear() async {
    setState(() => _clearing = true);
    try {
      await DefaultCacheManager().emptyCache();
      imageCache.clear();
      imageCache.clearLiveImages();
      _snack(context, 'Cached media cleared.');
    } catch (_) {
      _snack(context, 'Could not clear the cache.');
    } finally {
      if (mounted) setState(() => _clearing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      children: [
        const Padding(
          padding: EdgeInsets.all(16),
          child: Text(
            'Photos and avatars you view are cached on this device so they load faster. '
            'Clearing the cache does not delete any messages; media is downloaded again when needed.',
          ),
        ),
        ListTile(
          leading: _clearing
              ? const SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.cleaning_services_rounded),
          title: const Text('Clear cached media'),
          onTap: _clearing ? null : _clear,
        ),
      ],
    );
  }
}

// ------------------------------------------------------------------- Help

class _HelpSection extends StatelessWidget {
  const _HelpSection();

  @override
  Widget build(BuildContext context) {
    const items = [
      (
        'How do I find people?',
        'Open Chats, tap the pencil button and search by username or name. '
            'You can also add people to Contacts from their profile.'
      ),
      (
        'I did not receive the SMS code',
        'Check the number includes the country code, wait for the countdown to finish and tap "Resend code".'
      ),
      (
        'How do I block or report someone?',
        'Open their profile (tap their name in a chat) and choose Block or Report. '
            'You can also report a single message from its long-press menu.'
      ),
      (
        'How do I delete a message?',
        'Long-press your message and choose "Delete for everyone".'
      ),
      (
        'Are my messages end-to-end encrypted?',
        'No. Messages are protected in transit and by server access rules, but not end-to-end encrypted.'
      ),
    ];
    return ListView(
      children: [
        for (final (q, a) in items)
          ExpansionTile(
            title: Text(q),
            childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            expandedCrossAxisAlignment: CrossAxisAlignment.start,
            children: [Text(a)],
          ),
      ],
    );
  }
}

// ------------------------------------------------------------------ About

class _AboutSection extends StatelessWidget {
  const _AboutSection();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return FutureBuilder<PackageInfo>(
      future: PackageInfo.fromPlatform(),
      builder: (context, snap) {
        final v = snap.data;
        return ListView(
          padding: const EdgeInsets.all(24),
          children: [
            const Center(child: AppLogo(size: 88)),
            const SizedBox(height: 16),
            Center(
                child: Text(AppConfig.appName,
                    style: theme.textTheme.headlineMedium)),
            Center(
              child: Text(
                v == null ? '' : 'Version ${v.version} (${v.buildNumber})',
                style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant),
              ),
            ),
            const SizedBox(height: 24),
            Text(AppConfig.tagline,
                textAlign: TextAlign.center, style: theme.textTheme.bodyLarge),
            const SizedBox(height: 24),
            Text(
              'Privacy and security',
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            const Text(
              'MIVO is a server-protected messenger: traffic is encrypted with TLS and each user can only '
              'access their own data through database access rules. It is not end-to-end encrypted, so the '
              'service operator can technically read stored messages.',
            ),
          ],
        );
      },
    );
  }
}
