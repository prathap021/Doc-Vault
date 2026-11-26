import 'dart:io';

import 'package:doc_viewer_app/core/errors/document_failure.dart';
import 'package:doc_viewer_app/features/viewer/data/parsers/text_chunk_reader.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  group('TextChunkReader', () {
    test('reads lines and marks truncated when exceeding maxBytesToLoad', () async {
      final tempDir = await Directory.systemTemp.createTemp('doc_vault_test_');
      addTearDown(() => tempDir.delete(recursive: true));

      final file = File(p.join(tempDir.path, 'sample.txt'));
      await file.writeAsString('line 1\nline 2\nline 3\n');

      final full = await const TextChunkReader().readFile(file.path);
      expect(full.truncated, isFalse);
      expect(full.lines, ['line 1', 'line 2', 'line 3']);
      expect(full.characterCount, 21);

      final capped = await const TextChunkReader(maxBytesToLoad: 6).readFile(file.path);
      expect(capped.truncated, isTrue);
      expect(capped.lines, ['line 1']);
    });

    test('throws FileNotFoundFailure when file does not exist', () async {
      await expectLater(
        () => const TextChunkReader().readFile('/nonexistent/path/missing.txt'),
        throwsA(isA<FileNotFoundFailure>()),
      );
    });
  });
}
