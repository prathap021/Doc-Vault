import 'dart:io';

import 'package:path/path.dart' as p;

import '../../../core/constants/supported_formats.dart';

class DocumentItem {
  const DocumentItem({
    required this.path,
    required this.name,
    required this.format,
    required this.sizeBytes,
    required this.lastOpened,
    this.isPinned = false,
    this.offlinePath,
  });

  final String path;
  final String name;
  final DocumentFormat format;
  final int sizeBytes;
  final DateTime lastOpened;
  final bool isPinned;
  final String? offlinePath;

  bool get hasOfflineCopy => offlinePath != null && offlinePath!.isNotEmpty;

  String get effectivePath => hasOfflineCopy ? offlinePath! : path;

  /// Name shown in the UI. The document type is conveyed by its icon and
  /// label, so known extensions are hidden ("report.pdf" -> "report").
  String get displayName {
    if (format == DocumentFormat.unknown) return name;
    final stripped = p.basenameWithoutExtension(name);
    return stripped.isEmpty ? name : stripped;
  }

  static Future<DocumentItem> fromFilePath(
    String filePath, {
    String? offlinePath,
  }) async {
    final file = File(filePath);
    final stat = await file.stat();
    return DocumentItem(
      path: filePath,
      name: p.basename(filePath),
      format: DocumentFormat.fromPath(filePath),
      sizeBytes: stat.size,
      lastOpened: DateTime.now(),
      offlinePath: offlinePath,
    );
  }

  DocumentItem copyWith({
    String? path,
    String? name,
    DocumentFormat? format,
    int? sizeBytes,
    DateTime? lastOpened,
    bool? isPinned,
    String? offlinePath,
    bool clearOfflinePath = false,
  }) {
    return DocumentItem(
      path: path ?? this.path,
      name: name ?? this.name,
      format: format ?? this.format,
      sizeBytes: sizeBytes ?? this.sizeBytes,
      lastOpened: lastOpened ?? this.lastOpened,
      isPinned: isPinned ?? this.isPinned,
      offlinePath: clearOfflinePath ? null : (offlinePath ?? this.offlinePath),
    );
  }

  Map<String, dynamic> toJson() => {
        'path': path,
        'name': name,
        'extension': format.extension,
        'sizeBytes': sizeBytes,
        'lastOpened': lastOpened.toIso8601String(),
        'isPinned': isPinned,
        if (offlinePath != null) 'offlinePath': offlinePath,
      };

  factory DocumentItem.fromJson(Map<String, dynamic> json) {
    final pathValue = json['path'] as String;
    final extValue = json['extension'] as String? ?? '';
    return DocumentItem(
      path: pathValue,
      name: json['name'] as String? ?? p.basename(pathValue),
      format: extValue.isNotEmpty
          ? DocumentFormat.fromExtension(extValue)
          : DocumentFormat.fromPath(pathValue),
      sizeBytes: json['sizeBytes'] as int? ?? 0,
      lastOpened: DateTime.tryParse(json['lastOpened'] as String? ?? '') ??
          DateTime.now(),
      isPinned: json['isPinned'] as bool? ?? false,
      offlinePath: json['offlinePath'] as String?,
    );
  }
}
