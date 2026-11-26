import 'package:doc_viewer_app/app.dart';
import 'package:doc_viewer_app/core/constants/app_strings.dart';
import 'package:doc_viewer_app/core/router/app_router.dart';
import 'package:doc_viewer_app/features/home/presentation/providers/default_viewer_provider.dart';
import 'package:doc_viewer_app/features/home/presentation/providers/home_providers.dart';
import 'package:doc_viewer_app/features/home/presentation/screens/home_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('AppRouter shows fallback screen when /viewer has no document and recovers home', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({
      DefaultViewerPromptNotifier.handledKey: true,
    });
    final prefs = await SharedPreferences.getInstance();

    final container = ProviderContainer(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const DocVaultApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(HomeScreen), findsOneWidget);

    container.read(appRouterProvider).go(AppRoutes.viewerPath);
    await tester.pumpAndSettle();

    expect(find.text(AppStrings.documentNotProvidedError), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, AppStrings.appTitle));
    await tester.pumpAndSettle();

    expect(find.byType(HomeScreen), findsOneWidget);
  });
}
