import 'dart:io';

import 'package:doc_viewer_app/core/constants/supported_formats.dart';
import 'package:doc_viewer_app/features/home/data/offline_document_cache_service.dart';
import 'package:doc_viewer_app/features/home/domain/document_item.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  group('OfflineDocumentCacheService', () {
    test('caches source file deterministically and serves offline copy when original is deleted', () async {
      final sourceDir = await Directory.systemTemp.createTemp('offline_src_');
      final cacheBaseDir = await Directory.systemTemp.createTemp('offline_dst_');
      addTearDown(() async {
        if (await sourceDir.exists()) await sourceDir.delete(recursive: true);
        if (await cacheBaseDir.exists()) {
          await cacheBaseDir.delete(recursive: true);
        }
      });

      final sourceFile = File(p.join(sourceDir.path, 'handbook.txt'));
      await sourceFile.writeAsString('Offline manual content');

      final service = OfflineDocumentCacheService(
        baseDirectoryProvider: () async => cacheBaseDir,
      );

      final cachedPath1 = await service.cacheFile(sourceFile.path);
      final cachedPath2 = await service.cacheFile(sourceFile.path);

      expect(cachedPath1, isNotNull);
      expect(cachedPath1, cachedPath2);
      expect(await File(cachedPath1!).exists(), isTrue);
      expect(await File(cachedPath1).readAsString(), 'Offline manual content');

      final item = DocumentItem(
        path: sourceFile.path,
        name: 'handbook.txt',
        format: DocumentFormat.txt,
        sizeBytes: 22,
        lastOpened: DateTime(2026, 11, 26),
        offlinePath: cachedPath1,
      );

      // Delete original file and verify offline resolution still returns cachedPath1.
      await sourceFile.delete();
      expect(await service.resolveReadablePath(item), cachedPath1);

      // Delete cached file and verify resolveReadablePath returns null.
      await service.deleteCachedFile(cachedPath1);
      expect(await File(cachedPath1).exists(), isFalse);
      expect(await service.resolveReadablePath(item), isNull);
    });

    test('returns null for missing files and ignores deletes outside cache directory', () async {
      final outsideDir = await Directory.systemTemp.createTemp('outside_dir_');
      final cacheBaseDir = await Directory.systemTemp.createTemp('cache_base_');
      addTearDown(() async {
        if (await outsideDir.exists()) await outsideDir.delete(recursive: true);
        if (await cacheBaseDir.exists()) {
          await cacheBaseDir.delete(recursive: true);
        }
      });

      final outsideFile = File(p.join(outsideDir.path, 'keep_me.txt'));
      await outsideFile.writeAsString('do not delete');

      final service = OfflineDocumentCacheService(
        baseDirectoryProvider: () async => cacheBaseDir,
      );

      expect(
        await service.cacheFile(p.join(outsideDir.path, 'missing.pdf')),
        isNull,
      );

      await service.deleteCachedFile(outsideFile.path);
      expect(await outsideFile.exists(), isTrue);

      final uncachedPresent = DocumentItem(
        path: outsideFile.path,
        name: 'keep_me.txt',
        format: DocumentFormat.txt,
        sizeBytes: 13,
        lastOpened: DateTime(2026, 11, 26),
      );
      expect(await service.resolveReadablePath(uncachedPresent), outsideFile.path);
    });
  });
}
