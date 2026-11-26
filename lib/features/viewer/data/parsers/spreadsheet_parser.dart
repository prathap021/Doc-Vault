import 'dart:io';
import 'dart:typed_data';

import 'package:table_parser/table_parser.dart';

import '../../../../core/constants/app_strings.dart';
import '../../../../core/errors/document_failure.dart';
import '../../../../core/utils/isolate_runner.dart';
import '../../domain/parsed_spreadsheet.dart';

class SpreadsheetParser {
  const SpreadsheetParser();

  Future<ParsedSpreadsheet> parseFile(String filePath, {required bool isCsv}) async {
    final file = File(filePath);
    if (!await file.exists()) {
      throw FileNotFoundFailure(filePath);
    }
    final bytes = await file.readAsBytes();
    return parseBytes(bytes, isCsv: isCsv);
  }

  Future<ParsedSpreadsheet> parseBytes(
    Uint8List bytes, {
    required bool isCsv,
  }) {
    return runInBackground(() => _decodeSync(bytes, isCsv: isCsv));
  }

  static ParsedSpreadsheet _decodeSync(
    Uint8List bytes, {
    required bool isCsv,
  }) {
    try {
      final parser = isCsv
          ? TableParser.decodeCsvBytes(bytes)
          : TableParser.decodeBytes(bytes);

      final sheets = <ParsedSheet>[];
      for (final entry in parser.tables.entries) {
        final rawRows = entry.value.rows;
        var maxCols = 0;
        final normalizedRows = <List<String>>[];

        for (final row in rawRows) {
          if (row.length > maxCols) {
            maxCols = row.length;
          }
          normalizedRows.add(
            row.map((cell) => cell?.toString() ?? '').toList(),
          );
        }

        sheets.add(
          ParsedSheet(
            name: entry.key,
            rows: normalizedRows,
            maxColumns: maxCols,
          ),
        );
      }

      if (sheets.isEmpty) {
        return const ParsedSpreadsheet(
          sheets: [
            ParsedSheet(
              name: AppStrings.defaultSheetName,
              rows: [],
              maxColumns: 0,
            ),
          ],
        );
      }

      return ParsedSpreadsheet(sheets: sheets);
    } catch (e) {
      throw DocumentParseFailure(
        AppStrings.failedToParseSpreadsheet(isCsv),
        e,
      );
    }
  }
}
