import 'package:supabase_flutter/supabase_flutter.dart';

/// Converts any thrown error into a message safe to show to the user.
String describeError(Object e) {
  if (e is AuthException) return e.message;
  if (e is PostgrestException) {
    if (e.code == '23505') return 'That value is already taken.';
    if (e.code == '42501') return 'You are not allowed to do that.';
    final m = e.message.toLowerCase();
    if (m.contains('blocked')) return 'You cannot message this user.';
    if (m.contains('rate limit')) {
      return 'You are sending too fast. Please wait a moment.';
    }
    return e.message;
  }
  if (e is StorageException) return e.message;
  if (e is FunctionException) return 'Server function failed (${e.status}).';
  if (e is ArgumentError) return e.message.toString();
  final s = e.toString();
  if (s.contains('SocketException') ||
      s.contains('ClientException') ||
      s.contains('Failed host lookup')) {
    return 'No internet connection.';
  }
  return 'Something went wrong. Please try again.';
}
