import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:doc_viewer_app/core/constants/app_strings.dart';
import 'package:doc_viewer_app/core/constants/supported_formats.dart';
import 'package:doc_viewer_app/features/home/domain/document_item.dart';
import 'package:doc_viewer_app/features/viewer/presentation/screens/document_viewer_screen.dart';
import 'package:docx_file_viewer/docx_file_viewer.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:pdfrx/pdfrx.dart';

class _NoopCancellationToken implements PdfPageRenderCancellationToken {
  bool _canceled = false;

  @override
  void cancel() => _canceled = true;

  @override
  bool get isCanceled => _canceled;
}

class _FakePdfPage extends PdfPage {
  _FakePdfPage({
    required this.document,
    required this.pageNumber,
    required String text,
  }) : _text = text;

  @override
  final PdfDocument document;

  @override
  final int pageNumber;

  final String _text;

  @override
  double get width => 400;

  @override
  double get height => 600;

  @override
  PdfPageRotation get rotation => PdfPageRotation.none;

  @override
  bool get isLoaded => true;

  @override
  PdfPageRenderCancellationToken createCancellationToken() =>
      _NoopCancellationToken();

  @override
  Future<PdfImage?> render({
    int x = 0,
    int y = 0,
    int? width,
    int? height,
    double? fullWidth,
    double? fullHeight,
    int? backgroundColor,
    PdfPageRotation? rotationOverride,
    PdfAnnotationRenderingMode annotationRenderingMode =
        PdfAnnotationRenderingMode.annotationAndForms,
    int flags = PdfPageRenderFlags.none,
    PdfPageRenderCancellationToken? cancellationToken,
  }) async {
    return null;
  }

  @override
  Future<PdfPageRawText?> loadText() async {
    final rects = <PdfRect>[];
    for (var i = 0; i < _text.length; i++) {
      final left = 20.0 + (i % 30) * 10.0;
      final top = 560.0 - (i ~/ 30) * 18.0;
      rects.add(PdfRect(left, top, left + 9.0, top - 14.0));
    }
    return PdfPageRawText(_text, rects);
  }

  @override
  Future<List<PdfLink>> loadLinks({
    bool compact = false,
    bool enableAutoLinkDetection = true,
  }) async {
    return const <PdfLink>[];
  }
}

class _FakePdfDocument extends PdfDocument {
  _FakePdfDocument({
    required super.sourceName,
    required List<String> pageTexts,
  }) {
    _pages = List<PdfPage>.generate(
      pageTexts.length,
      (i) => _FakePdfPage(
        document: this,
        pageNumber: i + 1,
        text: pageTexts[i],
      ),
    );
  }

  final _events = StreamController<PdfDocumentEvent>.broadcast();
  late List<PdfPage> _pages;

  @override
  PdfPermissions? get permissions => null;

  @override
  bool get isEncrypted => false;

  @override
  Future<void> dispose() async {
    await _events.close();
  }

  @override
  Stream<PdfDocumentEvent> get events => _events.stream;

  @override
  Future<void> loadPagesProgressively<T>({
    PdfPageLoadingCallback<T>? onPageLoadProgress,
    T? data,
    Duration loadUnitDuration = const Duration(milliseconds: 250),
  }) async {}

  @override
  List<PdfPage> get pages => _pages;

  @override
  set pages(List<PdfPage> value) => _pages = value;

  @override
  Future<List<PdfOutlineNode>> loadOutline() async => const <PdfOutlineNode>[];

  @override
  bool isIdenticalDocumentHandle(Object? other) => identical(this, other);

  @override
  Future<bool> assemble() async => true;

  @override
  Future<Uint8List> encodePdf({
    bool incremental = false,
    bool removeSecurity = false,
  }) async {
    return Uint8List(0);
  }

  @override
  Future<T> useNativeDocumentHandle<T>(
    FutureOr<T> Function(int nativeDocumentHandle) task,
  ) {
    throw UnimplementedError();
  }

  @override
  Future<void> reloadPages({List<int>? pageNumbersToReload}) async {}
}

class _TestPdfrxEntryFunctions implements PdfrxEntryFunctions {
  @override
  Future<void> init() async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _pumpUntilFound(
  WidgetTester tester,
  Finder finder,
) async {
  for (var i = 0; i < 60 && finder.evaluate().isEmpty; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 40)),
    );
    await tester.pump(const Duration(milliseconds: 40));
  }
}

Uint8List _buildEncryptedXlsx(String password) {
  const sharedStrings = '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<sst xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" count="4" uniqueCount="4">
  <si><t>Department</t></si>
  <si><t>Budget</t></si>
  <si><t>Engineering</t></si>
  <si><t>450000</t></si>
</sst>''';
  const workbookXml = '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"
          xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">
  <sheets><sheet name="Summary" sheetId="1" r:id="rId1"/></sheets>
</workbook>''';
  const relsXml = '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
  <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/>
  <Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/sharedStrings" Target="sharedStrings.xml"/>
</Relationships>''';
  const rootRels = '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
  <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>
</Relationships>''';
  const sheet1Xml = '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">
  <sheetData>
    <row r="1"><c r="A1" t="s"><v>0</v></c><c r="B1" t="s"><v>1</v></c></row>
    <row r="2"><c r="A2" t="s"><v>2</v></c><c r="B2" t="s"><v>3</v></c></row>
  </sheetData>
</worksheet>''';
  const contentTypes = '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
  <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
  <Default Extension="xml" ContentType="application/xml"/>
</Types>''';

  final archive = Archive()
    ..addFile(ArchiveFile.string('[Content_Types].xml', contentTypes))
    ..addFile(ArchiveFile.string('_rels/.rels', rootRels))
    ..addFile(ArchiveFile.string('xl/workbook.xml', workbookXml))
    ..addFile(ArchiveFile.string('xl/_rels/workbook.xml.rels', relsXml))
    ..addFile(ArchiveFile.string('xl/sharedStrings.xml', sharedStrings))
    ..addFile(ArchiveFile.string('xl/worksheets/sheet1.xml', sheet1Xml));
  return Uint8List.fromList(ZipEncoder(password: password).encode(archive));
}

Uint8List _buildEncryptedPptx(String password) {
  const slide1Xml = '''
<p:sld xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main"
       xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main">
  <p:cSld><p:spTree><p:sp><p:txBody>
    <a:p><a:r><a:t>Confidential Roadmap</a:t></a:r></a:p>
    <a:p><a:r><a:t>Launch in Q4</a:t></a:r></a:p>
  </p:txBody></p:sp></p:spTree></p:cSld>
</p:sld>''';
  final archive = Archive()
    ..addFile(ArchiveFile.string('ppt/slides/slide1.xml', slide1Xml));
  return Uint8List.fromList(ZipEncoder(password: password).encode(archive));
}

Uint8List _buildEncryptedDocx(String password) {
  const documentXml = '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">
  <w:body><w:p><w:r><w:t>Private Employment Contract</w:t></w:r></w:p></w:body>
</w:document>''';
  const rootRels = '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
  <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/>
</Relationships>''';
  final archive = Archive()
    ..addFile(ArchiveFile.string('_rels/.rels', rootRels))
    ..addFile(ArchiveFile.string('word/document.xml', documentXml));
  return Uint8List.fromList(ZipEncoder(password: password).encode(archive));
}

void main() {
  late Directory tempDir;

  setUpAll(() {
    Pdfrx.cacheDirectoryPath = Directory.systemTemp.path;
    PdfrxEntryFunctions.instance = _TestPdfrxEntryFunctions();
  });

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('pdf_pw_widget_');
  });

  tearDown(() {
    if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
  });

  group('PDF Search & Universal Password Prompting', () {
    testWidgets('PdfDocumentView supports in-document text search, match navigation, and case sensitivity', (WidgetTester tester) async {
      final pdfPath = p.join(tempDir.path, 'annual_report.pdf');
      File(pdfPath).writeAsBytesSync(utf8.encode('%PDF-1.4\n'));

      final item = DocumentItem(
        path: pdfPath,
        name: 'annual_report.pdf',
        format: DocumentFormat.pdf,
        sizeBytes: 10,
        lastOpened: DateTime(2026, 11, 26),
      );

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: DocumentViewerScreen(
              document: item,
              pdfDocumentRefBuilder: (path, passwordProvider, generation) {
                return PdfDocumentRefByLoader(
                  (_) async => _FakePdfDocument(
                    sourceName: path,
                    pageTexts: const [
                      'Invoice summary invoice details',
                      'Second page invoice total',
                    ],
                  ),
                  key: PdfDocumentRefKey(path, <Object?>[generation]),
                );
              },
            ),
          ),
        ),
      );

      await _pumpUntilFound(tester, find.text(AppStrings.pageIndicator(1, 2)));
      expect(find.byTooltip(AppStrings.searchInDocumentTooltip), findsOneWidget);

      await tester.tap(find.byTooltip(AppStrings.searchInDocumentTooltip));
      await tester.pump();
      expect(find.byHintText(AppStrings.pdfSearchHint), findsOneWidget);

      await tester.enterText(
        find.byHintText(AppStrings.pdfSearchHint),
        'invoice',
      );
      await _pumpUntilFound(tester, find.text(AppStrings.searchMatchesCount(1, 3)));
      expect(find.text(AppStrings.searchMatchesCount(1, 3)), findsOneWidget);

      // Navigate to 2/3, 3/3, and back to 2/3
      await tester.tap(find.byTooltip(AppStrings.nextMatchTooltip));
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.searchMatchesCount(2, 3)), findsOneWidget);

      await tester.tap(find.byTooltip(AppStrings.nextMatchTooltip));
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.searchMatchesCount(3, 3)), findsOneWidget);

      await tester.tap(find.byTooltip(AppStrings.previousMatchTooltip));
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.searchMatchesCount(2, 3)), findsOneWidget);

      // Enable case sensitivity ('invoice' matches 2 lowercase occurrences, 'Invoice' matches 1)
      await tester.tap(find.byTooltip(AppStrings.matchCaseTooltip));
      await _pumpUntilFound(tester, find.text(AppStrings.searchMatchesCount(1, 2)));
      await tester.enterText(
        find.byHintText(AppStrings.pdfSearchHint),
        'Invoice',
      );
      await _pumpUntilFound(tester, find.text(AppStrings.searchMatchesCount(1, 1)));

      // Unfocus and close search
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.tap(find.byTooltip(AppStrings.hideSearchTooltip));
      await tester.pump();
      expect(find.byHintText(AppStrings.pdfSearchHint), findsNothing);
    });

    testWidgets('PdfDocumentView prompts for PDF password, shows retry error on wrong password, and unlocks with right password', (WidgetTester tester) async {
      final pdfPath = p.join(tempDir.path, 'locked.pdf');
      File(pdfPath).writeAsBytesSync(utf8.encode('%PDF-1.4\n'));

      final item = DocumentItem(
        path: pdfPath,
        name: 'locked.pdf',
        format: DocumentFormat.pdf,
        sizeBytes: 10,
        lastOpened: DateTime(2026, 11, 26),
      );

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: DocumentViewerScreen(
              document: item,
              pdfDocumentRefBuilder: (path, passwordProvider, generation) {
                return PdfDocumentRefByLoader(
                  (_) async {
                    while (true) {
                      final pw = await passwordProvider();
                      if (pw == null) {
                        throw const PdfPasswordException('Cancelled');
                      }
                      if (pw == 'pdf-secret') {
                        return _FakePdfDocument(
                          sourceName: path,
                          pageTexts: const ['Unlocked PDF content'],
                        );
                      }
                    }
                  },
                  key: PdfDocumentRefKey(path, <Object?>[generation]),
                );
              },
            ),
          ),
        ),
      );

      // Auto-prompts for PDF password
      await _pumpUntilFound(tester, find.text(AppStrings.passwordRequiredTitle));
      expect(
        find.text(AppStrings.enterPasswordPrompt('locked.pdf')),
        findsOneWidget,
      );

      // Cancel -> shows LockedDocumentView with Enter Password action
      await tester.tap(find.text(AppStrings.cancelAction));
      await _pumpUntilFound(tester, find.text(AppStrings.documentLockedTitle));
      expect(find.text(AppStrings.documentLockedTitle), findsOneWidget);
      expect(find.text(AppStrings.enterPasswordAction), findsOneWidget);

      // Tap Enter Password -> enter wrong password -> shows incorrect password error
      await tester.tap(find.text(AppStrings.enterPasswordAction));
      await _pumpUntilFound(tester, find.text(AppStrings.passwordRequiredTitle));
      await tester.enterText(find.byType(TextFormField), 'wrong-pw');
      await tester.tap(find.text(AppStrings.unlockDocumentAction));
      await _pumpUntilFound(
        tester,
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text(AppStrings.incorrectPasswordMessage),
        ),
      );

      expect(find.text(AppStrings.passwordRequiredTitle), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text(AppStrings.incorrectPasswordMessage),
        ),
        findsOneWidget,
      );

      // Enter right password -> unlocks PDF!
      await tester.enterText(find.byType(TextFormField), 'pdf-secret');
      await tester.tap(find.text(AppStrings.unlockDocumentAction));
      await _pumpUntilFound(tester, find.text(AppStrings.pageIndicator(1, 1)));
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.pageIndicator(1, 1)), findsOneWidget);
    });

    testWidgets('DocumentViewerScreen prompts password and unlocks protected XLSX spreadsheet', (WidgetTester tester) async {
      final xlsxPath = p.join(tempDir.path, 'finance.xlsx');
      final encryptedBytes = _buildEncryptedXlsx('xlsx-pass');
      File(xlsxPath).writeAsBytesSync(encryptedBytes);

      final item = DocumentItem(
        path: xlsxPath,
        name: 'finance.xlsx',
        format: DocumentFormat.xlsx,
        sizeBytes: encryptedBytes.length,
        lastOpened: DateTime(2026, 11, 26),
      );

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(home: DocumentViewerScreen(document: item)),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text(AppStrings.passwordRequiredTitle), findsOneWidget);
      expect(
        find.text(AppStrings.enterPasswordPrompt('finance.xlsx')),
        findsOneWidget,
      );

      // Enter wrong password first
      await tester.enterText(find.byType(TextFormField), 'bad');
      await tester.tap(find.text(AppStrings.unlockDocumentAction));
      await _pumpUntilFound(
        tester,
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text(AppStrings.incorrectPasswordMessage),
        ),
      );
      expect(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text(AppStrings.incorrectPasswordMessage),
        ),
        findsOneWidget,
      );

      // Enter right password -> unlocks and parses Excel sheet in memory
      await tester.enterText(find.byType(TextFormField), 'xlsx-pass');
      await tester.tap(find.text(AppStrings.unlockDocumentAction));
      await _pumpUntilFound(tester, find.text('Engineering'));
      expect(find.text('Department'), findsOneWidget);
      expect(find.text('450000'), findsOneWidget);
    });

    testWidgets('DocumentViewerScreen prompts password and unlocks protected PPTX presentation', (WidgetTester tester) async {
      final pptxPath = p.join(tempDir.path, 'secret_deck.pptx');
      final pptxBytes = _buildEncryptedPptx('pptx-pass');
      File(pptxPath).writeAsBytesSync(pptxBytes);

      final pptxItem = DocumentItem(
        path: pptxPath,
        name: 'secret_deck.pptx',
        format: DocumentFormat.pptx,
        sizeBytes: pptxBytes.length,
        lastOpened: DateTime(2026, 11, 26),
      );

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(home: DocumentViewerScreen(document: pptxItem)),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text(AppStrings.passwordRequiredTitle), findsOneWidget);
      await tester.enterText(find.byType(TextFormField), 'pptx-pass');
      await tester.tap(find.text(AppStrings.unlockDocumentAction));
      await _pumpUntilFound(tester, find.text('Confidential Roadmap'));
      expect(find.text('Launch in Q4'), findsOneWidget);
    });

    testWidgets('DocumentViewerScreen prompts password and unlocks protected DOCX document', (WidgetTester tester) async {
      final docxPath = p.join(tempDir.path, 'contract.docx');
      final docxBytes = _buildEncryptedDocx('docx-pass');
      File(docxPath).writeAsBytesSync(docxBytes);

      final docxItem = DocumentItem(
        path: docxPath,
        name: 'contract.docx',
        format: DocumentFormat.docx,
        sizeBytes: docxBytes.length,
        lastOpened: DateTime(2026, 11, 26),
      );

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(home: DocumentViewerScreen(document: docxItem)),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text(AppStrings.passwordRequiredTitle), findsOneWidget);
      await tester.enterText(find.byType(TextFormField), 'docx-pass');
      await tester.tap(find.text(AppStrings.unlockDocumentAction));
      await _pumpUntilFound(tester, find.byType(DocxView));
      expect(find.text(AppStrings.docxFlowModeLabel), findsOneWidget);
    });
  });
}

extension on CommonFinders {
  Finder byHintText(String hintText) => find.byWidgetPredicate(
        (widget) =>
            widget is TextField && widget.decoration?.hintText == hintText,
      );
}
