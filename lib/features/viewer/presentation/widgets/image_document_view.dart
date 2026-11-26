import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/constants/app_strings.dart';
import '../providers/viewer_providers.dart';

class ImageDocumentView extends ConsumerStatefulWidget {
  const ImageDocumentView({super.key, required this.filePath});

  final String filePath;

  @override
  ConsumerState<ImageDocumentView> createState() => _ImageDocumentViewState();
}

class _ImageDocumentViewState extends ConsumerState<ImageDocumentView> {
  final TransformationController _transformController =
      TransformationController();

  @override
  void dispose() {
    _transformController.dispose();
    super.dispose();
  }

  void _resetZoom() {
    _transformController.value = Matrix4.identity();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final quarterTurns =
        ref.watch(imageQuarterTurnsProvider(widget.filePath));

    return Column(
      children: [
        Expanded(
          child: Container(
            color: Colors.black,
            width: double.infinity,
            child: GestureDetector(
              onDoubleTap: _resetZoom,
              child: InteractiveViewer(
                transformationController: _transformController,
                minScale: 0.5,
                maxScale: 6.0,
                child: Center(
                  child: RotatedBox(
                    quarterTurns: quarterTurns,
                    child: Image.file(
                      File(widget.filePath),
                      fit: BoxFit.contain,
                      errorBuilder: (context, error, stackTrace) {
                        return Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(
                            AppStrings.unableToDecodeImage(error),
                            style: const TextStyle(color: Colors.white70),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        Container(
          color: theme.colorScheme.surfaceContainerLow,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: SafeArea(
            top: false,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton(
                  tooltip: AppStrings.rotateLeftTooltip,
                  icon: const Icon(Icons.rotate_left_rounded),
                  onPressed: () => ref
                      .read(imageQuarterTurnsProvider(widget.filePath).notifier)
                      .rotateLeft(),
                ),
                const SizedBox(width: 12),
                TextButton.icon(
                  onPressed: _resetZoom,
                  icon: const Icon(Icons.fit_screen_rounded),
                  label: const Text(AppStrings.resetZoomLabel),
                ),
                const SizedBox(width: 12),
                IconButton(
                  tooltip: AppStrings.rotateRightTooltip,
                  icon: const Icon(Icons.rotate_right_rounded),
                  onPressed: () => ref
                      .read(imageQuarterTurnsProvider(widget.filePath).notifier)
                      .rotateRight(),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
