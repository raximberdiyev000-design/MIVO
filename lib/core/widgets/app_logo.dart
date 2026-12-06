import 'package:flutter/material.dart';

import '../config/app_config.dart';

/// App logo used on splash, onboarding and about screens.
///
/// To use your own logo, drop a PNG at `assets/images/logo.png`
/// (see [AppConfig.logoAsset]). If the file is missing, a built-in
/// placeholder is drawn instead, so nothing else needs to change.
class AppLogo extends StatelessWidget {
  const AppLogo({super.key, this.size = 96});

  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ClipRRect(
      borderRadius: BorderRadius.circular(size * 0.28),
      child: SizedBox(
        width: size,
        height: size,
        child: Image.asset(
          AppConfig.logoAsset,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [scheme.primary, scheme.tertiary],
              ),
            ),
            child: Center(
              child: Icon(
                Icons.bubble_chart_rounded,
                size: size * 0.55,
                color: scheme.onPrimary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
