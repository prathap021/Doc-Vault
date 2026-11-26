abstract final class AppStrings {
  // App & Theme
  static const appTitle = 'Doc Vault';
  static const switchToDarkModeTooltip = 'Switch to dark mode';
  static const switchToLightModeTooltip = 'Switch to light mode';

  // Format Labels
  static const formatPdf = 'PDF';
  static const formatWord = 'Word';
  static const formatWordLegacy = 'Word (Legacy)';
  static const formatExcel = 'Excel';
  static const formatExcelLegacy = 'Excel (Legacy)';
  static const formatCsv = 'CSV';
  static const formatPowerPoint = 'PowerPoint';
  static const formatPowerPointLegacy = 'PowerPoint (Legacy)';
  static const formatJpegImage = 'JPEG Image';
  static const formatPngImage = 'PNG Image';
  static const formatPlainText = 'Plain Text';
  static const formatUnknown = 'Unknown';

  // Home Screen
  static const historyTooltip = 'Document history';
  static const setAsDefaultTooltip = 'Set as default viewer';
  static const setAsDefaultDialogTitle = 'Set Doc Vault as Default Viewer?';
  static const setAsDefaultDialogMessage =
      'Open PDF, Word, Excel, PowerPoint, images, and text documents directly '
      'in Doc Vault with automatic offline access.';
  static const setAsDefaultAction = 'Set as Default';
  static const notNowAction = 'Not Now';
  static const setAsDefaultSettingsOpened =
      'Opened system default app settings. Choose Doc Vault for your document types.';
  static const setAsDefaultManualInstructions =
      'To set Doc Vault as default, select a document in Files/Finder, choose '
      '"Open With" (or Get Info > Change All), and select Doc Vault.';
  static const clearRecentTooltip = 'Clear recent files';
  static const clearSearchTooltip = 'Clear search';
  static const openFileLabel = 'Open File';
  static const homeSearchHint = 'Search recent documents or extensions...';
  static const removeAction = 'Remove';
  static const filterAll = 'All';
  static const filterOffline = 'Offline';
  static const filterPdf = 'PDF';
  static const filterWord = 'Word';
  static const filterExcelCsv = 'Excel/CSV';
  static const filterSlides = 'Slides';
  static const filterImages = 'Images';
  static const filterText = 'Text';
  static const emptyStateTitle = 'Open Any Document';
  static const emptyStateSubtitle =
      'Supports PDF, Word (.docx/.doc), Excel (.xlsx/.xls/.csv), '
      'PowerPoint (.pptx/.ppt), Images (.jpg/.jpeg/.png), and Plain Text (.txt).';
  static const browseDeviceFilesLabel = 'Browse Device Files';

  static String fileNotFoundMessage(String path) =>
      'File no longer exists at: $path';

  // History Screen
  static const historyTitle = 'History';
  static const historySearchHint = 'Search history by name, type, or extension...';
  static const clearHistoryTooltip = 'Clear history';
  static const historyEmptyTitle = 'No Document History Yet';
  static const historyEmptySubtitle =
      'Documents you open are kept locally for offline viewing and listed here.';
  static const historyNoMatchesTitle = 'No Matching Documents';
  static const historyNoMatchesSubtitle =
      'Try adjusting your search query or filters.';
  static const offlineBadgeLabel = 'Offline';

  static String historySummary(int totalCount, int offlineCount) =>
      '$totalCount ${totalCount == 1 ? 'document' : 'documents'} • '
      '$offlineCount cached offline';

  // Recent File Tile
  static const fileBadgeFallback = 'FILE';
  static const unpinTooltip = 'Unpin';
  static const pinToTopTooltip = 'Pin to top';
  static const removeFromRecentsTooltip = 'Remove from recents';
  static const offlineAvailableTooltip = 'Available offline';

  // Router & Errors
  static const documentNotProvidedError = 'No document was selected for viewing.';
  static const sharedPrefsOverrideError =
      'SharedPreferences must be overridden in main()';
  static const noSystemViewerFound =
      'No compatible system viewer was found for this file.';
  static const noSlidesFoundInPptx =
      'No slides found inside the .pptx archive.';
  static const failedToParsePptx = 'Failed to parse .pptx presentation.';
  static const defaultSheetName = 'Sheet1';
  static const defaultSlideTitle = 'Slide';

  static const fileCouldNotBeFoundPrefix = 'The file could not be found at: ';
  static const unsupportedFileExtensionPrefix = 'Unsupported file extension: .';

  static String failedToParseSpreadsheet(bool isCsv) =>
      'Failed to parse ${isCsv ? 'CSV' : 'Excel'} spreadsheet.';

  // Document Viewer Screen
  static const shareTooltip = 'Share';
  static const openExternalTooltip = 'Open in system app';
  static const fileInfoTooltip = 'File info';
  static const fileDetailsTitle = 'File Details';
  static const infoLabelName = 'Name';
  static const infoLabelFormat = 'Format';
  static const infoLabelExtension = 'Extension';
  static const infoLabelSize = 'Size';
  static const infoLabelOffline = 'Offline';
  static const infoLabelOfflineReady = 'Saved locally for offline viewing';
  static const infoLabelOfflineUnavailable = 'Original file only';
  static const infoLabelOfflinePath = 'Offline Copy';
  static const infoLabelPath = 'Path';

  static String unableToShareMessage(Object error) =>
      'Unable to share file: $error';

  static String unableToOpenExternalMessage(Object error) =>
      'Unable to open externally: $error';

  static String documentSubtitle(String label, String formattedSize) =>
      '$label • $formattedSize';

  // Text Document View
  static const largeFilePreviewBanner =
      'Large file preview: showing the first 20 MB for smooth performance.';
  static const filterLinesHint = 'Filter lines...';
  static const toggleLineNumbersTooltip = 'Toggle line numbers';
  static const toggleMonospaceTooltip = 'Toggle monospace font';

  static String failedToReadText(Object error) =>
      'Failed to read text file: $error';

  static String linesCountLabel(int count) => '$count lines';

  // Spreadsheet Document View
  static const parsingSpreadsheetLabel = 'Parsing spreadsheet in background...';
  static const noRowsToDisplay = 'No rows to display.';

  static String failedToLoadSpreadsheet(Object error) =>
      'Failed to load spreadsheet: $error';

  static String filterRowsHint(String sheetName) =>
      'Filter rows in $sheetName...';

  // PPTX Document View
  static const extractingSlidesLabel = 'Extracting slides in background...';
  static const openInSystemViewerLabel = 'Open in System Viewer';
  static const speakerNotesLabel = 'Speaker Notes';
  static const bulletPrefix = '•  ';

  static String couldNotParsePptx(Object error) =>
      'Could not parse PowerPoint file: $error';

  static String slideTabLabel(int number) => 'Slide $number';

  static String slideHeaderLabel(int number) => 'SLIDE $number';

  // PDF Document View
  static const previousPageTooltip = 'Previous page';
  static const nextPageTooltip = 'Next page';
  static const zoomOutTooltip = 'Zoom out';
  static const zoomInTooltip = 'Zoom in';
  static const pdfSearchHint = 'Search in PDF...';
  static const previousMatchTooltip = 'Previous match';
  static const nextMatchTooltip = 'Next match';
  static const matchCaseTooltip = 'Match case';
  static const noMatchesFoundLabel = 'No matches';

  static String searchMatchesCount(int current, int total) =>
      '$current / $total';

  static String couldNotRenderPdf(Object error) =>
      'Could not render PDF: $error';

  static String pageIndicator(int current, int total) =>
      'Page $current / $total';

  // Document Password & Protection
  static const passwordRequiredTitle = 'Password Protected Document';
  static const passwordFieldLabel = 'Password';
  static const passwordFieldHint = 'Enter document password';
  static const showPasswordTooltip = 'Show password';
  static const hidePasswordTooltip = 'Hide password';
  static const unlockDocumentAction = 'Unlock';
  static const enterPasswordAction = 'Enter Password';
  static const cancelAction = 'Cancel';
  static const incorrectPasswordMessage =
      'Incorrect password. Please try again.';
  static const emptyPasswordMessage = 'Please enter a password.';
  static const decryptingDocumentLabel =
      'Verifying password and unlocking document...';
  static const documentLockedTitle = 'This Document is Password Protected';
  static const documentLockedSubtitle =
      'Enter the password to decrypt and view this document safely offline in Doc Vault.';
  static const legacyEncryptedUnsupportedCipher =
      'This legacy file uses an older cipher that can only be decrypted by '
      'your device\'s native viewer. Tap Open in System App and enter its password there.';
  static const documentUnlockedBanner =
      'Password verified. Tap Open in System App to view this legacy file.';

  static String enterPasswordPrompt(String fileName) =>
      'Enter the password to unlock "$fileName".';

  // DOCX Document View
  static const docxFlowModeLabel = 'Flow';
  static const docxPrintModeLabel = 'Print';
  static const hideSearchTooltip = 'Hide search';
  static const searchInDocumentTooltip = 'Search in document';

  // Image Document View
  static const rotateLeftTooltip = 'Rotate 90° left';
  static const rotateRightTooltip = 'Rotate 90° right';
  static const resetZoomLabel = 'Reset Zoom';

  static String unableToDecodeImage(Object error) =>
      'Unable to decode image: $error';

  // Legacy Format View
  static const openingLabel = 'Opening...';
  static const openInSystemAppLabel = 'Open in System App';

  static String legacyFormatTitle(String extUpper) =>
      'Legacy .$extUpper Binary Format';

  static String legacyFormatDescription(String extUpper) =>
      'Older .$extUpper files use a proprietary binary format. '
      'Open this file directly with your device\'s native viewer '
      '(QuickLook on iOS/macOS or Office/Docs on Android).';
}
