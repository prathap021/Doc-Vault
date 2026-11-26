import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/constants/app_strings.dart';
import '../../domain/parsed_presentation.dart';
import '../providers/viewer_providers.dart';

class PptxDocumentView extends ConsumerStatefulWidget {
  const PptxDocumentView({
    super.key,
    required this.filePath,
    this.decryptedBytes,
  });

  final String filePath;
  final Uint8List? decryptedBytes;

  @override
  ConsumerState<PptxDocumentView> createState() => _PptxDocumentViewState();
}

class _PptxDocumentViewState extends ConsumerState<PptxDocumentView> {
  final _pageController = PageController();

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final deckAsync = widget.decryptedBytes != null
        ? ref.watch(decryptedPptxDocumentProvider(widget.decryptedBytes!))
        : ref.watch(pptxDocumentProvider(widget.filePath));
    final currentIndex = ref.watch(pptxSlideIndexProvider(widget.filePath));

    return deckAsync.when(
      loading: () => const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 12),
            Text(AppStrings.extractingSlidesLabel),
          ],
        ),
      ),
      error: (error, _) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                AppStrings.couldNotParsePptx(error),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: () {
                  ref
                      .read(externalOpenerServiceProvider)
                      .openWithSystemApp(widget.filePath);
                },
                icon: const Icon(Icons.open_in_new_rounded),
                label: const Text(AppStrings.openInSystemViewerLabel),
              ),
            ],
          ),
        ),
      ),
      data: (deck) {
        final slides = deck.slides;
        final safeIndex = currentIndex.clamp(0, slides.length - 1);
        final currentSlide = slides[safeIndex];

        return Column(
          children: [
            Expanded(
              child: PageView.builder(
                controller: _pageController,
                itemCount: slides.length,
                onPageChanged: (index) => ref
                    .read(pptxSlideIndexProvider(widget.filePath).notifier)
                    .setIndex(index),
                itemBuilder: (context, index) {
                  return _SlideCard(slide: slides[index]);
                },
              ),
            ),
            if (currentSlide.speakerNotes.isNotEmpty)
              Container(
                width: double.infinity,
                constraints: const BoxConstraints(maxHeight: 110),
                padding: const EdgeInsets.all(12),
                color: theme.colorScheme.surfaceContainerLow,
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        AppStrings.speakerNotesLabel,
                        style: theme.textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        currentSlide.speakerNotes,
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ),
            Container(
              height: 64,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: theme.colorScheme.surface,
                border: Border(
                  top: BorderSide(color: theme.colorScheme.outlineVariant),
                ),
              ),
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: slides.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (context, index) {
                  final selected = index == safeIndex;
                  return ChoiceChip(
                    label: Text(AppStrings.slideTabLabel(index + 1)),
                    selected: selected,
                    onSelected: (_) {
                      _pageController.animateToPage(
                        index,
                        duration: const Duration(milliseconds: 220),
                        curve: Curves.easeOutCubic,
                      );
                    },
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }
}

class _SlideCard extends StatelessWidget {
  const _SlideCard({required this.slide});

  final ParsedSlide slide;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                AppStrings.slideHeaderLabel(slide.slideNumber),
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.primary,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              SelectableText(
                slide.title,
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (slide.bodyLines.isNotEmpty) ...[
                const SizedBox(height: 16),
                for (final line in slide.bodyLines)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(AppStrings.bulletPrefix),
                        Expanded(
                          child: SelectableText(
                            line,
                            style: theme.textTheme.bodyLarge,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
              if (slide.images.isNotEmpty) ...[
                const SizedBox(height: 16),
                for (final imageBytes in slide.images)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Image.memory(
                        imageBytes,
                        fit: BoxFit.contain,
                      ),
                    ),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
