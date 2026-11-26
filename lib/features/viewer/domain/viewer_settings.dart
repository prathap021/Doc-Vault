class TextViewerSettings {
  const TextViewerSettings({
    this.fontSize = 14.0,
    this.useMonospace = true,
    this.showLineNumbers = true,
    this.wrapLines = true,
  });

  final double fontSize;
  final bool useMonospace;
  final bool showLineNumbers;
  final bool wrapLines;

  TextViewerSettings copyWith({
    double? fontSize,
    bool? useMonospace,
    bool? showLineNumbers,
    bool? wrapLines,
  }) {
    return TextViewerSettings(
      fontSize: fontSize ?? this.fontSize,
      useMonospace: useMonospace ?? this.useMonospace,
      showLineNumbers: showLineNumbers ?? this.showLineNumbers,
      wrapLines: wrapLines ?? this.wrapLines,
    );
  }
}
