import 'package:doc_viewer_app/core/errors/document_failure.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('DocumentFailure', () {
    test('formats subclasses and preserves cause', () {
      const notFound = FileNotFoundFailure('/tmp/missing.pdf');
      expect(notFound.message, 'The file could not be found at: /tmp/missing.pdf');
      expect(notFound.toString(), 'DocumentFailure(${notFound.message})');

      const unsupported = UnsupportedFormatFailure('zip');
      expect(unsupported.message, 'Unsupported file extension: .zip');

      const cause = FormatException('bad header');
      const parseFailure = DocumentParseFailure('Corrupt archive', cause);
      expect(parseFailure.message, 'Corrupt archive');
      expect(parseFailure.cause, same(cause));

      const externalFailure = ExternalOpenFailure('No app available');
      expect(externalFailure.message, 'No app available');
    });
  });
}
