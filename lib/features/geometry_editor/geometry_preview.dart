import 'package:flutter/widgets.dart';

import 'geometry_edit.dart';

class GeometryPreview extends StatelessWidget {
  const GeometryPreview({
    super.key,
    required this.sourceSize,
    required this.edits,
    required this.child,
  });

  final PhotoSize sourceSize;
  final List<GeometryEdit> edits;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    Widget image =
        SizedBox.fromSize(size: sourceSize.logicalSize, child: child);
    for (final edit in edits) {
      final input = edit.input.logicalSize;
      image = SizedBox.fromSize(
        size: edit.output.logicalSize,
        child: ClipRect(
          child: OverflowBox(
            alignment: Alignment.topLeft,
            minWidth: input.width,
            maxWidth: input.width,
            minHeight: input.height,
            maxHeight: input.height,
            child: Transform(
              alignment: Alignment.topLeft,
              transform: edit.forward,
              filterQuality: FilterQuality.low,
              child: image,
            ),
          ),
        ),
      );
    }
    return FittedBox(fit: BoxFit.contain, child: image);
  }
}
