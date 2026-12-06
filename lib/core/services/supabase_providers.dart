import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/app_config.dart';

/// Only read when [AppConfig.isSupabaseConfigured] is true.
final supabaseClientProvider =
    Provider<SupabaseClient>((ref) => Supabase.instance.client);

final authStateProvider = StreamProvider<AuthState>((ref) {
  if (!AppConfig.isSupabaseConfigured) return const Stream.empty();
  return ref.watch(supabaseClientProvider).auth.onAuthStateChange;
});

/// Current session (null when signed out or Supabase is not configured).
final sessionProvider = Provider<Session?>((ref) {
  if (!AppConfig.isSupabaseConfigured) return null;
  ref.watch(authStateProvider);
  return ref.read(supabaseClientProvider).auth.currentSession;
});

final currentUserIdProvider =
    Provider<String?>((ref) => ref.watch(sessionProvider)?.user.id);
