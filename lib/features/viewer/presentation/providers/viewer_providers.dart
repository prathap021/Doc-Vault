import 'dart:typed_data';

import 'package:docx_file_viewer/docx_file_viewer.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/constants/supported_formats.dart';
import '../../../../core/services/document_protection_service.dart';
import '../../data/external_opener_service.dart';
import '../../data/parsers/pptx_parser.dart';
import '../../data/parsers/spreadsheet_parser.dart';
import '../../data/parsers/text_chunk_reader.dart';
import '../../domain/parsed_presentation.dart';
import '../../domain/parsed_spreadsheet.dart';
import '../../domain/viewer_settings.dart';

// Services & Parsers
final externalOpenerServiceProvider = Provider<ExternalOpenerService>(
  (ref) => const ExternalOpenerService(),
);

final documentProtectionServiceProvider = Provider<DocumentProtectionService>(
  (ref) => const DocumentProtectionService(),
);

final textChunkReaderProvider = Provider<TextChunkReader>(
  (ref) => const TextChunkReader(),
);

final spreadsheetParserProvider = Provider<SpreadsheetParser>(
  (ref) => const SpreadsheetParser(),
);

final pptxParserProvider = Provider<PptxParser>(
  (ref) => const PptxParser(),
);

// Async Document Loaders
final textDocumentProvider =
    FutureProvider.autoDispose.family<TextDocumentContent, String>(
  (ref, filePath) => ref.watch(textChunkReaderProvider).readFile(filePath),
);

final spreadsheetDocumentProvider = FutureProvider.autoDispose
    .family<ParsedSpreadsheet, ({String filePath, bool isCsv})>(
  (ref, arg) => ref
      .watch(spreadsheetParserProvider)
      .parseFile(arg.filePath, isCsv: arg.isCsv),
);

final decryptedSpreadsheetDocumentProvider = FutureProvider.autoDispose
    .family<ParsedSpreadsheet, ({Uint8List bytes, bool isCsv})>(
  (ref, arg) => ref
      .watch(spreadsheetParserProvider)
      .parseBytes(arg.bytes, isCsv: arg.isCsv),
);

final pptxDocumentProvider =
    FutureProvider.autoDispose.family<ParsedPresentation, String>(
  (ref, filePath) => ref.watch(pptxParserProvider).parseFile(filePath),
);

final decryptedPptxDocumentProvider =
    FutureProvider.autoDispose.family<ParsedPresentation, Uint8List>(
  (ref, bytes) => ref.watch(pptxParserProvider).parseBytes(bytes),
);

// Document Protection / Password Unlock State
enum DocumentAccessStatus {
  unprotected,
  locked,
  unlocking,
  unlocked,
  unsupportedCipher,
}

class DocumentAccessState {
  const DocumentAccessState({
    required this.status,
    required this.protectionType,
    this.decryptedBytes,
    this.hasIncorrectAttempt = false,
    this.message,
  });

  const DocumentAccessState.unprotected()
      : status = DocumentAccessStatus.unprotected,
        protectionType = DocumentProtectionType.none,
        decryptedBytes = null,
        hasIncorrectAttempt = false,
        message = null;

  final DocumentAccessStatus status;
  final DocumentProtectionType protectionType;
  final Uint8List? decryptedBytes;
  final bool hasIncorrectAttempt;
  final String? message;

  bool get needsUnlock =>
      status == DocumentAccessStatus.locked ||
      status == DocumentAccessStatus.unlocking;

  DocumentAccessState copyWith({
    DocumentAccessStatus? status,
    DocumentProtectionType? protectionType,
    Uint8List? decryptedBytes,
    bool? hasIncorrectAttempt,
    String? message,
  }) {
    return DocumentAccessState(
      status: status ?? this.status,
      protectionType: protectionType ?? this.protectionType,
      decryptedBytes: decryptedBytes ?? this.decryptedBytes,
      hasIncorrectAttempt: hasIncorrectAttempt ?? this.hasIncorrectAttempt,
      message: message ?? this.message,
    );
  }
}

class DocumentAccessController extends AutoDisposeFamilyNotifier<
    DocumentAccessState, ({String filePath, DocumentFormat format})> {
  @override
  DocumentAccessState build(({String filePath, DocumentFormat format}) arg) {
    if (arg.format == DocumentFormat.pdf) {
      // PDF encryption and retries are managed directly by PDFium/pdfrx.
      return const DocumentAccessState.unprotected();
    }
    final info = ref
        .read(documentProtectionServiceProvider)
        .inspectFileSync(arg.filePath, arg.format);
    if (!info.isProtected) {
      return const DocumentAccessState.unprotected();
    }
    return DocumentAccessState(
      status: DocumentAccessStatus.locked,
      protectionType: info.type,
    );
  }

  Future<DocumentUnlockResult> unlockWithPassword(String password) async {
    var disposed = false;
    ref.onDispose(() => disposed = true);

    state = state.copyWith(
      status: DocumentAccessStatus.unlocking,
      hasIncorrectAttempt: false,
    );

    try {
      final result =
          await ref.read(documentProtectionServiceProvider).unlockFile(
                filePath: arg.filePath,
                format: arg.format,
                password: password,
              );
      if (disposed) return result;

      switch (result) {
        case DocumentUnlockSuccess(:final decryptedBytes):
          state = state.copyWith(
            status: DocumentAccessStatus.unlocked,
            decryptedBytes: decryptedBytes,
            hasIncorrectAttempt: false,
          );
          break;
        case DocumentUnlockWrongPassword():
          state = state.copyWith(
            status: DocumentAccessStatus.locked,
            hasIncorrectAttempt: true,
          );
          break;
        case DocumentUnlockUnsupportedCipher(:final message):
          state = state.copyWith(
            status: DocumentAccessStatus.unsupportedCipher,
            message: message,
          );
          break;
      }
      return result;
    } catch (e) {
      if (!disposed) {
        state = state.copyWith(
          status: DocumentAccessStatus.locked,
          hasIncorrectAttempt: true,
        );
      }
      return const DocumentUnlockWrongPassword();
    }
  }
}

final documentAccessProvider = NotifierProvider.autoDispose.family<
    DocumentAccessController,
    DocumentAccessState,
    ({String filePath, DocumentFormat format})>(
  DocumentAccessController.new,
);

// Text Viewer State
class TextViewerState {
  const TextViewerState({
    this.settings = const TextViewerSettings(),
    this.searchQuery = '',
  });

  final TextViewerSettings settings;
  final String searchQuery;

  TextViewerState copyWith({
    TextViewerSettings? settings,
    String? searchQuery,
  }) {
    return TextViewerState(
      settings: settings ?? this.settings,
      searchQuery: searchQuery ?? this.searchQuery,
    );
  }
}

class TextViewerController
    extends AutoDisposeFamilyNotifier<TextViewerState, String> {
  @override
  TextViewerState build(String arg) => const TextViewerState();

  void setSearchQuery(String query) {
    state = state.copyWith(searchQuery: query);
  }

  void toggleLineNumbers() {
    state = state.copyWith(
      settings: state.settings.copyWith(
        showLineNumbers: !state.settings.showLineNumbers,
      ),
    );
  }

  void toggleMonospace() {
    state = state.copyWith(
      settings: state.settings.copyWith(
        useMonospace: !state.settings.useMonospace,
      ),
    );
  }
}

final textViewerControllerProvider = NotifierProvider.autoDispose
    .family<TextViewerController, TextViewerState, String>(
  TextViewerController.new,
);

// Spreadsheet Viewer State
class SpreadsheetViewerState {
  const SpreadsheetViewerState({
    this.selectedSheetIndex = 0,
    this.searchQuery = '',
  });

  final int selectedSheetIndex;
  final String searchQuery;

  SpreadsheetViewerState copyWith({
    int? selectedSheetIndex,
    String? searchQuery,
  }) {
    return SpreadsheetViewerState(
      selectedSheetIndex: selectedSheetIndex ?? this.selectedSheetIndex,
      searchQuery: searchQuery ?? this.searchQuery,
    );
  }
}

class SpreadsheetViewerController
    extends AutoDisposeFamilyNotifier<SpreadsheetViewerState, String> {
  @override
  SpreadsheetViewerState build(String arg) => const SpreadsheetViewerState();

  void selectSheet(int index) {
    state = state.copyWith(selectedSheetIndex: index);
  }

  void setSearchQuery(String query) {
    state = state.copyWith(searchQuery: query);
  }
}

final spreadsheetViewerControllerProvider = NotifierProvider.autoDispose
    .family<SpreadsheetViewerController, SpreadsheetViewerState, String>(
  SpreadsheetViewerController.new,
);

// PPTX Viewer State
class PptxSlideIndexController extends AutoDisposeFamilyNotifier<int, String> {
  @override
  int build(String arg) => 0;

  void setIndex(int index) {
    state = index;
  }
}

final pptxSlideIndexProvider =
    NotifierProvider.autoDispose.family<PptxSlideIndexController, int, String>(
  PptxSlideIndexController.new,
);

// DOCX Viewer State
class DocxViewerState {
  const DocxViewerState({
    this.pageMode = DocxPageMode.continuous,
    this.showSearch = false,
  });

  final DocxPageMode pageMode;
  final bool showSearch;

  DocxViewerState copyWith({
    DocxPageMode? pageMode,
    bool? showSearch,
  }) {
    return DocxViewerState(
      pageMode: pageMode ?? this.pageMode,
      showSearch: showSearch ?? this.showSearch,
    );
  }
}

class DocxViewerController
    extends AutoDisposeFamilyNotifier<DocxViewerState, String> {
  @override
  DocxViewerState build(String arg) => const DocxViewerState();

  void setPageMode(DocxPageMode mode) {
    state = state.copyWith(pageMode: mode);
  }

  void toggleSearch() {
    state = state.copyWith(showSearch: !state.showSearch);
  }
}

final docxViewerControllerProvider = NotifierProvider.autoDispose
    .family<DocxViewerController, DocxViewerState, String>(
  DocxViewerController.new,
);

// Image Viewer Rotation State
class ImageQuarterTurnsController
    extends AutoDisposeFamilyNotifier<int, String> {
  @override
  int build(String arg) => 0;

  void rotateLeft() {
    state = (state - 1) % 4;
  }

  void rotateRight() {
    state = (state + 1) % 4;
  }
}

final imageQuarterTurnsProvider = NotifierProvider.autoDispose
    .family<ImageQuarterTurnsController, int, String>(
  ImageQuarterTurnsController.new,
);

// PDF Viewer Page & Search State
class PdfPageState {
  const PdfPageState({
    this.currentPage = 1,
    this.totalPages = 0,
    this.showSearch = false,
    this.searchQuery = '',
    this.caseSensitive = false,
    this.matchCount = 0,
    this.currentMatchIndex = -1,
    this.isSearching = false,
  });

  final int currentPage;
  final int totalPages;
  final bool showSearch;
  final String searchQuery;
  final bool caseSensitive;
  final int matchCount;
  final int currentMatchIndex;
  final bool isSearching;

  PdfPageState copyWith({
    int? currentPage,
    int? totalPages,
    bool? showSearch,
    String? searchQuery,
    bool? caseSensitive,
    int? matchCount,
    int? currentMatchIndex,
    bool? isSearching,
  }) {
    return PdfPageState(
      currentPage: currentPage ?? this.currentPage,
      totalPages: totalPages ?? this.totalPages,
      showSearch: showSearch ?? this.showSearch,
      searchQuery: searchQuery ?? this.searchQuery,
      caseSensitive: caseSensitive ?? this.caseSensitive,
      matchCount: matchCount ?? this.matchCount,
      currentMatchIndex: currentMatchIndex ?? this.currentMatchIndex,
      isSearching: isSearching ?? this.isSearching,
    );
  }
}

class PdfPageController extends AutoDisposeFamilyNotifier<PdfPageState, String> {
  @override
  PdfPageState build(String arg) => const PdfPageState();

  void setCurrentPage(int pageNumber) {
    state = state.copyWith(currentPage: pageNumber);
  }

  void setTotalPages(int totalPages) {
    state = state.copyWith(totalPages: totalPages);
  }

  void toggleSearch() {
    final nextShow = !state.showSearch;
    if (!nextShow) {
      state = state.copyWith(
        showSearch: false,
        searchQuery: '',
        matchCount: 0,
        currentMatchIndex: -1,
        isSearching: false,
      );
    } else {
      state = state.copyWith(showSearch: true);
    }
  }

  void setSearchQuery(String query) {
    state = state.copyWith(
      searchQuery: query,
      matchCount: query.trim().isEmpty ? 0 : state.matchCount,
      currentMatchIndex: query.trim().isEmpty ? -1 : state.currentMatchIndex,
      isSearching: query.trim().isNotEmpty && state.isSearching,
    );
  }

  void toggleCaseSensitive() {
    state = state.copyWith(caseSensitive: !state.caseSensitive);
  }

  void setSearchStatus({
    required int matchCount,
    required int currentMatchIndex,
    required bool isSearching,
  }) {
    state = state.copyWith(
      matchCount: matchCount,
      currentMatchIndex: currentMatchIndex,
      isSearching: isSearching,
    );
  }
}

final pdfPageStateProvider =
    NotifierProvider.autoDispose.family<PdfPageController, PdfPageState, String>(
  PdfPageController.new,
);

// Legacy Format Opener State
class LegacyOpenerController extends AutoDisposeFamilyNotifier<AsyncValue<void>,
    ({String filePath, DocumentFormat format})> {
  @override
  AsyncValue<void> build(({String filePath, DocumentFormat format}) arg) {
    return const AsyncData<void>(null);
  }

  Future<void> openExternally() async {
    var disposed = false;
    ref.onDispose(() => disposed = true);

    state = const AsyncLoading<void>();
    try {
      await ref.read(externalOpenerServiceProvider).openWithSystemApp(
            arg.filePath,
            format: arg.format,
          );
      if (!disposed) {
        state = const AsyncData<void>(null);
      }
    } catch (e, st) {
      if (!disposed) {
        state = AsyncError<void>(e, st);
      }
    }
  }
}

final legacyOpenerProvider = NotifierProvider.autoDispose.family<
    LegacyOpenerController,
    AsyncValue<void>,
    ({String filePath, DocumentFormat format})>(
  LegacyOpenerController.new,
);
