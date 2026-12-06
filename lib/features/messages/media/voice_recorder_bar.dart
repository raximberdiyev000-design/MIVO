import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

/// Ovoz yozish paneli. Ochilishi bilan yozishni boshlaydi.
/// [onSend] yozuv baytlari va davomiyligi bilan chaqiriladi; [onCancel] bekor qilish.
class VoiceRecorderBar extends StatefulWidget {
  const VoiceRecorderBar({
    super.key,
    required this.onSend,
    required this.onCancel,
    required this.onError,
  });

  final Future<void> Function(Uint8List bytes, int durationMs) onSend;
  final VoidCallback onCancel;
  final void Function(String message) onError;

  static const maxDuration = Duration(minutes: 5);
  static const minDuration = Duration(seconds: 1);

  @override
  State<VoiceRecorderBar> createState() => _VoiceRecorderBarState();
}

class _VoiceRecorderBarState extends State<VoiceRecorderBar> {
  final AudioRecorder _recorder = AudioRecorder();
  final Stopwatch _watch = Stopwatch();
  Timer? _ticker;
  String? _path;
  bool _starting = true;
  bool _sending = false;
  Duration _elapsed = Duration.zero;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    try {
      if (!await _recorder.hasPermission()) {
        widget.onError('Microphone permission denied. Enable it in Android settings.');
        widget.onCancel();
        return;
      }
      final dir = await getTemporaryDirectory();
      _path = '${dir.path}/voice_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await _recorder.start(
        const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 64000),
        path: _path!,
      );
      _watch.start();
      _ticker = Timer.periodic(const Duration(milliseconds: 200), (_) {
        if (!mounted) return;
        setState(() => _elapsed = _watch.elapsed);
        if (_elapsed >= VoiceRecorderBar.maxDuration) _finish(send: true);
      });
      if (mounted) setState(() => _starting = false);
    } catch (_) {
      widget.onError('Could not start recording.');
      widget.onCancel();
    }
  }

  Future<void> _deleteTemp() async {
    final p = _path;
    if (p == null) return;
    try {
      final f = File(p);
      if (await f.exists()) await f.delete();
    } catch (_) {}
  }

  Future<void> _finish({required bool send}) async {
    if (_sending) return;
    _ticker?.cancel();
    _watch.stop();
    final duration = _watch.elapsed;
    String? path;
    try {
      path = await _recorder.stop();
    } catch (_) {}
    if (!send || path == null) {
      await _deleteTemp();
      widget.onCancel();
      return;
    }
    if (duration < VoiceRecorderBar.minDuration) {
      await _deleteTemp();
      widget.onError('Recording is too short.');
      widget.onCancel();
      return;
    }
    setState(() => _sending = true);
    try {
      final bytes = await File(path).readAsBytes();
      await widget.onSend(bytes, duration.inMilliseconds);
    } catch (e) {
      widget.onError('Could not send the voice message.');
    } finally {
      await _deleteTemp();
      widget.onCancel();
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _recorder.dispose();
    super.dispose();
  }

  String _fmt(Duration d) =>
      '${d.inMinutes}:${d.inSeconds.remainder(60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      children: [
        IconButton(
          tooltip: 'Cancel',
          onPressed: _sending ? null : () => _finish(send: false),
          icon: Icon(Icons.delete_outline_rounded, color: scheme.error),
        ),
        Icon(Icons.fiber_manual_record_rounded,
            color: _starting ? scheme.outline : scheme.error, size: 14),
        const SizedBox(width: 8),
        Text(_fmt(_elapsed),
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
        const Spacer(),
        IconButton.filled(
          tooltip: 'Send',
          onPressed: (_starting || _sending) ? null : () => _finish(send: true),
          icon: _sending
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.send_rounded),
        ),
      ],
    );
  }
}
