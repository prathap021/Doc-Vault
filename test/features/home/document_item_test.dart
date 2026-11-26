import 'dart:io';

import 'package:doc_viewer_app/core/constants/supported_formats.dart';
import 'package:doc_viewer_app/features/home/domain/document_item.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  group('DocumentItem', () {
    test('fromFilePath reads file name, size, format, and optional offlinePath', () async {
      final tempDir = await Directory.systemTemp.createTemp('doc_item_test_');
      addTearDown(() => tempDir.delete(recursive: true));

      final file = File(p.join(tempDir.path, 'quarterly_report.pdf'));
      await file.writeAsBytes(List<int>.filled(256, 65));

      final item = await DocumentItem.fromFilePath(
        file.path,
        offlinePath: '/cache/quarterly_report.pdf',
      );

      expect(item.path, file.path);
      expect(item.name, 'quarterly_report.pdf');
      expect(item.format, DocumentFormat.pdf);
      expect(item.sizeBytes, 256);
      expect(item.isPinned, isFalse);
      expect(item.hasOfflineCopy, isTrue);
      expect(item.effectivePath, '/cache/quarterly_report.pdf');
    });

    test('serializes to and from JSON with offlinePath and fallback handling', () {
      final openedAt = DateTime(2026, 11, 26, 10, 30);
      final item = DocumentItem(
        path: '/docs/notes.txt',
        name: 'notes.txt',
        format: DocumentFormat.txt,
        sizeBytes: 1024,
        lastOpened: openedAt,
        isPinned: true,
        offlinePath: '/cache/notes.txt',
      );

      final roundTripped = DocumentItem.fromJson(item.toJson());
      expect(roundTripped.path, item.path);
      expect(roundTripped.name, item.name);
      expect(roundTripped.format, DocumentFormat.txt);
      expect(roundTripped.sizeBytes, 1024);
      expect(roundTripped.lastOpened, openedAt);
      expect(roundTripped.isPinned, isTrue);
      expect(roundTripped.offlinePath, '/cache/notes.txt');

      final fallback = DocumentItem.fromJson(const {'path': '/docs/deck.pptx'});
      expect(fallback.name, 'deck.pptx');
      expect(fallback.format, DocumentFormat.pptx);
      expect(fallback.sizeBytes, 0);
      expect(fallback.isPinned, isFalse);
      expect(fallback.hasOfflineCopy, isFalse);
      expect(fallback.effectivePath, '/docs/deck.pptx');
    });

    test('copyWith updates provided fields and supports clearing offlinePath', () {
      final base = DocumentItem(
        path: '/docs/a.csv',
        name: 'a.csv',
        format: DocumentFormat.csv,
        sizeBytes: 10,
        lastOpened: DateTime(2026, 1, 1),
        offlinePath: '/cache/a.csv',
      );

      final pinned = base.copyWith(isPinned: true, sizeBytes: 42);
      expect(pinned.path, base.path);
      expect(pinned.name, base.name);
      expect(pinned.format, DocumentFormat.csv);
      expect(pinned.sizeBytes, 42);
      expect(pinned.isPinned, isTrue);
      expect(pinned.offlinePath, '/cache/a.csv');

      final cleared = pinned.copyWith(clearOfflinePath: true);
      expect(cleared.hasOfflineCopy, isFalse);
      expect(cleared.effectivePath, base.path);
    });
  });
}
