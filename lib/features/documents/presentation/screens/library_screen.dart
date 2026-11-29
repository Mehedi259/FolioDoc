import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/router/app_router.dart';
import '../../../../app/theme/app_theme.dart';
import '../../domain/entities/document_item.dart';
import '../providers/document_providers.dart';
import '../widgets/document_list_tile.dart';
import '../widgets/empty_library_view.dart';
import '../widgets/share_sheet_bottom_sheet.dart';
import '../widgets/storage_permission_banner.dart';

class LibraryScreen extends ConsumerStatefulWidget {
  const LibraryScreen({super.key});

  @override
  ConsumerState<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends ConsumerState<LibraryScreen> {
  final TextEditingController _searchController = TextEditingController();
  late final AppLifecycleListener _lifecycleListener;
  bool _searchOpen = false;
  bool _bannerDismissed = false;

  @override
  void initState() {
    super.initState();
    _lifecycleListener = AppLifecycleListener(
      onResume: _onAppResumed,
    );
  }

  @override
  void dispose() {
    _lifecycleListener.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _onAppResumed() async {
    await ref.read(storagePermissionProvider.notifier).refresh();
    await ref.read(libraryDocumentsProvider.notifier).refresh();
  }

  Future<void> _openDocument(DocumentItem document) async {
    await ref.read(libraryDocumentsProvider.notifier).recordOpened(document);
    if (!mounted) return;
    await AppRouter.openDocument(context, document);
  }

  Future<void> _pickAndOpenFile() async {
    final result = await ref.read(pickDocumentUseCaseProvider).call();
    if (!mounted) return;

    result.fold(
      onSuccess: (doc) async {
        if (doc == null) return;
        await ref.read(libraryDocumentsProvider.notifier).refresh();
        if (!mounted) return;
        await AppRouter.openDocument(context, doc);
      },
      onFailure: (failure) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(failure.message),
            behavior: SnackBarBehavior.floating,
          ),
        );
      },
    );
  }

  Future<void> _requestStorageAccess() async {
    final granted =
        await ref.read(storagePermissionProvider.notifier).requestAccess();
    if (granted && mounted) {
      await ref.read(libraryDocumentsProvider.notifier).refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final allDocsAsync = ref.watch(libraryDocumentsProvider);
    final filteredDocsAsync = ref.watch(filteredDocumentsProvider);
    final activeFilter = ref.watch(documentFilterProvider);
    final searchQuery = ref.watch(searchQueryProvider);
    final permissionState = ref.watch(storagePermissionProvider).value;

    final allDocs = allDocsAsync.value ?? const <DocumentItem>[];
    final pdfCount = allDocs.where((d) => d.kind.isPdf).length;
    final wordCount = allDocs.where((d) => d.kind.isWord).length;

    final showPermissionBanner = !_bannerDismissed &&
        permissionState != null &&
        !permissionState.granted;

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 16,
        title: _searchOpen
            ? TextField(
                controller: _searchController,
                autofocus: true,
                decoration: const InputDecoration(
                  hintText: 'Search PDF or Word files...',
                  border: InputBorder.none,
                ),
                onChanged: (value) =>
                    ref.read(searchQueryProvider.notifier).setQuery(value),
              )
            : Row(
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: AppTheme.navyPrimary,
                      borderRadius: BorderRadius.circular(9),
                    ),
                    alignment: Alignment.center,
                    child: const Icon(
                      Icons.auto_stories_rounded,
                      color: Colors.white,
                      size: 18,
                    ),
                  ),
                  const SizedBox(width: 10),
                  const Text(
                    'FolioDoc',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.3,
                    ),
                  ),
                ],
              ),
        actions: [
          IconButton(
            onPressed: () {
              if (_searchOpen) {
                _searchController.clear();
                ref.read(searchQueryProvider.notifier).clear();
              }
              setState(() => _searchOpen = !_searchOpen);
            },
            icon: Icon(_searchOpen ? Icons.close_rounded : Icons.search_rounded),
            tooltip: _searchOpen ? 'Close search' : 'Search files',
          ),
          IconButton(
            onPressed: () {
              ref
                  .read(themeModeProvider.notifier)
                  .toggleLightDark(MediaQuery.platformBrightnessOf(context));
            },
            icon: Icon(
              theme.brightness == Brightness.dark
                  ? Icons.light_mode_outlined
                  : Icons.dark_mode_outlined,
            ),
            tooltip: 'Toggle theme',
          ),
        ],
      ),
      body: Column(
        children: [
          if (showPermissionBanner)
            StoragePermissionBanner(
              onGrantTap: _requestStorageAccess,
              onBrowseTap: () {
                setState(() => _bannerDismissed = true);
                _pickAndOpenFile();
              },
            ),
          _FilterChipRow(
            activeFilter: activeFilter,
            allCount: allDocs.length,
            pdfCount: pdfCount,
            wordCount: wordCount,
            onSelected: (filter) =>
                ref.read(documentFilterProvider.notifier).setFilter(filter),
          ),
          const SizedBox(height: 6),
          Expanded(
            child: filteredDocsAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, _) => Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.error_outline_rounded, size: 42),
                      const SizedBox(height: 12),
                      Text(
                        'Could not scan documents',
                        style: theme.textTheme.titleMedium,
                      ),
                      const SizedBox(height: 12),
                      FilledButton(
                        onPressed: () =>
                            ref.read(libraryDocumentsProvider.notifier).refresh(),
                        child: const Text('Retry'),
                      ),
                    ],
                  ),
                ),
              ),
              data: (docs) {
                if (docs.isEmpty) {
                  final isFiltered =
                      activeFilter != DocumentFilter.all || searchQuery.isNotEmpty;
                  return EmptyLibraryView(
                    isFiltered: isFiltered,
                    onPickFile: _pickAndOpenFile,
                    onClearFilter: () {
                      _searchController.clear();
                      ref.read(searchQueryProvider.notifier).clear();
                      ref
                          .read(documentFilterProvider.notifier)
                          .setFilter(DocumentFilter.all);
                    },
                  );
                }

                return RefreshIndicator(
                  onRefresh: () =>
                      ref.read(libraryDocumentsProvider.notifier).refresh(),
                  child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 6, 16, 96),
                    itemCount: docs.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      final doc = docs[index];
                      return DocumentListTile(
                        document: doc,
                        onTap: () => _openDocument(doc),
                        onShareTap: () => showShareDocumentSheet(context, doc),
                      );
                    },
                  ),
                );
              },
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _pickAndOpenFile,
        icon: const Icon(Icons.add_rounded),
        label: const Text(
          'Open File',
          style: TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
    );
  }
}

class _FilterChipRow extends StatelessWidget {
  const _FilterChipRow({
    required this.activeFilter,
    required this.allCount,
    required this.pdfCount,
    required this.wordCount,
    required this.onSelected,
  });

  final DocumentFilter activeFilter;
  final int allCount;
  final int pdfCount;
  final int wordCount;
  final ValueChanged<DocumentFilter> onSelected;

  @override
  Widget build(BuildContext context) {
    final counts = {
      DocumentFilter.all: allCount,
      DocumentFilter.pdf: pdfCount,
      DocumentFilter.word: wordCount,
    };

    return SizedBox(
      height: 44,
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        scrollDirection: Axis.horizontal,
        itemCount: DocumentFilter.values.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final filter = DocumentFilter.values[index];
          final selected = filter == activeFilter;
          final count = counts[filter] ?? 0;

          return ChoiceChip(
            selected: selected,
            onSelected: (_) => onSelected(filter),
            showCheckmark: false,
            label: Text('${filter.label} ($count)'),
            labelStyle: TextStyle(
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            ),
          );
        },
      ),
    );
  }
}
