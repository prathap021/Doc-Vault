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
import 'package:doc_viewer_app/features/viewer/presentation/screens/document_viewer_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

class _StubDefaultDocumentHandlerService extends DefaultDocumentHandlerService {
  _StubDefaultDocumentHandlerService({
    this.openSettingsResult = true,
  });

  final bool openSettingsResult;
  void Function(String path)? _listener;
  int openSettingsCalls = 0;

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
  Future<bool> openDefaultAppSettings() async {
    openSettingsCalls++;
    return openSettingsResult;
  }
}

void main() {
  group('HomeScreen widget tests', () {
    testWidgets('shows set-as-default prompt on install, triggers settings, and opens incoming OS files', (WidgetTester tester) async {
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
      final handlerStub =
          _StubDefaultDocumentHandlerService(openSettingsResult: true);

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

      // Prompt shows automatically on fresh install
      expect(find.text(AppStrings.setAsDefaultDialogTitle), findsOneWidget);
      await tester.tap(find.text(AppStrings.setAsDefaultAction));
      await tester.pumpAndSettle();

      expect(handlerStub.openSettingsCalls, 1);
      expect(find.text(AppStrings.setAsDefaultSettingsOpened), findsOneWidget);
      expect(prefs.getBool(DefaultViewerPromptNotifier.handledKey), isTrue);
      expect(prefs.getBool(DefaultViewerPromptNotifier.configuredKey), isTrue);

      // Re-opening from AppBar icon also triggers dialog cleanly
      await tester.tap(find.byTooltip(AppStrings.setAsDefaultTooltip));
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.setAsDefaultDialogTitle), findsOneWidget);
      await tester.tap(find.text(AppStrings.notNowAction));
      await tester.pumpAndSettle();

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
          matching: find.text('meeting_notes.txt'),
        ),
        findsOneWidget,
      );
      expect(find.text('Agenda item 1'), findsOneWidget);

      await tester.tap(find.byType(BackButton));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.text('meeting_notes.txt'), findsOneWidget);
      expect(find.byTooltip(AppStrings.offlineAvailableTooltip), findsOneWidget);

      // Delete original file; tapping tile still opens DocumentViewerScreen offline!
      txtFile.deleteSync();
      await tester.tap(find.text('meeting_notes.txt'));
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

      // Navigate to HistoryScreen via AppBar icon
      await tester.tap(find.byTooltip(AppStrings.historyTooltip));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.byType(HistoryScreen), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(HistoryScreen),
          matching: find.text('meeting_notes.txt'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('filters by search and category, pins, removes missing file, and clears all', (WidgetTester tester) async {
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

      expect(find.text('alpha_notes.txt'), findsOneWidget);
      expect(find.text('beta_sales.csv'), findsOneWidget);
      expect(find.text('deleted_report.pdf'), findsOneWidget);

      // Category chip filtering
      await tester.tap(find.widgetWithText(FilterChip, AppStrings.filterExcelCsv));
      await tester.pump();
      expect(find.text('beta_sales.csv'), findsOneWidget);
      expect(find.text('alpha_notes.txt'), findsNothing);

      await tester.tap(find.widgetWithText(FilterChip, AppStrings.filterAll));
      await tester.pump();

      // Search filtering and clear button
      await tester.enterText(find.byType(SearchBar), 'alpha');
      await tester.pump();
      expect(find.text('alpha_notes.txt'), findsOneWidget);
      expect(find.text('beta_sales.csv'), findsNothing);

      await tester.tap(find.byTooltip(AppStrings.clearSearchTooltip));
      await tester.pump();
      expect(find.text('beta_sales.csv'), findsOneWidget);

      // Pin alpha_notes.txt so it displays Unpin tooltip
      await tester.tap(find.byTooltip(AppStrings.pinToTopTooltip).last);
      await tester.pump();
      expect(find.byTooltip(AppStrings.unpinTooltip), findsOneWidget);

      // Tapping missing file shows SnackBar with Remove action
      await tester.tap(find.text('deleted_report.pdf'));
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
      expect(find.text('deleted_report.pdf'), findsNothing);

      // Clear all recent files returns to empty state
      await tester.tap(find.byTooltip(AppStrings.clearRecentTooltip));
      await tester.pump();
      expect(find.text(AppStrings.emptyStateTitle), findsOneWidget);
    });
  });
}
