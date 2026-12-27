import 'dart:io';

/// Why nothing carries the app's own requests.
enum NoRoute { stopped, starting, guarded, strict, redirected }

/// Holds no address: a subscription's carries its token.
final class NoRouteException extends HttpException {
  final NoRoute reason;

  const NoRouteException(this.reason) : super('No route');

  @override
  String toString() => 'NoRouteException: ${reason.name}';
}

final class MessageException implements Exception {
  final String message;

  const MessageException(this.message);

  @override
  String toString() => message;
}

/// The system store still holds a link or key of [label] but gave no answer.
final class ProfileSecretUnavailableException implements Exception {
  final String label;

  const ProfileSecretUnavailableException(this.label);

  @override
  String toString() => 'ProfileSecretUnavailableException';
}

final class AgeSecretKeyRequiredException implements Exception {
  const AgeSecretKeyRequiredException();
}

/// [reason] is DownloadManager's COLUMN_REASON, null without a download.
final class SystemDownloadException implements Exception {
  final int? reason;

  const SystemDownloadException(this.reason);

  @override
  String toString() => 'SystemDownloadException: $reason';
}

/// The release lacks [name], or its checksum file does not list it.
final class ReleaseFileMissingException implements Exception {
  final String name;

  const ReleaseFileMissingException(this.name);

  @override
  String toString() => 'ReleaseFileMissingException: $name';
}

final class ReleaseNotVerifiedException implements Exception {
  final String name;

  const ReleaseNotVerifiedException(this.name);

  @override
  String toString() => 'ReleaseNotVerifiedException: $name';
}
