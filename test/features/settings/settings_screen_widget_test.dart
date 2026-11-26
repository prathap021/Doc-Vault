import 'package:doc_viewer_app/app.dart';
import 'package:doc_viewer_app/core/constants/app_strings.dart';
import 'package:doc_viewer_app/core/services/default_document_handler_service.dart';
import 'package:doc_viewer_app/core/theme/theme_provider.dart';
import 'package:doc_viewer_app/features/home/presentation/providers/default_viewer_provider.dart';
import 'package:doc_viewer_app/features/home/presentation/providers/home_providers.dart';
import 'package:doc_viewer_app/features/settings/presentation/screens/default_apps_screen.dart';
import 'package:doc_viewer_app/features/settings/presentation/screens/settings_screen.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Behaves like iOS/macOS: the OS cannot report or change default apps.
class _UndetectableHandlerService extends DefaultDocumentHandlerService {
  const _UndetectableHandlerService();

  @override
  Future<String?> getInitialDocumentPath() async => null;

  @override
  void listenForIncomingDocuments(void Function(String path) onDocumentPath) {}

  @override
  void clearListener() {}

  @override
  Future<Map<String, DefaultAppInfo>> queryDefaultApps(
    List<String> mimeTypes,
  ) async =>
      {for (final m in mimeTypes) m: const DefaultAppInfo.unknown()};

  @override
  Future<SetDefaultOutcome> setAsDefault(List<String> mimeTypes) async =>
      SetDefaultOutcome.manual;
}

Future<ProviderContainer> _pumpApp(WidgetTester tester) async {
  tester.view.physicalSize = const Size(800, 1800);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  SharedPreferences.setMockInitialValues({
    DefaultViewerPromptNotifier.handledKey: true,
  });
  final prefs = await SharedPreferences.getInstance();
  final container = ProviderContainer(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      defaultDocumentHandlerServiceProvider
          .overrideWithValue(const _UndetectableHandlerService()),
    ],
  );
  addTearDown(container.dispose);

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: const DocVaultApp(),
    ),
  );
  await tester.pumpAndSettle();
  return container;
}

void main() {
  testWidgets('Settings switches theme and opens the default-app screen', (tester) async {
    final container = await _pumpApp(tester);

    await tester.tap(find.text(AppStrings.navSettings));
    await tester.pumpAndSettle();
    expect(find.byType(SettingsScreen), findsOneWidget);

    await tester.tap(find.text(AppStrings.themeDark));
    await tester.pumpAndSettle();
    expect(container.read(themeModeProvider), ThemeMode.dark);

    // Supported documents are listed by type, never by extension.
    expect(find.text(AppStrings.categoryPowerPoint), findsOneWidget);
    expect(find.textContaining('.pptx'), findsNothing);

    await tester.tap(find.text(AppStrings.defaultAppTileTitle));
    await tester.pumpAndSettle();
    expect(find.byType(DefaultAppsScreen), findsOneWidget);
  });

  testWidgets('On iOS, where defaults cannot be detected, manual Share-sheet steps are shown', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);

    await _pumpApp(tester);
    await tester.tap(find.text(AppStrings.navSettings));
    await tester.pumpAndSettle();
    expect(find.text(AppStrings.defaultSummaryUnknown), findsOneWidget);

    await tester.tap(find.text(AppStrings.defaultAppTileTitle));
    await tester.pumpAndSettle();

    expect(find.text(AppStrings.defaultAppsManualBody), findsOneWidget);
    expect(find.text(AppStrings.manualStepsIos[1]), findsOneWidget);
    expect(find.text(AppStrings.setAllAsDefaultAction), findsNothing);
    // No Android-only settings shortcut on iOS.
    expect(find.text(AppStrings.openSystemSettingsAction), findsNothing);
    debugDefaultTargetPlatformOverride = null;
  });
}
