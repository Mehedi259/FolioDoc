import 'dart:convert';
import 'dart:io';

import 'package:shared_preferences/shared_preferences.dart';

import '../../../../core/constants/app_constants.dart';
import '../../domain/entities/document_item.dart';
import '../models/document_item_dto.dart';

/// Persists recently opened or imported documents in SharedPreferences.
class LocalRecentDataSource {
  LocalRecentDataSource(this._preferences);

  static const String _recentDocsKey = 'foliodoc.recent_documents.v1';

  final SharedPreferences _preferences;

  Future<List<DocumentItem>> loadRecentDocuments() async {
    final raw = _preferences.getStringList(_recentDocsKey);
    if (raw == null || raw.isEmpty) return const [];

    final validDocs = <DocumentItem>[];
    for (final itemJson in raw) {
      try {
        final decoded = jsonDecode(itemJson);
        if (decoded is! Map<String, dynamic>) continue;
        final doc = DocumentItemDto.fromMap(decoded).toDomain();
        if (doc.path.isNotEmpty && await File(doc.path).exists()) {
          validDocs.add(doc.copyWith(isRecent: true));
        }
      } catch (_) {
        // Ignore corrupted entries instead of breaking the library load.
      }
    }
    return validDocs;
  }

  Future<void> saveRecentDocument(DocumentItem document) async {
    final existing = await loadRecentDocuments();
    final updated = <DocumentItem>[
      document.copyWith(isRecent: true, lastModified: DateTime.now()),
      ...existing.where((d) => d.path != document.path),
    ].take(AppConstants.maxRecentDocuments).toList(growable: false);

    final encoded = updated
        .map((doc) => jsonEncode(DocumentItemDto.fromDomain(doc).toJson()))
        .toList(growable: false);
    await _preferences.setStringList(_recentDocsKey, encoded);
  }
}

