import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../navigation/app_router.dart';
import 'supabase_providers.dart';

enum PushStatus { notStarted, unavailable, denied, active }

final pushStatusProvider = StateProvider<PushStatus>((_) => PushStatus.notStarted);

final pushServiceProvider = Provider<PushService>(
  (ref) => PushService(ref),
);

/// FCM tokenini ro'yxatdan o'tkazadi va bildirishnoma bosilganda suhbatni ochadi.
///
/// `android/app/google-services.json` bo'lmasa Firebase ishga tushmaydi — ilova
/// buzilmaydi, holat [PushStatus.unavailable] bo'ladi (README'ga qarang).
class PushService {
  PushService(this._ref);
  final Ref _ref;

  StreamSubscription<String>? _refreshSub;
  StreamSubscription<RemoteMessage>? _openedSub;
  bool _started = false;

  Future<void> start() async {
    if (_started) return;
    _started = true;
    try {
      await Firebase.initializeApp();
    } catch (_) {
      _ref.read(pushStatusProvider.notifier).state = PushStatus.unavailable;
      return;
    }

    try {
      final messaging = FirebaseMessaging.instance;
      final settings = await messaging.requestPermission();
      if (settings.authorizationStatus == AuthorizationStatus.denied) {
        _ref.read(pushStatusProvider.notifier).state = PushStatus.denied;
        return;
      }

      final token = await messaging.getToken();
      if (token != null) await _register(token);
      _refreshSub = messaging.onTokenRefresh.listen(_register);

      // Ilova fonda bo'lib, bildirishnoma bosilganda.
      _openedSub = FirebaseMessaging.onMessageOpenedApp.listen(_open);
      // Ilova butunlay yopiq bo'lib, bildirishnoma bilan ochilganda.
      final initial = await messaging.getInitialMessage();
      if (initial != null) _open(initial);

      _ref.read(pushStatusProvider.notifier).state = PushStatus.active;
    } catch (_) {
      _ref.read(pushStatusProvider.notifier).state = PushStatus.unavailable;
    }
  }

  Future<void> _register(String token) async {
    try {
      await _ref
          .read(supabaseClientProvider)
          .rpc('register_device_token', params: {'p_token': token});
    } catch (_) {/* keyingi ishga tushirishda qayta uriniladi */}
  }

  void _open(RemoteMessage m) {
    final id = m.data['conversation_id'];
    if (id is String && id.isNotEmpty) {
      _ref.read(routerProvider).push(Routes.chat(id));
    }
  }

  /// Chiqishdan oldin: shu qurilmaga bildirishnoma kelmasligi uchun tokenni o'chiradi.
  Future<void> unregister() async {
    try {
      final token = await FirebaseMessaging.instance.getToken();
      if (token != null) {
        await _ref
            .read(supabaseClientProvider)
            .from('device_tokens')
            .delete()
            .eq('token', token);
      }
      await FirebaseMessaging.instance.deleteToken();
    } catch (_) {}
  }

  void dispose() {
    _refreshSub?.cancel();
    _openedSub?.cancel();
  }
}
