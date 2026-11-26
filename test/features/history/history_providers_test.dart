import 'package:doc_viewer_app/core/constants/supported_formats.dart';
import 'package:doc_viewer_app/features/history/presentation/providers/history_providers.dart';
import 'package:doc_viewer_app/features/home/data/recent_files_repository.dart';
import 'package:doc_viewer_app/features/home/domain/document_item.dart';
import 'package:doc_viewer_app/features/home/presentation/providers/home_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('history_providers', () {
    test('sorts chronologically, computes offline stats, and filters by search/category/offline', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final repo = RecentFilesRepository(prefs);

      // Pinned older item vs newer unpinned items
      await repo.upsert(
        DocumentItem(
          path: '/docs/pinned_old.pdf',
          name: 'pinned_old.pdf',
          format: DocumentFormat.pdf,
          sizeBytes: 100,
          lastOpened: DateTime(2026, 1, 1),
          isPinned: true,
          offlinePath: '/cache/pinned_old.pdf',
        ),
      );
      await repo.upsert(
        DocumentItem(
          path: '/docs/mid_sheet.csv',
          name: 'mid_sheet.csv',
          format: DocumentFormat.csv,
          sizeBytes: 200,
          lastOpened: DateTime(2026, 1, 2),
        ),
      );
      await repo.upsert(
        DocumentItem(
          path: '/docs/newest_notes.txt',
          name: 'newest_notes.txt',
          format: DocumentFormat.txt,
          sizeBytes: 300,
          lastOpened: DateTime(2026, 1, 3),
          offlinePath: '/cache/newest_notes.txt',
        ),
      );

      final container = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      );
      addTearDown(container.dispose);

      final historySub = container.listen(filteredHistoryFilesProvider, (_, __) {});
      final statsSub = container.listen(historyStatsProvider, (_, __) {});
      addTearDown(() {
        historySub.close();
        statsSub.close();
      });

      // Chronological order (newest first), ignoring pin priority
      expect(
        container.read(filteredHistoryFilesProvider).map((e) => e.name).toList(),
        ['newest_notes.txt', 'mid_sheet.csv', 'pinned_old.pdf'],
      );
      expect(container.read(historyStatsProvider), (total: 3, offlineCount: 2));

      // Offline-only filter
      container.read(historyOfflineOnlyProvider.notifier).toggle();
      expect(
        container.read(filteredHistoryFilesProvider).map((e) => e.name).toList(),
        ['newest_notes.txt', 'pinned_old.pdf'],
      );

      // Category filter combined with offline filter
      container
          .read(historyCategoryFilterProvider.notifier)
          .setCategory(DocumentCategory.pdf);
      expect(
        container.read(filteredHistoryFilesProvider).map((e) => e.name).toList(),
        ['pinned_old.pdf'],
      );

      // Search query matching format label & name
      container.read(historyOfflineOnlyProvider.notifier).setValue(false);
      container.read(historyCategoryFilterProvider.notifier).setCategory(null);
      container.read(historySearchQueryProvider.notifier).setQuery('csv');
      expect(
        container.read(filteredHistoryFilesProvider).map((e) => e.name).toList(),
        ['mid_sheet.csv'],
      );

      container.read(historySearchQueryProvider.notifier).clear();
      expect(container.read(filteredHistoryFilesProvider), hasLength(3));
    });
  });
}
