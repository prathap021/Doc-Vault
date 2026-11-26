import 'package:doc_viewer_app/core/constants/supported_formats.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('DocumentFormat.fromPath', () {
    test('recognizes all 12 supported extensions case-insensitively', () {
      expect(DocumentFormat.fromPath('/tmp/report.pdf'), DocumentFormat.pdf);
      expect(DocumentFormat.fromPath('/tmp/letter.DOCX'), DocumentFormat.docx);
      expect(DocumentFormat.fromPath('/tmp/legacy.doc'), DocumentFormat.doc);
      expect(DocumentFormat.fromPath('/tmp/budget.xlsx'), DocumentFormat.xlsx);
      expect(DocumentFormat.fromPath('/tmp/old.xls'), DocumentFormat.xls);
      expect(DocumentFormat.fromPath('/tmp/export.CSV'), DocumentFormat.csv);
      expect(DocumentFormat.fromPath('/tmp/deck.pptx'), DocumentFormat.pptx);
      expect(DocumentFormat.fromPath('/tmp/old_deck.ppt'), DocumentFormat.ppt);
      expect(DocumentFormat.fromPath('/tmp/scan.jpg'), DocumentFormat.jpg);
      expect(DocumentFormat.fromPath('/tmp/photo.jpeg'), DocumentFormat.jpeg);
      expect(DocumentFormat.fromPath('/tmp/screen.PNG'), DocumentFormat.png);
      expect(DocumentFormat.fromPath('/tmp/notes.txt'), DocumentFormat.txt);
    });

    test('returns unknown for unsupported, empty, or trailing-dot paths', () {
      expect(DocumentFormat.fromPath('/tmp/noext'), DocumentFormat.unknown);
      expect(DocumentFormat.fromPath('/tmp/trailing.'), DocumentFormat.unknown);
      expect(DocumentFormat.fromPath('/tmp/archive.zip'), DocumentFormat.unknown);
    });
  });

  group('DocumentFormat.fromExtension and metadata', () {
    test('normalizes leading dot, whitespace, and case', () {
      expect(DocumentFormat.fromExtension('.PDF'), DocumentFormat.pdf);
      expect(DocumentFormat.fromExtension('  docx  '), DocumentFormat.docx);
      expect(DocumentFormat.fromExtension(''), DocumentFormat.unknown);
    });

    test('exposes expected categories, legacy flags, and allExtensions', () {
      // Images are not document types, so the picker no longer offers them.
      expect(DocumentFormat.allExtensions, hasLength(9));
      expect(
        DocumentFormat.allExtensions,
        isNot(anyElement(isIn(['jpg', 'jpeg', 'png']))),
      );
      expect(DocumentFormat.doc.isLegacyBinary, isTrue);
      expect(DocumentFormat.xls.isLegacyBinary, isTrue);
      expect(DocumentFormat.ppt.isLegacyBinary, isTrue);
      expect(DocumentFormat.docx.isLegacyBinary, isFalse);
      expect(DocumentFormat.csv.category, DocumentCategory.spreadsheet);
      expect(DocumentFormat.unknown.category, DocumentCategory.unsupported);
      expect(DocumentFormat.pdf.mimeType, 'application/pdf');
    });
  });

  group('DocumentCategory', () {
    test('lists only document types for the dashboard, without images', () {
      expect(DocumentCategory.documentTypes, [
        DocumentCategory.pdf,
        DocumentCategory.word,
        DocumentCategory.spreadsheet,
        DocumentCategory.presentation,
        DocumentCategory.plainText,
      ]);
      expect(DocumentCategory.image.isDocument, isFalse);
      expect(DocumentCategory.unsupported.isDocument, isFalse);
      expect(DocumentFormat.png.isDocument, isFalse);
      expect(DocumentFormat.docx.isDocument, isTrue);
    });

    test('groups distinct MIME types per document type', () {
      expect(DocumentCategory.pdf.mimeTypes, ['application/pdf']);
      expect(DocumentCategory.word.mimeTypes, [
        'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
        'application/msword',
      ]);
      expect(DocumentCategory.spreadsheet.mimeTypes, hasLength(3));
      expect(DocumentCategory.plainText.mimeTypes, ['text/plain']);
    });
  });
}
