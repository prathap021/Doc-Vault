import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:doc_viewer_app/core/errors/document_failure.dart';
import 'package:doc_viewer_app/features/viewer/data/parsers/pptx_parser.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('PptxParser', () {
    test('extracts slides, speaker notes, embedded images, and sorts slide numbers', () async {
      final archive = Archive();
      const slide1Xml = '''
<p:sld xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main"
       xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main">
  <p:cSld><p:spTree><p:sp><p:txBody>
    <a:p><a:r><a:t>Quarterly Review</a:t></a:r></a:p>
    <a:p><a:r><a:t>Revenue grew 24% YoY</a:t></a:r></a:p>
  </p:txBody></p:sp></p:spTree></p:cSld>
</p:sld>''';
      const slide10Xml = '''
<p:sld xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main"
       xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main">
  <p:cSld><p:spTree/></p:cSld>
</p:sld>''';
      const notes1Xml = '''
<p:notes xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main"
         xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main">
  <p:cSld><p:spTree><p:sp><p:txBody>
    <a:p><a:r><a:t>1</a:t></a:r></a:p>
    <a:p><a:r><a:t>Mention APAC expansion</a:t></a:r></a:p>
  </p:txBody></p:sp></p:spTree></p:cSld>
</p:notes>''';
      const rels1Xml = '''
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
  <Relationship Id="rId1"
    Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image"
    Target="../media/image1.png"/>
</Relationships>''';

      final fakePng = Uint8List.fromList([137, 80, 78, 71, 13, 10, 26, 10]);

      // Add slide10 before slide1 to verify numeric sorting.
      final s10Bytes = utf8.encode(slide10Xml);
      archive.addFile(ArchiveFile('ppt/slides/slide10.xml', s10Bytes.length, s10Bytes));

      final s1Bytes = utf8.encode(slide1Xml);
      archive.addFile(ArchiveFile('ppt/slides/slide1.xml', s1Bytes.length, s1Bytes));

      final nBytes = utf8.encode(notes1Xml);
      archive.addFile(
        ArchiveFile('ppt/notesSlides/notesSlide1.xml', nBytes.length, nBytes),
      );

      final rBytes = utf8.encode(rels1Xml);
      archive.addFile(
        ArchiveFile('ppt/slides/_rels/slide1.xml.rels', rBytes.length, rBytes),
      );
      archive.addFile(ArchiveFile('ppt/media/image1.png', fakePng.length, fakePng));

      final zipBytes = Uint8List.fromList(ZipEncoder().encode(archive));
      final parsed = await const PptxParser().parseBytes(zipBytes);

      expect(parsed.slides, hasLength(2));
      expect(parsed.slides.first.slideNumber, 1);
      expect(parsed.slides.first.title, 'Quarterly Review');
      expect(parsed.slides.first.bodyLines, ['Revenue grew 24% YoY']);
      expect(parsed.slides.first.speakerNotes, 'Mention APAC expansion');
      expect(parsed.slides.first.images, hasLength(1));
      expect(parsed.slides.first.images.first, fakePng);

      expect(parsed.slides.last.slideNumber, 10);
      expect(parsed.slides.last.title, 'Slide');
      expect(parsed.slides.last.bodyLines, isEmpty);
    });

    test('throws FileNotFoundFailure or DocumentParseFailure for invalid inputs', () async {
      await expectLater(
        () => const PptxParser().parseFile('/nonexistent/deck.pptx'),
        throwsA(isA<FileNotFoundFailure>()),
      );

      final emptyArchive = Archive()
        ..addFile(ArchiveFile('docProps/app.xml', 4, [60, 120, 47, 62]));
      final emptyZip = Uint8List.fromList(ZipEncoder().encode(emptyArchive));

      await expectLater(
        () => const PptxParser().parseBytes(emptyZip),
        throwsA(isA<DocumentParseFailure>()),
      );
    });
  });
}
