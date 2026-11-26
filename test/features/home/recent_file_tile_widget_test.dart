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

    testWidgets('RecentFileTile hides the extension, shows type/size/time, and invokes menu actions', (WidgetTester tester) async {
      var tapped = 0;
      var toggledPin = 0;
      var removed = 0;

      final item = DocumentItem(
        path: '/tmp/notes.txt',
        name: 'notes.txt',
        format: DocumentFormat.txt,
        sizeBytes: 1024,
        lastOpened: DateTime(2026, 11, 26, 9),
        isPinned: true,
        offlinePath: '/cache/notes.txt',
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: RecentFileTile(
              item: item,
              now: DateTime(2026, 11, 26, 12),
              onTap: () => tapped++,
              onTogglePin: () => toggledPin++,
              onRemove: () => removed++,
            ),
          ),
        ),
      );

      expect(find.text('notes'), findsOneWidget);
      expect(find.textContaining('.txt'), findsNothing);
      expect(find.textContaining('.TXT'), findsNothing);
      expect(find.text('Plain Text • 1.0 KB • 3 h ago'), findsOneWidget);
      expect(find.byTooltip(AppStrings.pinnedTooltip), findsOneWidget);
      expect(find.byTooltip(AppStrings.offlineAvailableTooltip), findsOneWidget);

      await tester.tap(find.text('notes'));
      await tester.pump();
      expect(tapped, 1);

      await tester.tap(find.byTooltip(AppStrings.moreActionsTooltip));
      await tester.pumpAndSettle();
      // Pinned items offer "Unpin".
      await tester.tap(find.text(AppStrings.unpinAction));
      await tester.pumpAndSettle();
      expect(toggledPin, 1);

      await tester.tap(find.byTooltip(AppStrings.moreActionsTooltip));
      await tester.pumpAndSettle();
      await tester.tap(find.text(AppStrings.removeFromRecentsAction));
      await tester.pumpAndSettle();
      expect(removed, 1);
    });

    testWidgets('RecentFileTile keeps unknown names intact and hides offline/pin icons when not applicable', (WidgetTester tester) async {
      final unknownItem = DocumentItem(
        path: '/tmp/raw_blob',
        name: 'raw_blob',
        format: DocumentFormat.unknown,
        sizeBytes: 500,
        lastOpened: DateTime(2020, 3, 4),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: RecentFileTile(
              item: unknownItem,
              now: DateTime(2026, 11, 26),
              onTap: () {},
              onTogglePin: () {},
              onRemove: () {},
            ),
          ),
        ),
      );

      expect(find.text('raw_blob'), findsOneWidget);
      expect(find.text('Unknown • 500 B • Mar 4, 2020'), findsOneWidget);
      expect(find.byTooltip(AppStrings.offlineAvailableTooltip), findsNothing);
      expect(find.byTooltip(AppStrings.pinnedTooltip), findsNothing);

      await tester.tap(find.byTooltip(AppStrings.moreActionsTooltip));
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.pinAction), findsOneWidget);
    });
  });
}
