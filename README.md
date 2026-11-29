# FolioDoc

A clean, fast Flutter & Kotlin Android reader for **PDF** and **Word (`.docx` / `.doc`)** documents with direct file sharing to **WhatsApp**, **Messenger**, **Telegram**, and the Android Share Sheet.

## Features

- **Simple Library:** Automatic device discovery (`MediaStore` + common document folders) with `All`, `PDF`, and `Word` filters, search, light/dark themes, recent history, and `+ Open File` picker.
- **Full-Screen PDF Reader:** Powered by PDFium (`pdfrx`) with immersive tap-to-toggle chrome, pinch-to-zoom, page jump, scroll thumb, and in-document text search.
- **Full-Screen Word Reader (`.docx` & `.doc`):**
  - Native Flutter `.docx` rendering (`docx_file_viewer`) with headings, lists, tables, text selection, zoom, search, and **Light / Sepia / Dark** paper themes.
  - Pure-Kotlin offline OLE2/Word 97–2003 (`PlcPcd`), RTF, and OOXML XML fallback extractor (`LegacyDocExtractor.kt`).
- **Direct Document Sharing:** Dispatches the original `.pdf`, `.docx`, or `.doc` file directly via Android `FileProvider` with read URI grants to WhatsApp, Facebook Messenger, Telegram, or the system share sheet.
- **Open-With Support:** Registers Android `ACTION_VIEW` and `ACTION_SEND` intent filters so documents opened from external apps launch straight into the full-screen reader.

## Architecture

### Flutter (`lib/`) — Feature-First Clean Architecture + Riverpod
- `app/`: Theme tokens (`AppTheme`), route navigation (`AppRouter`), root app lifecycle & external intent stream (`FolioDocApp`).
- `core/`: Typed `Result<T>` / sealed `AppFailure`, formatters, and typed Kotlin platform bridge (`AndroidDocumentBridge`).
- `features/documents/domain/`: Immutable entities (`DocumentItem`, `DocumentKind`, `ShareTarget`), `DocumentRepository`, and single-purpose use cases.
- `features/documents/data/`: DTO mapper, `SharedPreferences` recent store, native channel data source, and `DocumentRepositoryImpl`.
- `features/documents/presentation/`: Riverpod notifiers/providers, `LibraryScreen`, `PdfReaderScreen`, `WordReaderScreen`, and `ShareDocumentSheet`.

### Native Android (`android/app/src/main/kotlin/com/foliodoc/folio_doc/`) — Modular Kotlin
- `channel/DocumentChannelCoordinator.kt`: Coroutine-backed `MethodChannel` & `EventChannel` dispatcher.
- `discovery/DocumentScanner.kt` & `UriFileResolver.kt`: Off-main-thread storage scanning and `content://` URI caching with magic-byte detection.
- `sharing/DirectShareManager.kt` & `ShareTarget.kt`: Package visibility (`<queries>`), `FileProvider` URI preparation, and direct messaging app dispatch.
- `permission/StorageAccessManager.kt`: Android 7–15+ storage and Android 11+ All Files Access management.
- `word/LegacyDocExtractor.kt`: Pure-Kotlin OLE2 binary `.doc`, RTF, and XML `.docx` fallback extractor.

## Getting Started

```bash
flutter pub get
flutter analyze
flutter test
flutter run --release
```
