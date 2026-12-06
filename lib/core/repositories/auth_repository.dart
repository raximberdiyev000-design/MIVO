import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/supabase_providers.dart';

final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => AuthRepository(ref.watch(supabaseClientProvider)),
);

/// Real Supabase phone auth. Requires an SMS provider (Twilio, MessageBird,
/// Vonage or Textlocal) enabled under Authentication > Providers > Phone.
class AuthRepository {
  AuthRepository(this._client);
  final SupabaseClient _client;

  /// Sends an SMS code to an E.164 number such as +998901234567.
  Future<void> sendOtp(String phone) => _client.auth.signInWithOtp(phone: phone);

  Future<AuthResponse> verifyOtp({
    required String phone,
    required String token,
  }) =>
      _client.auth.verifyOTP(phone: phone, token: token, type: OtpType.sms);

  Future<void> signOut() => _client.auth.signOut();

  /// Calls the `delete-account` Edge Function (which uses the service-role key
  /// on the server) and then clears the local session.
  Future<void> deleteAccount() async {
    final res = await _client.functions.invoke('delete-account');
    if (res.status != 200) {
      throw FunctionException(status: res.status, details: res.data);
    }
    await _client.auth.signOut();
  }
}
