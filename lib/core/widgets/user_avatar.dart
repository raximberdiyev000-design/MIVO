import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../repositories/profile_repository.dart';
import '../repositories/storage_urls.dart';

/// Avatar from a private storage path (signed URL, cached) with an initial
/// fallback and an optional online dot for [onlineUserId].
class UserAvatar extends ConsumerWidget {
  const UserAvatar({
    super.key,
    required this.name,
    this.avatarPath,
    this.bucket = 'avatars',
    this.radius = 26,
    this.onlineUserId,
    this.localBytes,
  });

  final String name;
  final String? avatarPath;
  final String bucket;
  final double radius;
  final String? onlineUserId;
  final MemoryImage? localBytes;

  static const _palette = [
    Color(0xFF6C5CE7),
    Color(0xFF0984E3),
    Color(0xFF00B894),
    Color(0xFFE17055),
    Color(0xFFE84393),
    Color(0xFFF39C12),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final color = _palette[name.hashCode.abs() % _palette.length];
    final initial = name.trim().isEmpty ? '?' : name.trim()[0].toUpperCase();

    final fallback = CircleAvatar(
      radius: radius,
      backgroundColor: color,
      child: Text(initial,
          style: TextStyle(
              color: Colors.white,
              fontSize: radius * 0.8,
              fontWeight: FontWeight.w700)),
    );

    Widget avatar = fallback;
    if (localBytes != null) {
      avatar = CircleAvatar(radius: radius, backgroundImage: localBytes);
    } else if (avatarPath != null) {
      final url =
          ref.watch(signedUrlProvider(storageKey(bucket, avatarPath!))).valueOrNull;
      if (url != null) {
        avatar = CachedNetworkImage(
          imageUrl: url,
          cacheKey: '$bucket|$avatarPath',
          imageBuilder: (_, img) =>
              CircleAvatar(radius: radius, backgroundImage: img),
          placeholder: (_, __) => fallback,
          errorWidget: (_, __, ___) => fallback,
        );
      }
    }

    if (onlineUserId == null) return avatar;
    final online =
        ref.watch(presenceProvider(onlineUserId!)).valueOrNull?.isOnline ??
            false;
    if (!online) return avatar;
    return Stack(
      children: [
        avatar,
        Positioned(
          right: 0,
          bottom: 0,
          child: Container(
            width: radius * 0.5,
            height: radius * 0.5,
            decoration: BoxDecoration(
              color: const Color(0xFF2ECC71),
              shape: BoxShape.circle,
              border: Border.all(
                  color: Theme.of(context).scaffoldBackgroundColor, width: 2),
            ),
          ),
        ),
      ],
    );
  }
}
