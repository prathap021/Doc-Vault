import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../domain/document_item.dart';

class RecentFilesRepository {
  RecentFilesRepository(this._prefs);

  static const _storageKey = 'doc_vault_recent_files_v1';
  static const _maxItems = 40;

  final SharedPreferences _prefs;

  List<DocumentItem> loadAll() {
    final raw = _prefs.getString(_storageKey);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw) as List<dynamic>;
      return decoded
          .whereType<Map<String, dynamic>>()
          .map(DocumentItem.fromJson)
          .toList()
        ..sort((a, b) {
          if (a.isPinned != b.isPinned) return a.isPinned ? -1 : 1;
          return b.lastOpened.compareTo(a.lastOpened);
        });
    } catch (_) {
      return const [];
    }
  }

  Future<List<DocumentItem>> upsert(DocumentItem item) async {
    final current = loadAll().where((e) => e.path != item.path).toList();
    final updated = [item, ...current].take(_maxItems).toList();
    await _save(updated);
    return loadAll();
  }

  Future<List<DocumentItem>> togglePin(String path) async {
    final current = loadAll();
    final updated = current
        .map((item) =>
            item.path == path ? item.copyWith(isPinned: !item.isPinned) : item)
        .toList();
    await _save(updated);
    return loadAll();
  }

  Future<List<DocumentItem>> remove(String path) async {
    final updated = loadAll().where((e) => e.path != path).toList();
    await _save(updated);
    return updated;
  }

  Future<void> clear() async {
    await _prefs.remove(_storageKey);
  }

  Future<void> _save(List<DocumentItem> items) async {
    final encoded = jsonEncode(items.map((e) => e.toJson()).toList());
    await _prefs.setString(_storageKey, encoded);
  }
}
