import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:doc_viewer_app/core/constants/app_strings.dart';
import 'package:doc_viewer_app/core/constants/supported_formats.dart';
import 'package:doc_viewer_app/core/errors/document_failure.dart';
import 'package:doc_viewer_app/core/theme/app_theme.dart';
import 'package:doc_viewer_app/features/home/domain/document_item.dart';
import 'package:doc_viewer_app/features/viewer/data/external_opener_service.dart';
import 'package:doc_viewer_app/features/viewer/presentation/providers/viewer_providers.dart';
import 'package:doc_viewer_app/features/viewer/presentation/screens/document_viewer_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

class _FailingOpenerService extends ExternalOpenerService {
  const _FailingOpenerService();

  @override
  Future<void> openWithSystemApp(
    String filePath, {
    DocumentFormat? format,
  }) async {
    throw const ExternalOpenFailure('No compatible app');
  }
}

Future<void> _pumpUntilFound(
  WidgetTester tester,
  Finder finder,
) async {
  for (var i = 0; i < 60 && finder.evaluate().isEmpty; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Uint8List _buildValid1x1Png() {
  final crcTable = List<int>.generate(256, (n) {
    var c = n;
    for (var k = 0; k < 8; k++) {
      c = (c & 1) != 0 ? (0xedb88320 ^ (c >>> 1)) : (c >>> 1);
    }
    return c;
  });

  int crc32(List<int> data) {
    var c = 0xffffffff;
    for (final b in data) {
      c = crcTable[(c ^ b) & 0xff] ^ (c >>> 8);
    }
    return c ^ 0xffffffff;
  }

  List<int> chunk(String type, List<int> data) {
    final typeBytes = ascii.encode(type);
    final length = ByteData(4)..setUint32(0, data.length);
    final crc = ByteData(4)..setUint32(0, crc32([...typeBytes, ...data]));
    return [
      ...length.buffer.asUint8List(),
      ...typeBytes,
      ...data,
      ...crc.buffer.asUint8List(),
    ];
  }

  final ihdr = [
    0, 0, 0, 1,
    0, 0, 0, 1,
    8,
    6,
    0, 0, 0,
  ];
  final idat = zlib.encode([0, 255, 0, 0, 255]);

  return Uint8List.fromList([
    137, 80, 78, 71, 13, 10, 26, 10,
    ...chunk('IHDR', ihdr),
    ...chunk('IDAT', idat),
    ...chunk('IEND', const []),
  ]);
}

Uint8List _buildTwoSlidePptx() {
  final archive = Archive();
  const slide1Xml = '''
<p:sld xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main"
       xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main">
  <p:cSld><p:spTree><p:sp><p:txBody>
    <a:p><a:r><a:t>Kickoff Deck</a:t></a:r></a:p>
    <a:p><a:r><a:t>Architecture overview</a:t></a:r></a:p>
  </p:txBody></p:sp></p:spTree></p:cSld>
</p:sld>''';
  const slide2Xml = '''
<p:sld xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main"
       xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main">
  <p:cSld><p:spTree><p:sp><p:txBody>
    <a:p><a:r><a:t>Milestones</a:t></a:r></a:p>
    <a:p><a:r><a:t>Ship v1.0</a:t></a:r></a:p>
  </p:txBody></p:sp></p:spTree></p:cSld>
</p:sld>''';
  const notes1Xml = '''
<p:notes xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main"
         xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main">
  <p:cSld><p:spTree><p:sp><p:txBody>
    <a:p><a:r><a:t>Introduce the team</a:t></a:r></a:p>
  </p:txBody></p:sp></p:spTree></p:cSld>
</p:notes>''';

  final s1 = utf8.encode(slide1Xml);
  final s2 = utf8.encode(slide2Xml);
  final n1 = utf8.encode(notes1Xml);
  archive.addFile(ArchiveFile('ppt/slides/slide1.xml', s1.length, s1));
  archive.addFile(ArchiveFile('ppt/slides/slide2.xml', s2.length, s2));
  archive.addFile(ArchiveFile('ppt/notesSlides/notesSlide1.xml', n1.length, n1));

  return Uint8List.fromList(ZipEncoder().encode(archive));
}

void main() {
  group('DocumentViewerScreen and viewer widgets', () {
    testWidgets('shows File Details sheet and renders TextDocumentView in dark mode', (WidgetTester tester) async {
      final tempDir = Directory.systemTemp.createTempSync('viewer_txt_');
      addTearDown(() => tempDir.deleteSync(recursive: true));

      final txtFile = File(p.join(tempDir.path, 'app.log'));
      txtFile.writeAsStringSync('INFO boot complete\nERROR connection lost\n');

      final item = DocumentItem(
        path: txtFile.path,
        name: 'app.log',
        format: DocumentFormat.txt,
        sizeBytes: txtFile.lengthSync(),
        lastOpened: DateTime(2026, 11, 26),
      );

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.light(),
            darkTheme: AppTheme.dark(),
            themeMode: ThemeMode.dark,
            home: DocumentViewerScreen(document: item),
          ),
        ),
      );

      await _pumpUntilFound(tester, find.text('INFO boot complete'));
      expect(
        Theme.of(tester.element(find.byType(DocumentViewerScreen))).brightness,
        Brightness.dark,
      );
      expect(find.text('INFO boot complete'), findsOneWidget);
      expect(find.text('ERROR connection lost'), findsOneWidget);
      expect(find.text('1'), findsOneWidget);
      expect(find.text('2'), findsOneWidget);

      // Filter lines
      await tester.enterText(find.byType(TextField), 'error');
      await tester.pump();
      expect(find.text('ERROR connection lost'), findsOneWidget);
      expect(find.text('INFO boot complete'), findsNothing);

      // Toggle line numbers off and monospace off
      await tester.tap(find.byTooltip(AppStrings.toggleLineNumbersTooltip));
      await tester.tap(find.byTooltip(AppStrings.toggleMonospaceTooltip));
      await tester.pump();
      expect(find.text('2'), findsNothing);
      expect(find.byIcon(Icons.text_fields_rounded), findsOneWidget);

      // Open File info bottom sheet
      await tester.tap(find.byTooltip(AppStrings.fileInfoTooltip));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text(AppStrings.fileDetailsTitle), findsOneWidget);
      expect(find.text(txtFile.path), findsOneWidget);
    });

    testWidgets('renders SpreadsheetDocumentView for CSV and filters rows', (WidgetTester tester) async {
      final tempDir = Directory.systemTemp.createTempSync('viewer_csv_');
      addTearDown(() => tempDir.deleteSync(recursive: true));

      final csvFile = File(p.join(tempDir.path, 'team.csv'));
      csvFile.writeAsStringSync('Name,Role\nAlice,Engineer\nBob,Designer\n');

      final item = DocumentItem(
        path: csvFile.path,
        name: 'team.csv',
        format: DocumentFormat.csv,
        sizeBytes: csvFile.lengthSync(),
        lastOpened: DateTime(2026, 11, 26),
      );

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(home: DocumentViewerScreen(document: item)),
        ),
      );

      await _pumpUntilFound(tester, find.text('Alice'));
      expect(find.text('Engineer'), findsOneWidget);
      expect(find.text('Bob'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'designer');
      await tester.pump();
      expect(find.text('Bob'), findsOneWidget);
      expect(find.text('Alice'), findsNothing);

      await tester.enterText(find.byType(TextField), 'no-match-xyz');
      await tester.pump();
      expect(find.text(AppStrings.noRowsToDisplay), findsOneWidget);
    });

    testWidgets('renders PptxDocumentView slides, speaker notes, and navigation chips', (WidgetTester tester) async {
      final tempDir = Directory.systemTemp.createTempSync('viewer_pptx_');
      addTearDown(() => tempDir.deleteSync(recursive: true));

      final pptxFile = File(p.join(tempDir.path, 'deck.pptx'));
      pptxFile.writeAsBytesSync(_buildTwoSlidePptx());

      final item = DocumentItem(
        path: pptxFile.path,
        name: 'deck.pptx',
        format: DocumentFormat.pptx,
        sizeBytes: pptxFile.lengthSync(),
        lastOpened: DateTime(2026, 11, 26),
      );

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(home: DocumentViewerScreen(document: item)),
        ),
      );

      await _pumpUntilFound(tester, find.text('Kickoff Deck'));
      expect(find.text('Architecture overview'), findsOneWidget);
      expect(find.text(AppStrings.speakerNotesLabel), findsOneWidget);
      expect(find.text('Introduce the team'), findsOneWidget);

      await tester.tap(find.widgetWithText(ChoiceChip, AppStrings.slideTabLabel(2)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('Milestones'), findsOneWidget);
      expect(find.text('Ship v1.0'), findsOneWidget);
    });

    testWidgets('renders ImageDocumentView with rotation and reset zoom controls', (WidgetTester tester) async {
      final tempDir = Directory.systemTemp.createTempSync('viewer_img_');
      addTearDown(() => tempDir.deleteSync(recursive: true));

      final pngFile = File(p.join(tempDir.path, 'pixel.png'));
      pngFile.writeAsBytesSync(_buildValid1x1Png());

      final item = DocumentItem(
        path: pngFile.path,
        name: 'pixel.png',
        format: DocumentFormat.png,
        sizeBytes: pngFile.lengthSync(),
        lastOpened: DateTime(2026, 11, 26),
      );

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(home: DocumentViewerScreen(document: item)),
        ),
      );
      await tester.pump();

      expect(tester.widget<RotatedBox>(find.byType(RotatedBox)).quarterTurns, 0);

      await tester.tap(find.byTooltip(AppStrings.rotateRightTooltip));
      await tester.pump();
      expect(tester.widget<RotatedBox>(find.byType(RotatedBox)).quarterTurns, 1);

      await tester.tap(find.byTooltip(AppStrings.rotateLeftTooltip));
      await tester.pump();
      expect(tester.widget<RotatedBox>(find.byType(RotatedBox)).quarterTurns, 0);

      final viewer = tester.widget<InteractiveViewer>(find.byType(InteractiveViewer));
      viewer.transformationController!.value = Matrix4.diagonal3Values(2, 2, 1);
      await tester.tap(find.text(AppStrings.resetZoomLabel));
      await tester.pump();
      expect(viewer.transformationController!.value, Matrix4.identity());
    });

    testWidgets('renders LegacyFormatView controls and handles opener errors', (WidgetTester tester) async {
      final legacyItem = DocumentItem(
        path: '/nonexistent/legacy_file.doc',
        name: 'legacy_file.doc',
        format: DocumentFormat.doc,
        sizeBytes: 2048,
        lastOpened: DateTime(2026, 11, 26),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            externalOpenerServiceProvider
                .overrideWithValue(const _FailingOpenerService()),
          ],
          child: MaterialApp(home: DocumentViewerScreen(document: legacyItem)),
        ),
      );

      expect(find.text(AppStrings.legacyFormatTitle('DOC')), findsOneWidget);
      expect(find.text(AppStrings.openInSystemAppLabel), findsOneWidget);

      await tester.tap(find.text(AppStrings.openInSystemAppLabel));
      await tester.pump();
      expect(find.textContaining('DocumentFailure'), findsOneWidget);
    });

    testWidgets('renders DocxDocumentView Flow/Print and search controls', (WidgetTester tester) async {
      final docxItem = DocumentItem(
        path: '/nonexistent/document.docx',
        name: 'document.docx',
        format: DocumentFormat.docx,
        sizeBytes: 1024,
        lastOpened: DateTime(2026, 11, 26),
      );

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(home: DocumentViewerScreen(document: docxItem)),
        ),
      );
      expect(find.text(AppStrings.docxFlowModeLabel), findsOneWidget);
      expect(find.text(AppStrings.docxPrintModeLabel), findsOneWidget);
      await tester.tap(find.text(AppStrings.docxPrintModeLabel));
      await tester.tap(find.byTooltip(AppStrings.searchInDocumentTooltip));
      await tester.pump();
      expect(find.byTooltip(AppStrings.hideSearchTooltip), findsOneWidget);
    });
  });
}
