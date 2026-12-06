import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/models/profile.dart';
import '../../core/navigation/app_router.dart';
import '../../core/repositories/chat_repository.dart';
import '../../core/repositories/profile_repository.dart';
import '../../core/utils/errors.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/user_avatar.dart';

/// Search users by username or display name and start a private chat.
class NewChatScreen extends ConsumerStatefulWidget {
  const NewChatScreen({super.key});

  @override
  ConsumerState<NewChatScreen> createState() => _NewChatScreenState();
}

class _NewChatScreenState extends ConsumerState<NewChatScreen> {
  final _query = TextEditingController();
  Timer? _debounce;
  List<Profile> _results = [];
  bool _loading = false;
  bool _starting = false;
  String? _error;

  @override
  void dispose() {
    _debounce?.cancel();
    _query.dispose();
    super.dispose();
  }

  void _onChanged(String v) {
    _debounce?.cancel();
    if (v.trim().replaceFirst('@', '').length < 2) {
      setState(() {
        _results = [];
        _error = null;
        _loading = false;
      });
      return;
    }
    setState(() => _loading = true);
    _debounce = Timer(const Duration(milliseconds: 350), () async {
      try {
        final r = await ref.read(profileRepositoryProvider).search(v);
        if (!mounted || _query.text != v) return;
        setState(() {
          _results = r;
          _error = null;
          _loading = false;
        });
      } catch (e) {
        if (mounted) {
          setState(() {
            _error = describeError(e);
            _loading = false;
          });
        }
      }
    });
  }

  Future<void> _start(Profile p) async {
    if (_starting) return;
    setState(() => _starting = true);
    try {
      final id =
          await ref.read(chatRepositoryProvider).getOrCreatePrivateChat(p.id);
      if (mounted) context.pushReplacement(Routes.chat(id));
    } catch (e) {
      if (mounted) {
        setState(() => _starting = false);
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(describeError(e))));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('New chat')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: TextField(
              controller: _query,
              autofocus: true,
              onChanged: _onChanged,
              decoration: const InputDecoration(
                hintText: 'Search by username or name',
                prefixIcon: Icon(Icons.search_rounded),
              ),
            ),
          ),
          if (_loading || _starting) const LinearProgressIndicator(),
          Expanded(
            child: _error != null
                ? EmptyState(
                    icon: Icons.cloud_off_rounded,
                    title: 'Search failed',
                    message: _error)
                : _results.isEmpty
                    ? EmptyState(
                        icon: Icons.person_search_rounded,
                        title: _query.text.trim().length < 2
                            ? 'Find people'
                            : (_loading ? 'Searching...' : 'No users found'),
                        message: _query.text.trim().length < 2
                            ? 'Type at least 2 characters.'
                            : null,
                      )
                    : ListView.builder(
                        itemCount: _results.length,
                        itemBuilder: (_, i) {
                          final p = _results[i];
                          return ListTile(
                            leading: UserAvatar(
                                name: p.title, avatarPath: p.avatarPath),
                            title: Text(p.title,
                                style: theme.textTheme.titleMedium),
                            subtitle: Text('@${p.username ?? ''}'),
                            onTap: () => _start(p),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}
