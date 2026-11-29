import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/error/app_failure.dart';
import '../../../../core/error/result.dart';
import '../../domain/entities/document_item.dart';
import '../../domain/repositories/document_repository.dart';
import '../datasources/local_recent_datasource.dart';
import '../datasources/native_document_datasource.dart';

class DocumentRepositoryImpl implements DocumentRepository {
  DocumentRepositoryImpl({
    required NativeDocumentDataSource nativeDataSource,
    required LocalRecentDataSource recentDataSource,
  })  : _native = nativeDataSource,
        _recent = recentDataSource;

  final NativeDocumentDataSource _native;
  final LocalRecentDataSource _recent;

  @override
  Future<Result<List<DocumentItem>>> loadLibraryDocuments() async {
    try {
      final results = await Future.wait([
        _recent.loadRecentDocuments(),
        _native.scanDeviceDocuments(),
      ]);
      final recents = results[0];
      final scanned = results[1];

      final mergedByPath = <String, DocumentItem>{};
      for (final doc in recents) {
        mergedByPath[doc.path] = doc.copyWith(isRecent: true);
      }
      for (final doc in scanned) {
        mergedByPath.putIfAbsent(doc.path, () => doc);
      }

      final sorted = mergedByPath.values.toList()
        ..sort((a, b) {
          if (a.isRecent != b.isRecent) {
            return a.isRecent ? -1 : 1;
          }
          return b.lastModified.compareTo(a.lastModified);
        });

      return Success(sorted);
    } catch (e) {
      return FailureResult(
        DocumentDiscoveryFailure(
          'Unable to load documents from device storage.',
          cause: e,
        ),
      );
    }
  }

  @override
  Future<Result<DocumentItem?>> pickDocumentFromDevice() async {
    try {
      final picked = await FilePicker.pickFile(
        dialogTitle: 'Open PDF or Word Document',
        type: FileType.custom,
        allowedExtensions: AppConstants.supportedExtensions,
      );
      if (picked == null) return const Success(null);

      DocumentItem? resolvedDoc;
      final localPath = picked.path;
      if (localPath != null && await File(localPath).exists()) {
        final file = File(localPath);
        final stat = await file.stat();
        final ext = (picked.extension ??
                (picked.name.contains('.') ? picked.name.split('.').last : 'pdf'))
            .toLowerCase();
        resolvedDoc = DocumentItem(
          id: file.path,
          name: picked.name,
          path: file.path,
          kind: DocumentKind.fromExtension(ext),
          sizeBytes: stat.size,
          lastModified: stat.modified,
          folderName: 'Picked File',
          isRecent: true,
        );
      } else if (picked.uri.toString().isNotEmpty) {
        resolvedDoc = await _native.resolveUri(picked.uri.toString());
        if (resolvedDoc == null) {
          // Last-resort stream copy using XFile if content URI cannot be opened natively.
          final bytes = await picked.xFile.readAsBytes();
          final tempDir = await getTemporaryDirectory();
          final target = File('${tempDir.path}/${picked.name}');
          await target.writeAsBytes(bytes, flush: true);
          resolvedDoc = DocumentItem(
            id: target.path,
            name: picked.name,
            path: target.path,
            kind: DocumentKind.fromExtension(picked.extension ?? 'pdf'),
            sizeBytes: bytes.length,
            lastModified: DateTime.now(),
            folderName: 'Picked File',
            isRecent: true,
          );
        }
      }

      if (resolvedDoc != null) {
        await _recent.saveRecentDocument(resolvedDoc);
      }
      return Success(resolvedDoc);
    } catch (e) {
      return FailureResult(
        DocumentLoadFailure('Failed to open selected file.', cause: e),
      );
    }
  }

  @override
  Future<void> recordRecentDocument(DocumentItem document) =>
      _recent.saveRecentDocument(document);

  @override
  Future<StoragePermissionState> getStoragePermissionState() =>
      _native.getStoragePermissionState();

  @override
  Future<bool> requestStoragePermission() => _native.requestStoragePermission();

  @override
  Future<Map<ShareTarget, bool>> getAvailableShareTargets() =>
      _native.getAvailableShareTargets();

  @override
  Future<Result<ShareOutcome>> shareDocument({
    required DocumentItem document,
    required ShareTarget target,
    bool fallbackToChooser = false,
  }) async {
    try {
      final outcome = await _native.shareDocument(
        document: document,
        target: target,
        fallbackToChooser: fallbackToChooser,
      );
      if (outcome.status == ShareDispatchStatus.failed) {
        return FailureResult(
          DocumentShareFailure(
            outcome.message ?? 'Could not share ${document.name}.',
          ),
        );
      }
      return Success(outcome);
    } catch (e) {
      return FailureResult(
        DocumentShareFailure('Unable to share ${document.name}.', cause: e),
      );
    }
  }

  @override
  Future<DocumentItem?> getInitialIncomingDocument() =>
      _native.getInitialIncomingDocument();

  @override
  Stream<DocumentItem> watchIncomingDocuments() =>
      _native.watchIncomingDocuments();

  @override
  Future<Result<LegacyWordContent>> extractLegacyWordContent(
    String filePath, {
    bool forceFallback = false,
  }) async {
    try {
      final content = await _native.extractLegacyWordContent(
        filePath,
        forceFallback: forceFallback,
      );
      return Success(content);
    } catch (e) {
      return FailureResult(
        DocumentLoadFailure('Could not read Word (.doc) file.', cause: e),
      );
    }
  }
}

