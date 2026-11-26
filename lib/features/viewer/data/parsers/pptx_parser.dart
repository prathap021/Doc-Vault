import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:path/path.dart' as p;
import 'package:xml/xml.dart';

import '../../../../core/constants/app_strings.dart';
import '../../../../core/errors/document_failure.dart';
import '../../../../core/utils/isolate_runner.dart';
import '../../domain/parsed_presentation.dart';

class PptxParser {
  const PptxParser();

  Future<ParsedPresentation> parseFile(String filePath) async {
    final file = File(filePath);
    if (!await file.exists()) {
      throw FileNotFoundFailure(filePath);
    }
    final bytes = await file.readAsBytes();
    return parseBytes(bytes);
  }

  Future<ParsedPresentation> parseBytes(Uint8List bytes) {
    return runInBackground(() => _decodeSync(bytes));
  }

  static ParsedPresentation _decodeSync(Uint8List bytes) {
    try {
      final archive = ZipDecoder().decodeBytes(bytes);
      final filesByName = <String, ArchiveFile>{
        for (final file in archive)
          if (file.isFile) file.name: file,
      };

      final slidePattern = RegExp(r'^ppt/slides/slide(\d+)\.xml$');
      final slideEntries = <_IndexedSlideEntry>[];

      for (final name in filesByName.keys) {
        final match = slidePattern.firstMatch(name);
        if (match != null) {
          final number = int.parse(match.group(1)!);
          slideEntries.add(_IndexedSlideEntry(number, name));
        }
      }

      slideEntries.sort((a, b) => a.number.compareTo(b.number));

      if (slideEntries.isEmpty) {
        throw const DocumentParseFailure(
          AppStrings.noSlidesFoundInPptx,
        );
      }

      final slides = <ParsedSlide>[];
      for (final entry in slideEntries) {
        final slideXml = utf8.decode(
          filesByName[entry.path]!.content as List<int>,
          allowMalformed: true,
        );
        final doc = XmlDocument.parse(slideXml);
        final extracted = _extractSlideText(doc);
        final notes = _extractNotes(entry.number, filesByName);
        final images = _extractSlideImages(entry.number, filesByName);

        slides.add(
          ParsedSlide(
            slideNumber: entry.number,
            title: extracted.$1,
            bodyLines: extracted.$2,
            speakerNotes: notes,
            images: images,
          ),
        );
      }

      return ParsedPresentation(slides: slides);
    } on DocumentFailure {
      rethrow;
    } catch (e) {
      throw DocumentParseFailure(AppStrings.failedToParsePptx, e);
    }
  }

  static (String, List<String>) _extractSlideText(XmlDocument doc) {
    final paragraphs = <String>[];

    for (final pNode in doc.findAllElements('p', namespaceUri: '*')) {
      final buffer = StringBuffer();
      for (final tNode in pNode.findAllElements('t', namespaceUri: '*')) {
        buffer.write(tNode.innerText);
      }
      final text = buffer.toString().trim();
      if (text.isNotEmpty) {
        paragraphs.add(text);
      }
    }

    if (paragraphs.isEmpty) {
      return (AppStrings.defaultSlideTitle, const []);
    }

    return (paragraphs.first, paragraphs.skip(1).toList());
  }

  static String _extractNotes(
    int slideNumber,
    Map<String, ArchiveFile> filesByName,
  ) {
    final notesPath = 'ppt/notesSlides/notesSlide$slideNumber.xml';
    final notesFile = filesByName[notesPath];
    if (notesFile == null) return '';

    final xmlStr = utf8.decode(
      notesFile.content as List<int>,
      allowMalformed: true,
    );
    final doc = XmlDocument.parse(xmlStr);
    final lines = <String>[];
    for (final pNode in doc.findAllElements('p', namespaceUri: '*')) {
      final buffer = StringBuffer();
      for (final tNode in pNode.findAllElements('t', namespaceUri: '*')) {
        buffer.write(tNode.innerText);
      }
      final line = buffer.toString().trim();
      if (line.isNotEmpty && line != slideNumber.toString()) {
        lines.add(line);
      }
    }
    return lines.join('\n');
  }

  static List<Uint8List> _extractSlideImages(
    int slideNumber,
    Map<String, ArchiveFile> filesByName,
  ) {
    final relsPath = 'ppt/slides/_rels/slide$slideNumber.xml.rels';
    final relsFile = filesByName[relsPath];
    if (relsFile == null) return const [];

    final xmlStr = utf8.decode(
      relsFile.content as List<int>,
      allowMalformed: true,
    );
    final doc = XmlDocument.parse(xmlStr);
    final images = <Uint8List>[];

    for (final rel in doc.findAllElements('Relationship')) {
      final type = rel.getAttribute('Type') ?? '';
      final target = rel.getAttribute('Target') ?? '';
      if (!type.endsWith('/image') || target.isEmpty) continue;

      final resolved = p.posix.normalize(p.posix.join('ppt/slides', target));
      final imageFile = filesByName[resolved];
      if (imageFile == null) continue;

      final ext = p.extension(resolved).toLowerCase();
      if (ext == '.png' || ext == '.jpg' || ext == '.jpeg' || ext == '.webp') {
        images.add(Uint8List.fromList(imageFile.content as List<int>));
      }
    }

    return images;
  }
}

class _IndexedSlideEntry {
  const _IndexedSlideEntry(this.number, this.path);

  final int number;
  final String path;
}
