import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/services/default_document_handler_service.dart';
import 'home_providers.dart';

final defaultDocumentHandlerServiceProvider =
    Provider<DefaultDocumentHandlerService>(
  (ref) => const DefaultDocumentHandlerService(),
);

class DefaultViewerPromptState {
  const DefaultViewerPromptState({
    required this.hasHandledPrompt,
    required this.isDefaultConfigured,
  });

  final bool hasHandledPrompt;
  final bool isDefaultConfigured;

  bool get shouldShowInstallPrompt => !hasHandledPrompt;

  DefaultViewerPromptState copyWith({
    bool? hasHandledPrompt,
    bool? isDefaultConfigured,
  }) {
    return DefaultViewerPromptState(
      hasHandledPrompt: hasHandledPrompt ?? this.hasHandledPrompt,
      isDefaultConfigured: isDefaultConfigured ?? this.isDefaultConfigured,
    );
  }
}

class DefaultViewerPromptNotifier extends Notifier<DefaultViewerPromptState> {
  static const handledKey = 'doc_vault_default_prompt_handled_v1';
  static const configuredKey = 'doc_vault_default_configured_v1';

  @override
  DefaultViewerPromptState build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    return DefaultViewerPromptState(
      hasHandledPrompt: prefs.getBool(handledKey) ?? false,
      isDefaultConfigured: prefs.getBool(configuredKey) ?? false,
    );
  }

  Future<void> dismissPrompt() async {
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs.setBool(handledKey, true);
    state = state.copyWith(hasHandledPrompt: true);
  }

  Future<bool> requestSetAsDefault() async {
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs.setBool(handledKey, true);
    await prefs.setBool(configuredKey, true);
    state = state.copyWith(
      hasHandledPrompt: true,
      isDefaultConfigured: true,
    );
    return ref.read(defaultDocumentHandlerServiceProvider).openDefaultAppSettings();
  }
}

final defaultViewerPromptProvider =
    NotifierProvider<DefaultViewerPromptNotifier, DefaultViewerPromptState>(
  DefaultViewerPromptNotifier.new,
);
