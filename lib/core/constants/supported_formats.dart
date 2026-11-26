import 'package:flutter/material.dart';

import 'app_strings.dart';

enum DocumentCategory {
  pdf,
  word,
  spreadsheet,
  presentation,
  image,
  plainText,
  unsupported,
}

enum DocumentFormat {
  pdf(
    extension: 'pdf',
    label: AppStrings.formatPdf,
    category: DocumentCategory.pdf,
    mimeType: 'application/pdf',
    isLegacyBinary: false,
    accentColor: Color(0xFFD32F2F),
    icon: Icons.picture_as_pdf_rounded,
  ),
  docx(
    extension: 'docx',
    label: AppStrings.formatWord,
    category: DocumentCategory.word,
    mimeType:
        'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
    isLegacyBinary: false,
    accentColor: Color(0xFF1976D2),
    icon: Icons.description_rounded,
  ),
  doc(
    extension: 'doc',
    label: AppStrings.formatWordLegacy,
    category: DocumentCategory.word,
    mimeType: 'application/msword',
    isLegacyBinary: true,
    accentColor: Color(0xFF1565C0),
    icon: Icons.description_outlined,
  ),
  xlsx(
    extension: 'xlsx',
    label: AppStrings.formatExcel,
    category: DocumentCategory.spreadsheet,
    mimeType:
        'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    isLegacyBinary: false,
    accentColor: Color(0xFF2E7D32),
    icon: Icons.table_chart_rounded,
  ),
  xls(
    extension: 'xls',
    label: AppStrings.formatExcelLegacy,
    category: DocumentCategory.spreadsheet,
    mimeType: 'application/vnd.ms-excel',
    isLegacyBinary: true,
    accentColor: Color(0xFF1B5E20),
    icon: Icons.table_chart_outlined,
  ),
  csv(
    extension: 'csv',
    label: AppStrings.formatCsv,
    category: DocumentCategory.spreadsheet,
    mimeType: 'text/csv',
    isLegacyBinary: false,
    accentColor: Color(0xFF00796B),
    icon: Icons.grid_on_rounded,
  ),
  pptx(
    extension: 'pptx',
    label: AppStrings.formatPowerPoint,
    category: DocumentCategory.presentation,
    mimeType:
        'application/vnd.openxmlformats-officedocument.presentationml.presentation',
    isLegacyBinary: false,
    accentColor: Color(0xFFE65100),
    icon: Icons.slideshow_rounded,
  ),
  ppt(
    extension: 'ppt',
    label: AppStrings.formatPowerPointLegacy,
    category: DocumentCategory.presentation,
    mimeType: 'application/vnd.ms-powerpoint',
    isLegacyBinary: true,
    accentColor: Color(0xFFBF360C),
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
    accentColor: Color(0xFF455A64),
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

  static const List<String> allExtensions = [
    'pdf',
    'docx',
    'doc',
    'xlsx',
    'xls',
    'csv',
    'pptx',
    'ppt',
    'jpg',
    'jpeg',
    'png',
    'txt',
  ];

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
