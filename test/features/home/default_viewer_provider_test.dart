import 'package:doc_viewer_app/core/constants/supported_formats.dart';
import 'package:doc_viewer_app/core/services/default_document_handler_service.dart';
import 'package:doc_viewer_app/features/home/presentation/providers/default_viewer_provider.dart';
import 'package:doc_viewer_app/features/home/presentation/providers/home_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Simulates the Android flow: one confirmation per MIME type, applied when
/// the user "picks Doc Vault" in the system sheet.
class _FakeHandlerService extends DefaultDocumentHandlerService {
  _FakeHandlerService({
    Map<String, DefaultAppInfo>? initial,
    this.allAtOnce = false,
  }) : statuses = {
          for (final mime in DefaultAppsNotifier.allMimeTypes)
            mime: const DefaultAppInfo(DefaultAppStatus.notSet),
          ...?initial,
        };

  final Map<String, DefaultAppInfo> statuses;
  final bool allAtOnce;
  final List<List<String>> setCalls = [];

  @override
  bool get appliesAllAtOnce => allAtOnce;

  @override
  Future<Map<String, DefaultAppInfo>> queryDefaultApps(
    List<String> mimeTypes,
  ) async =>
      {for (final m in mimeTypes) m: statuses[m]!};

  @override
  Future<SetDefaultOutcome> setAsDefault(List<String> mimeTypes) async {
    setCalls.add(mimeTypes);
    if (allAtOnce) {
      for (final m in mimeTypes) {
        statuses[m] = const DefaultAppInfo(DefaultAppStatus.thisApp);
      }
      return SetDefaultOutcome.applied;
    }
    final target = mimeTypes.first;
    if (statuses[target]!.status == DefaultAppStatus.otherApp) {
      return SetDefaultOutcome.otherAppSettingsOpened;
    }
    return SetDefaultOutcome.chooserShown;
  }

  /// What happens when the user taps Doc Vault + "Always".
  void userPicksDocVault(String mime) =>
      statuses[mime] = const DefaultAppInfo(DefaultAppStatus.thisApp);
}

Future<ProviderContainer> _container(_FakeHandlerService service) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final container = ProviderContainer(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      defaultDocumentHandlerServiceProvider.overrideWithValue(service),
    ],
  );
  addTearDown(container.dispose);
  return container;
}

void main() {
  group('defaultViewerPromptProvider', () {
    test('shows the prompt on fresh install and persists dismissals', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final container = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      );
      addTearDown(container.dispose);

      final initial = container.read(defaultViewerPromptProvider);
      expect(initial.shouldShowInstallPrompt, isTrue);
      expect(initial.isBannerDismissed, isFalse);

      final notifier = container.read(defaultViewerPromptProvider.notifier);
      await notifier.dismissPrompt();
      await notifier.dismissBanner();

      final updated = container.read(defaultViewerPromptProvider);
      expect(updated.shouldShowInstallPrompt, isFalse);
      expect(updated.isBannerDismissed, isTrue);
      expect(prefs.getBool(DefaultViewerPromptNotifier.handledKey), isTrue);
      expect(
        prefs.getBool(DefaultViewerPromptNotifier.bannerDismissedKey),
        isTrue,
      );
    });
  });

  group('defaultAppsProvider', () {
    test('groups statuses by document type and reports partial/other apps', () async {
      final service = _FakeHandlerService(
        initial: {
          'application/pdf': const DefaultAppInfo(DefaultAppStatus.thisApp),
          'application/msword': const DefaultAppInfo(DefaultAppStatus.thisApp),
          'text/plain': const DefaultAppInfo(
            DefaultAppStatus.otherApp,
            appName: 'Notes',
          ),
        },
      );
      final container = await _container(service);

      final state = await container.read(defaultAppsProvider.future);
      expect(state.canDetect, isTrue);
      expect(state.categories.map((c) => c.category),
          DocumentCategory.documentTypes);

      final pdf = state.categories.first;
      expect(pdf.isDefault, isTrue);

      final word = state.categories[1];
      expect(word.isPartial, isTrue);
      expect(word.defaultCount, 1);
      expect(word.pendingMimeTypes, [
        'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
      ]);

      final text = state.categories.last;
      expect(text.hasOtherApp, isTrue);
      expect(text.otherAppName, 'Notes');

      expect(state.defaultCategoryCount, 1);
      expect(state.isAllDefault, isFalse);
    });

    test('reports unknown (no banner) when the platform cannot detect defaults', () async {
      final service = _FakeHandlerService(
        initial: {
          for (final m in DefaultAppsNotifier.allMimeTypes)
            m: const DefaultAppInfo.unknown(),
        },
      );
      final container = await _container(service);

      final state = await container.read(defaultAppsProvider.future);
      expect(state.canDetect, isFalse);
      expect(state.isAllDefault, isFalse);
      expect(state.categories.every((c) => c.isUnknown), isTrue);
    });

    test('setDefaultFor asks only for the pending formats of that type', () async {
      final service = _FakeHandlerService(
        initial: {
          'application/msword': const DefaultAppInfo(DefaultAppStatus.thisApp),
        },
      );
      final container = await _container(service);
      await container.read(defaultAppsProvider.future);

      final outcome = await container
          .read(defaultAppsProvider.notifier)
          .setDefaultFor(DocumentCategory.word);

      expect(outcome, SetDefaultOutcome.chooserShown);
      expect(service.setCalls.single, [
        'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
      ]);
    });

    test('guided setup advances one type per confirmation and stops when the user backs out', () async {
      final service = _FakeHandlerService();
      final container = await _container(service);
      await container.read(defaultAppsProvider.future);
      final notifier = container.read(defaultAppsProvider.notifier);

      expect(await notifier.setDefaultForAll(), SetDefaultOutcome.chooserShown);
      expect(service.setCalls.last, ['application/pdf']);

      // User picks Doc Vault -> app resumes -> next type is requested.
      service.userPicksDocVault('application/pdf');
      await notifier.refresh();
      expect(service.setCalls, hasLength(2));
      final second = service.setCalls.last.single;
      expect(second, isNot('application/pdf'));

      // User dismisses the sheet this time -> guided setup stops.
      await notifier.refresh();
      expect(service.setCalls, hasLength(2));
      expect(
        container.read(defaultAppsProvider).value!.defaultCategoryCount,
        1,
      );
    });

    test('platforms that register everything at once apply all pending types in one call', () async {
      final service = _FakeHandlerService(allAtOnce: true);
      final container = await _container(service);
      await container.read(defaultAppsProvider.future);

      final outcome =
          await container.read(defaultAppsProvider.notifier).setDefaultForAll();

      expect(outcome, SetDefaultOutcome.applied);
      expect(service.setCalls.single, DefaultAppsNotifier.allMimeTypes);
      expect(container.read(defaultAppsProvider).value!.isAllDefault, isTrue);
    });
  });
}
