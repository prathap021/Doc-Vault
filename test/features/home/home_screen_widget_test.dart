import 'dart:io';

import 'package:doc_viewer_app/app.dart';
import 'package:doc_viewer_app/core/constants/app_strings.dart';
import 'package:doc_viewer_app/core/constants/supported_formats.dart';
import 'package:doc_viewer_app/core/services/default_document_handler_service.dart';
import 'package:doc_viewer_app/core/theme/theme_provider.dart';
import 'package:doc_viewer_app/features/history/presentation/screens/history_screen.dart';
import 'package:doc_viewer_app/features/home/data/offline_document_cache_service.dart';
import 'package:doc_viewer_app/features/home/data/recent_files_repository.dart';
import 'package:doc_viewer_app/features/home/domain/document_item.dart';
import 'package:doc_viewer_app/features/home/presentation/providers/default_viewer_provider.dart';
import 'package:doc_viewer_app/features/home/presentation/providers/home_providers.dart';
import 'package:doc_viewer_app/features/home/presentation/screens/home_screen.dart';
import 'package:doc_viewer_app/features/settings/presentation/screens/default_apps_screen.dart';
import 'package:doc_viewer_app/features/viewer/presentation/screens/document_viewer_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

class _StubDefaultDocumentHandlerService extends DefaultDocumentHandlerService {
  _StubDefaultDocumentHandlerService();

  void Function(String path)? _listener;
  final List<List<String>> setCalls = [];
  final Map<String, DefaultAppInfo> statuses = {
    for (final mime in DefaultAppsNotifier.allMimeTypes)
      mime: const DefaultAppInfo(DefaultAppStatus.notSet),
  };

  @override
  void listenForIncomingDocuments(void Function(String path) onDocumentPath) {
    _listener = onDocumentPath;
  }

  @override
  void clearListener() {
    _listener = null;
  }

  void simulateIncomingDocument(String path) {
    _listener?.call(path);
  }

  @override
  Future<String?> getInitialDocumentPath() async => null;

  @override
  Future<Map<String, DefaultAppInfo>> queryDefaultApps(
    List<String> mimeTypes,
  ) async =>
      {for (final m in mimeTypes) m: statuses[m]!};

  @override
  Future<SetDefaultOutcome> setAsDefault(List<String> mimeTypes) async {
    setCalls.add(mimeTypes);
    return SetDefaultOutcome.chooserShown;
  }
}

void _useTallViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(800, 1800);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

Future<void> _simulateResume(WidgetTester tester) async {
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  await tester.pumpAndSettle();
}

void main() {
  group('HomeScreen widget tests', () {
    testWidgets('first-run prompt leads to default-app setup, status refreshes on resume, and incoming OS files open', (WidgetTester tester) async {
      _useTallViewport(tester);
      final tempDir = Directory.systemTemp.createTempSync('home_default_');
      final cacheBaseDir =
          Directory.systemTemp.createTempSync('home_default_cache_');
      addTearDown(() {
        if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
        if (cacheBaseDir.existsSync()) cacheBaseDir.deleteSync(recursive: true);
      });

      final incomingFile = File(p.join(tempDir.path, 'external_open.txt'));
      incomingFile.writeAsStringSync('Opened from system Files app');

      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final handlerStub = _StubDefaultDocumentHandlerService();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            offlineDocumentCacheServiceProvider.overrideWithValue(
              OfflineDocumentCacheService(
                baseDirectoryProvider: () async => cacheBaseDir,
              ),
            ),
            defaultDocumentHandlerServiceProvider.overrideWithValue(handlerStub),
          ],
          child: const DocVaultApp(),
        ),
      );
      await tester.pumpAndSettle();

      // Prompt shows automatically on fresh install and leads to setup.
      expect(find.text(AppStrings.setAsDefaultDialogTitle), findsOneWidget);
      await tester.tap(find.text(AppStrings.setAsDefaultAction));
      await tester.pumpAndSettle();

      expect(find.byType(DefaultAppsScreen), findsOneWidget);
      expect(prefs.getBool(DefaultViewerPromptNotifier.handledKey), isTrue);
      expect(find.text(AppStrings.defaultProgressLabel(0, 5)), findsOneWidget);
      expect(find.text(AppStrings.defaultStatusNotSet), findsNWidgets(5));

      // "Set" on PDF asks the OS (Android shows its Open-with sheet).
      await tester.tap(find.text(AppStrings.setDefaultAction).first);
      await tester.pumpAndSettle();
      expect(handlerStub.setCalls.single, ['application/pdf']);
      expect(find.text(AppStrings.defaultChooserShown), findsOneWidget);

      // User picks Doc Vault + Always; status is re-read when the app resumes.
      handlerStub.statuses['application/pdf'] =
          const DefaultAppInfo(DefaultAppStatus.thisApp);
      await _simulateResume(tester);
      expect(find.text(AppStrings.defaultProgressLabel(1, 5)), findsOneWidget);
      expect(find.text(AppStrings.defaultStatusThisApp), findsOneWidget);

      // Back on the dashboard, the banner invites finishing setup.
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.byType(HomeScreen), findsOneWidget);
      expect(find.text(AppStrings.defaultBannerTitle), findsOneWidget);
      await tester.tap(find.text(AppStrings.dismissAction));
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.defaultBannerTitle), findsNothing);

      // Simulate external OS file-open intent
      handlerStub.simulateIncomingDocument(incomingFile.path);
      for (var i = 0; i < 60 && find.text('Opened from system Files app').evaluate().isEmpty; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump(const Duration(milliseconds: 50));
      }

      expect(find.byType(DocumentViewerScreen), findsOneWidget);
      expect(find.text('Opened from system Files app'), findsOneWidget);
    });

    testWidgets('picks a file, caches offline, navigates via GoRouter, opens offline after source deletion, and toggles dark mode', (WidgetTester tester) async {
      _useTallViewport(tester);
      final tempDir = Directory.systemTemp.createTempSync('home_widget_pick_');
      final cacheBaseDir =
          Directory.systemTemp.createTempSync('home_widget_cache_');
      addTearDown(() {
        if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
        if (cacheBaseDir.existsSync()) cacheBaseDir.deleteSync(recursive: true);
      });

      final txtFile = File(p.join(tempDir.path, 'meeting_notes.txt'));
      txtFile.writeAsStringSync('Agenda item 1\nAgenda item 2\n');

      SharedPreferences.setMockInitialValues({
        DefaultViewerPromptNotifier.handledKey: true,
      });
      final prefs = await SharedPreferences.getInstance();

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          offlineDocumentCacheServiceProvider.overrideWithValue(
            OfflineDocumentCacheService(
              baseDirectoryProvider: () async => cacheBaseDir,
            ),
          ),
          pickDocumentPathProvider.overrideWithValue(() async => txtFile.path),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const DocVaultApp(),
        ),
      );

      expect(find.text(AppStrings.emptyStateTitle), findsOneWidget);
      expect(container.read(themeModeProvider), ThemeMode.system);

      // Toggle dark mode from HomeScreen AppBar
      await tester.tap(find.byTooltip(AppStrings.switchToDarkModeTooltip));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(container.read(themeModeProvider), ThemeMode.dark);
      expect(
        Theme.of(tester.element(find.byType(HomeScreen))).brightness,
        Brightness.dark,
      );
      expect(find.byTooltip(AppStrings.switchToLightModeTooltip), findsOneWidget);

      await tester.tap(find.text(AppStrings.browseDeviceFilesLabel));
      for (var i = 0; i < 60 && find.text('Agenda item 1').evaluate().isEmpty; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump(const Duration(milliseconds: 50));
      }

      expect(
        find.descendant(
          of: find.byType(DocumentViewerScreen),
          matching: find.text('meeting_notes'),
        ),
        findsOneWidget,
      );
      expect(find.text('Agenda item 1'), findsOneWidget);

      await tester.tap(find.byType(BackButton));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      // Dashboard shows the type, not the extension.
      expect(find.text('meeting_notes'), findsOneWidget);
      expect(find.textContaining('.txt'), findsNothing);
      expect(find.byTooltip(AppStrings.offlineAvailableTooltip), findsOneWidget);

      // Delete original file; tapping tile still opens DocumentViewerScreen offline!
      txtFile.deleteSync();
      await tester.tap(find.text('meeting_notes'));
      for (var i = 0; i < 60 && find.byType(DocumentViewerScreen).evaluate().isEmpty; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(find.byType(DocumentViewerScreen), findsOneWidget);

      await tester.tap(find.byType(BackButton));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      // Navigate to HistoryScreen via the navigation bar
      await tester.tap(find.text(AppStrings.navHistory));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.byType(HistoryScreen), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(HistoryScreen),
          matching: find.text('meeting_notes'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('filters by search and category, pins, removes missing file, and clears all', (WidgetTester tester) async {
      _useTallViewport(tester);
      final tempDir = Directory.systemTemp.createTempSync('home_widget_list_');
      addTearDown(() => tempDir.deleteSync(recursive: true));

      final txtFile = File(p.join(tempDir.path, 'alpha_notes.txt'));
      txtFile.writeAsStringSync('Hello world');
      final csvFile = File(p.join(tempDir.path, 'beta_sales.csv'));
      csvFile.writeAsStringSync('col1,col2\n1,2\n');
      final missingPath = p.join(tempDir.path, 'deleted_report.pdf');

      SharedPreferences.setMockInitialValues({
        DefaultViewerPromptNotifier.handledKey: true,
      });
      final prefs = await SharedPreferences.getInstance();
      final repo = RecentFilesRepository(prefs);
      await repo.upsert(
        DocumentItem(
          path: txtFile.path,
          name: 'alpha_notes.txt',
          format: DocumentFormat.txt,
          sizeBytes: 11,
          lastOpened: DateTime(2026, 1, 1),
        ),
      );
      await repo.upsert(
        DocumentItem(
          path: csvFile.path,
          name: 'beta_sales.csv',
          format: DocumentFormat.csv,
          sizeBytes: 14,
          lastOpened: DateTime(2026, 1, 2),
        ),
      );
      await repo.upsert(
        DocumentItem(
          path: missingPath,
          name: 'deleted_report.pdf',
          format: DocumentFormat.pdf,
          sizeBytes: 512,
          lastOpened: DateTime(2026, 1, 3),
        ),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
          ],
          child: const DocVaultApp(),
        ),
      );
      await tester.pump();

      expect(find.text('alpha_notes'), findsOneWidget);
      expect(find.text('beta_sales'), findsOneWidget);
      expect(find.text('deleted_report'), findsOneWidget);
      // Type cards show counts, never extensions.
      expect(find.text(AppStrings.documentCountLabel(3)), findsOneWidget);
      expect(find.text(AppStrings.categoryPowerPoint), findsOneWidget);

      // Document-type card filtering (tap again to clear)
      await tester.tap(find.text(AppStrings.categoryExcel));
      await tester.pump();
      expect(find.text('beta_sales'), findsOneWidget);
      expect(find.text('alpha_notes'), findsNothing);

      await tester.tap(find.text(AppStrings.categoryExcel));
      await tester.pump();
      expect(find.text('alpha_notes'), findsOneWidget);

      await tester.tap(find.text(AppStrings.categoryPowerPoint));
      await tester.pump();
      expect(
        find.text(AppStrings.emptyCategoryTitle(AppStrings.categoryPowerPoint)),
        findsOneWidget,
      );
      await tester.tap(find.text(AppStrings.categoryAll));
      await tester.pump();

      // Search filtering and clear button
      await tester.enterText(find.byType(SearchBar), 'alpha');
      await tester.pump();
      expect(find.text('alpha_notes'), findsOneWidget);
      expect(find.text('beta_sales'), findsNothing);

      await tester.tap(find.byTooltip(AppStrings.clearSearchTooltip));
      await tester.pump();
      expect(find.text('beta_sales'), findsOneWidget);

      // Pin alpha_notes (oldest, so last) from its overflow menu
      await tester.tap(find.byTooltip(AppStrings.moreActionsTooltip).last);
      await tester.pumpAndSettle();
      await tester.tap(find.text(AppStrings.pinAction));
      await tester.pumpAndSettle();
      expect(find.byTooltip(AppStrings.pinnedTooltip), findsOneWidget);

      // Tapping missing file shows SnackBar with Remove action
      await tester.tap(find.text('deleted_report'));
      for (var i = 0; i < 40 && find.text(AppStrings.fileNotFoundMessage(missingPath)).evaluate().isEmpty; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(find.text(AppStrings.fileNotFoundMessage(missingPath)), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 350));
      await tester.tap(find.text(AppStrings.removeAction));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('deleted_report'), findsNothing);

      // Clearing asks for confirmation, then returns to the empty state
      await tester.tap(find.byTooltip(AppStrings.clearRecentTooltip));
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.clearRecentConfirmTitle), findsOneWidget);
      await tester.tap(find.text(AppStrings.clearAction));
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.emptyStateTitle), findsOneWidget);
    });
  });
}
