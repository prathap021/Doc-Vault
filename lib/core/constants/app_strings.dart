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

  // Document categories (dashboard types — never extensions)
  static const categoryPdf = 'PDF';
  static const categoryWord = 'Word';
  static const categoryExcel = 'Excel';
  static const categoryPowerPoint = 'PowerPoint';
  static const categoryText = 'Text';
  static const categoryImage = 'Images';
  static const categoryAll = 'All';

  static String documentCountLabel(int count) =>
      count == 1 ? '1 file' : '$count files';

  // Navigation
  static const navHome = 'Home';
  static const navHistory = 'History';
  static const navSettings = 'Settings';

  // Home Screen
  static const historyTooltip = 'Document history';
  static const setAsDefaultTooltip = 'Set as default viewer';
  static const setAsDefaultDialogTitle = 'Open documents with Doc Vault';
  static const setAsDefaultDialogMessage =
      'Make Doc Vault the default app so PDF, Word, Excel, PowerPoint and text '
      'documents open here straight from your files, email, and downloads.';
  static const setAsDefaultBenefitOffline = 'Every document stays available offline';
  static const setAsDefaultBenefitPassword = 'Unlock password-protected files';
  static const setAsDefaultBenefitFast = 'Opens instantly, no account needed';
  static const setAsDefaultAction = 'Set as default';
  static const notNowAction = 'Not now';
  static const setUpAction = 'Set up';
  static const dismissAction = 'Dismiss';
  static const defaultBannerTitle = 'Make Doc Vault your default';
  static String defaultBannerSubtitle(int done, int total) => done == 0
      ? 'Open documents here automatically from any app.'
      : 'Default for $done of $total document types. Finish setup to open the rest here.';
  static const setAsDefaultSettingsOpened =
      'Opened system settings. Choose Doc Vault for your documents.';
  static const setAsDefaultManualInstructions =
      'Open any document from your files app, choose "Open with", pick Doc '
      'Vault and select "Always".';
  static const clearRecentTooltip = 'Clear recent documents';
  static const clearRecentConfirmTitle = 'Clear recent documents?';
  static const clearRecentConfirmMessage =
      'This removes every document from Doc Vault, including offline copies. '
      'The original files are not deleted.';
  static const clearAction = 'Clear';
  static const clearSearchTooltip = 'Clear search';
  static const openFileLabel = 'Open document';
  static const homeHeadline = 'Your documents';
  static String homeSummary(int total, int offline) => total == 0
      ? 'Open a document to get started'
      : '$total ${total == 1 ? 'document' : 'documents'} • $offline available offline';
  static const homeSearchHint = 'Search documents';
  static const documentTypesSection = 'Document types';
  static const recentSection = 'Recent documents';
  static const viewAllAction = 'View all';
  static const removeAction = 'Remove';
  static const filterAll = 'All';
  static const filterOffline = 'Offline';
  static const filterPdf = categoryPdf;
  static const filterWord = categoryWord;
  static const filterExcelCsv = categoryExcel;
  static const filterSlides = categoryPowerPoint;
  static const filterText = categoryText;
  static const emptyStateTitle = 'Open your first document';
  static const emptyStateSubtitle =
      'PDF, Word, Excel, PowerPoint and text documents open right here, '
      'even offline and when they are password protected.';
  static const browseDeviceFilesLabel = 'Browse documents';
  static String emptyCategoryTitle(String category) => 'No $category documents';
  static const emptyCategorySubtitle =
      'Documents of this type will appear here once you open them.';
  static const noSearchResultsTitle = 'No matching documents';
  static const noSearchResultsSubtitle = 'Try a different name or document type.';

  static String fileNotFoundMessage(String path) =>
      'File no longer exists at: $path';

  // Settings Screen
  static const settingsTitle = 'Settings';
  static const appearanceSection = 'Appearance';
  static const themeSystem = 'System';
  static const themeLight = 'Light';
  static const themeDark = 'Dark';
  static const defaultAppSection = 'Default app';
  static const defaultAppTileTitle = 'Default document app';
  static const supportedDocumentsSection = 'Supported documents';
  static const supportedDocumentsSubtitle =
      'Password-protected PDF and Office documents are unlocked on your device.';
  static const aboutSection = 'About';
  static const aboutDescription =
      'Doc Vault keeps a private, offline copy of every document you open. '
      'Nothing is uploaded.';

  // Default App Screen
  static const defaultAppsTitle = 'Default app';
  static const defaultAppsHeadline = 'Open documents with Doc Vault';
  static const defaultAppsAndroidBody =
      'Android asks you to confirm each document type. When the system sheet '
      'appears, choose Doc Vault and tap "Always".';
  static const defaultAppsLinuxBody =
      'Doc Vault registers itself with your desktop so documents open here '
      'when you double-click them in your file manager.';
  static const defaultAppsManualBody =
      'This platform lets only you choose default apps. Follow the steps below '
      'once for each document type.';
  static const setAllAsDefaultAction = 'Set as default for all';
  static const setDefaultAction = 'Set';
  static const continueAction = 'Continue';
  static const openSystemSettingsAction = 'Open system settings';
  static const defaultStatusThisApp = 'Opens with Doc Vault';
  static const defaultStatusNotSet = 'No default app yet';
  static const defaultStatusUnknown = 'Status unavailable';
  static String defaultStatusOtherApp(String app) => 'Opens with $app';
  static String defaultStatusPartial(int done, int total) =>
      'Doc Vault opens $done of $total formats';
  static String defaultProgressLabel(int done, int total) =>
      '$done of $total document types';
  static const defaultAllSetLabel = 'Doc Vault is your default document app';
  static String defaultSummary(int done, int total) => done == total
      ? 'Default for all document types'
      : done == 0
          ? 'Not set as default'
          : 'Default for $done of $total document types';
  static const defaultSummaryUnknown = 'Choose Doc Vault when opening a document';
  static const defaultChooserShown =
      'Choose Doc Vault, then tap "Always".';
  static String defaultOtherAppSettingsOpened(String app) =>
      '$app opens these files right now. Tap "Open by default", then '
      '"Clear defaults", and come back to finish.';
  static const defaultOtherAppSettingsOpenedGeneric =
      'Another app opens these files right now. Tap "Open by default", then '
      '"Clear defaults", and come back to finish.';
  static const defaultApplied = 'Doc Vault is now the default.';
  static const defaultAlreadySet = 'Doc Vault is already the default.';
  static const manualStepsTitle = 'How to set it up';
  static const manualStepsIos = [
    'Open the Files app and tap any document.',
    'Tap the Share button and choose Doc Vault.',
    'Doc Vault keeps an offline copy so it opens faster next time.',
  ];
  static const manualStepsMac = [
    'In Finder, select any document and choose File > Get Info.',
    'Under "Open with", choose Doc Vault.',
    'Click "Change All" to use Doc Vault for every document of that type.',
  ];
  static const manualStepsWindows = [
    'Right-click any document and choose "Open with" > "Choose another app".',
    'Select Doc Vault.',
    'Tick "Always use this app", then click OK.',
  ];
  static const manualStepsGeneric = [
    'Open any document from your files app.',
    'Choose "Open with" and pick Doc Vault.',
    'Select "Always" so the document type opens here every time.',
  ];

  // History Screen
  static const historyTitle = 'History';
  static const historySearchHint = 'Search by name or type';
  static const clearHistoryTooltip = 'Clear history';
  static const historyToday = 'Today';
  static const historyYesterday = 'Yesterday';
  static const historyThisWeek = 'Earlier this week';
  static const historyEarlier = 'Older';
  static const historyEmptyTitle = 'Nothing here yet';
  static const historyEmptySubtitle =
      'Documents you open are kept locally for offline viewing and listed here.';
  static const historyNoMatchesTitle = 'No matching documents';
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
  static const pinnedTooltip = 'Pinned';
  static const moreActionsTooltip = 'More actions';
  static const unpinAction = 'Unpin';
  static const pinAction = 'Pin to top';
  static const removeFromRecentsAction = 'Remove from recents';

  static String tileSubtitle(String type, String size, String when) =>
      '$type • $size • $when';

  // Relative time
  static const justNow = 'Just now';
  static String minutesAgo(int m) => '$m min ago';
  static String hoursAgo(int h) => '$h h ago';
  static const yesterday = 'Yesterday';
  static String daysAgo(int d) => '$d days ago';
  static const monthAbbreviations = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];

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
  static const fileDetailsTitle = 'Document details';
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
  static const passwordRequiredTitle = 'Password required';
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
  static const documentLockedTitle = 'This document is locked';
  static const documentLockedSubtitle =
      'Enter its password to unlock it. Decryption happens on this device and '
      'the password is never stored.';
  static const legacyEncryptedUnsupportedCipher =
      'This legacy file uses an older cipher that can only be decrypted by '
      'your device\'s native viewer. Tap Open in System App and enter its password there.';
  static const documentUnlockedBanner =
      'Password verified. Tap Open in System App to view this legacy file.';

  static String enterPasswordPrompt(String fileName) =>
      '"$fileName" is protected. Enter its password to open it.';
  static const passwordNeverStoredNote = 'Your password stays on this device.';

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
