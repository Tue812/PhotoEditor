import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'geometry_edit.dart';
import 'geometry_preview.dart';

enum GeometryTool {
  crop('Cắt ảnh', Icons.crop),
  rotate('Xoay ảnh', Icons.rotate_right),
  flip('Lật ảnh', Icons.flip),
  resize('Đổi kích thước', Icons.photo_size_select_large),
  ratio('Tỷ lệ ảnh', Icons.aspect_ratio),
  perspective('Phối cảnh', Icons.transform),
  stretch('Kéo giãn', Icons.open_in_full);

  const GeometryTool(this.label, this.icon);
  final String label;
  final IconData icon;
}

class GeometryPage extends StatefulWidget {
  const GeometryPage({
    super.key,
    required this.tool,
    required this.size,
    required this.preview,
  });

  final GeometryTool tool;
  final PhotoSize size;
  final Widget preview;

  @override
  State<GeometryPage> createState() => _GeometryPageState();
}

class _GeometryPageState extends State<GeometryPage> {
  static const frame = Rect.fromLTWH(0, 0, 1, 1);
  static const dimensionHint =
      'Ảnh tối đa 8192 px mỗi cạnh và 24 triệu điểm ảnh.';
  static const ratios = [
    (1, 1),
    (4, 3),
    (3, 4),
    (9, 16),
    (16, 9),
    (3, 2),
    (2, 3)
  ];
  late final width = TextEditingController(text: '${widget.size.width}');
  late final height = TextEditingController(text: '${widget.size.height}');
  final corners = List<Offset>.of(unitCorners);
  Rect crop = frame;
  (int, int)? ratio;
  int turns = 0;
  double angle = 0, scaleX = 1, scaleY = 1;
  bool flipX = false, flipY = false, lockRatio = true;
  int? activeCorner;
  bool movingCrop = false;
  bool previewResult = false;
  Offset dragStart = Offset.zero;
  Rect cropStart = frame;

  bool get isCrop =>
      widget.tool == GeometryTool.crop || widget.tool == GeometryTool.ratio;
  bool get selectsArea => isCrop || widget.tool == GeometryTool.perspective;

  @override
  void initState() {
    super.initState();
    if (widget.tool == GeometryTool.ratio) chooseRatio(ratios.first);
  }

  @override
  void dispose() {
    width.dispose();
    height.dispose();
    super.dispose();
  }

  PhotoSize? checkedDimensions(int? width, int? height) {
    if (width == null ||
        height == null ||
        width < 1 ||
        height < 1 ||
        width > 8192 ||
        height > 8192 ||
        width * height > 24000000) {
      return null;
    }
    return (width: width, height: height);
  }

  PhotoSize? get dimensions =>
      checkedDimensions(int.tryParse(width.text), int.tryParse(height.text));

  PhotoSize? get stretchedDimensions => checkedDimensions(
      math.max(1, (widget.size.width * scaleX).round()),
      math.max(1, (widget.size.height * scaleY).round()));

  double? get normalizedRatio {
    final selected = ratio;
    if (selected == null) return null;
    return selected.$1 * widget.size.height / (selected.$2 * widget.size.width);
  }

  void chooseRatio((int, int)? value) {
    ratio = value;
    final aspect = normalizedRatio;
    if (aspect == null) return;
    final w = math.min(1.0, aspect);
    final h = w / aspect;
    crop = Rect.fromCenter(width: w, height: h, center: frame.center);
  }

  GeometryEdit? get edit {
    final size = widget.size;
    return switch (widget.tool) {
      GeometryTool.crop || GeometryTool.ratio => crop == frame
          ? null
          : GeometryEdit.crop(size, crop,
              ratioWidth: ratio?.$1, ratioHeight: ratio?.$2),
      GeometryTool.perspective =>
        List.generate(4, (i) => corners[i] == unitCorners[i])
                .every((same) => same)
            ? null
            : GeometryEdit.perspective(size, corners),
      GeometryTool.rotate => (turns * 90 + angle.round()) % 360 == 0
          ? null
          : GeometryEdit.rotate(size, turns * 90 + angle.round()),
      GeometryTool.flip => flipX || flipY
          ? GeometryEdit.flip(size, horizontal: flipX, vertical: flipY)
          : null,
      GeometryTool.resize => dimensions == null || dimensions == size
          ? null
          : GeometryEdit.resize(size, dimensions!),
      GeometryTool.stretch =>
        stretchedDimensions == null || stretchedDimensions == size
            ? null
            : GeometryEdit.resize(size, stretchedDimensions!),
    };
  }

  @override
  Widget build(BuildContext context) {
    final operation = edit;
    final output = operation?.output ?? widget.size;
    final showSelection = selectsArea && !previewResult;
    final widgetPreview = GeometryPreview(
      sourceSize: widget.size,
      edits: [if (!showSelection && operation != null) operation],
      child: widget.preview,
    );
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.tool.label),
        actions: [
          TextButton(
            onPressed: operation == null
                ? null
                : () => Navigator.pop(context, operation),
            child: const Text('Áp dụng'),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        child: LayoutBuilder(
            builder: (context, bounds) => Column(
                  children: [
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: showSelection
                            ? selectionPreview(widgetPreview)
                            : Center(child: widgetPreview),
                      ),
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text('${output.width} × ${output.height} px',
                            style: Theme.of(context).textTheme.bodySmall),
                        if (selectsArea) ...[
                          const SizedBox(width: 12),
                          FilterChip(
                            label: const Text('Xem kết quả'),
                            selected: previewResult,
                            onSelected: operation == null
                                ? null
                                : (value) =>
                                    setState(() => previewResult = value),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 6),
                    ConstrainedBox(
                      constraints:
                          BoxConstraints(maxHeight: bounds.maxHeight * .53),
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                        child: controls(),
                      ),
                    ),
                  ],
                )),
      ),
    );
  }

  Widget selectionPreview(Widget preview) => LayoutBuilder(
        builder: (context, bounds) {
          final size = applyBoxFit(
                  BoxFit.contain, widget.size.logicalSize, bounds.biggest)
              .destination;
          final points = isCrop ? cropCorners(crop) : corners;
          return Center(
            child: SizedBox.fromSize(
              size: size,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onPanDown: (d) => startDrag(d.localPosition, size, points),
                onPanUpdate: (d) => updateDrag(d.localPosition, size),
                child: CustomPaint(
                  foregroundPainter: _FramePainter(points, isCrop),
                  child: preview,
                ),
              ),
            ),
          );
        },
      );

  List<Offset> cropCorners(Rect rect) =>
      [rect.topLeft, rect.topRight, rect.bottomRight, rect.bottomLeft];

  Offset fromPreview(Offset p, Size size) =>
      Offset(p.dx / size.width, p.dy / size.height);

  void startDrag(Offset point, Size size, List<Offset> points) {
    activeCorner = null;
    var nearest = 30.0;
    for (var i = 0; i < points.length; i++) {
      final distance =
          (Offset(points[i].dx * size.width, points[i].dy * size.height) -
                  point)
              .distance;
      if (distance <= nearest) {
        activeCorner = i;
        nearest = distance;
      }
    }
    dragStart = fromPreview(point, size);
    cropStart = crop;
    movingCrop = isCrop && activeCorner == null && crop.contains(dragStart);
  }

  void updateDrag(Offset point, Size size) {
    final position = fromPreview(point, size);
    final corner = activeCorner;
    if (movingCrop) {
      final delta = position - dragStart;
      setState(() => crop = cropStart.shift(Offset(
            delta.dx.clamp(-cropStart.left, 1 - cropStart.right),
            delta.dy.clamp(-cropStart.top, 1 - cropStart.bottom),
          )));
    } else if (corner != null && isCrop) {
      setState(() => resizeCrop(corner, position));
    } else if (corner != null) {
      final updated = List<Offset>.of(corners);
      updated[corner] =
          Offset(position.dx.clamp(0.0, 1.0), position.dy.clamp(0.0, 1.0));
      // Require a convex quadrilateral with no coincident or crossing edges.
      for (var i = 0; i < 4; i++) {
        final a = updated[(i + 1) % 4] - updated[i];
        final b = updated[(i + 2) % 4] - updated[(i + 1) % 4];
        if (a.dx * b.dy - a.dy * b.dx < .005) return;
      }
      setState(() => corners[corner] = updated[corner]);
    }
  }

  void resizeCrop(int corner, Offset position) {
    final anchor = cropCorners(cropStart)[(corner + 2) % 4];
    final sx = corner == 0 || corner == 3 ? -1.0 : 1.0;
    final sy = corner < 2 ? -1.0 : 1.0;
    final maxWidth = sx < 0 ? anchor.dx : 1 - anchor.dx;
    final maxHeight = sy < 0 ? anchor.dy : 1 - anchor.dy;
    final aspect = normalizedRatio;
    var w = ((position.dx - anchor.dx) * sx)
        .clamp(math.min(.04, maxWidth), maxWidth);
    var h = ((position.dy - anchor.dy) * sy)
        .clamp(math.min(.04, maxHeight), maxHeight);
    if (aspect != null) {
      final maxW = math.min(maxWidth, maxHeight * aspect);
      w = math.max(w, h * aspect).clamp(math.min(.04, maxW), maxW);
      h = w / aspect;
    }
    crop = Rect.fromPoints(anchor, anchor + Offset(sx * w, sy * h));
  }

  Widget controls() => switch (widget.tool) {
        GeometryTool.crop || GeometryTool.ratio => Column(
            children: [
              const Text(
                  'Kéo các góc để cắt, kéo bên trong để di chuyển khung.'),
              const SizedBox(height: 8),
              Wrap(spacing: 6, children: [
                ChoiceChip(
                    label: const Text('Tự do'),
                    selected: ratio == null,
                    onSelected: (_) => setState(() => chooseRatio(null))),
                for (final value in ratios)
                  ChoiceChip(
                      label: Text('${value.$1}:${value.$2}'),
                      selected: ratio == value,
                      onSelected: (_) => setState(() => chooseRatio(value))),
              ]),
            ],
          ),
        GeometryTool.perspective =>
          const Text('Kéo bốn góc đến các góc của vùng cần làm thẳng.'),
        GeometryTool.rotate => Column(
            children: [
              Wrap(spacing: 8, children: [
                OutlinedButton.icon(
                    onPressed: () => setState(() => turns--),
                    icon: const Icon(Icons.rotate_left),
                    label: const Text('Trái 90°')),
                OutlinedButton.icon(
                    onPressed: () => setState(() => turns++),
                    icon: const Icon(Icons.rotate_right),
                    label: const Text('Phải 90°')),
              ]),
              slider('Góc xoay', '${angle.round()}°', angle, -45, 45,
                  (value) => setState(() => angle = value)),
            ],
          ),
        GeometryTool.flip => Wrap(spacing: 8, children: [
            FilterChip(
                label: const Text('Lật ngang'),
                selected: flipX,
                onSelected: (v) => setState(() => flipX = v)),
            FilterChip(
                label: const Text('Lật dọc'),
                selected: flipY,
                onSelected: (v) => setState(() => flipY = v)),
          ]),
        GeometryTool.resize => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Expanded(
                    child: dimensionField(width, 'Rộng (px)', widget.size.width,
                        height, widget.size.height)),
                const SizedBox(width: 12),
                Expanded(
                    child: dimensionField(height, 'Cao (px)',
                        widget.size.height, width, widget.size.width)),
              ]),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Giữ tỷ lệ'),
                value: lockRatio,
                onChanged: (v) => setState(() {
                  lockRatio = v;
                  if (v) {
                    syncDimension(width.text, widget.size.width, height,
                        widget.size.height);
                  }
                }),
              ),
              if (dimensions == null)
                const Text('Nhập kích thước hợp lệ bằng pixel. $dimensionHint'),
            ],
          ),
        GeometryTool.stretch => Column(
            children: [
              slider('Chiều ngang', '${(scaleX * 100).round()}%', scaleX, .5, 2,
                  (v) => setState(() => scaleX = v)),
              slider('Chiều dọc', '${(scaleY * 100).round()}%', scaleY, .5, 2,
                  (v) => setState(() => scaleY = v)),
              if (stretchedDimensions == null) const Text(dimensionHint),
            ],
          ),
      };

  void syncDimension(String value, int reference, TextEditingController other,
      int otherReference) {
    final parsed = int.tryParse(value);
    if (parsed != null && parsed > 0) {
      other.text =
          '${math.max(1, (parsed * otherReference / reference).round())}';
    }
  }

  Widget dimensionField(TextEditingController controller, String label,
          int reference, TextEditingController other, int otherReference) =>
      TextField(
        controller: controller,
        decoration: InputDecoration(labelText: label),
        keyboardType: TextInputType.number,
        inputFormatters: [
          FilteringTextInputFormatter.digitsOnly,
          LengthLimitingTextInputFormatter(4)
        ],
        onChanged: (v) => setState(() {
          if (lockRatio) syncDimension(v, reference, other, otherReference);
        }),
      );

  Widget slider(String label, String readout, double value, double min,
          double max, ValueChanged<double> changed) =>
      Row(children: [
        SizedBox(width: 85, child: Text(label)),
        Expanded(
            child: Slider(
          value: value,
          min: min,
          max: max,
          divisions: ((max - min) * (max <= 2 ? 100 : 1)).round(),
          onChanged: changed,
        )),
        SizedBox(width: 48, child: Text(readout, textAlign: TextAlign.end)),
      ]);
}

class _FramePainter extends CustomPainter {
  const _FramePainter(this.points, this.showGrid);

  final List<Offset> points;
  final bool showGrid;

  @override
  void paint(Canvas canvas, Size size) {
    final p = points
        .map((p) => Offset(p.dx * size.width, p.dy * size.height))
        .toList();
    final outline = Path()..addPolygon(p, true);
    final shade = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size)
      ..addPath(outline, Offset.zero);
    canvas.drawPath(shade, Paint()..color = Colors.black54);
    canvas.drawPath(
        outline,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5);
    if (showGrid) {
      for (final t in [1 / 3, 2 / 3]) {
        final grid = Paint()..color = Colors.white54;
        canvas.drawLine(
            Offset.lerp(p[0], p[1], t)!, Offset.lerp(p[3], p[2], t)!, grid);
        canvas.drawLine(
            Offset.lerp(p[0], p[3], t)!, Offset.lerp(p[1], p[2], t)!, grid);
      }
    }
    for (final point in p) {
      canvas.drawCircle(point, 8, Paint()..color = Colors.black54);
      canvas.drawCircle(point, 6, Paint()..color = Colors.white);
    }
  }

  @override
  bool shouldRepaint(covariant _FramePainter oldDelegate) => true;
}
