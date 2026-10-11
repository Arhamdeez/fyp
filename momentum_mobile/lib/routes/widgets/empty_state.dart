import 'package:flutter/material.dart';

import '../../theme/momentum_theme.dart';

enum EmptyStateType {
  firstUse,
  noResults,
  noInternet,
  gpsDisabled,
  error,
}

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.type,
    this.message,
    this.onRetry,
  });

  final EmptyStateType type;
  final String? message;
  final VoidCallback? onRetry;

  ({String title, String body, String? action}) _copy() => switch (type) {
        EmptyStateType.firstUse => (
            title: 'Set a trip',
            body: message ?? 'Pick from and to, then find routes.',
            action: null,
          ),
        EmptyStateType.noResults => (
            title: 'No routes',
            body: message ?? 'Try a different pair of places.',
            action: 'Retry',
          ),
        EmptyStateType.noInternet => (
            title: 'Offline',
            body: message ?? 'Reconnect and try again.',
            action: 'Retry',
          ),
        EmptyStateType.gpsDisabled => (
            title: 'Location off',
            body: message ?? 'Allow location to use your current place.',
            action: 'Retry',
          ),
        EmptyStateType.error => (
            title: 'Couldn’t load',
            body: message ?? 'Something failed. Try once more.',
            action: 'Retry',
          ),
      };

  @override
  Widget build(BuildContext context) {
    final copy = _copy();
    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 28, 28, 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            copy.title,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 8),
          Text(
            copy.body,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: MomentumColors.muted,
                  height: 1.45,
                ),
          ),
          if (copy.action != null && onRetry != null) ...[
            const SizedBox(height: 16),
            TextButton(onPressed: onRetry, child: Text(copy.action!)),
          ],
        ],
      ),
    );
  }
}
