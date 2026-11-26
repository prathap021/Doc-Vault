import 'dart:io';
import 'dart:typed_data';

import 'package:docx_file_viewer/docx_file_viewer.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/constants/app_strings.dart';
import '../providers/viewer_providers.dart';

class DocxDocumentView extends ConsumerWidget {
  const DocxDocumentView({
    super.key,
    required this.filePath,
    this.decryptedBytes,
  });

  final String filePath;
  final Uint8List? decryptedBytes;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final bytes = decryptedBytes;
    final file = bytes == null ? File(filePath) : null;
    final viewerState = ref.watch(docxViewerControllerProvider(filePath));

    final config = DocxViewConfig(
      enableZoom: true,
      enableSearch: true,
      pageMode: viewerState.pageMode,
      theme: isDark ? DocxViewTheme.dark() : DocxViewTheme.light(),
      backgroundColor: isDark ? const Color(0xFF1A1C1E) : Colors.white,
    );

    return Column(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          color: theme.colorScheme.surfaceContainerLow,
          child: Row(
            children: [
              SegmentedButton<DocxPageMode>(
                segments: const [
                  ButtonSegment(
                    value: DocxPageMode.continuous,
                    label: Text(AppStrings.docxFlowModeLabel),
                    icon: Icon(Icons.view_stream_rounded, size: 16),
                  ),
                  ButtonSegment(
                    value: DocxPageMode.paged,
                    label: Text(AppStrings.docxPrintModeLabel),
                    icon: Icon(Icons.article_outlined, size: 16),
                  ),
                ],
                selected: {viewerState.pageMode},
                onSelectionChanged: (selection) {
                  ref
                      .read(docxViewerControllerProvider(filePath).notifier)
                      .setPageMode(selection.first);
                },
              ),
              const Spacer(),
              IconButton(
                tooltip: viewerState.showSearch
                    ? AppStrings.hideSearchTooltip
                    : AppStrings.searchInDocumentTooltip,
                icon: Icon(
                  viewerState.showSearch
                      ? Icons.search_off_rounded
                      : Icons.search_rounded,
                ),
                onPressed: () => ref
                    .read(docxViewerControllerProvider(filePath).notifier)
                    .toggleSearch(),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: viewerState.showSearch
              ? DocxViewWithSearch(
                  file: file,
                  bytes: bytes,
                  config: config,
                )
              : bytes != null
                  ? DocxView.bytes(bytes, config: config)
                  : DocxView.file(file!, config: config),
        ),
      ],
    );
  }
}
