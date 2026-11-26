import 'package:flutter/material.dart';

import 'app_strings.dart';

/// High-level document families shown to the user. The dashboard groups files
/// by these types and never surfaces raw file extensions.
enum DocumentCategory {
  pdf(
    label: AppStrings.categoryPdf,
    icon: Icons.picture_as_pdf_rounded,
    accentColor: Color(0xFFE5484D),
  ),
  word(
    label: AppStrings.categoryWord,
    icon: Icons.description_rounded,
    accentColor: Color(0xFF2F6FED),
  ),
  spreadsheet(
    label: AppStrings.categoryExcel,
    icon: Icons.table_chart_rounded,
    accentColor: Color(0xFF1F9D55),
  ),
  presentation(
    label: AppStrings.categoryPowerPoint,
    icon: Icons.slideshow_rounded,
    accentColor: Color(0xFFE8710A),
  ),
  image(
    label: AppStrings.categoryImage,
    icon: Icons.image_rounded,
    accentColor: Color(0xFF8E4EC6),
  ),
  plainText(
    label: AppStrings.categoryText,
    icon: Icons.article_rounded,
    accentColor: Color(0xFF5B6B7F),
  ),
  unsupported(
    label: AppStrings.formatUnknown,
    icon: Icons.insert_drive_file_rounded,
    accentColor: Color(0xFF757575),
  );

  const DocumentCategory({
    required this.label,
    required this.icon,
    required this.accentColor,
  });

  final String label;
  final IconData icon;
  final Color accentColor;

  /// The document families Doc Vault supports, in dashboard order.
  static const List<DocumentCategory> documentTypes = [
    pdf,
    word,
    spreadsheet,
    presentation,
    plainText,
  ];

  /// Images are still rendered for legacy history entries, but they are not a
  /// document type: they are excluded from the picker, OS registration, and
  /// the dashboard.
  bool get isDocument => documentTypes.contains(this);

  List<DocumentFormat> get formats => [
        for (final format in DocumentFormat.values)
          if (format.category == this) format,
      ];

  /// Distinct MIME types for this family, used for default-app registration.
  List<String> get mimeTypes => formats.map((f) => f.mimeType).toSet().toList();
}

enum DocumentFormat {
  pdf(
    extension: 'pdf',
    label: AppStrings.formatPdf,
    category: DocumentCategory.pdf,
    mimeType: 'application/pdf',
    isLegacyBinary: false,
    accentColor: Color(0xFFE5484D),
    icon: Icons.picture_as_pdf_rounded,
  ),
  docx(
    extension: 'docx',
    label: AppStrings.formatWord,
    category: DocumentCategory.word,
    mimeType:
        'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
    isLegacyBinary: false,
    accentColor: Color(0xFF2F6FED),
    icon: Icons.description_rounded,
  ),
  doc(
    extension: 'doc',
    label: AppStrings.formatWordLegacy,
    category: DocumentCategory.word,
    mimeType: 'application/msword',
    isLegacyBinary: true,
    accentColor: Color(0xFF2559C7),
    icon: Icons.description_outlined,
  ),
  xlsx(
    extension: 'xlsx',
    label: AppStrings.formatExcel,
    category: DocumentCategory.spreadsheet,
    mimeType:
        'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    isLegacyBinary: false,
    accentColor: Color(0xFF1F9D55),
    icon: Icons.table_chart_rounded,
  ),
  xls(
    extension: 'xls',
    label: AppStrings.formatExcelLegacy,
    category: DocumentCategory.spreadsheet,
    mimeType: 'application/vnd.ms-excel',
    isLegacyBinary: true,
    accentColor: Color(0xFF17804A),
    icon: Icons.table_chart_outlined,
  ),
  csv(
    extension: 'csv',
    label: AppStrings.formatCsv,
    category: DocumentCategory.spreadsheet,
    mimeType: 'text/csv',
    isLegacyBinary: false,
    accentColor: Color(0xFF0F8B7E),
    icon: Icons.grid_on_rounded,
  ),
  pptx(
    extension: 'pptx',
    label: AppStrings.formatPowerPoint,
    category: DocumentCategory.presentation,
    mimeType:
        'application/vnd.openxmlformats-officedocument.presentationml.presentation',
    isLegacyBinary: false,
    accentColor: Color(0xFFE8710A),
    icon: Icons.slideshow_rounded,
  ),
  ppt(
    extension: 'ppt',
    label: AppStrings.formatPowerPointLegacy,
    category: DocumentCategory.presentation,
    mimeType: 'application/vnd.ms-powerpoint',
    isLegacyBinary: true,
    accentColor: Color(0xFFC75A08),
    icon: Icons.slideshow_outlined,
  ),
  jpg(
    extension: 'jpg',
    label: AppStrings.formatJpegImage,
    category: DocumentCategory.image,
    mimeType: 'image/jpeg',
    isLegacyBinary: false,
    accentColor: Color(0xFF7B1FA2),
    icon: Icons.image_rounded,
  ),
  jpeg(
    extension: 'jpeg',
    label: AppStrings.formatJpegImage,
    category: DocumentCategory.image,
    mimeType: 'image/jpeg',
    isLegacyBinary: false,
    accentColor: Color(0xFF7B1FA2),
    icon: Icons.image_rounded,
  ),
  png(
    extension: 'png',
    label: AppStrings.formatPngImage,
    category: DocumentCategory.image,
    mimeType: 'image/png',
    isLegacyBinary: false,
    accentColor: Color(0xFF6A1B9A),
    icon: Icons.image_rounded,
  ),
  txt(
    extension: 'txt',
    label: AppStrings.formatPlainText,
    category: DocumentCategory.plainText,
    mimeType: 'text/plain',
    isLegacyBinary: false,
    accentColor: Color(0xFF5B6B7F),
    icon: Icons.article_rounded,
  ),
  unknown(
    extension: '',
    label: AppStrings.formatUnknown,
    category: DocumentCategory.unsupported,
    mimeType: 'application/octet-stream',
    isLegacyBinary: false,
    accentColor: Color(0xFF757575),
    icon: Icons.insert_drive_file_rounded,
  );

  const DocumentFormat({
    required this.extension,
    required this.label,
    required this.category,
    required this.mimeType,
    required this.isLegacyBinary,
    required this.accentColor,
    required this.icon,
  });

  final String extension;
  final String label;
  final DocumentCategory category;
  final String mimeType;
  final bool isLegacyBinary;
  final Color accentColor;
  final IconData icon;

  /// Formats that count as documents (everything except images/unknown).
  static final List<DocumentFormat> documentFormats = [
    for (final format in values)
      if (format.category.isDocument) format,
  ];

  /// Extensions offered by the file picker: document formats only.
  static final List<String> allExtensions = [
    for (final format in documentFormats) format.extension,
  ];

  bool get isDocument => category.isDocument;

  static DocumentFormat fromExtension(String ext) {
    final normalized = ext.replaceFirst('.', '').trim().toLowerCase();
    for (final format in DocumentFormat.values) {
      if (format != DocumentFormat.unknown && format.extension == normalized) {
        return format;
      }
    }
    return DocumentFormat.unknown;
  }

  static DocumentFormat fromPath(String filePath) {
    final dotIndex = filePath.lastIndexOf('.');
    if (dotIndex == -1 || dotIndex == filePath.length - 1) {
      return DocumentFormat.unknown;
    }
    return fromExtension(filePath.substring(dotIndex + 1));
  }
}
