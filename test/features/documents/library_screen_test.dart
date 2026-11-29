import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:folio_doc/app/app.dart';
import 'package:folio_doc/core/error/result.dart';
import 'package:folio_doc/features/documents/domain/entities/document_item.dart';
import 'package:folio_doc/features/documents/domain/repositories/document_repository.dart';
import 'package:folio_doc/features/documents/presentation/providers/document_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeDocumentRepository implements DocumentRepository {
  _FakeDocumentRepository(this.documents);

  final List<DocumentItem> documents;
  ShareTarget? lastSharedTarget;
  DocumentItem? lastSharedDocument;

  @override
  Future<Result<List<DocumentItem>>> loadLibraryDocuments() async =>
      Success(documents);

  @override
  Future<Result<DocumentItem?>> pickDocumentFromDevice() async =>
      const Success(null);

  @override
  Future<void> recordRecentDocument(DocumentItem document) async {}

  @override
  Future<StoragePermissionState> getStoragePermissionState() async =>
      const StoragePermissionState(
        granted: true,
        requiresAllFilesPermission: true,
      );

  @override
  Future<bool> requestStoragePermission() async => true;

  @override
  Future<Map<ShareTarget, bool>> getAvailableShareTargets() async => const {
        ShareTarget.whatsapp: true,
        ShareTarget.messenger: true,
        ShareTarget.telegram: true,
        ShareTarget.system: true,
      };

  @override
  Future<Result<ShareOutcome>> shareDocument({
    required DocumentItem document,
    required ShareTarget target,
    bool fallbackToChooser = false,
  }) async {
    lastSharedDocument = document;
    lastSharedTarget = target;
    return Success(
      ShareOutcome(
        status: ShareDispatchStatus.launched,
        target: target,
      ),
    );
  }

  @override
  Future<DocumentItem?> getInitialIncomingDocument() async => null;

  @override
  Stream<DocumentItem> watchIncomingDocuments() => const Stream.empty();

  @override
  Future<Result<LegacyWordContent>> extractLegacyWordContent(
    String filePath, {
    bool forceFallback = false,
  }) async =>
      const Success(
        LegacyWordContent(
          format: 'doc',
          paragraphs: ['Sample Word content'],
          isEncrypted: false,
        ),
      );
}

void main() {
  testWidgets('Library filters PDF/Word and opens direct Share sheet',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final now = DateTime.now();

    final fakeRepo = _FakeDocumentRepository([
      DocumentItem(
        id: '/docs/syllabus.pdf',
        name: 'syllabus.pdf',
        path: '/docs/syllabus.pdf',
        kind: DocumentKind.pdf,
        sizeBytes: 256000,
        lastModified: now,
        folderName: 'Download',
      ),
      DocumentItem(
        id: '/docs/report.docx',
        name: 'report.docx',
        path: '/docs/report.docx',
        kind: DocumentKind.docx,
        sizeBytes: 48000,
        lastModified: now,
        folderName: 'Documents',
      ),
    ]);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          documentRepositoryProvider.overrideWithValue(fakeRepo),
        ],
        child: const FolioDocApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('FolioDoc'), findsOneWidget);
    expect(find.text('syllabus.pdf'), findsOneWidget);
    expect(find.text('report.docx'), findsOneWidget);
    expect(find.text('All (2)'), findsOneWidget);
    expect(find.text('PDF (1)'), findsOneWidget);
    expect(find.text('Word (1)'), findsOneWidget);

    // Filter to Word only
    await tester.tap(find.text('Word (1)'));
    await tester.pumpAndSettle();
    expect(find.text('syllabus.pdf'), findsNothing);
    expect(find.text('report.docx'), findsOneWidget);

    // Tap Share button on report.docx -> opens WhatsApp / Messenger / Telegram sheet
    await tester.tap(find.byIcon(Icons.share_rounded).first);
    await tester.pumpAndSettle();

    expect(find.text('WhatsApp'), findsOneWidget);
    expect(find.text('Messenger'), findsOneWidget);
    expect(find.text('Telegram'), findsOneWidget);
    expect(find.text('More'), findsOneWidget);

    // Dispatch share directly to Telegram
    await tester.tap(find.text('Telegram'));
    await tester.pumpAndSettle();
    expect(fakeRepo.lastSharedTarget, ShareTarget.telegram);
    expect(fakeRepo.lastSharedDocument?.name, 'report.docx');
  });
}

