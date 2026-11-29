import '../../domain/entities/document_item.dart';

/// Serialization model mapping between native platform maps / local JSON and [DocumentItem].
final class DocumentItemDto {
  const DocumentItemDto({
    required this.id,
    required this.name,
    required this.path,
    required this.extension,
    required this.sizeBytes,
    required this.lastModifiedMs,
    required this.folderName,
    this.isRecent = false,
  });

  final String id;
  final String name;
  final String path;
  final String extension;
  final int sizeBytes;
  final int lastModifiedMs;
  final String folderName;
  final bool isRecent;

  factory DocumentItemDto.fromMap(Map<String, dynamic> map) {
    final name = (map['name'] as String?) ?? 'Document';
    final path = (map['path'] as String?) ?? '';
    final ext = (map['extension'] as String?) ??
        (name.contains('.') ? name.split('.').last : 'pdf');
    return DocumentItemDto(
      id: (map['id'] as String?) ?? path,
      name: name,
      path: path,
      extension: ext.toLowerCase(),
      sizeBytes: (map['sizeBytes'] as num?)?.toInt() ?? 0,
      lastModifiedMs: (map['lastModifiedMs'] as num?)?.toInt() ??
          DateTime.now().millisecondsSinceEpoch,
      folderName: (map['folderName'] as String?) ?? 'Storage',
      isRecent: map['isRecent'] == true,
    );
  }

  factory DocumentItemDto.fromDomain(DocumentItem entity) {
    return DocumentItemDto(
      id: entity.id,
      name: entity.name,
      path: entity.path,
      extension: entity.kind.name,
      sizeBytes: entity.sizeBytes,
      lastModifiedMs: entity.lastModified.millisecondsSinceEpoch,
      folderName: entity.folderName,
      isRecent: entity.isRecent,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'name': name,
        'path': path,
        'extension': extension,
        'sizeBytes': sizeBytes,
        'lastModifiedMs': lastModifiedMs,
        'folderName': folderName,
        'isRecent': isRecent,
      };

  DocumentItem toDomain() {
    return DocumentItem(
      id: id,
      name: name,
      path: path,
      kind: DocumentKind.fromExtension(extension),
      sizeBytes: sizeBytes,
      lastModified: DateTime.fromMillisecondsSinceEpoch(lastModifiedMs),
      folderName: folderName,
      isRecent: isRecent,
    );
  }
}

