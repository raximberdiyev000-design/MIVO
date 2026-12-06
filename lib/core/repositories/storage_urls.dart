import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/supabase_providers.dart';

/// Key format: `<bucket>|<path>`.
String storageKey(String bucket, String path) => '$bucket|$path';

/// Signed URL for a private storage object, cached ~50 minutes.
/// Files are never exposed through public URLs.
final signedUrlProvider =
    FutureProvider.autoDispose.family<String?, String>((ref, key) async {
  final link = ref.keepAlive();
  final timer = Timer(const Duration(minutes: 50), link.close);
  ref.onDispose(timer.cancel);

  final i = key.indexOf('|');
  final bucket = key.substring(0, i);
  final path = key.substring(i + 1);
  try {
    return await ref
        .read(supabaseClientProvider)
        .storage
        .from(bucket)
        .createSignedUrl(path, 3600);
  } catch (_) {
    // e.g. hidden by the owner's photo-visibility setting
    link.close();
    return null;
  }
});
