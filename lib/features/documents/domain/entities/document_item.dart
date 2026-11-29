import 'package:flutter/foundation.dart';

enum DocumentKind {
  pdf,
  docx,
  doc;

  bool get isPdf => this == DocumentKind.pdf;
  bool get isWord => this == DocumentKind.docx || this == DocumentKind.doc;

  String get badgeLabel => switch (this) {
        DocumentKind.pdf => 'PDF',
        DocumentKind.docx => 'DOCX',
        DocumentKind.doc => 'DOC',
      };

  static DocumentKind fromExtension(String ext) {
    return switch (ext.trim().toLowerCase()) {
      'pdf' => DocumentKind.pdf,
      'docx' => DocumentKind.docx,
      'doc' => DocumentKind.doc,
      _ => DocumentKind.pdf,
    };
  }
}

enum DocumentFilter {
  all,
  pdf,
  word;

  String get label => switch (this) {
        DocumentFilter.all => 'All',
        DocumentFilter.pdf => 'PDF',
        DocumentFilter.word => 'Word',
      };
}

enum ShareTarget {
  whatsapp('whatsapp', 'WhatsApp'),
  messenger('messenger', 'Messenger'),
  telegram('telegram', 'Telegram'),
  system('system', 'More Apps');

  const ShareTarget(this.id, this.displayName);

  final String id;
  final String displayName;
}

enum ShareDispatchStatus {
  launched,
  notInstalled,
  failed,
}

@immutable
class ShareOutcome {
  const ShareOutcome({
    required this.status,
    required this.target,
    this.packageName,
    this.message,
  });

  final ShareDispatchStatus status;
  final ShareTarget target;
  final String? packageName;
  final String? message;
}

@immutable
class StoragePermissionState {
  const StoragePermissionState({
    required this.granted,
    required this.requiresAllFilesPermission,
  });

  final bool granted;
  final bool requiresAllFilesPermission;
}

@immutable
class LegacyWordContent {
  const LegacyWordContent({
    required this.format,
    required this.paragraphs,
    required this.isEncrypted,
  });

  final String format;
  final List<String> paragraphs;
  final bool isEncrypted;
}

@immutable
class DocumentItem {
  const DocumentItem({
    required this.id,
    required this.name,
    required this.path,
    required this.kind,
    required this.sizeBytes,
    required this.lastModified,
    required this.folderName,
    this.isRecent = false,
  });

  final String id;
  final String name;
  final String path;
  final DocumentKind kind;
  final int sizeBytes;
  final DateTime lastModified;
  final String folderName;
  final bool isRecent;

  DocumentItem copyWith({
    String? id,
    String? name,
    String? path,
    DocumentKind? kind,
    int? sizeBytes,
    DateTime? lastModified,
    String? folderName,
    bool? isRecent,
  }) {
    return DocumentItem(
      id: id ?? this.id,
      name: name ?? this.name,
      path: path ?? this.path,
      kind: kind ?? this.kind,
      sizeBytes: sizeBytes ?? this.sizeBytes,
      lastModified: lastModified ?? this.lastModified,
      folderName: folderName ?? this.folderName,
      isRecent: isRecent ?? this.isRecent,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DocumentItem &&
          runtimeType == other.runtimeType &&
          path == other.path;

  @override
  int get hashCode => path.hashCode;
}

