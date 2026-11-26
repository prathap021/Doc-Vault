import 'package:doc_viewer_app/core/constants/app_strings.dart';
import 'package:doc_viewer_app/core/constants/supported_formats.dart';
import 'package:doc_viewer_app/features/home/domain/document_item.dart';
import 'package:doc_viewer_app/features/home/presentation/widgets/format_badge.dart';
import 'package:doc_viewer_app/features/home/presentation/widgets/recent_file_tile.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('FormatBadge and RecentFileTile', () {
    testWidgets('FormatBadge displays format icon', (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: FormatBadge(format: DocumentFormat.pdf),
          ),
        ),
      );

      final icon = tester.widget<Icon>(find.byType(Icon));
      expect(icon.icon, Icons.picture_as_pdf_rounded);
      expect(icon.color, DocumentFormat.pdf.accentColor);
    });

    testWidgets('RecentFileTile displays metadata, pin and offline indicators, and invokes callbacks', (WidgetTester tester) async {
      var tapped = 0;
      var toggledPin = 0;
      var removed = 0;

      final item = DocumentItem(
        path: '/tmp/notes.txt',
        name: 'notes.txt',
        format: DocumentFormat.txt,
        sizeBytes: 1024,
        lastOpened: DateTime(2026, 11, 26),
        isPinned: true,
        offlinePath: '/cache/notes.txt',
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: RecentFileTile(
              item: item,
              onTap: () => tapped++,
              onTogglePin: () => toggledPin++,
              onRemove: () => removed++,
            ),
          ),
        ),
      );

      expect(find.text('notes.txt'), findsOneWidget);
      expect(find.text('.TXT • Plain Text • 1.0 KB'), findsOneWidget);
      expect(find.byIcon(Icons.push_pin_rounded), findsNWidgets(2));
      expect(find.byTooltip(AppStrings.offlineAvailableTooltip), findsOneWidget);

      await tester.tap(find.text('notes.txt'));
      await tester.tap(find.byTooltip(AppStrings.unpinTooltip));
      await tester.tap(find.byTooltip(AppStrings.removeFromRecentsTooltip));
      await tester.pump();

      expect(tapped, 1);
      expect(toggledPin, 1);
      expect(removed, 1);
    });

    testWidgets('RecentFileTile renders FILE fallback and hides offline icon when uncached', (WidgetTester tester) async {
      final unknownItem = DocumentItem(
        path: '/tmp/raw_blob',
        name: 'raw_blob',
        format: DocumentFormat.unknown,
        sizeBytes: 500,
        lastOpened: DateTime(2026, 11, 26),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: RecentFileTile(
              item: unknownItem,
              onTap: () {},
              onTogglePin: () {},
              onRemove: () {},
            ),
          ),
        ),
      );

      expect(find.text('FILE • Unknown • 500 B'), findsOneWidget);
      expect(find.byTooltip(AppStrings.pinToTopTooltip), findsOneWidget);
      expect(find.byTooltip(AppStrings.offlineAvailableTooltip), findsNothing);
    });
  });
}
