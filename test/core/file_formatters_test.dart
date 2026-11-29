import 'package:flutter_test/flutter_test.dart';
import 'package:folio_doc/core/utils/file_formatters.dart';
import 'package:folio_doc/features/documents/data/models/document_item_dto.dart';
import 'package:folio_doc/features/documents/domain/entities/document_item.dart';

void main() {
  group('FileFormatters', () {
    test('formats byte sizes cleanly', () {
      expect(FileFormatters.formatBytes(0), '0 B');
      expect(FileFormatters.formatBytes(512), '512 B');
      expect(FileFormatters.formatBytes(1536), '1.5 KB');
      expect(FileFormatters.formatBytes(1024 * 1024 * 3), '3.0 MB');
      expect(FileFormatters.formatBytes(1024 * 1024 * 14), '14 MB');
    });

    test('formats relative dates cleanly', () {
      final now = DateTime(2026, 11, 29, 15, 0);
      expect(
        FileFormatters.formatRelativeDate(
          now.subtract(const Duration(seconds: 20)),
          now: now,
        ),
        'Just now',
      );
      expect(
        FileFormatters.formatRelativeDate(
          now.subtract(const Duration(minutes: 15)),
          now: now,
        ),
        '15m ago',
      );
      expect(
        FileFormatters.formatRelativeDate(
          now.subtract(const Duration(days: 1)),
          now: now,
        ),
        'Yesterday',
      );
    });
  });

  group('DocumentItemDto', () {
    test('maps native channel map to DocumentItem and back', () {
      final dto = DocumentItemDto.fromMap({
        'id': '/storage/emulated/0/Download/report.docx',
        'name': 'report.docx',
        'path': '/storage/emulated/0/Download/report.docx',
        'extension': 'docx',
        'sizeBytes': 42010,
        'lastModifiedMs': 1764400000000,
        'folderName': 'Download',
      });

      final domain = dto.toDomain();
      expect(domain.kind, DocumentKind.docx);
      expect(domain.kind.isWord, isTrue);
      expect(domain.kind.isPdf, isFalse);
      expect(domain.sizeBytes, 42010);
      expect(domain.folderName, 'Download');

      final roundTrip = DocumentItemDto.fromDomain(domain).toJson();
      expect(roundTrip['extension'], 'docx');
      expect(roundTrip['name'], 'report.docx');
    });
  });
}

