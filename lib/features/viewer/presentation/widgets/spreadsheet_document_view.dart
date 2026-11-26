import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/constants/app_strings.dart';
import '../providers/viewer_providers.dart';

class SpreadsheetDocumentView extends ConsumerWidget {
  const SpreadsheetDocumentView({
    super.key,
    required this.filePath,
    required this.isCsv,
    this.decryptedBytes,
  });

  final String filePath;
  final bool isCsv;
  final Uint8List? decryptedBytes;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final workbookAsync = decryptedBytes != null
        ? ref.watch(
            decryptedSpreadsheetDocumentProvider(
              (bytes: decryptedBytes!, isCsv: isCsv),
            ),
          )
        : ref.watch(
            spreadsheetDocumentProvider((filePath: filePath, isCsv: isCsv)),
          );
    final viewerState =
        ref.watch(spreadsheetViewerControllerProvider(filePath));

    return workbookAsync.when(
      loading: () => const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 12),
            Text(AppStrings.parsingSpreadsheetLabel),
          ],
        ),
      ),
      error: (error, _) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            AppStrings.failedToLoadSpreadsheet(error),
            textAlign: TextAlign.center,
          ),
        ),
      ),
      data: (workbook) {
        final safeIndex = viewerState.selectedSheetIndex
            .clamp(0, workbook.sheets.length - 1);
        final sheet = workbook.sheets[safeIndex];
        final query = viewerState.searchQuery.trim().toLowerCase();

        final visibleRows = query.isEmpty
            ? sheet.rows
            : sheet.rows
                .where(
                  (row) => row.any(
                    (cell) => cell.toLowerCase().contains(query),
                  ),
                )
                .toList();

        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
              child: TextField(
                decoration: InputDecoration(
                  hintText: AppStrings.filterRowsHint(sheet.name),
                  prefixIcon: const Icon(Icons.search_rounded),
                  isDense: true,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onChanged: (value) => ref
                    .read(
                      spreadsheetViewerControllerProvider(filePath).notifier,
                    )
                    .setSearchQuery(value),
              ),
            ),
            if (workbook.sheets.length > 1)
              SizedBox(
                height: 44,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  itemCount: workbook.sheets.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemBuilder: (context, index) {
                    return ChoiceChip(
                      label: Text(workbook.sheets[index].name),
                      selected: index == safeIndex,
                      onSelected: (_) => ref
                          .read(
                            spreadsheetViewerControllerProvider(filePath)
                                .notifier,
                          )
                          .selectSheet(index),
                    );
                  },
                ),
              ),
            Expanded(
              child: visibleRows.isEmpty || sheet.maxColumns == 0
                  ? const Center(child: Text(AppStrings.noRowsToDisplay))
                  : _VirtualizedGrid(
                      rows: visibleRows,
                      columnCount: sheet.maxColumns,
                      highlightQuery: query,
                    ),
            ),
          ],
        );
      },
    );
  }
}

class _VirtualizedGrid extends StatelessWidget {
  const _VirtualizedGrid({
    required this.rows,
    required this.columnCount,
    required this.highlightQuery,
  });

  final List<List<String>> rows;
  final int columnCount;
  final String highlightQuery;

  static const double _cellWidth = 148;
  static const double _rowNumberWidth = 54;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final totalWidth = _rowNumberWidth + (columnCount * _cellWidth);

    return Scrollbar(
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: SizedBox(
          width: totalWidth,
          child: ListView.builder(
            itemCount: rows.length,
            itemExtent: 40,
            itemBuilder: (context, rowIndex) {
              final row = rows[rowIndex];
              final isHeader = rowIndex == 0 && highlightQuery.isEmpty;

              return Container(
                decoration: BoxDecoration(
                  color: isHeader
                      ? theme.colorScheme.primaryContainer.withAlpha(110)
                      : rowIndex.isEven
                          ? theme.colorScheme.surface
                          : theme.colorScheme.surfaceContainerLowest,
                  border: Border(
                    bottom: BorderSide(
                      color: theme.colorScheme.outlineVariant.withAlpha(110),
                    ),
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      width: _rowNumberWidth,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        border: Border(
                          right: BorderSide(
                            color:
                                theme.colorScheme.outlineVariant.withAlpha(120),
                          ),
                        ),
                      ),
                      child: Text(
                        '${rowIndex + 1}',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    for (var col = 0; col < columnCount; col++)
                      Container(
                        width: _cellWidth,
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        alignment: Alignment.centerLeft,
                        decoration: BoxDecoration(
                          border: Border(
                            right: BorderSide(
                              color: theme.colorScheme.outlineVariant
                                  .withAlpha(80),
                            ),
                          ),
                        ),
                        child: Text(
                          col < row.length ? row[col] : '',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontWeight:
                                isHeader ? FontWeight.w700 : FontWeight.w400,
                          ),
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
