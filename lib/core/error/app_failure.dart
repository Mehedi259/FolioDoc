/// Base sealed failure hierarchy used across domain, data, and presentation layers.
sealed class AppFailure {
  const AppFailure(this.message, {this.cause});

  final String message;
  final Object? cause;
}

final class StoragePermissionFailure extends AppFailure {
  const StoragePermissionFailure(super.message, {super.cause});
}

final class DocumentDiscoveryFailure extends AppFailure {
  const DocumentDiscoveryFailure(super.message, {super.cause});
}

final class DocumentLoadFailure extends AppFailure {
  const DocumentLoadFailure(super.message, {super.cause});
}

final class DocumentShareFailure extends AppFailure {
  const DocumentShareFailure(super.message, {super.cause});
}

