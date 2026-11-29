import 'package:flutter/material.dart';

class EmptyLibraryView extends StatelessWidget {
  const EmptyLibraryView({
    super.key,
    required this.isFiltered,
    required this.onPickFile,
    required this.onClearFilter,
  });

  final bool isFiltered;
  final VoidCallback onPickFile;
  final VoidCallback onClearFilter;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest
                    .withValues(alpha: 0.6),
                shape: BoxShape.circle,
              ),
              child: Icon(
                isFiltered
                    ? Icons.filter_list_off_rounded
                    : Icons.auto_stories_rounded,
                size: 32,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              isFiltered ? 'No matching documents' : 'No PDF or Word files yet',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 6),
            Text(
              isFiltered
                  ? 'Try clearing your filter or search query.'
                  : 'Open any PDF, DOC, or DOCX file from your device in full screen.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: isFiltered ? onClearFilter : onPickFile,
              icon: Icon(
                isFiltered ? Icons.clear_all_rounded : Icons.folder_open_rounded,
              ),
              label: Text(isFiltered ? 'Show All Files' : 'Open File'),
            ),
          ],
        ),
      ),
    );
  }
}

