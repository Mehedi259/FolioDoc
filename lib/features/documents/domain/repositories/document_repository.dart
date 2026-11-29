import '../../../../core/error/result.dart';
import '../entities/document_item.dart';

abstract interface class DocumentRepository {
  Future<Result<List<DocumentItem>>> loadLibraryDocuments();

  Future<Result<DocumentItem?>> pickDocumentFromDevice();

  Future<void> recordRecentDocument(DocumentItem document);

  Future<StoragePermissionState> getStoragePermissionState();

  Future<bool> requestStoragePermission();

  Future<Map<ShareTarget, bool>> getAvailableShareTargets();

  Future<Result<ShareOutcome>> shareDocument({
    required DocumentItem document,
    required ShareTarget target,
    bool fallbackToChooser = false,
  });

  Future<DocumentItem?> getInitialIncomingDocument();

  Stream<DocumentItem> watchIncomingDocuments();

  Future<Result<LegacyWordContent>> extractLegacyWordContent(
    String filePath, {
    bool forceFallback = false,
  });
}

