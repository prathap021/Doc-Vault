import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:pdfrx/pdfrx.dart';

import '../../../../core/constants/app_strings.dart';
import '../../../../core/constants/supported_formats.dart';
import '../providers/viewer_providers.dart';
import 'document_password_dialog.dart';

typedef PdfDocumentRefBuilder = PdfDocumentRef Function(
  String filePath,
  PdfPasswordProvider passwordProvider,
  int reloadGeneration,
);

class PdfDocumentView extends ConsumerStatefulWidget {
  const PdfDocumentView({
    super.key,
    required this.filePath,
    this.fileName,
    this.documentRefBuilder,
  });

  final String filePath;
  final String? fileName;
  final PdfDocumentRefBuilder? documentRefBuilder;

  @override
  ConsumerState<PdfDocumentView> createState() => _PdfDocumentViewState();
}

class _PdfDocumentViewState extends ConsumerState<PdfDocumentView> {
  final PdfViewerController _controller = PdfViewerController();
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();

  PdfTextSearcher? _textSearcher;
  int _passwordAttempts = 0;
  int _reloadGeneration = 0;
  bool _disposed = false;

  String get _effectiveFileName =>
      widget.fileName ?? p.basename(widget.filePath);

  @override
  void dispose() {
    _disposed = true;
    _detachTextSearcher();
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  void _detachTextSearcher() {
    _textSearcher?.removeListener(_onSearchChanged);
    _textSearcher?.dispose();
    _textSearcher = null;
  }

  void _onSearchChanged() {
    if (_disposed || !mounted) return;
    final searcher = _textSearcher;
    if (searcher == null) return;
    ref.read(pdfPageStateProvider(widget.filePath).notifier).setSearchStatus(
          matchCount: searcher.matches.length,
          currentMatchIndex: searcher.currentIndex ?? -1,
          isSearching: searcher.isSearching,
        );
  }

  void _startSearch(
    String rawQuery, {
    bool resetFirst = false,
  }) {
    final query = rawQuery.trim();
    final notifier = ref.read(pdfPageStateProvider(widget.filePath).notifier);
    notifier.setSearchQuery(rawQuery);

    final searcher = _textSearcher;
    if (searcher == null) return;

    if (query.isEmpty) {
      searcher.resetTextSearch();
      return;
    }

    if (resetFirst) {
      searcher.resetTextSearch();
    }
    final caseSensitive =
        ref.read(pdfPageStateProvider(widget.filePath)).caseSensitive;
    searcher.startTextSearch(
      query,
      caseInsensitive: !caseSensitive,
      goToFirstMatch: true,
      searchImmediately: true,
    );
  }

  Future<void> _goToPreviousMatch() async {
    final searcher = _textSearcher;
    if (searcher == null || searcher.matches.isEmpty) return;
    final future = searcher.goToPrevMatch();
    _onSearchChanged();
    final result = await future;
    if (result == -1 && searcher.matches.isNotEmpty) {
      await searcher.goToMatchOfIndex(searcher.matches.length - 1);
    }
    _onSearchChanged();
  }

  Future<void> _goToNextMatch() async {
    final searcher = _textSearcher;
    if (searcher == null || searcher.matches.isEmpty) return;
    final future = searcher.goToNextMatch();
    _onSearchChanged();
    final result = await future;
    if (result == -1 && searcher.matches.isNotEmpty) {
      await searcher.goToMatchOfIndex(0);
    }
    _onSearchChanged();
  }

  Future<String?> _requestPdfPassword() async {
    if (SchedulerBinding.instance.schedulerPhase != SchedulerPhase.idle) {
      final completer = Completer<void>();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!completer.isCompleted) {
          completer.complete();
        }
      });
      await completer.future;
    }
    if (_disposed || !mounted) return null;

    final isRetry = _passwordAttempts > 0;
    _passwordAttempts++;
    return showDocumentPasswordDialog(
      context,
      fileName: _effectiveFileName,
      isRetry: isRetry,
    );
  }

  void _retryPasswordPrompt() {
    if (_disposed || !mounted) return;
    setState(() {
      _passwordAttempts = 0;
      _reloadGeneration++;
    });
  }

  void _toggleSearch() {
    final notifier = ref.read(pdfPageStateProvider(widget.filePath).notifier);
    final wasOpen = ref.read(pdfPageStateProvider(widget.filePath)).showSearch;
    notifier.toggleSearch();
    if (wasOpen) {
      _searchController.clear();
      _textSearcher?.resetTextSearch();
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!_disposed && mounted) {
          _searchFocusNode.requestFocus();
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pageState = ref.watch(pdfPageStateProvider(widget.filePath));
    final documentRef = widget.documentRefBuilder?.call(
          widget.filePath,
          _requestPdfPassword,
          _reloadGeneration,
        ) ??
        PdfDocumentRefFile(
          widget.filePath,
          passwordProvider: _requestPdfPassword,
          firstAttemptByEmptyPassword: true,
          key: PdfDocumentRefKey(widget.filePath, <Object?>[_reloadGeneration]),
        );

    return Column(
      children: [
        _buildTopToolbar(theme, pageState),
        const Divider(height: 1),
        Expanded(
          child: PdfViewer(
            documentRef,
            controller: _controller,
            params: PdfViewerParams(
              matchTextColor:
                  theme.colorScheme.tertiary.withValues(alpha: 0.35),
              activeMatchTextColor:
                  theme.colorScheme.primary.withValues(alpha: 0.55),
              pagePaintCallbacks: [
                (canvas, pageRect, page) => _textSearcher
                    ?.pageTextMatchPaintCallback(canvas, pageRect, page),
              ],
              onPageChanged: (pageNumber) {
                if (pageNumber != null && !_disposed && mounted) {
                  ref
                      .read(pdfPageStateProvider(widget.filePath).notifier)
                      .setCurrentPage(pageNumber);
                }
              },
              onViewerReady: (document, controller) {
                if (_disposed || !mounted) return;
                _passwordAttempts = 0;
                ref
                    .read(pdfPageStateProvider(widget.filePath).notifier)
                    .setTotalPages(document.pages.length);
                _detachTextSearcher();
                _textSearcher = PdfTextSearcher(_controller)
                  ..addListener(_onSearchChanged);
                final existingQuery =
                    ref.read(pdfPageStateProvider(widget.filePath)).searchQuery;
                if (existingQuery.trim().isNotEmpty) {
                  _startSearch(existingQuery);
                }
              },
              loadingBannerBuilder: (context, bytesDownloaded, totalBytes) {
                return const Center(child: CircularProgressIndicator());
              },
              errorBannerBuilder: (context, error, stackTrace, documentRef) {
                if (error is PdfPasswordException) {
                  return LockedDocumentView(
                    fileName: _effectiveFileName,
                    hasIncorrectAttempt: _passwordAttempts > 0,
                    onEnterPassword: _retryPasswordPrompt,
                    onOpenExternally: () => ref
                        .read(externalOpenerServiceProvider)
                        .openWithSystemApp(
                          widget.filePath,
                          format: DocumentFormat.pdf,
                        ),
                  );
                }
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      AppStrings.couldNotRenderPdf(error),
                      textAlign: TextAlign.center,
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        if (pageState.totalPages > 0)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerLow,
              border: Border(
                top: BorderSide(color: theme.colorScheme.outlineVariant),
              ),
            ),
            child: SafeArea(
              top: false,
              child: Row(
                children: [
                  IconButton(
                    tooltip: AppStrings.previousPageTooltip,
                    icon: const Icon(Icons.chevron_left_rounded),
                    onPressed: pageState.currentPage > 1
                        ? () => _controller.goToPage(
                              pageNumber: pageState.currentPage - 1,
                            )
                        : null,
                  ),
                  Text(
                    AppStrings.pageIndicator(
                      pageState.currentPage,
                      pageState.totalPages,
                    ),
                    style: theme.textTheme.labelLarge,
                  ),
                  IconButton(
                    tooltip: AppStrings.nextPageTooltip,
                    icon: const Icon(Icons.chevron_right_rounded),
                    onPressed: pageState.currentPage < pageState.totalPages
                        ? () => _controller.goToPage(
                              pageNumber: pageState.currentPage + 1,
                            )
                        : null,
                  ),
                  const Spacer(),
                  IconButton(
                    tooltip: AppStrings.zoomOutTooltip,
                    icon: const Icon(Icons.zoom_out_rounded),
                    onPressed: () => _controller.zoomDown(),
                  ),
                  IconButton(
                    tooltip: AppStrings.zoomInTooltip,
                    icon: const Icon(Icons.zoom_in_rounded),
                    onPressed: () => _controller.zoomUp(),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildTopToolbar(ThemeData theme, PdfPageState pageState) {
    final hasQuery = pageState.searchQuery.trim().isNotEmpty;
    final hasMatches = pageState.matchCount > 0;
    final displayIndex =
        pageState.currentMatchIndex >= 0 ? pageState.currentMatchIndex + 1 : 0;

    return Container(
      color: theme.colorScheme.surfaceContainerLow,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: pageState.showSearch
          ? Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _searchController,
                    focusNode: _searchFocusNode,
                    textInputAction: TextInputAction.search,
                    decoration: InputDecoration(
                      hintText: AppStrings.pdfSearchHint,
                      prefixIcon: const Icon(Icons.search_rounded),
                      suffixIcon: hasQuery
                          ? IconButton(
                              tooltip: AppStrings.clearSearchTooltip,
                              icon: const Icon(Icons.clear_rounded, size: 18),
                              onPressed: () {
                                _searchController.clear();
                                _startSearch('');
                              },
                            )
                          : null,
                      isDense: true,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    onChanged: _startSearch,
                    onSubmitted: (value) {
                      if (hasMatches &&
                          _textSearcher?.pattern == value.trim()) {
                        unawaited(_goToNextMatch());
                      } else {
                        _startSearch(value, resetFirst: true);
                      }
                    },
                  ),
                ),
                if (pageState.isSearching) ...[
                  const SizedBox(width: 8),
                  const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ],
                if (hasQuery && (hasMatches || !pageState.isSearching)) ...[
                  const SizedBox(width: 8),
                  Text(
                    hasMatches
                        ? AppStrings.searchMatchesCount(
                            displayIndex,
                            pageState.matchCount,
                          )
                        : AppStrings.noMatchesFoundLabel,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: hasMatches
                          ? theme.colorScheme.onSurfaceVariant
                          : theme.colorScheme.error,
                    ),
                  ),
                ],
                IconButton(
                  tooltip: AppStrings.matchCaseTooltip,
                  isSelected: pageState.caseSensitive,
                  icon: Text(
                    'Aa',
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: pageState.caseSensitive
                          ? theme.colorScheme.primary
                          : theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  onPressed: () {
                    ref
                        .read(pdfPageStateProvider(widget.filePath).notifier)
                        .toggleCaseSensitive();
                    if (hasQuery) {
                      _startSearch(_searchController.text, resetFirst: true);
                    }
                  },
                ),
                IconButton(
                  tooltip: AppStrings.previousMatchTooltip,
                  icon: const Icon(Icons.keyboard_arrow_up_rounded),
                  onPressed:
                      hasMatches ? () => unawaited(_goToPreviousMatch()) : null,
                ),
                IconButton(
                  tooltip: AppStrings.nextMatchTooltip,
                  icon: const Icon(Icons.keyboard_arrow_down_rounded),
                  onPressed:
                      hasMatches ? () => unawaited(_goToNextMatch()) : null,
                ),
                IconButton(
                  tooltip: AppStrings.hideSearchTooltip,
                  icon: const Icon(Icons.close_rounded),
                  onPressed: _toggleSearch,
                ),
              ],
            )
          : Row(
              children: [
                Text(
                  AppStrings.formatPdf,
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const Spacer(),
                IconButton(
                  tooltip: AppStrings.searchInDocumentTooltip,
                  icon: const Icon(Icons.search_rounded),
                  onPressed: _toggleSearch,
                ),
              ],
            ),
    );
  }
}
