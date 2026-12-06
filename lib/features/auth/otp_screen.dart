import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/navigation/app_router.dart';
import '../../core/repositories/auth_repository.dart';
import '../../core/utils/errors.dart';

class OtpScreen extends ConsumerStatefulWidget {
  const OtpScreen({super.key, required this.phone});
  final String? phone;

  @override
  ConsumerState<OtpScreen> createState() => _OtpScreenState();
}

class _OtpScreenState extends ConsumerState<OtpScreen> {
  static const _resendSeconds = 60;

  final _code = TextEditingController();
  Timer? _timer;
  int _remaining = _resendSeconds;
  bool _verifying = false;
  bool _resending = false;
  String? _error;
  String? _info;

  @override
  void initState() {
    super.initState();
    if (widget.phone == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) context.go(Routes.phone);
      });
      return;
    }
    _startTimer();
  }

  void _startTimer() {
    _timer?.cancel();
    setState(() => _remaining = _resendSeconds);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      if (_remaining <= 1) {
        t.cancel();
        setState(() => _remaining = 0);
      } else {
        setState(() => _remaining--);
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _code.dispose();
    super.dispose();
  }

  Future<void> _verify() async {
    final token = _code.text.trim();
    if (token.length != 6 || _verifying) return;
    setState(() {
      _verifying = true;
      _error = null;
      _info = null;
    });
    try {
      await ref
          .read(authRepositoryProvider)
          .verifyOtp(phone: widget.phone!, token: token);
      // Success: the session change makes the router redirect automatically
      // (to profile setup for new users, otherwise to chats). Keep spinner.
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _verifying = false;
        _error = describeError(e);
        _code.clear();
      });
    }
  }

  Future<void> _resend() async {
    if (_remaining > 0 || _resending) return;
    setState(() {
      _resending = true;
      _error = null;
      _info = null;
    });
    try {
      await ref.read(authRepositoryProvider).sendOtp(widget.phone!);
      if (!mounted) return;
      _startTimer();
      setState(() => _info = 'A new code was sent.');
    } catch (e) {
      if (mounted) setState(() => _error = describeError(e));
    } finally {
      if (mounted) setState(() => _resending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: () => context.pop()),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Verification code',
                  style: theme.textTheme.headlineMedium),
              const SizedBox(height: 8),
              Text(
                'Enter the 6-digit code sent to ${widget.phone ?? ''}.',
                style: theme.textTheme.bodyLarge
                    ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              ),
              const SizedBox(height: 28),
              TextField(
                controller: _code,
                enabled: !_verifying,
                autofocus: true,
                maxLength: 6,
                keyboardType: TextInputType.number,
                textAlign: TextAlign.center,
                autofillHints: const [AutofillHints.oneTimeCode],
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                style: const TextStyle(
                    fontSize: 30, fontWeight: FontWeight.w700, letterSpacing: 14),
                decoration: const InputDecoration(counterText: ''),
                onChanged: (v) {
                  if (v.length == 6) _verify();
                },
              ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
              ],
              if (_info != null) ...[
                const SizedBox(height: 8),
                Text(_info!, style: TextStyle(color: theme.colorScheme.primary)),
              ],
              const SizedBox(height: 24),
              FilledButton(
                onPressed:
                    (_verifying || _code.text.length != 6) ? null : _verify,
                child: _verifying
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(strokeWidth: 2.5))
                    : const Text('Verify'),
              ),
              const SizedBox(height: 16),
              Center(
                child: TextButton(
                  onPressed: (_remaining > 0 || _resending || _verifying)
                      ? null
                      : _resend,
                  child: Text(_remaining > 0
                      ? 'Resend code in 0:${_remaining.toString().padLeft(2, '0')}'
                      : (_resending ? 'Sending...' : 'Resend code')),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
