import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/models/profile.dart';
import '../../core/repositories/contacts_repository.dart';
import '../../core/repositories/profile_repository.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/user_avatar.dart';

/// Multi-select user picker (contacts first, plus search). Pops with the
/// selected profiles, or null if cancelled.
class UserPickerScreen extends ConsumerStatefulWidget {
  const UserPickerScreen({
    super.key,
    this.excludeIds = const {},
    this.title = 'Select members',
    this.confirmLabel = 'Done',
  });

  final Set<String> excludeIds;
  final String title;
  final String confirmLabel;

  @override
  ConsumerState<UserPickerScreen> createState() => _UserPickerScreenState();
}

class _UserPickerScreenState extends ConsumerState<UserPickerScreen> {
  final _query = TextEditingController();
  final Map<String, Profile> _selected = {};
  List<Profile> _results = [];
  Timer? _debounce;
  bool _searching = false;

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
        _searching = false;
      });
      return;
    }
    setState(() => _searching = true);
    _debounce = Timer(const Duration(milliseconds: 350), () async {
      try {
        final r = await ref.read(profileRepositoryProvider).search(v);
        if (mounted) setState(() => _results = r);
      } catch (_) {
        if (mounted) setState(() => _results = []);
      } finally {
        if (mounted) setState(() => _searching = false);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final contacts = ref.watch(contactsProvider).valueOrNull ?? const [];
    final searching = _query.text.trim().replaceFirst('@', '').length >= 2;
    final List<Profile> shown = searching
        ? _results
        : [for (final c in contacts) c.profile];
    final visible =
        shown.where((p) => !widget.excludeIds.contains(p.id)).toList();

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        actions: [
          TextButton(
            onPressed: _selected.isEmpty
                ? null
                : () => context.pop(_selected.values.toList()),
            child: Text('${widget.confirmLabel} (${_selected.length})'),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: TextField(
              controller: _query,
              onChanged: _onChanged,
              decoration: const InputDecoration(
                hintText: 'Search by username or name',
                prefixIcon: Icon(Icons.search_rounded),
              ),
            ),
          ),
          if (_selected.isNotEmpty)
            SizedBox(
              height: 44,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                children: [
                  for (final p in _selected.values)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: InputChip(
                        label: Text(p.title),
                        onDeleted: () => setState(() => _selected.remove(p.id)),
                      ),
                    ),
                ],
              ),
            ),
          if (_searching) const LinearProgressIndicator(),
          Expanded(
            child: visible.isEmpty
                ? EmptyState(
                    icon: Icons.person_search_rounded,
                    title: searching ? 'No users found' : 'No contacts yet',
                    message: searching
                        ? null
                        : 'Search by username to find people.',
                  )
                : ListView.builder(
                    itemCount: visible.length,
                    itemBuilder: (_, i) {
                      final p = visible[i];
                      final on = _selected.containsKey(p.id);
                      return CheckboxListTile(
                        value: on,
                        onChanged: (_) => setState(() {
                          on ? _selected.remove(p.id) : _selected[p.id] = p;
                        }),
                        secondary: UserAvatar(
                            name: p.title, avatarPath: p.avatarPath),
                        title: Text(p.title),
                        subtitle: Text('@${p.username ?? ''}'),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
