import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:doc_viewer_app/core/constants/supported_formats.dart';
import 'package:doc_viewer_app/core/errors/document_failure.dart';
import 'package:doc_viewer_app/core/services/document_protection_service.dart';
import 'package:doc_viewer_app/features/viewer/data/external_opener_service.dart';
import 'package:doc_viewer_app/features/viewer/presentation/providers/viewer_providers.dart';
import 'package:docx_file_viewer/docx_file_viewer.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

class _FakeExternalOpenerService extends ExternalOpenerService {
  const _FakeExternalOpenerService({this.shouldThrow = false});

  final bool shouldThrow;

  @override
  Future<void> openWithSystemApp(
    String filePath, {
    DocumentFormat? format,
  }) async {
    if (shouldThrow) {
      throw const ExternalOpenFailure('Open failed');
    }
  }
}

void main() {
  group('viewer_providers', () {
    test('textViewerControllerProvider updates search, line numbers, and monospace', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      const path = '/tmp/a.txt';
      final sub = container.listen(textViewerControllerProvider(path), (_, __) {});
      addTearDown(sub.close);

      final notifier = container.read(textViewerControllerProvider(path).notifier);
      notifier.setSearchQuery('err');
      notifier.toggleLineNumbers();
      notifier.toggleMonospace();

      final state = container.read(textViewerControllerProvider(path));
      expect(state.searchQuery, 'err');
      expect(state.settings.showLineNumbers, isFalse);
      expect(state.settings.useMonospace, isFalse);
    });

    test('spreadsheet, pptx, docx, image, and pdf controllers update state', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      const path = '/tmp/doc';
      final sSub = container.listen(spreadsheetViewerControllerProvider(path), (_, __) {});
      final pSub = container.listen(pptxSlideIndexProvider(path), (_, __) {});
      final dSub = container.listen(docxViewerControllerProvider(path), (_, __) {});
      final iSub = container.listen(imageQuarterTurnsProvider(path), (_, __) {});
      final pdfSub = container.listen(pdfPageStateProvider(path), (_, __) {});
      addTearDown(() {
        sSub.close();
        pSub.close();
        dSub.close();
        iSub.close();
        pdfSub.close();
      });

      container.read(spreadsheetViewerControllerProvider(path).notifier)
        ..selectSheet(2)
        ..setSearchQuery('total');
      expect(container.read(spreadsheetViewerControllerProvider(path)).selectedSheetIndex, 2);
      expect(container.read(spreadsheetViewerControllerProvider(path)).searchQuery, 'total');

      container.read(pptxSlideIndexProvider(path).notifier).setIndex(3);
      expect(container.read(pptxSlideIndexProvider(path)), 3);

      container.read(docxViewerControllerProvider(path).notifier)
        ..setPageMode(DocxPageMode.paged)
        ..toggleSearch();
      expect(container.read(docxViewerControllerProvider(path)).pageMode, DocxPageMode.paged);
      expect(container.read(docxViewerControllerProvider(path)).showSearch, isTrue);

      container.read(imageQuarterTurnsProvider(path).notifier).rotateRight();
      expect(container.read(imageQuarterTurnsProvider(path)), 1);
      container.read(imageQuarterTurnsProvider(path).notifier).rotateLeft();
      expect(container.read(imageQuarterTurnsProvider(path)), 0);

      container.read(pdfPageStateProvider(path).notifier)
        ..setTotalPages(10)
        ..setCurrentPage(4)
        ..toggleSearch()
        ..setSearchQuery('invoice')
        ..toggleCaseSensitive()
        ..setSearchStatus(
          matchCount: 5,
          currentMatchIndex: 1,
          isSearching: false,
        );
      final pdfState = container.read(pdfPageStateProvider(path));
      expect(pdfState.totalPages, 10);
      expect(pdfState.currentPage, 4);
      expect(pdfState.showSearch, isTrue);
      expect(pdfState.searchQuery, 'invoice');
      expect(pdfState.caseSensitive, isTrue);
      expect(pdfState.matchCount, 5);
      expect(pdfState.currentMatchIndex, 1);

      container.read(pdfPageStateProvider(path).notifier).toggleSearch();
      expect(container.read(pdfPageStateProvider(path)).showSearch, isFalse);
      expect(container.read(pdfPageStateProvider(path)).matchCount, 0);
    });

    test('documentAccessProvider tracks locked -> wrong password -> unlocked', () async {
      final tempDir = Directory.systemTemp.createTempSync('doc_access_prov_');
      addTearDown(() => tempDir.deleteSync(recursive: true));

      final archive = Archive()
        ..addFile(ArchiveFile.string('ppt/slides/slide1.xml', '<slide/>'));
      final zipBytes = Uint8List.fromList(
        ZipEncoder(password: 'open123').encode(archive),
      );
      final filePath = p.join(tempDir.path, 'locked.pptx');
      File(filePath).writeAsBytesSync(zipBytes);

      final container = ProviderContainer();
      addTearDown(container.dispose);

      final arg = (filePath: filePath, format: DocumentFormat.pptx);
      final sub = container.listen(documentAccessProvider(arg), (_, __) {});
      addTearDown(sub.close);

      expect(container.read(documentAccessProvider(arg)).status, DocumentAccessStatus.locked);

      final wrongRes = await container
          .read(documentAccessProvider(arg).notifier)
          .unlockWithPassword('bad');
      expect(wrongRes, isA<DocumentUnlockWrongPassword>());
      expect(container.read(documentAccessProvider(arg)).status, DocumentAccessStatus.locked);
      expect(container.read(documentAccessProvider(arg)).hasIncorrectAttempt, isTrue);

      final rightRes = await container
          .read(documentAccessProvider(arg).notifier)
          .unlockWithPassword('open123');
      expect(rightRes, isA<DocumentUnlockSuccess>());
      expect(container.read(documentAccessProvider(arg)).status, DocumentAccessStatus.unlocked);
      expect(container.read(documentAccessProvider(arg)).decryptedBytes, isNotNull);
    });

    test('legacyOpenerProvider tracks success and error AsyncValue states', () async {
      const arg = (filePath: '/tmp/legacy.doc', format: DocumentFormat.doc);

      final successContainer = ProviderContainer(
        overrides: [
          externalOpenerServiceProvider
              .overrideWithValue(const _FakeExternalOpenerService()),
        ],
      );
      addTearDown(successContainer.dispose);
      final sSub = successContainer.listen(legacyOpenerProvider(arg), (_, __) {});
      addTearDown(sSub.close);

      await successContainer
          .read(legacyOpenerProvider(arg).notifier)
          .openExternally();
      expect(successContainer.read(legacyOpenerProvider(arg)).hasError, isFalse);

      final failContainer = ProviderContainer(
        overrides: [
          externalOpenerServiceProvider.overrideWithValue(
            const _FakeExternalOpenerService(shouldThrow: true),
          ),
        ],
      );
      addTearDown(failContainer.dispose);
      final fSub = failContainer.listen(legacyOpenerProvider(arg), (_, __) {});
      addTearDown(fSub.close);

      await failContainer
          .read(legacyOpenerProvider(arg).notifier)
          .openExternally();
      expect(failContainer.read(legacyOpenerProvider(arg)).hasError, isTrue);
    });
  });
}
