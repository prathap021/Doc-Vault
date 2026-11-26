import 'package:doc_viewer_app/core/services/default_document_handler_service.dart';
import 'package:doc_viewer_app/features/home/presentation/providers/default_viewer_provider.dart';
import 'package:doc_viewer_app/features/home/presentation/providers/home_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeDefaultDocumentHandlerService extends DefaultDocumentHandlerService {
  const _FakeDefaultDocumentHandlerService({
    this.openSettingsResult = true,
  });

  final bool openSettingsResult;

  @override
  Future<bool> openDefaultAppSettings() async => openSettingsResult;
}

void main() {
  group('defaultViewerPromptProvider', () {
    test('defaults to showing prompt on fresh install and persists dismissPrompt', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();

      final container = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      );
      addTearDown(container.dispose);

      final initial = container.read(defaultViewerPromptProvider);
      expect(initial.shouldShowInstallPrompt, isTrue);
      expect(initial.hasHandledPrompt, isFalse);
      expect(initial.isDefaultConfigured, isFalse);

      await container.read(defaultViewerPromptProvider.notifier).dismissPrompt();

      final dismissed = container.read(defaultViewerPromptProvider);
      expect(dismissed.shouldShowInstallPrompt, isFalse);
      expect(dismissed.hasHandledPrompt, isTrue);
      expect(dismissed.isDefaultConfigured, isFalse);
      expect(prefs.getBool(DefaultViewerPromptNotifier.handledKey), isTrue);
    });

    test('requestSetAsDefault persists configuration and delegates to handler service', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          defaultDocumentHandlerServiceProvider.overrideWithValue(
            const _FakeDefaultDocumentHandlerService(openSettingsResult: true),
          ),
        ],
      );
      addTearDown(container.dispose);

      final opened = await container
          .read(defaultViewerPromptProvider.notifier)
          .requestSetAsDefault();

      expect(opened, isTrue);
      final updated = container.read(defaultViewerPromptProvider);
      expect(updated.shouldShowInstallPrompt, isFalse);
      expect(updated.isDefaultConfigured, isTrue);
      expect(prefs.getBool(DefaultViewerPromptNotifier.configuredKey), isTrue);
    });
  });
}
