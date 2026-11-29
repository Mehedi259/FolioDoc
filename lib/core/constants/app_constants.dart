/// Application-wide constants for platform channels, supported formats, and limits.
final class AppConstants {
  AppConstants._();

  static const String appName = 'FolioDoc';
  static const String methodChannelName = 'com.foliodoc.folio_doc/documents';
  static const String incomingEventChannelName =
      'com.foliodoc.folio_doc/incoming_documents';

  static const List<String> supportedExtensions = ['pdf', 'docx', 'doc'];
  static const int maxRecentDocuments = 25;
}

