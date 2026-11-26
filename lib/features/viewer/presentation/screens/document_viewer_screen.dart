import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../../../core/constants/app_strings.dart';
import '../../../../core/constants/supported_formats.dart';
import '../../../../core/services/document_protection_service.dart';
import '../../../../core/utils/file_size_formatter.dart';
import '../../../home/domain/document_item.dart';
import '../../../home/presentation/widgets/format_badge.dart';
import '../providers/viewer_providers.dart';
import '../widgets/document_password_dialog.dart';
import '../widgets/docx_document_view.dart';
import '../widgets/image_document_view.dart';
import '../widgets/legacy_format_view.dart';
import '../widgets/pdf_document_view.dart';
import '../widgets/pptx_document_view.dart';
import '../widgets/spreadsheet_document_view.dart';
import '../widgets/text_document_view.dart';

class DocumentViewerScreen extends ConsumerStatefulWidget {
  const DocumentViewerScreen({
    super.key,
    required this.document,
    @visibleForTesting this.pdfDocumentRefBuilder,
  });

  final DocumentItem document;
  final PdfDocumentRefBuilder? pdfDocumentRefBuilder;

  @override
  ConsumerState<DocumentViewerScreen> createState() =>
      _DocumentViewerScreenState();
}

class _DocumentViewerScreenState extends ConsumerState<DocumentViewerScreen> {
  bool _isPrompting = false;

  ({String filePath, DocumentFormat format}) get _accessArg => (
        filePath: widget.document.effectivePath,
        format: widget.document.format,
      );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_promptForPasswordIfLocked());
    });
  }

  @override
  void didUpdateWidget(covariant DocumentViewerScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.document.effectivePath != widget.document.effectivePath ||
        oldWidget.document.format != widget.document.format) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        unawaited(_promptForPasswordIfLocked());
      });
    }
  }

  Future<void> _promptForPasswordIfLocked() async {
    if (_isPrompting || !mounted) return;
    _isPrompting = true;
    try {
      while (mounted) {
        final accessState = ref.read(documentAccessProvider(_accessArg));
        if (accessState.status != DocumentAccessStatus.locked) {
          break;
        }
        final password = await showDocumentPasswordDialog(
          context,
          fileName: widget.document.name,
          isRetry: accessState.hasIncorrectAttempt,
        );
        if (password == null || !mounted) {
          break;
        }
        final result = await ref
            .read(documentAccessProvider(_accessArg).notifier)
            .unlockWithPassword(password);
        if (!mounted ||
            result is DocumentUnlockSuccess ||
            result is DocumentUnlockUnsupportedCipher) {
          break;
        }
      }
    } finally {
      _isPrompting = false;
    }
  }

  Future<void> _shareFile(BuildContext context) async {
    try {
      await SharePlus.instance.share(
        ShareParams(files: [XFile(widget.document.effectivePath)]),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppStrings.unableToShareMessage(e))),
      );
    }
  }

  Future<void> _openExternally(BuildContext context) async {
    try {
      await ref.read(externalOpenerServiceProvider).openWithSystemApp(
            widget.document.effectivePath,
            format: widget.document.format,
          );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppStrings.unableToOpenExternalMessage(e))),
      );
    }
  }

  void _showInfoSheet(BuildContext context) {
    final document = widget.document;
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  FormatBadge(format: document.format, size: 44),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      AppStrings.fileDetailsTitle,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              _InfoRow(label: AppStrings.infoLabelName, value: document.name),
              _InfoRow(
                label: AppStrings.infoLabelFormat,
                value: document.format.label,
              ),
              _InfoRow(
                label: AppStrings.infoLabelExtension,
                value: '.${document.format.extension}',
              ),
              _InfoRow(
                label: AppStrings.infoLabelSize,
                value: formatFileSize(document.sizeBytes),
              ),
              _InfoRow(
                label: AppStrings.infoLabelOffline,
                value: document.hasOfflineCopy
                    ? AppStrings.infoLabelOfflineReady
                    : AppStrings.infoLabelOfflineUnavailable,
              ),
              if (document.hasOfflineCopy)
                _InfoRow(
                  label: AppStrings.infoLabelOfflinePath,
                  value: document.offlinePath!,
                ),
              _InfoRow(label: AppStrings.infoLabelPath, value: document.path),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final document = widget.document;
    final accessState = ref.watch(documentAccessProvider(_accessArg));

    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Row(
          children: [
            FormatBadge(format: document.format, size: 36),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    document.displayName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium,
                  ),
                  Text(
                    AppStrings.documentSubtitle(
                      document.format.label,
                      formatFileSize(document.sizeBytes),
                    ),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: AppStrings.shareTooltip,
            icon: const Icon(Icons.ios_share_rounded),
            onPressed: () => _shareFile(context),
          ),
          IconButton(
            tooltip: AppStrings.openExternalTooltip,
            icon: const Icon(Icons.open_in_new_rounded),
            onPressed: () => _openExternally(context),
          ),
          IconButton(
            tooltip: AppStrings.fileInfoTooltip,
            icon: const Icon(Icons.info_outline_rounded),
            onPressed: () => _showInfoSheet(context),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: _buildViewerBody(context, accessState),
    );
  }

  Widget _buildViewerBody(
    BuildContext context,
    DocumentAccessState accessState,
  ) {
    final document = widget.document;
    final targetPath = document.effectivePath;

    if (accessState.needsUnlock) {
      return LockedDocumentView(
        fileName: document.name,
        isUnlocking: accessState.status == DocumentAccessStatus.unlocking,
        hasIncorrectAttempt: accessState.hasIncorrectAttempt,
        onEnterPassword: () {
          unawaited(_promptForPasswordIfLocked());
        },
        onOpenExternally: () => _openExternally(context),
      );
    }

    if (accessState.status == DocumentAccessStatus.unsupportedCipher) {
      return LegacyFormatView(
        filePath: targetPath,
        format: document.format,
        unlockedNotice:
            accessState.message ?? AppStrings.legacyEncryptedUnsupportedCipher,
      );
    }

    final decryptedBytes = accessState.decryptedBytes;
    switch (document.format) {
      case DocumentFormat.pdf:
        return PdfDocumentView(
          filePath: targetPath,
          fileName: document.name,
          documentRefBuilder: widget.pdfDocumentRefBuilder,
        );
      case DocumentFormat.docx:
        return DocxDocumentView(
          filePath: targetPath,
          decryptedBytes: decryptedBytes,
        );
      case DocumentFormat.xlsx:
        return SpreadsheetDocumentView(
          filePath: targetPath,
          isCsv: false,
          decryptedBytes: decryptedBytes,
        );
      case DocumentFormat.csv:
        return SpreadsheetDocumentView(
          filePath: targetPath,
          isCsv: true,
          decryptedBytes: decryptedBytes,
        );
      case DocumentFormat.pptx:
        return PptxDocumentView(
          filePath: targetPath,
          decryptedBytes: decryptedBytes,
        );
      case DocumentFormat.jpg:
      case DocumentFormat.jpeg:
      case DocumentFormat.png:
        return ImageDocumentView(filePath: targetPath);
      case DocumentFormat.txt:
        return TextDocumentView(filePath: targetPath);
      case DocumentFormat.doc:
      case DocumentFormat.xls:
      case DocumentFormat.ppt:
      case DocumentFormat.unknown:
        return LegacyFormatView(
          filePath: targetPath,
          format: document.format,
          unlockedNotice: accessState.status == DocumentAccessStatus.unlocked
              ? AppStrings.documentUnlockedBanner
              : null,
        );
    }
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 96,
            child: Text(
              label,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
            ),
          ),
          Expanded(
            child: SelectableText(
              value,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ],
      ),
    );
  }
}
