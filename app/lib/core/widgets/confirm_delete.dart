import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme.dart';

/// Shared "Delete activity?" confirmation. Returns true if confirmed.
Future<bool> confirmDeleteActivity(BuildContext context) async {
  HapticFeedback.mediumImpact();
  return await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: AppColors.surface,
          title: Text('Delete activity?', style: AppText.display(22)),
          content: Text(
              'Its route, stats and splits will be removed. This can\'t be undone.',
              style: AppText.body()),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel')),
            FilledButton(
              style: FilledButton.styleFrom(
                  backgroundColor: AppColors.coral,
                  foregroundColor: Colors.black),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Delete'),
            ),
          ],
        ),
      ) ??
      false;
}
