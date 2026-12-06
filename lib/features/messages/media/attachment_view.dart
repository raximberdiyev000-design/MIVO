import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/models/extras.dart';
import '../../../core/repositories/storage_urls.dart';
import 'media_viewers.dart';
import 'voice_player.dart';

String formatBytes(int b) {
  if (b < 1024) return '$b B';
  if (b < 1024 * 1024) return '${(b / 1024).toStringAsFixed(1)} KB';
  return '${(b / (1024 * 1024)).toStringAsFixed(1)} MB';
}

/// Xabar qo'shimchasini turiga qarab ko'rsatadi (rasm, video, fayl, ovoz).
/// Fayllar faqat imzolangan (vaqtinchalik) URL orqali olinadi.
class AttachmentView extends ConsumerWidget {
  const AttachmentView({
    super.key,
    required this.kind,
    required this.attachment,
    required this.foreground,
  });

  final String kind;
  final MessageAttachment? attachment;
  final Color foreground;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final a = attachment;
    if (a == null) {
      return SizedBox(
        width: 160,
        height: 60,
        child: Center(
          child: SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2, color: foreground)),
        ),
      );
    }
    final key = storageKey('chat-media', a.storagePath);
    final url = ref.watch(signedUrlProvider(key)).valueOrNull;

    switch (kind) {
      case 'image':
        return _image(context, a, url, key);
      case 'video':
        return _video(context, a, url);
      case 'voice':
        return VoicePlayer(
            url: url, durationMs: a.durationMs, color: foreground);
      default:
        return _file(context, a, url);
    }
  }

  Widget _image(BuildContext context, MessageAttachment a, String? url, String key) {
    final ratio = (a.width != null && a.height != null && a.height! > 0)
        ? (a.width! / a.height!).clamp(0.6, 1.8)
        : 1.3;
    return GestureDetector(
      onTap: url == null
          ? null
          : () => Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => ImageViewerScreen(url: url, cacheKey: key))),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: AspectRatio(
          aspectRatio: ratio.toDouble(),
          child: url == null
              ? Container(color: foreground.withValues(alpha: 0.1))
              : CachedNetworkImage(
                  imageUrl: url,
                  cacheKey: key,
                  fit: BoxFit.cover,
                  placeholder: (_, __) =>
                      Container(color: foreground.withValues(alpha: 0.1)),
                  errorWidget: (_, __, ___) => Icon(Icons.broken_image_rounded,
                      color: foreground.withValues(alpha: 0.6)),
                ),
        ),
      ),
    );
  }

  Widget _video(BuildContext context, MessageAttachment a, String? url) {
    return GestureDetector(
      onTap: url == null
          ? null
          : () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => VideoViewerScreen(url: url))),
      child: Container(
        width: 220,
        height: 140,
        decoration: BoxDecoration(
          color: Colors.black87,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            const Icon(Icons.play_circle_fill_rounded,
                size: 52, color: Colors.white),
            Positioned(
              left: 10,
              bottom: 8,
              right: 10,
              child: Text(
                '${a.fileName} · ${formatBytes(a.sizeBytes)}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white70, fontSize: 12),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _file(BuildContext context, MessageAttachment a, String? url) {
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: url == null
          ? null
          : () async {
              final ok = await launchUrl(Uri.parse(url),
                  mode: LaunchMode.externalApplication);
              if (!ok && context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                    content: Text('No app found to open this file.')));
              }
            },
      child: SizedBox(
        width: 220,
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: foreground.withValues(alpha: 0.15),
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.insert_drive_file_rounded, color: foreground),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(a.fileName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          color: foreground, fontWeight: FontWeight.w600)),
                  Text(formatBytes(a.sizeBytes),
                      style: TextStyle(
                          color: foreground.withValues(alpha: 0.7), fontSize: 12)),
                ],
              ),
            ),
            Icon(Icons.download_rounded, color: foreground.withValues(alpha: 0.8)),
          ],
        ),
      ),
    );
  }
}
