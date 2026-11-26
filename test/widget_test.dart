import 'package:doc_viewer_app/app.dart';
import 'package:doc_viewer_app/core/constants/app_strings.dart';
import 'package:doc_viewer_app/features/home/presentation/providers/home_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('DocVaultApp renders home empty state and first-install default viewer prompt', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
        ],
        child: const DocVaultApp(),
      ),
    );
    for (var i = 0;
        i < 30 && find.text(AppStrings.setAsDefaultDialogTitle).evaluate().isEmpty;
        i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pumpAndSettle();
    }

    expect(find.text(AppStrings.appTitle), findsOneWidget);
    // App bar logo, empty-state logo, and the first-run sheet's logo.
    expect(find.byType(Image), findsNWidgets(3));
    expect(find.text(AppStrings.emptyStateTitle), findsOneWidget);
    expect(find.text(AppStrings.openFileLabel), findsOneWidget);

    // First install automatically prompts to set Doc Vault as default viewer
    expect(find.text(AppStrings.setAsDefaultDialogTitle), findsOneWidget);
    // The sheet scrolls on short screens; bring the button into view.
    await tester.ensureVisible(find.text(AppStrings.notNowAction));
    await tester.pumpAndSettle();
    await tester.tap(find.text(AppStrings.notNowAction));
    await tester.pumpAndSettle();
    expect(find.text(AppStrings.setAsDefaultDialogTitle), findsNothing);
    expect(find.byType(Image), findsNWidgets(2));

    // Navigation bar exposes the three sections.
    expect(find.text(AppStrings.navHome), findsOneWidget);
    expect(find.text(AppStrings.navHistory), findsOneWidget);
    expect(find.text(AppStrings.navSettings), findsOneWidget);
  });
}
