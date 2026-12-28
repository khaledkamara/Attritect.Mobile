import 'package:flutter/material.dart';

import '../data/crud_source.dart';

/// A centered message with an optional button: nothing to show, no access, or no connection.
class CrudMessage extends StatelessWidget {
  const CrudMessage(this.message, {super.key, this.icon = Icons.inbox_outlined, this.action, this.onAction});

  /// What went wrong, with a button to try again.
  factory CrudMessage.failure(CrudResult<Object?> result, CrudSource source, VoidCallback retry) {
    final (icon, text) = switch (result.status) {
      0 => (Icons.cloud_off, result.problem),
      401 => (Icons.lock_outline, source.text('Unauthorized')),
      403 => (Icons.lock_outline, source.text('Forbidden')),
      404 => (Icons.search_off, source.text('NotFound')),
      _ => (Icons.error_outline, result.problem),
    };
    return CrudMessage(text, icon: icon, action: source.text('Try again'), onAction: retry);
  }

  final String message;
  final IconData icon;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 16,
            children: [
              Icon(icon, size: 48, color: Theme.of(context).colorScheme.outline),
              Text(message, textAlign: TextAlign.center),
              if (action != null) FilledButton.tonal(onPressed: onAction, child: Text(action!)),
            ],
          ),
        ),
      );
}
