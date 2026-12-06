import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/models/profile.dart';
import '../../core/navigation/app_router.dart';
import '../../core/repositories/group_repository.dart';
import '../../core/utils/errors.dart';
import '../../core/widgets/user_avatar.dart';

class CreateGroupScreen extends ConsumerStatefulWidget {
  const CreateGroupScreen({super.key});

  @override
  ConsumerState<CreateGroupScreen> createState() => _CreateGroupScreenState();
}

class _CreateGroupScreenState extends ConsumerState<CreateGroupScreen> {
  final _form = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _description = TextEditingController();
  List<Profile> _members = [];
  Uint8List? _avatarBytes;
  String? _avatarName;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _pickMembers() async {
    final result = await context.push<List<Profile>>(Routes.pickUsers);
    if (result != null) setState(() => _members = result);
  }

  Future<void> _pickAvatar() async {
    try {
      final f = await ImagePicker().pickImage(
          source: ImageSource.gallery, maxWidth: 1024, maxHeight: 1024, imageQuality: 85);
      if (f == null) return;
      final bytes = await f.readAsBytes();
      setState(() {
        _avatarBytes = bytes;
        _avatarName = f.name;
      });
    } catch (_) {
      setState(() => _error = 'Could not open the gallery.');
    }
  }

  Future<void> _create() async {
    if (!_form.currentState!.validate()) return;
    if (_members.isEmpty) {
      setState(() => _error = 'Add at least one member.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final repo = ref.read(groupRepositoryProvider);
    try {
      final id = await repo.create(
        title: _title.text,
        description: _description.text,
        memberIds: _members.map((m) => m.id).toList(),
      );
      if (_avatarBytes != null) {
        try {
          final path = await repo.uploadAvatar(
              id, _avatarBytes!, _avatarName ?? 'group.jpg');
          await repo.updateInfo(id, avatarPath: path);
        } catch (_) {
          // The group exists; the avatar can be set later from group info.
        }
      }
      if (mounted) context.pushReplacement(Routes.chat(id));
    } catch (e) {
      if (mounted) setState(() => _error = describeError(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('New group')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Form(
            key: _form,
            child: Column(
              children: [
                GestureDetector(
                  onTap: _saving ? null : _pickAvatar,
                  child: Stack(
                    children: [
                      UserAvatar(
                        name: _title.text.isEmpty ? 'G' : _title.text,
                        radius: 48,
                        localBytes:
                            _avatarBytes == null ? null : MemoryImage(_avatarBytes!),
                      ),
                      Positioned(
                        right: 0,
                        bottom: 0,
                        child: CircleAvatar(
                          radius: 16,
                          backgroundColor: theme.colorScheme.primary,
                          child: Icon(Icons.camera_alt_rounded,
                              size: 17, color: theme.colorScheme.onPrimary),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
                TextFormField(
                  controller: _title,
                  maxLength: 64,
                  onChanged: (_) => setState(() {}),
                  validator: (v) =>
                      (v ?? '').trim().isEmpty ? 'Enter a group name' : null,
                  decoration: const InputDecoration(
                      labelText: 'Group name', counterText: ''),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _description,
                  maxLength: 300,
                  maxLines: 3,
                  decoration: const InputDecoration(
                      labelText: 'Description (optional)'),
                ),
                const SizedBox(height: 8),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.group_add_rounded),
                  title: Text(_members.isEmpty
                      ? 'Add members'
                      : '${_members.length} member${_members.length == 1 ? '' : 's'} selected'),
                  subtitle: _members.isEmpty
                      ? null
                      : Text(_members.map((m) => m.title).join(', '),
                          maxLines: 2, overflow: TextOverflow.ellipsis),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: _saving ? null : _pickMembers,
                ),
                if (_error != null) ...[
                  const SizedBox(height: 8),
                  Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
                ],
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: _saving ? null : _create,
                  child: _saving
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(strokeWidth: 2.5))
                      : const Text('Create group'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
