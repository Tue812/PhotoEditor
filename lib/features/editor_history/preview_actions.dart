import 'dart:math' as math;

import 'package:flutter/material.dart';

class PreviewActions extends StatelessWidget {
  const PreviewActions({
    super.key,
    required this.imageBounds,
    required this.showingOriginal,
    required this.onCompare,
    this.onUndo,
    this.onRedo,
  });

  final Rect imageBounds;
  final bool showingOriginal;
  final VoidCallback onCompare;
  final VoidCallback? onUndo;
  final VoidCallback? onRedo;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, bounds) {
          const inset = 8.0;
          const minControlWidth = 160.0;
          final halfWidth = math.max(imageBounds.width, minControlWidth) / 2;
          final side =
              math.max(inset, imageBounds.center.dx - halfWidth + inset);
          final bottom =
              math.max(inset, bounds.maxHeight - imageBounds.bottom + inset);
          final style = IconButton.styleFrom(
            backgroundColor: const Color(0xE6211D25),
            foregroundColor: Colors.white,
            disabledBackgroundColor: const Color(0xB3211D25),
            disabledForegroundColor: Colors.white38,
          );
          return Stack(
            children: [
              Positioned(
                left: side,
                bottom: bottom,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton.filledTonal(
                      tooltip: 'Hoàn tác',
                      onPressed: onUndo,
                      style: style,
                      icon: const Icon(Icons.undo_rounded, size: 22),
                    ),
                    const SizedBox(width: 4),
                    IconButton.filledTonal(
                      tooltip: 'Làm lại',
                      onPressed: onRedo,
                      style: style,
                      icon: const Icon(Icons.redo_rounded, size: 22),
                    ),
                  ],
                ),
              ),
              Positioned(
                right: side,
                bottom: bottom,
                child: IconButton.filledTonal(
                  tooltip: showingOriginal
                      ? 'Xem ảnh đã chỉnh sửa'
                      : 'So sánh với ảnh gốc',
                  onPressed: onCompare,
                  isSelected: showingOriginal,
                  style: showingOriginal ? null : style,
                  icon: const Icon(Icons.compare_outlined, size: 22),
                ),
              ),
            ],
          );
        },
      );
}
