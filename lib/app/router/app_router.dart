import 'package:flutter/material.dart';

import '../../features/documents/domain/entities/document_item.dart';
import '../../features/documents/presentation/screens/pdf_reader_screen.dart';
import '../../features/documents/presentation/screens/word_reader_screen.dart';

final class AppRouter {
  AppRouter._();

  static Route<void> buildReaderRoute(DocumentItem document) {
    return MaterialPageRoute<void>(
      builder: (_) => document.kind.isPdf
          ? PdfReaderScreen(document: document)
          : WordReaderScreen(document: document),
    );
  }

  static Future<void> openDocument(
    BuildContext context,
    DocumentItem document,
  ) {
    return Navigator.of(context).push(buildReaderRoute(document));
  }
}

