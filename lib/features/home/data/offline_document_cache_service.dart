import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../domain/document_item.dart';

class OfflineDocumentCacheService {
  const OfflineDocumentCacheService({
    Future<Directory> Function()? baseDirectoryProvider,
  }) : _baseDirectoryProvider = baseDirectoryProvider;

  static const _cacheFolderName = 'offline_documents';

  final Future<Directory> Function()? _baseDirectoryProvider;

  Future<Directory?> _resolveCacheDir() async {
    try {
      final baseDir = _baseDirectoryProvider != null
          ? await _baseDirectoryProvider()
          : await getApplicationDocumentsDirectory();
      final cacheDir = Directory(p.join(baseDir.path, _cacheFolderName));
      if (!await cacheDir.exists()) {
        await cacheDir.create(recursive: true);
      }
      return cacheDir;
    } catch (_) {
      return null;
    }
  }

  /// Copies [sourcePath] into the app's offline documents directory and returns
  /// the cached file path, or `null` if caching cannot be completed.
  Future<String?> cacheFile(String sourcePath) async {
    try {
      final sourceFile = File(sourcePath);
      if (!await sourceFile.exists()) return null;

      final cacheDir = await _resolveCacheDir();
      if (cacheDir == null) return null;

      final targetName = '${_stableHash(sourcePath)}_${p.basename(sourcePath)}';
      final targetPath = p.join(cacheDir.path, targetName);
      if (p.equals(p.normalize(sourcePath), p.normalize(targetPath))) {
        return targetPath;
      }

      await sourceFile.copy(targetPath);
      return targetPath;
    } catch (_) {
      return null;
    }
  }

  /// Returns an existing offline copy path if available, otherwise [item.path]
  /// if it still exists on disk, or `null` if neither is readable.
  Future<String?> resolveReadablePath(DocumentItem item) async {
    final cached = item.offlinePath;
    if (cached != null && cached.isNotEmpty && await File(cached).exists()) {
      return cached;
    }
    if (await File(item.path).exists()) {
      return item.path;
    }
    return null;
  }

  /// Deletes a cached file previously created under `offline_documents`.
  Future<void> deleteCachedFile(String? offlinePath) async {
    if (offlinePath == null || offlinePath.isEmpty) return;
    try {
      final cacheDir = await _resolveCacheDir();
      if (cacheDir == null) return;
      final normalizedTarget = p.normalize(offlinePath);
      final normalizedCacheDir = p.normalize(cacheDir.path);
      if (!p.isWithin(normalizedCacheDir, normalizedTarget)) return;

      final file = File(normalizedTarget);
      if (await file.exists()) {
        await file.delete();
      }
    } catch (_) {
      // Ignore best-effort cache cleanup failures.
    }
  }

  static String _stableHash(String input) {
    // 32-bit FNV-1a hash keeps cached filenames deterministic across runs.
    var hash = 0x811c9dc5;
    for (final unit in input.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0xffffffff;
    }
    return hash.toRadixString(16).padLeft(8, '0');
  }
}
