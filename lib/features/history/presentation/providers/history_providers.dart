import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/constants/supported_formats.dart';
import '../../../home/domain/document_item.dart';
import '../../../home/presentation/providers/home_providers.dart';

class HistorySearchQueryNotifier extends AutoDisposeNotifier<String> {
  @override
  String build() => '';

  void setQuery(String query) {
    state = query;
  }

  void clear() {
    state = '';
  }
}

final historySearchQueryProvider =
    NotifierProvider.autoDispose<HistorySearchQueryNotifier, String>(
  HistorySearchQueryNotifier.new,
);

class HistoryCategoryFilterNotifier
    extends AutoDisposeNotifier<DocumentCategory?> {
  @override
  DocumentCategory? build() => null;

  void setCategory(DocumentCategory? category) {
    state = category;
  }
}

final historyCategoryFilterProvider = NotifierProvider.autoDispose<
    HistoryCategoryFilterNotifier, DocumentCategory?>(
  HistoryCategoryFilterNotifier.new,
);

class HistoryOfflineOnlyNotifier extends AutoDisposeNotifier<bool> {
  @override
  bool build() => false;

  void toggle() {
    state = !state;
  }

  void setValue(bool value) {
    state = value;
  }
}

final historyOfflineOnlyProvider =
    NotifierProvider.autoDispose<HistoryOfflineOnlyNotifier, bool>(
  HistoryOfflineOnlyNotifier.new,
);

final historyItemsProvider = Provider.autoDispose<List<DocumentItem>>((ref) {
  final files = List<DocumentItem>.of(ref.watch(recentFilesProvider));
  files.sort((a, b) => b.lastOpened.compareTo(a.lastOpened));
  return files;
});

final historyStatsProvider =
    Provider.autoDispose<({int total, int offlineCount})>((ref) {
  final items = ref.watch(historyItemsProvider);
  final offlineCount = items.where((item) => item.hasOfflineCopy).length;
  return (total: items.length, offlineCount: offlineCount);
});

final filteredHistoryFilesProvider =
    Provider.autoDispose<List<DocumentItem>>((ref) {
  final items = ref.watch(historyItemsProvider);
  final category = ref.watch(historyCategoryFilterProvider);
  final offlineOnly = ref.watch(historyOfflineOnlyProvider);
  final query = ref.watch(historySearchQueryProvider).trim().toLowerCase();

  return items.where((file) {
    final matchesOffline = !offlineOnly || file.hasOfflineCopy;
    final matchesCategory =
        category == null || file.format.category == category;
    final matchesQuery = query.isEmpty ||
        file.name.toLowerCase().contains(query) ||
        file.format.extension.toLowerCase().contains(query) ||
        file.format.label.toLowerCase().contains(query);
    return matchesOffline && matchesCategory && matchesQuery;
  }).toList();
});
