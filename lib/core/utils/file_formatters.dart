/// Pure formatting helpers for document metadata displayed in library and readers.
final class FileFormatters {
  FileFormatters._();

  static String formatBytes(int bytes) {
    if (bytes <= 0) return '0 B';
    const units = ['B', 'KB', 'MB', 'GB'];
    var value = bytes.toDouble();
    var unitIndex = 0;
    while (value >= 1024 && unitIndex < units.length - 1) {
      value /= 1024;
      unitIndex++;
    }
    final formatted =
        value >= 10 || unitIndex == 0 ? value.round().toString() : value.toStringAsFixed(1);
    return '$formatted ${units[unitIndex]}';
  }

  static String formatRelativeDate(DateTime dateTime, {DateTime? now}) {
    final reference = now ?? DateTime.now();
    final diff = reference.difference(dateTime);
    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inHours < 1) return '${diff.inMinutes}m ago';
    if (diff.inDays == 0) return '${diff.inHours}h ago';
    if (diff.inDays == 1) return 'Yesterday';
    if (diff.inDays < 7) return '${diff.inDays}d ago';

    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final month = months[dateTime.month - 1];
    return dateTime.year == reference.year
        ? '$month ${dateTime.day}'
        : '$month ${dateTime.day}, ${dateTime.year}';
  }

  static String displayTitle(String fileName) {
    final trimmed = fileName.trim();
    if (trimmed.isEmpty) return 'Untitled Document';
    return trimmed;
  }

  static String extensionLabel(String extension) {
    final ext = extension.trim().toUpperCase();
    return ext.isEmpty ? 'DOC' : ext;
  }
}

