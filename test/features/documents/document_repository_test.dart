import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:folio_doc/core/platform/android_document_bridge.dart';
import 'package:folio_doc/features/documents/data/datasources/local_recent_datasource.dart';
import 'package:folio_doc/features/documents/data/datasources/native_document_datasource.dart';
import 'package:folio_doc/features/documents/data/repositories/document_repository_impl.dart';
import 'package:folio_doc/features/documents/domain/entities/document_item.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeBridge extends AndroidDocumentBridge {
  _FakeBridge({
    required this.scannedDocs,
    this.shareResult = const {'status': 'launched', 'packageName': 'com.whatsapp'},
  });

  final List<Map<String, dynamic>> scannedDocs;
  final Map<String, dynamic> shareResult;
  Map<String, dynamic>? lastShareCall;

  @override
  Future<List<Map<String, dynamic>>> scanDeviceDocuments() async => scannedDocs;

  @override
  Future<Map<String, dynamic>> shareDocument({
    required String filePath,
    required String targetId,
    bool fallbackToChooser = false,
  }) async {
    lastShareCall = {
      'filePath': filePath,
      'targetId': targetId,
      'fallbackToChooser': fallbackToChooser,
    };
    return shareResult;
  }

  @override
  Future<Map<String, bool>> getAvailableShareTargets() async => {
        'whatsapp': true,
        'messenger': true,
        'telegram': true,
        'system': true,
      };
}

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('foliodoc_repo_test_');
    SharedPreferences.setMockInitialValues({});
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('merges recent documents above scanned documents without duplicates', () async {
    final pdfFile = File('${tempDir.path}/contract.pdf')..writeAsStringSync('pdf');
    final docxFile = File('${tempDir.path}/notes.docx')..writeAsStringSync('docx');

    final prefs = await SharedPreferences.getInstance();
    final recentDs = LocalRecentDataSource(prefs);
    final recentDoc = DocumentItem(
      id: docxFile.path,
      name: 'notes.docx',
      path: docxFile.path,
      kind: DocumentKind.docx,
      sizeBytes: 4,
      lastModified: DateTime.now(),
      folderName: 'Download',
    );
    await recentDs.saveRecentDocument(recentDoc);

    final bridge = _FakeBridge(
      scannedDocs: [
        {
          'id': pdfFile.path,
          'name': 'contract.pdf',
          'path': pdfFile.path,
          'extension': 'pdf',
          'sizeBytes': 3,
          'lastModifiedMs': DateTime.now().millisecondsSinceEpoch,
          'folderName': 'Download',
        },
        {
          'id': docxFile.path,
          'name': 'notes.docx',
          'path': docxFile.path,
          'extension': 'docx',
          'sizeBytes': 4,
          'lastModifiedMs': DateTime.now().millisecondsSinceEpoch - 5000,
          'folderName': 'Download',
        },
      ],
    );

    final repo = DocumentRepositoryImpl(
      nativeDataSource: NativeDocumentDataSource(bridge),
      recentDataSource: recentDs,
    );

    final res = await repo.loadLibraryDocuments();
    final docs = res.valueOrNull!;
    expect(docs.length, 2);
    expect(docs.first.name, 'notes.docx');
    expect(docs.first.isRecent, isTrue);
    expect(docs.last.name, 'contract.pdf');
  });

  test('dispatches direct share to WhatsApp with exact file path', () async {
    final prefs = await SharedPreferences.getInstance();
    final bridge = _FakeBridge(scannedDocs: const []);
    final repo = DocumentRepositoryImpl(
      nativeDataSource: NativeDocumentDataSource(bridge),
      recentDataSource: LocalRecentDataSource(prefs),
    );

    final doc = DocumentItem(
      id: '/tmp/invoice.pdf',
      name: 'invoice.pdf',
      path: '/tmp/invoice.pdf',
      kind: DocumentKind.pdf,
      sizeBytes: 1200,
      lastModified: DateTime.now(),
      folderName: 'Download',
    );

    final outcome = (await repo.shareDocument(
      document: doc,
      target: ShareTarget.whatsapp,
    ))
        .valueOrNull!;

    expect(outcome.status, ShareDispatchStatus.launched);
    expect(bridge.lastShareCall?['filePath'], '/tmp/invoice.pdf');
    expect(bridge.lastShareCall?['targetId'], 'whatsapp');
  });

  test('reports notInstalled cleanly when target messaging app is absent', () async {
    final prefs = await SharedPreferences.getInstance();
    final bridge = _FakeBridge(
      scannedDocs: const [],
      shareResult: const {'status': 'not_installed', 'displayName': 'Messenger'},
    );
    final repo = DocumentRepositoryImpl(
      nativeDataSource: NativeDocumentDataSource(bridge),
      recentDataSource: LocalRecentDataSource(prefs),
    );

    final doc = DocumentItem(
      id: '/tmp/notes.docx',
      name: 'notes.docx',
      path: '/tmp/notes.docx',
      kind: DocumentKind.docx,
      sizeBytes: 800,
      lastModified: DateTime.now(),
      folderName: 'Download',
    );

    final outcome = (await repo.shareDocument(
      document: doc,
      target: ShareTarget.messenger,
    ))
        .valueOrNull!;

    expect(outcome.status, ShareDispatchStatus.notInstalled);
    expect(outcome.target, ShareTarget.messenger);
  });
}
