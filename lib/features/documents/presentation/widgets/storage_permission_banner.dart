import 'package:flutter/material.dart';

class StoragePermissionBanner extends StatelessWidget {
  const StoragePermissionBanner({
    super.key,
    required this.onGrantTap,
    required this.onBrowseTap,
  });

  final VoidCallback onGrantTap;
  final VoidCallback onBrowseTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: theme.colorScheme.primary.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: theme.colorScheme.primary.withValues(alpha: 0.18),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.folder_open_rounded,
                color: theme.colorScheme.primary,
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Show all PDF & Word files automatically',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Allow storage access so Downloads, Documents, and WhatsApp files appear right here.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              FilledButton.tonal(
                onPressed: onGrantTap,
                child: const Text('Allow Access'),
              ),
              const SizedBox(width: 8),
              TextButton(
                onPressed: onBrowseTap,
                child: const Text('Browse Manually'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

