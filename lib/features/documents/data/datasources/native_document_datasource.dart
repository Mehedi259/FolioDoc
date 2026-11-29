import '../../../../core/platform/android_document_bridge.dart';
import '../../domain/entities/document_item.dart';
import '../models/document_item_dto.dart';

/// Delegates device scanning, FileProvider sharing, and legacy .doc extraction to Kotlin.
class NativeDocumentDataSource {
  NativeDocumentDataSource(this._bridge);

  final AndroidDocumentBridge _bridge;

  Future<List<DocumentItem>> scanDeviceDocuments() async {
    final rawList = await _bridge.scanDeviceDocuments();
    return rawList
        .map((raw) => DocumentItemDto.fromMap(raw).toDomain())
        .where((doc) => doc.path.isNotEmpty)
        .toList(growable: false);
  }

  Future<StoragePermissionState> getStoragePermissionState() async {
    final state = await _bridge.getStoragePermissionState();
    return StoragePermissionState(
      granted: state['granted'] == true,
      requiresAllFilesPermission: state['requiresAllFilesPermission'] != false,
    );
  }

  Future<bool> requestStoragePermission() => _bridge.requestStoragePermission();

  Future<Map<ShareTarget, bool>> getAvailableShareTargets() async {
    final raw = await _bridge.getAvailableShareTargets();
    return {
      for (final target in ShareTarget.values)
        target: raw[target.id] ?? (target == ShareTarget.system),
    };
  }

  Future<ShareOutcome> shareDocument({
    required DocumentItem document,
    required ShareTarget target,
    bool fallbackToChooser = false,
  }) async {
    final res = await _bridge.shareDocument(
      filePath: document.path,
      targetId: target.id,
      fallbackToChooser: fallbackToChooser,
    );
    final statusRaw = res['status'] as String?;
    return switch (statusRaw) {
      'launched' => ShareOutcome(
          status: ShareDispatchStatus.launched,
          target: target,
          packageName: res['packageName'] as String?,
        ),
      'not_installed' => ShareOutcome(
          status: ShareDispatchStatus.notInstalled,
          target: target,
          message: '${target.displayName} is not installed on this device.',
        ),
      _ => ShareOutcome(
          status: ShareDispatchStatus.failed,
          target: target,
          message: 'Unable to share ${document.name}.',
        ),
    };
  }

  Future<DocumentItem?> getInitialIncomingDocument() async {
    final raw = await _bridge.getInitialIncomingDocument();
    if (raw == null) return null;
    final doc = DocumentItemDto.fromMap(raw).toDomain();
    return doc.path.isEmpty ? null : doc;
  }

  Stream<DocumentItem> watchIncomingDocuments() {
    return _bridge
        .watchIncomingDocuments()
        .map((raw) => DocumentItemDto.fromMap(raw).toDomain())
        .where((doc) => doc.path.isNotEmpty);
  }

  Future<DocumentItem?> resolveUri(String uri) async {
    final raw = await _bridge.resolveUri(uri);
    if (raw == null) return null;
    final doc = DocumentItemDto.fromMap(raw).toDomain();
    return doc.path.isEmpty ? null : doc;
  }

  Future<LegacyWordContent> extractLegacyWordContent(
    String filePath, {
    bool forceFallback = false,
  }) async {
    final raw = await _bridge.extractLegacyDoc(
      filePath,
      forceFallback: forceFallback,
    );
    final paragraphs = (raw['paragraphs'] as List<dynamic>? ?? const [])
        .whereType<String>()
        .toList(growable: false);
    return LegacyWordContent(
      format: (raw['format'] as String?) ?? 'doc',
      paragraphs: paragraphs,
      isEncrypted: raw['isEncrypted'] == true,
    );
  }
}

