import 'package:doc_viewer_app/core/utils/file_size_formatter.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('formatFileSize', () {
    test('formats negative and byte-level values', () {
      expect(formatFileSize(-5), '0 B');
      expect(formatFileSize(0), '0 B');
      expect(formatFileSize(512), '512 B');
      expect(formatFileSize(1023), '1023 B');
    });

    test('formats kilobytes, megabytes, gigabytes, and terabytes', () {
      expect(formatFileSize(1024), '1.0 KB');
      expect(formatFileSize(1536), '1.5 KB');
      expect(formatFileSize(12 * 1024), '12 KB');
      expect(formatFileSize(5 * 1024 * 1024), '5.0 MB');
      expect(formatFileSize(15 * 1024 * 1024), '15 MB');
      expect(formatFileSize(2 * 1024 * 1024 * 1024), '2.0 GB');
      expect(formatFileSize(3 * 1024 * 1024 * 1024 * 1024), '3.0 TB');
    });
  });
}
