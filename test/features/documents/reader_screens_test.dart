import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:folio_doc/features/documents/domain/entities/document_item.dart';
import 'package:folio_doc/features/documents/presentation/screens/pdf_reader_screen.dart';
import 'package:folio_doc/features/documents/presentation/screens/word_reader_screen.dart';

Uint8List _buildMinimalDocxBytes(String paragraphText) {
  final entries = <String, List<int>>{
    '[Content_Types].xml': utf8.encode(
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
      '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
      '<Default Extension="xml" ContentType="application/xml"/>'
      '<Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>'
      '</Types>',
    ),
    '_rels/.rels': utf8.encode(
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/>'
      '</Relationships>',
    ),
    'word/document.xml': utf8.encode(
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">'
      '<w:body><w:p><w:r><w:t>$paragraphText</w:t></w:r></w:p></w:body>'
      '</w:document>',
    ),
  };

  final out = BytesBuilder();
  final centralDir = BytesBuilder();
  var offset = 0;

  for (final entry in entries.entries) {
    final nameBytes = utf8.encode(entry.key);
    final data = entry.value;
    final crc = _crc32(data);

    final localHeader = BytesBuilder()
      ..add(_u32(0x04034B50))
      ..add(_u16(20))
      ..add(_u16(0))
      ..add(_u16(0))
      ..add(_u16(0))
      ..add(_u16(0))
      ..add(_u32(crc))
      ..add(_u32(data.length))
      ..add(_u32(data.length))
      ..add(_u16(nameBytes.length))
      ..add(_u16(0))
      ..add(nameBytes);

    final localBytes = localHeader.takeBytes();
    out.add(localBytes);
    out.add(data);

    centralDir
      ..add(_u32(0x02014B50))
      ..add(_u16(20))
      ..add(_u16(20))
      ..add(_u16(0))
      ..add(_u16(0))
      ..add(_u16(0))
      ..add(_u16(0))
      ..add(_u32(crc))
      ..add(_u32(data.length))
      ..add(_u32(data.length))
      ..add(_u16(nameBytes.length))
      ..add(_u16(0))
      ..add(_u16(0))
      ..add(_u16(0))
      ..add(_u16(0))
      ..add(_u32(0))
      ..add(_u32(offset))
      ..add(nameBytes);

    offset += localBytes.length + data.length;
  }

  final cdBytes = centralDir.takeBytes();
  out
    ..add(cdBytes)
    ..add(_u32(0x06054B50))
    ..add(_u16(0))
    ..add(_u16(0))
    ..add(_u16(entries.length))
    ..add(_u16(entries.length))
    ..add(_u32(cdBytes.length))
    ..add(_u32(offset))
    ..add(_u16(0));

  return out.takeBytes();
}

List<int> _u16(int v) => [v & 0xFF, (v >> 8) & 0xFF];
List<int> _u32(int v) =>
    [v & 0xFF, (v >> 8) & 0xFF, (v >> 16) & 0xFF, (v >> 24) & 0xFF];

int _crc32(List<int> data) {
  var crc = 0xFFFFFFFF;
  for (final byte in data) {
    crc ^= byte;
    for (var i = 0; i < 8; i++) {
      final mask = -(crc & 1);
      crc = (crc >> 1) ^ (0xEDB88320 & mask);
    }
  }
  return (~crc) & 0xFFFFFFFF;
}

void main() {
  testWidgets('PdfReaderScreen mounts and toggles chrome without exceptions',
      (WidgetTester tester) async {
    final tempDir = Directory.systemTemp.createTempSync('foliodoc_pdf_test_');
    addTearDown(() {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    final pdfFile = File('${tempDir.path}/sample.pdf')
      ..writeAsStringSync('%PDF-1.4\n%%EOF');

    final doc = DocumentItem(
      id: pdfFile.path,
      name: 'sample.pdf',
      path: pdfFile.path,
      kind: DocumentKind.pdf,
      sizeBytes: pdfFile.lengthSync(),
      lastModified: DateTime.now(),
      folderName: 'Download',
    );

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: PdfReaderScreen(
            document: doc,
            viewerBuilder: (_) => const ColoredBox(color: Colors.black),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('sample.pdf'), findsOneWidget);
    expect(find.byIcon(Icons.share_rounded), findsOneWidget);

    await tester.pump(const Duration(seconds: 4));
    expect(tester.takeException(), isNull);
  });

  testWidgets('PdfReaderScreen shows clean fallback when file is missing',
      (WidgetTester tester) async {
    final doc = DocumentItem(
      id: '/nonexistent/missing.pdf',
      name: 'missing.pdf',
      path: '/nonexistent/missing.pdf',
      kind: DocumentKind.pdf,
      sizeBytes: 100,
      lastModified: DateTime.now(),
      folderName: 'Download',
    );

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: PdfReaderScreen(document: doc),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('File not found: missing.pdf'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
    expect(tester.takeException(), isNull);
  });

  testWidgets('WordReaderScreen renders DOCX text without reload loop',
      (WidgetTester tester) async {
    final tempDir = Directory.systemTemp.createTempSync('foliodoc_docx_test_');
    addTearDown(() {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    final docxFile = File('${tempDir.path}/letter.docx')
      ..writeAsBytesSync(_buildMinimalDocxBytes('Hello FolioDoc Word Reader'));

    final doc = DocumentItem(
      id: docxFile.path,
      name: 'letter.docx',
      path: docxFile.path,
      kind: DocumentKind.docx,
      sizeBytes: docxFile.lengthSync(),
      lastModified: DateTime.now(),
      folderName: 'Download',
    );

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: WordReaderScreen(document: doc),
        ),
      ),
    );

    // Wait up to 3s for real async File.readAsBytes inside DocxView to finish.
    for (var i = 0; i < 15; i++) {
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await tester.pump();
      if (find.byType(CircularProgressIndicator).evaluate().isEmpty) break;
    }

    expect(find.text('letter.docx'), findsOneWidget);

    final renderedDocxText = find.byWidgetPredicate(
      (widget) =>
          widget is SelectableText &&
          (widget.textSpan?.toPlainText().contains('Hello FolioDoc Word Reader') ??
              false),
    );
    expect(renderedDocxText, findsOneWidget);

    // Verify auto-hide rebuild does not reset DocxView back to a loading spinner.
    await tester.pump(const Duration(seconds: 4));
    expect(renderedDocxText, findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
