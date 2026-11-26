import '../constants/app_strings.dart';

sealed class DocumentFailure implements Exception {
  const DocumentFailure(this.message, [this.cause]);

  final String message;
  final Object? cause;

  @override
  String toString() => 'DocumentFailure($message)';
}

final class FileNotFoundFailure extends DocumentFailure {
  const FileNotFoundFailure(String path)
      : super('${AppStrings.fileCouldNotBeFoundPrefix}$path');
}

final class UnsupportedFormatFailure extends DocumentFailure {
  const UnsupportedFormatFailure(String extension)
      : super('${AppStrings.unsupportedFileExtensionPrefix}$extension');
}

final class DocumentParseFailure extends DocumentFailure {
  const DocumentParseFailure(super.message, [super.cause]);
}

final class ExternalOpenFailure extends DocumentFailure {
  const ExternalOpenFailure(super.message, [super.cause]);
}

final class DocumentPasswordFailure extends DocumentFailure {
  const DocumentPasswordFailure(super.message, [super.cause]);
}
