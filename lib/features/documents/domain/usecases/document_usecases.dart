import '../../../../core/error/result.dart';
import '../entities/document_item.dart';
import '../repositories/document_repository.dart';

final class LoadLibraryUseCase {
  const LoadLibraryUseCase(this._repository);

  final DocumentRepository _repository;

  Future<Result<List<DocumentItem>>> call() => _repository.loadLibraryDocuments();
}

final class PickDocumentUseCase {
  const PickDocumentUseCase(this._repository);

  final DocumentRepository _repository;

  Future<Result<DocumentItem?>> call() => _repository.pickDocumentFromDevice();
}

final class RecordRecentUseCase {
  const RecordRecentUseCase(this._repository);

  final DocumentRepository _repository;

  Future<void> call(DocumentItem document) =>
      _repository.recordRecentDocument(document);
}

final class ShareDocumentUseCase {
  const ShareDocumentUseCase(this._repository);

  final DocumentRepository _repository;

  Future<Result<ShareOutcome>> call({
    required DocumentItem document,
    required ShareTarget target,
    bool fallbackToChooser = false,
  }) =>
      _repository.shareDocument(
        document: document,
        target: target,
        fallbackToChooser: fallbackToChooser,
      );
}

final class ExtractLegacyWordUseCase {
  const ExtractLegacyWordUseCase(this._repository);

  final DocumentRepository _repository;

  Future<Result<LegacyWordContent>> call(
    String filePath, {
    bool forceFallback = false,
  }) =>
      _repository.extractLegacyWordContent(
        filePath,
        forceFallback: forceFallback,
      );
}

