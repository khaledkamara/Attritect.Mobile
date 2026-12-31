import 'package:flutter/material.dart';

import '../data/crud_source.dart';

/// Asks before something that matters. True only for a clear yes.
Future<bool> confirm(BuildContext context, String question, {required String yes, required String no}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        content: Text(question),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(no)),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(yes)),
        ],
      ),
    ) ??
    false;

/// Opens one of the phone's file screens, and says so when that fails.
Future<T?> fileScreen<T>(BuildContext context, CrudSource source, Future<T> Function() open) async {
  try {
    return await open();
  } catch (error) {
    debugPrint('File: $error');
    if (context.mounted) showProblem(context, source.text('File problem'));
    return null;
  }
}

void showProblem(BuildContext context, String text) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
