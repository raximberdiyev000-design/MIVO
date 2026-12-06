import 'package:flutter/material.dart';

import '../../core/widgets/empty_state.dart';

/// Shown when the app was started without Supabase credentials.
class SetupRequiredScreen extends StatelessWidget {
  const SetupRequiredScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: SafeArea(
        child: EmptyState(
          icon: Icons.settings_suggest_rounded,
          title: 'Backend not configured',
          message:
              'Create a Supabase project, copy .env.example to .env and fill in '
              'SUPABASE_URL and SUPABASE_ANON_KEY, then run:\n\n'
              'flutter run --dart-define-from-file=.env\n\n'
              'Phone login also needs an SMS provider enabled in Supabase '
              '(Authentication > Providers > Phone).',
        ),
      ),
    );
  }
}
