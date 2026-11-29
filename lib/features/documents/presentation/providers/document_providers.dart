import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../core/platform/android_document_bridge.dart';
import '../../data/datasources/local_recent_datasource.dart';
import '../../data/datasources/native_document_datasource.dart';
import '../../data/repositories/document_repository_impl.dart';
import '../../domain/entities/document_item.dart';
import '../../domain/repositories/document_repository.dart';
import '../../domain/usecases/document_usecases.dart';

final sharedPreferencesProvider = Provider<SharedPreferences>(
  (ref) => throw UnimplementedError('SharedPreferences must be overridden in main()'),
);

final androidDocumentBridgeProvider = Provider<AndroidDocumentBridge>(
  (ref) => AndroidDocumentBridge(),
);

final localRecentDataSourceProvider = Provider<LocalRecentDataSource>(
  (ref) => LocalRecentDataSource(ref.watch(sharedPreferencesProvider)),
);

final nativeDocumentDataSourceProvider = Provider<NativeDocumentDataSource>(
  (ref) => NativeDocumentDataSource(ref.watch(androidDocumentBridgeProvider)),
);

final documentRepositoryProvider = Provider<DocumentRepository>(
  (ref) => DocumentRepositoryImpl(
    nativeDataSource: ref.watch(nativeDocumentDataSourceProvider),
    recentDataSource: ref.watch(localRecentDataSourceProvider),
  ),
);

final loadLibraryUseCaseProvider = Provider<LoadLibraryUseCase>(
  (ref) => LoadLibraryUseCase(ref.watch(documentRepositoryProvider)),
);

final pickDocumentUseCaseProvider = Provider<PickDocumentUseCase>(
  (ref) => PickDocumentUseCase(ref.watch(documentRepositoryProvider)),
);

final recordRecentUseCaseProvider = Provider<RecordRecentUseCase>(
  (ref) => RecordRecentUseCase(ref.watch(documentRepositoryProvider)),
);

final shareDocumentUseCaseProvider = Provider<ShareDocumentUseCase>(
  (ref) => ShareDocumentUseCase(ref.watch(documentRepositoryProvider)),
);

final extractLegacyWordUseCaseProvider = Provider<ExtractLegacyWordUseCase>(
  (ref) => ExtractLegacyWordUseCase(ref.watch(documentRepositoryProvider)),
);

class ThemeModeNotifier extends Notifier<ThemeMode> {
  static const String _themePrefKey = 'foliodoc.theme_mode.v1';

  @override
  ThemeMode build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    final stored = prefs.getString(_themePrefKey);
    return switch (stored) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
  }

  Future<void> toggleLightDark(Brightness platformBrightness) async {
    final effectiveDark = state == ThemeMode.dark ||
        (state == ThemeMode.system && platformBrightness == Brightness.dark);
    final next = effectiveDark ? ThemeMode.light : ThemeMode.dark;
    state = next;
    await ref.read(sharedPreferencesProvider).setString(_themePrefKey, next.name);
  }
}

final themeModeProvider = NotifierProvider<ThemeModeNotifier, ThemeMode>(
  ThemeModeNotifier.new,
);

class DocumentFilterNotifier extends Notifier<DocumentFilter> {
  @override
  DocumentFilter build() => DocumentFilter.all;

  void setFilter(DocumentFilter filter) => state = filter;
}

final documentFilterProvider =
    NotifierProvider<DocumentFilterNotifier, DocumentFilter>(
  DocumentFilterNotifier.new,
);

class SearchQueryNotifier extends Notifier<String> {
  @override
  String build() => '';

  void setQuery(String query) => state = query;

  void clear() => state = '';
}

final searchQueryProvider = NotifierProvider<SearchQueryNotifier, String>(
  SearchQueryNotifier.new,
);

class StoragePermissionNotifier extends AsyncNotifier<StoragePermissionState> {
  @override
  Future<StoragePermissionState> build() {
    return ref.watch(documentRepositoryProvider).getStoragePermissionState();
  }

  Future<void> refresh() async {
    state = AsyncData(
      await ref.read(documentRepositoryProvider).getStoragePermissionState(),
    );
  }

  Future<bool> requestAccess() async {
    final granted =
        await ref.read(documentRepositoryProvider).requestStoragePermission();
    await refresh();
    return granted;
  }
}

final storagePermissionProvider =
    AsyncNotifierProvider<StoragePermissionNotifier, StoragePermissionState>(
  StoragePermissionNotifier.new,
);

final shareTargetsProvider = FutureProvider<Map<ShareTarget, bool>>((ref) {
  return ref.watch(documentRepositoryProvider).getAvailableShareTargets();
});

class LibraryDocumentsNotifier extends AsyncNotifier<List<DocumentItem>> {
  @override
  Future<List<DocumentItem>> build() async {
    final result = await ref.watch(loadLibraryUseCaseProvider).call();
    return result.fold(
      onSuccess: (docs) => docs,
      onFailure: (failure) => throw Exception(failure.message),
    );
  }

  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      final result = await ref.read(loadLibraryUseCaseProvider).call();
      return result.fold(
        onSuccess: (docs) => docs,
        onFailure: (failure) => throw Exception(failure.message),
      );
    });
  }

  Future<void> recordOpened(DocumentItem doc) async {
    await ref.read(recordRecentUseCaseProvider).call(doc);
    final current = state.value ?? const <DocumentItem>[];
    final updated = <DocumentItem>[
      doc.copyWith(isRecent: true, lastModified: DateTime.now()),
      ...current.where((d) => d.path != doc.path),
    ];
    state = AsyncData(updated);
  }
}

final libraryDocumentsProvider =
    AsyncNotifierProvider<LibraryDocumentsNotifier, List<DocumentItem>>(
  LibraryDocumentsNotifier.new,
);

final filteredDocumentsProvider =
    Provider<AsyncValue<List<DocumentItem>>>((ref) {
  final docsAsync = ref.watch(libraryDocumentsProvider);
  final filter = ref.watch(documentFilterProvider);
  final query = ref.watch(searchQueryProvider).trim().toLowerCase();

  return docsAsync.whenData((docs) {
    return docs.where((doc) {
      final matchesKind = switch (filter) {
        DocumentFilter.all => true,
        DocumentFilter.pdf => doc.kind.isPdf,
        DocumentFilter.word => doc.kind.isWord,
      };
      if (!matchesKind) return false;
      if (query.isEmpty) return true;
      return doc.name.toLowerCase().contains(query) ||
          doc.folderName.toLowerCase().contains(query);
    }).toList(growable: false);
  });
});

