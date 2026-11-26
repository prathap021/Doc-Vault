import 'dart:typed_data';

class ParsedSlide {
  const ParsedSlide({
    required this.slideNumber,
    required this.title,
    required this.bodyLines,
    required this.speakerNotes,
    required this.images,
  });

  final int slideNumber;
  final String title;
  final List<String> bodyLines;
  final String speakerNotes;
  final List<Uint8List> images;
}

class ParsedPresentation {
  const ParsedPresentation({
    required this.slides,
  });

  final List<ParsedSlide> slides;
}
