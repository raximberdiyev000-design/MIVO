import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/repositories/profile_repository.dart';
import '../../core/utils/errors.dart';
import '../../core/utils/validators.dart';
import '../../core/widgets/user_avatar.dart';

enum _UsernameStatus { idle, checking, available, taken, invalid, error }

/// Used both for first-time setup ([isSetup] = true) and for editing.
class ProfileFormScreen extends ConsumerStatefulWidget {
  const ProfileFormScreen({super.key, required this.isSetup});
  final bool isSetup;

  @override
  ConsumerState<ProfileFormScreen> createState() => _ProfileFormScreenState();
}

class _ProfileFormScreenState extends ConsumerState<ProfileFormScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _username = TextEditingController();
  final _bio = TextEditingController();

  String? _originalUsername;
  String? _avatarPath;
  Uint8List? _pickedBytes;
  String? _pickedName;

  Timer? _debounce;
  _UsernameStatus _status = _UsernameStatus.idle;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final p = ref.read(myProfileProvider).valueOrNull;
    if (p != null) {
      _name.text = p.displayName;
      _username.text = p.username ?? '';
      _bio.text = p.bio;
      _originalUsername = p.username;
      _avatarPath = p.avatarPath;
      if (p.username != null) _status = _UsernameStatus.available;
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _name.dispose();
    _username.dispose();
    _bio.dispose();
    super.dispose();
  }

  void _onUsernameChanged(String v) {
    _debounce?.cancel();
    final value = v.trim().toLowerCase();
    if (Validators.username(value) != null) {
      setState(() => _status =
          value.isEmpty ? _UsernameStatus.idle : _UsernameStatus.invalid);
      return;
    }
    if (value == _originalUsername) {
      setState(() => _status = _UsernameStatus.available);
      return;
    }
    setState(() => _status = _UsernameStatus.checking);
    _debounce = Timer(const Duration(milliseconds: 500), () async {
      try {
        final free =
            await ref.read(profileRepositoryProvider).isUsernameAvailable(value);
        if (!mounted || _username.text.trim().toLowerCase() != value) return;
        setState(() => _status =
            free ? _UsernameStatus.available : _UsernameStatus.taken);
      } catch (_) {
        if (mounted) setState(() => _status = _UsernameStatus.error);
      }
    });
  }

  Future<void> _pickImage() async {
    try {
      final file = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1024,
        maxHeight: 1024,
        imageQuality: 85,
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      if (bytes.length > ProfileRepository.maxAvatarBytes) {
        setState(() => _error = 'Image must be smaller than 5 MB.');
        return;
      }
      setState(() {
        _pickedBytes = bytes;
        _pickedName = file.name;
        _error = null;
      });
    } catch (e) {
      setState(() => _error = 'Could not open the gallery.');
    }
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    if (_status == _UsernameStatus.taken ||
        _status == _UsernameStatus.checking) {
      setState(() => _error = _status == _UsernameStatus.taken
          ? 'That username is already taken.'
          : 'Still checking the username, one moment.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final repo = ref.read(profileRepositoryProvider);
    try {
      String? newAvatar;
      if (_pickedBytes != null) {
        newAvatar = await repo.uploadAvatar(
            _pickedBytes!, _pickedName ?? 'avatar.jpg');
      }
      await repo.save(
        displayName: _name.text,
        username: _username.text,
        bio: _bio.text,
        avatarPath: newAvatar,
      );
      ref.invalidate(myProfileProvider);
      await ref.read(myProfileProvider.future);
      if (!mounted) return;
      if (widget.isSetup) {
        // Router redirect moves a completed profile to /chats.
      } else {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Profile saved')));
        context.pop();
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = describeError(e);
          if (e.toString().contains('23505')) _status = _UsernameStatus.taken;
        });
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget? _usernameSuffix() {
    switch (_status) {
      case _UsernameStatus.checking:
        return const Padding(
          padding: EdgeInsets.all(14),
          child: SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2)),
        );
      case _UsernameStatus.available:
        return const Icon(Icons.check_circle_rounded, color: Colors.green);
      case _UsernameStatus.taken:
      case _UsernameStatus.invalid:
        return Icon(Icons.error_rounded,
            color: Theme.of(context).colorScheme.error);
      default:
        return null;
    }
  }

  String? _usernameHelper() {
    switch (_status) {
      case _UsernameStatus.available:
        return 'Username is available';
      case _UsernameStatus.taken:
        return 'Username is already taken';
      case _UsernameStatus.error:
        return 'Could not check availability';
      default:
        return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final name = _name.text.isEmpty ? 'You' : _name.text;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.isSetup ? 'Set up your profile' : 'Edit profile'),
        automaticallyImplyLeading: !widget.isSetup,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Form(
            key: _form,
            child: Column(
              children: [
                GestureDetector(
                  onTap: _saving ? null : _pickImage,
                  child: Stack(
                    children: [
                      UserAvatar(
                        name: name,
                        avatarPath: _avatarPath,
                        radius: 52,
                        localBytes: _pickedBytes == null
                            ? null
                            : MemoryImage(_pickedBytes!),
                      ),
                      Positioned(
                        right: 0,
                        bottom: 0,
                        child: CircleAvatar(
                          radius: 17,
                          backgroundColor: theme.colorScheme.primary,
                          child: Icon(Icons.camera_alt_rounded,
                              size: 18, color: theme.colorScheme.onPrimary),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 28),
                TextFormField(
                  controller: _name,
                  textCapitalization: TextCapitalization.words,
                  maxLength: 64,
                  validator: Validators.displayName,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                      labelText: 'Name', counterText: ''),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _username,
                  maxLength: 32,
                  autocorrect: false,
                  validator: Validators.username,
                  onChanged: _onUsernameChanged,
                  decoration: InputDecoration(
                    labelText: 'Username',
                    prefixText: '@',
                    counterText: '',
                    helperText: _usernameHelper(),
                    suffixIcon: _usernameSuffix(),
                  ),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _bio,
                  maxLength: 300,
                  maxLines: 3,
                  validator: Validators.bio,
                  decoration: const InputDecoration(labelText: 'Bio (optional)'),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 8),
                  Text(_error!,
                      style: TextStyle(color: theme.colorScheme.error)),
                ],
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: _saving ? null : _save,
                  child: _saving
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(strokeWidth: 2.5))
                      : Text(widget.isSetup ? 'Continue' : 'Save'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
