import 'dart:io';

import 'package:doc_viewer_app/core/constants/supported_formats.dart';
import 'package:doc_viewer_app/features/home/data/offline_document_cache_service.dart';
import 'package:doc_viewer_app/features/home/presentation/providers/home_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('home_providers', () {
    test('sharedPreferencesProvider throws when not overridden', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      expect(
        () => container.read(sharedPreferencesProvider),
        throwsA(isA<UnimplementedError>()),
      );
    });

    test('pickAndRegisterFile caches offline, opens offline when source deleted, and cleans cache on remove', () async {
      final tempDir = await Directory.systemTemp.createTemp('home_prov_test_');
      final cacheBaseDir = await Directory.systemTemp.createTemp('home_cache_');
      addTearDown(() async {
        if (await tempDir.exists()) await tempDir.delete(recursive: true);
        if (await cacheBaseDir.exists()) {
          await cacheBaseDir.delete(recursive: true);
        }
      });

      final txtFile = File(p.join(tempDir.path, 'notes.txt'));
      await txtFile.writeAsString('hello offline');
      final csvFile = File(p.join(tempDir.path, 'budget.csv'));
      await csvFile.writeAsString('a,b\n1,2\n');

      String? nextPickedPath;
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          offlineDocumentCacheServiceProvider.overrideWithValue(
            OfflineDocumentCacheService(
              baseDirectoryProvider: () async => cacheBaseDir,
            ),
          ),
          pickDocumentPathProvider.overrideWithValue(() async => nextPickedPath),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(recentFilesProvider.notifier);

      // Cancelled picker returns null and keeps state empty.
      expect(await notifier.pickAndRegisterFile(), isNull);
      expect(container.read(recentFilesProvider), isEmpty);

      // Pick first file -> cached offline and pinned.
      nextPickedPath = txtFile.path;
      final addedTxt = await notifier.pickAndRegisterFile();
      expect(addedTxt?.name, 'notes.txt');
      expect(addedTxt?.hasOfflineCopy, isTrue);
      expect(await File(addedTxt!.offlinePath!).exists(), isTrue);

      await notifier.togglePin(txtFile.path);
      expect(container.read(recentFilesProvider).first.isPinned, isTrue);

      // Re-picking the pinned file preserves its pinned flag.
      final repickedTxt = await notifier.pickAndRegisterFile();
      expect(repickedTxt?.isPinned, isTrue);

      // Delete original txtFile and verify prepareDocumentForOpening falls back to offline copy.
      await txtFile.delete();
      final preparedOffline =
          await notifier.prepareDocumentForOpening(repickedTxt!);
      expect(preparedOffline, isNotNull);
      expect(preparedOffline!.effectivePath, repickedTxt.offlinePath);

      // Pick second file and test category + search filtering (by extension and label).
      nextPickedPath = csvFile.path;
      final addedCsv = await notifier.pickAndRegisterFile();
      expect(container.read(filteredRecentFilesProvider), hasLength(2));

      container
          .read(selectedCategoryFilterProvider.notifier)
          .setCategory(DocumentCategory.spreadsheet);
      expect(
        container.read(filteredRecentFilesProvider).map((e) => e.name).toList(),
        ['budget.csv'],
      );

      container.read(selectedCategoryFilterProvider.notifier).setCategory(null);
      container.read(homeSearchQueryProvider.notifier).setQuery('Plain Text');
      expect(
        container.read(filteredRecentFilesProvider).map((e) => e.name).toList(),
        ['notes.txt'],
      );

      container.read(homeSearchQueryProvider.notifier).setQuery('');
      await notifier.markOpened(addedTxt);
      await notifier.remove(csvFile.path);
      expect(container.read(recentFilesProvider), hasLength(1));
      expect(await File(addedCsv!.offlinePath!).exists(), isFalse);

      await notifier.clearAll();
      expect(container.read(recentFilesProvider), isEmpty);
      expect(await File(addedTxt.offlinePath!).exists(), isFalse);
    });
  });
}
