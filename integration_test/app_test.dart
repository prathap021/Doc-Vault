import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:doc_viewer_app/app.dart';
import 'package:doc_viewer_app/core/constants/app_strings.dart';
import 'package:doc_viewer_app/features/history/presentation/screens/history_screen.dart';
import 'package:doc_viewer_app/features/home/data/offline_document_cache_service.dart';
import 'package:doc_viewer_app/features/home/presentation/providers/home_providers.dart';
import 'package:doc_viewer_app/features/home/presentation/screens/home_screen.dart';
import 'package:doc_viewer_app/features/viewer/presentation/screens/document_viewer_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

Uint8List _create1x1Png() {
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

  return Uint8List.fromList([
    137, 80, 78, 71, 13, 10, 26, 10,
    ...chunk('IHDR', [0, 0, 0, 1, 0, 0, 0, 1, 8, 6, 0, 0, 0]),
    ...chunk('IDAT', zlib.encode([0, 255, 0, 0, 255])),
    ...chunk('IEND', const []),
  ]);
}

Uint8List _createSamplePptx() {
  final archive = Archive();
  const slide1Xml = '''
<p:sld xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main"
       xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main">
  <p:cSld><p:spTree><p:sp><p:txBody>
    <a:p><a:r><a:t>Integration Deck</a:t></a:r></a:p>
    <a:p><a:r><a:t>Automated end-to-end check</a:t></a:r></a:p>
  </p:txBody></p:sp></p:spTree></p:cSld>
</p:sld>''';
  const slide2Xml = '''
<p:sld xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main"
       xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main">
  <p:cSld><p:spTree><p:sp><p:txBody>
    <a:p><a:r><a:t>Summary Slide</a:t></a:r></a:p>
  </p:txBody></p:sp></p:spTree></p:cSld>
</p:sld>''';
  const notes1Xml = '''
<p:notes xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main"
         xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main">
  <p:cSld><p:spTree><p:sp><p:txBody>
    <a:p><a:r><a:t>Verify speaker notes display</a:t></a:r></a:p>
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

Future<void> _pumpUntilVisible(WidgetTester tester, Finder finder) async {
  for (var i = 0; i < 60 && finder.evaluate().isEmpty; i++) {
    await Future<void>.delayed(const Duration(milliseconds: 50));
    await tester.pump();
  }
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late Directory cacheBaseDir;
  late File txtFile;
  late File csvFile;
  late File pptxFile;
  late File pngFile;
  late File legacyDocFile;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('doc_vault_it_');
    cacheBaseDir = await Directory.systemTemp.createTemp('doc_vault_it_cache_');

    txtFile = File(p.join(tempDir.path, 'readme_notes.txt'));
    await txtFile.writeAsString('First line\nSecond searchable line\n');

    csvFile = File(p.join(tempDir.path, 'metrics.csv'));
    await csvFile.writeAsString('Metric,Value\nLatency,12ms\nFPS,120\n');

    pptxFile = File(p.join(tempDir.path, 'roadmap.pptx'));
    await pptxFile.writeAsBytes(_createSamplePptx());

    pngFile = File(p.join(tempDir.path, 'badge.png'));
    await pngFile.writeAsBytes(_create1x1Png());

    legacyDocFile = File(p.join(tempDir.path, 'archive_memo.doc'));
    await legacyDocFile.writeAsBytes([0xD0, 0xCF, 0x11, 0xE0]);
  });

  tearDownAll(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
    if (await cacheBaseDir.exists()) {
      await cacheBaseDir.delete(recursive: true);
    }
  });

  testWidgets('end-to-end GoRouter, dark mode, offline caching, history search, and viewing flow', (WidgetTester tester) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
    addTearDown(prefs.clear);

    var nextPath = txtFile.path;

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          offlineDocumentCacheServiceProvider.overrideWithValue(
            OfflineDocumentCacheService(
              baseDirectoryProvider: () async => cacheBaseDir,
            ),
          ),
          pickDocumentPathProvider.overrideWithValue(() async => nextPath),
        ],
        child: const DocVaultApp(),
      ),
    );
    await tester.pumpAndSettle();

    // 1. Handle first-install "Set Doc Vault as Default Viewer?" prompt.
    expect(find.text(AppStrings.setAsDefaultDialogTitle), findsOneWidget);
    await tester.tap(find.text(AppStrings.notNowAction));
    await tester.pumpAndSettle();

    // 2. Toggle Dark Mode on HomeScreen and verify theme propagates.
    expect(find.text(AppStrings.emptyStateTitle), findsOneWidget);
    await tester.tap(find.byTooltip(AppStrings.switchToDarkModeTooltip));
    await tester.pumpAndSettle();
    expect(
      Theme.of(tester.element(find.byType(HomeScreen))).brightness,
      Brightness.dark,
    );

    // 2. Browse and open a .txt file via GoRouter (caches copy offline).
    await tester.tap(find.text(AppStrings.browseDeviceFilesLabel));
    await _pumpUntilVisible(tester, find.text('First line'));

    expect(
      find.descendant(
        of: find.byType(DocumentViewerScreen),
        matching: find.text('readme_notes.txt'),
      ),
      findsOneWidget,
    );
    expect(
      Theme.of(tester.element(find.byType(DocumentViewerScreen))).brightness,
      Brightness.dark,
    );
    expect(find.text('Second searchable line'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'searchable');
    await tester.pump();
    expect(find.text('First line'), findsNothing);
    expect(find.text('Second searchable line'), findsOneWidget);

    await tester.tap(find.byTooltip(AppStrings.fileInfoTooltip));
    await tester.pumpAndSettle();
    expect(find.text(AppStrings.fileDetailsTitle), findsOneWidget);
    expect(find.text(AppStrings.infoLabelOfflineReady), findsOneWidget);

    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    // 3. Open .csv, .pptx, .png, and .doc files.
    nextPath = csvFile.path;
    await tester.tap(find.text(AppStrings.openFileLabel));
    await _pumpUntilVisible(tester, find.text('Latency'));
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    nextPath = pptxFile.path;
    await tester.tap(find.text(AppStrings.openFileLabel));
    await _pumpUntilVisible(tester, find.text('Integration Deck'));
    await tester.tap(find.widgetWithText(ChoiceChip, AppStrings.slideTabLabel(2)));
    await tester.pumpAndSettle();
    expect(find.text('Summary Slide'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    nextPath = pngFile.path;
    await tester.tap(find.text(AppStrings.openFileLabel));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip(AppStrings.rotateRightTooltip));
    await tester.pump();
    expect(tester.widget<RotatedBox>(find.byType(RotatedBox)).quarterTurns, 1);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    nextPath = legacyDocFile.path;
    await tester.tap(find.text(AppStrings.openFileLabel));
    await tester.pumpAndSettle();
    expect(find.text(AppStrings.legacyFormatTitle('DOC')), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    // 4. Open HistoryScreen via AppBar button, search, filter offline, and open offline copy after deleting original file!
    await tester.tap(find.byTooltip(AppStrings.historyTooltip));
    await tester.pumpAndSettle();
    expect(find.byType(HistoryScreen), findsOneWidget);

    Finder inHistory(Finder inner) => find.descendant(
          of: find.byType(HistoryScreen),
          matching: inner,
        );

    expect(inHistory(find.text(AppStrings.historySummary(5, 5))), findsOneWidget);

    await tester.enterText(inHistory(find.byType(SearchBar)), 'readme');
    await tester.pumpAndSettle();
    expect(inHistory(find.text('readme_notes.txt')), findsOneWidget);
    expect(inHistory(find.text('metrics.csv')), findsNothing);

    await txtFile.delete();
    await tester.tap(inHistory(find.text('readme_notes.txt')));
    await _pumpUntilVisible(tester, find.text('First line'));
    expect(find.byType(DocumentViewerScreen), findsOneWidget);

    await tester.tap(
      find.descendant(
        of: find.byType(DocumentViewerScreen),
        matching: find.byType(BackButton),
      ),
    );
    await tester.pumpAndSettle();

    // 5. Clear history and confirm empty state.
    await tester.tap(inHistory(find.byTooltip(AppStrings.clearHistoryTooltip)));
    await tester.pumpAndSettle();
    expect(inHistory(find.text(AppStrings.historyEmptyTitle)), findsOneWidget);
  });
}
