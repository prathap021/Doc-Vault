import 'package:doc_viewer_app/features/viewer/domain/viewer_settings.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('TextViewerSettings', () {
    test('uses sensible defaults and updates via copyWith', () {
      const defaults = TextViewerSettings();
      expect(defaults.fontSize, 14.0);
      expect(defaults.useMonospace, isTrue);
      expect(defaults.showLineNumbers, isTrue);
      expect(defaults.wrapLines, isTrue);

      final updated = defaults.copyWith(
        fontSize: 18.0,
        useMonospace: false,
        showLineNumbers: false,
      );
      expect(updated.fontSize, 18.0);
      expect(updated.useMonospace, isFalse);
      expect(updated.showLineNumbers, isFalse);
      expect(updated.wrapLines, isTrue);
    });
  });
}
