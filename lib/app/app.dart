import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/constants/app_constants.dart';
import '../features/documents/domain/entities/document_item.dart';
import '../features/documents/presentation/providers/document_providers.dart';
import '../features/documents/presentation/screens/library_screen.dart';
import 'router/app_router.dart';
import 'theme/app_theme.dart';

class FolioDocApp extends ConsumerStatefulWidget {
  const FolioDocApp({super.key});

  @override
  ConsumerState<FolioDocApp> createState() => _FolioDocAppState();
}

class _FolioDocAppState extends ConsumerState<FolioDocApp> {
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();
  StreamSubscription<DocumentItem>? _incomingSub;

  @override
  void initState() {
    super.initState();
    _initIncomingDocumentHandlers();
  }

  @override
  void dispose() {
    _incomingSub?.cancel();
    super.dispose();
  }

  Future<void> _initIncomingDocumentHandlers() async {
    final repo = ref.read(documentRepositoryProvider);
    _incomingSub = repo.watchIncomingDocuments().listen(_openIncomingDocument);

    final initialDoc = await repo.getInitialIncomingDocument();
    if (initialDoc != null && mounted) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _openIncomingDocument(initialDoc);
      });
    }
  }

  Future<void> _openIncomingDocument(DocumentItem doc) async {
    await ref.read(libraryDocumentsProvider.notifier).recordOpened(doc);
    _navigatorKey.currentState?.push(AppRouter.buildReaderRoute(doc));
  }

  @override
  Widget build(BuildContext context) {
    final themeMode = ref.watch(themeModeProvider);

    return MaterialApp(
      title: AppConstants.appName,
      navigatorKey: _navigatorKey,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: themeMode,
      home: const LibraryScreen(),
    );
  }
}

