import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../core/constants/app_strings.dart';
import '../../../../core/constants/supported_formats.dart';
import '../../data/offline_document_cache_service.dart';
import '../../data/recent_files_repository.dart';
import '../../domain/document_item.dart';

final sharedPreferencesProvider = Provider<SharedPreferences>((ref) {
  throw UnimplementedError(AppStrings.sharedPrefsOverrideError);
});

final recentFilesRepositoryProvider = Provider<RecentFilesRepository>((ref) {
  return RecentFilesRepository(ref.watch(sharedPreferencesProvider));
});

final offlineDocumentCacheServiceProvider =
    Provider<OfflineDocumentCacheService>((ref) {
  return const OfflineDocumentCacheService();
});

final pickDocumentPathProvider = Provider<Future<String?> Function()>((ref) {
  return () async {
    final result = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: DocumentFormat.allExtensions,
      allowMultiple: false,
    );
    return result?.files.firstOrNull?.path;
  };
});

class SelectedCategoryFilterNotifier extends Notifier<DocumentCategory?> {
  @override
  DocumentCategory? build() => null;

  void setCategory(DocumentCategory? category) {
    state = category;
  }
}

final selectedCategoryFilterProvider =
    NotifierProvider<SelectedCategoryFilterNotifier, DocumentCategory?>(
  SelectedCategoryFilterNotifier.new,
);

class HomeSearchQueryNotifier extends Notifier<String> {
  @override
  String build() => '';

  void setQuery(String query) {
    state = query;
  }
}

final homeSearchQueryProvider =
    NotifierProvider<HomeSearchQueryNotifier, String>(
  HomeSearchQueryNotifier.new,
);

class RecentFilesNotifier extends Notifier<List<DocumentItem>> {
  @override
  List<DocumentItem> build() {
    return ref.watch(recentFilesRepositoryProvider).loadAll();
  }

  Future<DocumentItem?> pickAndRegisterFile() async {
    final filePath = await ref.read(pickDocumentPathProvider)();
    if (filePath == null || filePath.isEmpty) return null;
    return registerAndPreparePath(filePath);
  }

  /// Registers [filePath] from a picker or OS default-handler intent, caches
  /// it locally for offline access, and returns the updated [DocumentItem].
  Future<DocumentItem?> registerAndPreparePath(String filePath) async {
    if (filePath.isEmpty || !await File(filePath).exists()) return null;

    final existing = state.where((e) => e.path == filePath).firstOrNull;
    final cacheService = ref.read(offlineDocumentCacheServiceProvider);
    final cachedPath = await cacheService.cacheFile(filePath);
    final item = await DocumentItem.fromFilePath(
      filePath,
      offlinePath: cachedPath ?? existing?.offlinePath,
    );
    final merged = item.copyWith(isPinned: existing?.isPinned ?? false);
    final previous = state;
    final updated = await ref.read(recentFilesRepositoryProvider).upsert(merged);
    state = updated;
    await _deleteRemovedCaches(previous, updated);
    return merged;
  }

  /// Ensures a document is readable (using the original file when present and
  /// caching it for offline access, or falling back to its cached offline copy).
  /// Returns `null` if neither the original nor a cached offline copy exists.
  Future<DocumentItem?> prepareDocumentForOpening(DocumentItem item) async {
    final cacheService = ref.read(offlineDocumentCacheServiceProvider);
    final originalExists = await File(item.path).exists();

    String? resolvedOfflinePath = item.offlinePath;
    if (originalExists) {
      resolvedOfflinePath =
          await cacheService.cacheFile(item.path) ?? resolvedOfflinePath;
    } else {
      final cachedExists = resolvedOfflinePath != null &&
          resolvedOfflinePath.isNotEmpty &&
          await File(resolvedOfflinePath).exists();
      if (!cachedExists) {
        return null;
      }
    }

    final latestSize =
        originalExists ? await File(item.path).length() : item.sizeBytes;
    final updatedItem = item.copyWith(
      sizeBytes: latestSize,
      lastOpened: DateTime.now(),
      offlinePath: resolvedOfflinePath,
    );
    final previous = state;
    final updated =
        await ref.read(recentFilesRepositoryProvider).upsert(updatedItem);
    state = updated;
    await _deleteRemovedCaches(previous, updated);
    return updatedItem;
  }

  Future<void> markOpened(DocumentItem item) async {
    final previous = state;
    final updated = await ref.read(recentFilesRepositoryProvider).upsert(
          item.copyWith(lastOpened: DateTime.now()),
        );
    state = updated;
    await _deleteRemovedCaches(previous, updated);
  }

  Future<void> togglePin(String path) async {
    state = await ref.read(recentFilesRepositoryProvider).togglePin(path);
  }

  Future<void> remove(String path) async {
    final previous = state;
    final updated = await ref.read(recentFilesRepositoryProvider).remove(path);
    state = updated;
    await _deleteRemovedCaches(previous, updated);
  }

  Future<void> clearAll() async {
    final previous = state;
    await ref.read(recentFilesRepositoryProvider).clear();
    state = const [];
    await _deleteRemovedCaches(previous, const []);
  }

  Future<void> _deleteRemovedCaches(
    List<DocumentItem> previous,
    List<DocumentItem> remaining,
  ) async {
    final activeOfflinePaths =
        remaining.map((e) => e.offlinePath).whereType<String>().toSet();
    final cacheService = ref.read(offlineDocumentCacheServiceProvider);
    for (final oldItem in previous) {
      final oldOffline = oldItem.offlinePath;
      if (oldOffline != null && !activeOfflinePaths.contains(oldOffline)) {
        await cacheService.deleteCachedFile(oldOffline);
      }
    }
  }
}

final recentFilesProvider =
    NotifierProvider<RecentFilesNotifier, List<DocumentItem>>(
  RecentFilesNotifier.new,
);

/// Recent files that are documents. Images opened by older versions stay in
/// storage (so their offline copies are managed) but are not shown.
final documentFilesProvider = Provider<List<DocumentItem>>((ref) {
  return ref
      .watch(recentFilesProvider)
      .where((file) => file.format.isDocument)
      .toList();
});

/// Number of recent documents per dashboard document type.
final documentCountsProvider = Provider<Map<DocumentCategory, int>>((ref) {
  final counts = {
    for (final category in DocumentCategory.documentTypes) category: 0,
  };
  for (final file in ref.watch(documentFilesProvider)) {
    counts.update(file.format.category, (v) => v + 1, ifAbsent: () => 1);
  }
  return counts;
});

bool matchesDocumentQuery(DocumentItem file, String normalizedQuery) {
  if (normalizedQuery.isEmpty) return true;
  return file.name.toLowerCase().contains(normalizedQuery) ||
      file.format.label.toLowerCase().contains(normalizedQuery) ||
      file.format.category.label.toLowerCase().contains(normalizedQuery);
}

final filteredRecentFilesProvider = Provider<List<DocumentItem>>((ref) {
  final files = ref.watch(documentFilesProvider);
  final category = ref.watch(selectedCategoryFilterProvider);
  final query = ref.watch(homeSearchQueryProvider).trim().toLowerCase();

  return files.where((file) {
    final matchesCategory =
        category == null || file.format.category == category;
    return matchesCategory && matchesDocumentQuery(file, query);
  }).toList();
});

/// Guards one-time launch work (incoming document, first-run prompt) so it
/// does not repeat when the navigation shell is rebuilt.
class AppStartupNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  /// Returns true only for the first caller.
  bool claim() {
    if (state) return false;
    state = true;
    return true;
  }
}

final appStartupHandledProvider =
    NotifierProvider<AppStartupNotifier, bool>(AppStartupNotifier.new);
