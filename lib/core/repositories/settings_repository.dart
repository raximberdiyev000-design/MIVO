import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/extras.dart';
import '../services/supabase_providers.dart';

final settingsRepositoryProvider = Provider<SettingsRepository>(
  (ref) => SettingsRepository(
    ref.watch(supabaseClientProvider),
    () => ref.read(currentUserIdProvider),
  ),
);

/// Serverda saqlanadigan foydalanuvchi sozlamalari (maxfiylik, bildirishnoma).
class UserSettingsNotifier extends AsyncNotifier<UserSettings> {
  @override
  Future<UserSettings> build() async {
    final uid = ref.watch(currentUserIdProvider);
    if (uid == null) return const UserSettings();
    return ref.read(settingsRepositoryProvider).fetch();
  }

  /// Optimistik yangilash; xatoda oldingi holatga qaytaradi va xatoni tashlaydi.
  Future<void> modify(UserSettings Function(UserSettings) change) async {
    final before = state.valueOrNull ?? const UserSettings();
    final after = change(before);
    state = AsyncData(after);
    try {
      await ref.read(settingsRepositoryProvider).save(after);
    } catch (e) {
      state = AsyncData(before);
      rethrow;
    }
  }
}

final userSettingsProvider =
    AsyncNotifierProvider<UserSettingsNotifier, UserSettings>(
        UserSettingsNotifier.new);

class SettingsRepository {
  SettingsRepository(this._client, this._uid);
  final SupabaseClient _client;
  final String? Function() _uid;

  String get _me {
    final id = _uid();
    if (id == null) throw StateError('Not signed in');
    return id;
  }

  Future<UserSettings> fetch() async {
    final row = await _client
        .from('user_settings')
        .select(UserSettings.columns)
        .eq('user_id', _me)
        .maybeSingle();
    return row == null ? const UserSettings() : UserSettings.fromMap(row);
  }

  Future<void> save(UserSettings s) => _client.from('user_settings').upsert({
        'user_id': _me,
        'show_online': s.showOnline,
        'photo_visibility': s.photoVisibility,
        'notifications_enabled': s.notificationsEnabled,
        'push_preview': s.pushPreview,
        'language': s.language,
      });
}
