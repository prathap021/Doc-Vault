import 'dart:async';
import 'dart:io';

import 'package:doc_viewer_app/app.dart';
import 'package:doc_viewer_app/core/constants/app_strings.dart';
import 'package:doc_viewer_app/core/constants/supported_formats.dart';
import 'package:doc_viewer_app/core/router/app_router.dart';
import 'package:doc_viewer_app/features/history/presentation/screens/history_screen.dart';
import 'package:doc_viewer_app/features/home/data/offline_document_cache_service.dart';
import 'package:doc_viewer_app/features/home/data/recent_files_repository.dart';
import 'package:doc_viewer_app/features/home/domain/document_item.dart';
import 'package:doc_viewer_app/features/home/presentation/providers/default_viewer_provider.dart';
import 'package:doc_viewer_app/features/home/presentation/providers/home_providers.dart';
import 'package:doc_viewer_app/features/viewer/presentation/screens/document_viewer_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

Finder _inHistory(Finder inner) => find.descendant(
      of: find.byType(HistoryScreen),
      matching: inner,
    );

void main() {
  group('HistoryScreen widget tests', () {
    testWidgets('shows empty history state when no documents were opened', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(800, 1800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({
        DefaultViewerPromptNotifier.handledKey: true,
      });
      final prefs = await SharedPreferences.getInstance();

      final container = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const DocVaultApp(),
        ),
      );
      await tester.pump();

      container.read(appRouterProvider).go(AppRoutes.historyPath);
      await tester.pumpAndSettle();

      expect(_inHistory(find.text(AppStrings.historyTitle)), findsWidgets);
      expect(find.text(AppStrings.historyEmptyTitle), findsOneWidget);
    });

    testWidgets('searches history, filters offline/category, opens offline copy, and clears history', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(800, 1800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final sourceDir = Directory.systemTemp.createTempSync('hist_src_');
      final cacheBaseDir = Directory.systemTemp.createTempSync('hist_cache_');
      addTearDown(() {
        if (sourceDir.existsSync()) sourceDir.deleteSync(recursive: true);
        if (cacheBaseDir.existsSync()) cacheBaseDir.deleteSync(recursive: true);
      });

      final txtFile = File(p.join(sourceDir.path, 'offline_guide.txt'));
      txtFile.writeAsStringSync('Offline content line');
      final csvFile = File(p.join(sourceDir.path, 'online_sheet.csv'));
      csvFile.writeAsStringSync('k,v\n1,2\n');

      final cacheService = OfflineDocumentCacheService(
        baseDirectoryProvider: () async => cacheBaseDir,
      );
      final offlineDir = Directory(p.join(cacheBaseDir.path, 'offline_documents'))
        ..createSync(recursive: true);
      final cachedTxt = File(p.join(offlineDir.path, 'cached_offline_guide.txt'))
        ..writeAsStringSync('Offline content line');

      SharedPreferences.setMockInitialValues({
        DefaultViewerPromptNotifier.handledKey: true,
      });
      final prefs = await SharedPreferences.getInstance();
      final repo = RecentFilesRepository(prefs);
      await repo.upsert(
        DocumentItem(
          path: txtFile.path,
          name: 'offline_guide.txt',
          format: DocumentFormat.txt,
          sizeBytes: 20,
          lastOpened: DateTime(2026, 1, 2),
          offlinePath: cachedTxt.path,
        ),
      );
      await repo.upsert(
        DocumentItem(
          path: csvFile.path,
          name: 'online_sheet.csv',
          format: DocumentFormat.csv,
          sizeBytes: 8,
          lastOpened: DateTime(2026, 1, 1),
        ),
      );

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          offlineDocumentCacheServiceProvider.overrideWithValue(cacheService),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const DocVaultApp(),
        ),
      );
      await tester.pump();

      unawaited(container.read(appRouterProvider).pushNamed(AppRoutes.historyName));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      expect(_inHistory(find.text(AppStrings.historySummary(2, 1))), findsOneWidget);
      expect(_inHistory(find.text('offline_guide')), findsOneWidget);
      expect(_inHistory(find.text('online_sheet')), findsOneWidget);

      // Filter by Offline chip
      await tester.tap(_inHistory(find.widgetWithText(FilterChip, AppStrings.filterOffline)));
      await tester.pump();
      expect(_inHistory(find.text('offline_guide')), findsOneWidget);
      expect(_inHistory(find.text('online_sheet')), findsNothing);

      // Reset Offline chip and search by query
      await tester.tap(_inHistory(find.widgetWithText(FilterChip, AppStrings.filterOffline)));
      await tester.pump();

      await tester.enterText(_inHistory(find.byType(SearchBar)), 'online');
      await tester.pump();
      expect(_inHistory(find.text('online_sheet')), findsOneWidget);
      expect(_inHistory(find.text('offline_guide')), findsNothing);

      // No matches empty state
      await tester.enterText(_inHistory(find.byType(SearchBar)), 'does-not-exist');
      await tester.pump();
      expect(_inHistory(find.text(AppStrings.historyNoMatchesTitle)), findsOneWidget);

      // Clear search query
      await tester.tap(_inHistory(find.byTooltip(AppStrings.clearSearchTooltip)));
      await tester.pump();
      expect(_inHistory(find.text('offline_guide')), findsOneWidget);

      // Delete original txtFile and tap offline_guide.txt -> opens offline copy!
      txtFile.deleteSync();
      await tester.tap(_inHistory(find.text('offline_guide')));
      for (var i = 0; i < 60 && find.text('Offline content line').evaluate().isEmpty; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(find.byType(DocumentViewerScreen), findsOneWidget);
      expect(find.text('Offline content line'), findsOneWidget);

      await tester.tap(
        find.descendant(
          of: find.byType(DocumentViewerScreen),
          matching: find.byType(BackButton),
        ),
      );
      await tester.pumpAndSettle();

      // Clear history deletes cached copy and shows empty state
      await tester.tap(_inHistory(find.byTooltip(AppStrings.clearHistoryTooltip)));
      await tester.pumpAndSettle();
      await tester.tap(find.text(AppStrings.clearAction));
      await tester.pumpAndSettle();
      for (var i = 0; i < 40 && cachedTxt.existsSync(); i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 25)),
        );
      }
      expect(_inHistory(find.text(AppStrings.historyEmptyTitle)), findsOneWidget);
      expect(cachedTxt.existsSync(), isFalse);
    });
  });
}
