import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/constants/supported_formats.dart';
import '../../../../core/services/default_document_handler_service.dart';
import '../../../../core/services/linux_default_document_handler_service.dart';
import 'home_providers.dart';

/// Command-line arguments passed to `main`. Desktop platforms deliver
/// "Open with Doc Vault" documents this way. Overridden in `main()`.
final launchArgumentsProvider = Provider<List<String>>((ref) => const []);

final defaultDocumentHandlerServiceProvider =
    Provider<DefaultDocumentHandlerService>((ref) {
  // defaultTargetPlatform (not dart:io Platform) so widget tests, which run
  // as Android, never shell out to the host's xdg-mime.
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.linux) {
    return LinuxDefaultDocumentHandlerService();
  }
  return const DefaultDocumentHandlerService();
});

// First-run prompt & dashboard banner

class DefaultViewerPromptState {
  const DefaultViewerPromptState({
    required this.hasHandledPrompt,
    required this.isBannerDismissed,
  });

  final bool hasHandledPrompt;
  final bool isBannerDismissed;

  bool get shouldShowInstallPrompt => !hasHandledPrompt;

  DefaultViewerPromptState copyWith({
    bool? hasHandledPrompt,
    bool? isBannerDismissed,
  }) {
    return DefaultViewerPromptState(
      hasHandledPrompt: hasHandledPrompt ?? this.hasHandledPrompt,
      isBannerDismissed: isBannerDismissed ?? this.isBannerDismissed,
    );
  }
}

class DefaultViewerPromptNotifier extends Notifier<DefaultViewerPromptState> {
  static const handledKey = 'doc_vault_default_prompt_handled_v1';
  static const bannerDismissedKey = 'doc_vault_default_banner_dismissed_v1';

  @override
  DefaultViewerPromptState build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    return DefaultViewerPromptState(
      hasHandledPrompt: prefs.getBool(handledKey) ?? false,
      isBannerDismissed: prefs.getBool(bannerDismissedKey) ?? false,
    );
  }

  Future<void> dismissPrompt() async {
    await ref.read(sharedPreferencesProvider).setBool(handledKey, true);
    state = state.copyWith(hasHandledPrompt: true);
  }

  Future<void> dismissBanner() async {
    await ref.read(sharedPreferencesProvider).setBool(bannerDismissedKey, true);
    state = state.copyWith(isBannerDismissed: true);
  }
}

final defaultViewerPromptProvider =
    NotifierProvider<DefaultViewerPromptNotifier, DefaultViewerPromptState>(
  DefaultViewerPromptNotifier.new,
);

// Default-app status per document type

class CategoryDefaultStatus {
  const CategoryDefaultStatus({
    required this.category,
    required this.byMimeType,
  });

  final DocumentCategory category;
  final Map<String, DefaultAppInfo> byMimeType;

  int get total => byMimeType.length;

  int get defaultCount => byMimeType.values
      .where((i) => i.status == DefaultAppStatus.thisApp)
      .length;

  bool get isDefault => total > 0 && defaultCount == total;

  bool get isPartial => defaultCount > 0 && !isDefault;

  bool get isUnknown =>
      byMimeType.values.every((i) => i.status == DefaultAppStatus.unknown);

  /// Name of the app currently opening this type instead of Doc Vault.
  String? get otherAppName => byMimeType.values
      .where((i) => i.status == DefaultAppStatus.otherApp)
      .map((i) => i.appName)
      .whereType<String>()
      .firstOrNull;

  bool get hasOtherApp => byMimeType.values
      .any((i) => i.status == DefaultAppStatus.otherApp);

  List<String> get pendingMimeTypes => [
        for (final entry in byMimeType.entries)
          if (entry.value.status != DefaultAppStatus.thisApp) entry.key,
      ];
}

class DefaultAppsState {
  const DefaultAppsState(this.categories);

  final List<CategoryDefaultStatus> categories;

  /// False when the platform cannot report defaults at all.
  bool get canDetect => categories.any((c) => !c.isUnknown);

  int get defaultCategoryCount => categories.where((c) => c.isDefault).length;

  bool get isAllDefault =>
      canDetect && categories.every((c) => c.isDefault);

  List<String> get pendingMimeTypes =>
      [for (final c in categories) ...c.pendingMimeTypes];

  DefaultAppStatus? statusOf(String mimeType) {
    for (final c in categories) {
      final info = c.byMimeType[mimeType];
      if (info != null) return info.status;
    }
    return null;
  }

  CategoryDefaultStatus? categoryFor(String mimeType) {
    for (final c in categories) {
      if (c.byMimeType.containsKey(mimeType)) return c;
    }
    return null;
  }
}

class DefaultAppsNotifier extends AsyncNotifier<DefaultAppsState> {
  /// MIME type whose system chooser is open while guided setup runs.
  String? _awaitingMimeType;
  bool _guided = false;
  bool _refreshing = false;

  DefaultDocumentHandlerService get _service =>
      ref.read(defaultDocumentHandlerServiceProvider);

  static List<String> get allMimeTypes => [
        for (final c in DocumentCategory.documentTypes) ...c.mimeTypes,
      ];

  @override
  Future<DefaultAppsState> build() => _load();

  Future<DefaultAppsState> _load() async {
    final infos = await _service.queryDefaultApps(allMimeTypes);
    return DefaultAppsState([
      for (final category in DocumentCategory.documentTypes)
        CategoryDefaultStatus(
          category: category,
          byMimeType: {
            for (final mime in category.mimeTypes)
              mime: infos[mime] ?? const DefaultAppInfo.unknown(),
          },
        ),
    ]);
  }

  /// Re-reads statuses (called when the app resumes from a system sheet or
  /// settings page) and advances guided setup if the user picked Doc Vault.
  Future<void> refresh() async {
    if (_refreshing) return;
    _refreshing = true;
    try {
      final next = await AsyncValue.guard(_load);
      state = next;
      final awaited = _awaitingMimeType;
      if (_guided && awaited != null) {
        _awaitingMimeType = null;
        if (next.valueOrNull?.statusOf(awaited) == DefaultAppStatus.thisApp) {
          await _continueGuidedSetup();
        } else {
          // User cancelled or chose another app: stop instead of nagging.
          _guided = false;
        }
      }
    } finally {
      _refreshing = false;
    }
  }

  Future<SetDefaultOutcome> setDefaultFor(DocumentCategory category) async {
    _guided = false;
    _awaitingMimeType = null;
    final current = await future;
    final status = current.categories
        .where((c) => c.category == category)
        .firstOrNull;
    final pending = status?.pendingMimeTypes ?? category.mimeTypes;
    if (pending.isEmpty) return SetDefaultOutcome.alreadyDefault;
    final outcome = await _service.setAsDefault(pending);
    if (outcome == SetDefaultOutcome.applied) await refresh();
    return outcome;
  }

  /// Linux registers everything at once. Android confirms each type, so the
  /// next system sheet opens automatically each time the user picks Doc Vault.
  Future<SetDefaultOutcome> setDefaultForAll() async {
    final current = await future;
    if (_service.appliesAllAtOnce || !current.canDetect) {
      final pending = current.canDetect ? current.pendingMimeTypes : allMimeTypes;
      if (pending.isEmpty) return SetDefaultOutcome.alreadyDefault;
      final outcome = await _service.setAsDefault(pending);
      if (outcome == SetDefaultOutcome.applied) await refresh();
      return outcome;
    }
    _guided = true;
    return _continueGuidedSetup();
  }

  Future<SetDefaultOutcome> _continueGuidedSetup() async {
    final pending = state.valueOrNull?.pendingMimeTypes ?? const <String>[];
    if (pending.isEmpty) {
      _guided = false;
      return SetDefaultOutcome.alreadyDefault;
    }
    final mime = pending.first;
    final outcome = await _service.setAsDefault([mime]);
    if (outcome == SetDefaultOutcome.chooserShown) {
      _awaitingMimeType = mime;
    } else {
      _guided = false;
    }
    return outcome;
  }
}

final defaultAppsProvider =
    AsyncNotifierProvider<DefaultAppsNotifier, DefaultAppsState>(
  DefaultAppsNotifier.new,
);
