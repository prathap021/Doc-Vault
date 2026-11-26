import 'package:doc_viewer_app/core/constants/supported_formats.dart';
import 'package:doc_viewer_app/features/home/data/recent_files_repository.dart';
import 'package:doc_viewer_app/features/home/domain/document_item.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('RecentFilesRepository', () {
    late RecentFilesRepository repository;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      repository = RecentFilesRepository(prefs);
    });

    test('returns empty list when empty or when stored JSON is malformed', () async {
      expect(repository.loadAll(), isEmpty);

      SharedPreferences.setMockInitialValues({
        'doc_vault_recent_files_v1': '{not-valid-json',
      });
      final prefs = await SharedPreferences.getInstance();
      final corruptedRepo = RecentFilesRepository(prefs);
      expect(corruptedRepo.loadAll(), isEmpty);
    });

    test('upserts, deduplicates, and sorts pinned before unpinned by recency', () async {
      await repository.upsert(
        DocumentItem(
          path: '/a.pdf',
          name: 'a.pdf',
          format: DocumentFormat.pdf,
          sizeBytes: 100,
          lastOpened: DateTime(2026, 1, 1),
        ),
      );
      await repository.upsert(
        DocumentItem(
          path: '/b.txt',
          name: 'b.txt',
          format: DocumentFormat.txt,
          sizeBytes: 200,
          lastOpened: DateTime(2026, 1, 2),
        ),
      );
      await repository.togglePin('/a.pdf');

      final items = repository.loadAll();
      expect(items.map((e) => e.path).toList(), ['/a.pdf', '/b.txt']);
      expect(items.first.isPinned, isTrue);

      // Re-upserting existing path updates instead of duplicating.
      final updated = await repository.upsert(
        DocumentItem(
          path: '/b.txt',
          name: 'b.txt',
          format: DocumentFormat.txt,
          sizeBytes: 300,
          lastOpened: DateTime(2026, 1, 3),
        ),
      );
      expect(updated, hasLength(2));
      expect(updated.last.sizeBytes, 300);
    });

    test('caps stored items to 40 entries', () async {
      for (var i = 0; i < 45; i++) {
        await repository.upsert(
          DocumentItem(
            path: '/doc_$i.txt',
            name: 'doc_$i.txt',
            format: DocumentFormat.txt,
            sizeBytes: i,
            lastOpened: DateTime(2026, 1, 1).add(Duration(minutes: i)),
          ),
        );
      }

      final loaded = repository.loadAll();
      expect(loaded, hasLength(40));
      expect(loaded.first.path, '/doc_44.txt');
      expect(loaded.last.path, '/doc_5.txt');
    });

    test('removes single item and clears all items', () async {
      await repository.upsert(
        DocumentItem(
          path: '/a.csv',
          name: 'a.csv',
          format: DocumentFormat.csv,
          sizeBytes: 10,
          lastOpened: DateTime(2026, 1, 1),
        ),
      );
      await repository.upsert(
        DocumentItem(
          path: '/b.csv',
          name: 'b.csv',
          format: DocumentFormat.csv,
          sizeBytes: 20,
          lastOpened: DateTime(2026, 1, 2),
        ),
      );

      final afterRemove = await repository.remove('/a.csv');
      expect(afterRemove.map((e) => e.path).toList(), ['/b.csv']);

      await repository.clear();
      expect(repository.loadAll(), isEmpty);
    });
  });
}
