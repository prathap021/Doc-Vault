import 'dart:convert';
import 'dart:io';

import '../../../../core/errors/document_failure.dart';
import '../../../../core/utils/isolate_runner.dart';

class TextDocumentContent {
  const TextDocumentContent({
    required this.lines,
    required this.characterCount,
    required this.truncated,
  });

  final List<String> lines;
  final int characterCount;
  final bool truncated;
}

class TextChunkReader {
  const TextChunkReader({this.maxBytesToLoad = 20 * 1024 * 1024});

  /// Safety cap (20 MB) to prevent OOM on gigantic log files while keeping
  /// 99.9% of documents completely loaded and virtualized line-by-line.
  final int maxBytesToLoad;

  Future<TextDocumentContent> readFile(String filePath) async {
    final file = File(filePath);
    if (!await file.exists()) {
      throw FileNotFoundFailure(filePath);
    }
    final length = await file.length();
    final truncated = length > maxBytesToLoad;

    final bytes = truncated
        ? await _readPrefixBytes(file, maxBytesToLoad)
        : await file.readAsBytes();

    return runInBackground(() => _splitLinesSync(bytes, truncated));
  }

  Future<List<int>> _readPrefixBytes(File file, int count) async {
    final raf = await file.open();
    try {
      return await raf.read(count);
    } finally {
      await raf.close();
    }
  }

  static TextDocumentContent _splitLinesSync(
    List<int> bytes,
    bool truncated,
  ) {
    final text = utf8.decode(bytes, allowMalformed: true);
    final lines = const LineSplitter().convert(text);
    return TextDocumentContent(
      lines: lines,
      characterCount: text.length,
      truncated: truncated,
    );
  }
}
