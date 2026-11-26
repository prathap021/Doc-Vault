import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:doc_viewer_app/core/errors/document_failure.dart';
import 'package:doc_viewer_app/features/viewer/data/parsers/spreadsheet_parser.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  group('SpreadsheetParser', () {
    test('parses CSV bytes in background isolate and computes maxColumns', () async {
      final csvBytes = Uint8List.fromList(
        utf8.encode('Name,Role\nAlice,Engineer,98\nBob,Designer,95\n'),
      );
      final result = await const SpreadsheetParser().parseBytes(
        csvBytes,
        isCsv: true,
      );

      expect(result.sheets, isNotEmpty);
      expect(result.sheets.first.rows.length, 3);
      expect(result.sheets.first.maxColumns, 3);
      expect(result.sheets.first.rows[1], ['Alice', 'Engineer', '98']);
    });

    test('parses CSV file from disk and throws FileNotFoundFailure if missing', () async {
      final tempDir = await Directory.systemTemp.createTemp('sheet_test_');
      addTearDown(() => tempDir.delete(recursive: true));

      final file = File(p.join(tempDir.path, 'data.csv'));
      await file.writeAsString('Col1,Col2\nVal1,Val2\n');

      final result = await const SpreadsheetParser().parseFile(
        file.path,
        isCsv: true,
      );
      expect(result.sheets.first.rows, [
        ['Col1', 'Col2'],
        ['Val1', 'Val2'],
      ]);

      await expectLater(
        () => const SpreadsheetParser().parseFile(
          p.join(tempDir.path, 'missing.csv'),
          isCsv: true,
        ),
        throwsA(isA<FileNotFoundFailure>()),
      );
    });

    test('throws DocumentParseFailure for invalid xlsx bytes', () async {
      final invalidBytes = Uint8List.fromList([1, 2, 3, 4, 5]);
      await expectLater(
        () => const SpreadsheetParser().parseBytes(invalidBytes, isCsv: false),
        throwsA(isA<DocumentParseFailure>()),
      );
    });
  });
}
