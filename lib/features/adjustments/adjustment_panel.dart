import '../control_strip.dart';
import '../tool_art.dart';
import 'package:flutter/gestures.dart' show DragStartBehavior;
import 'package:flutter/material.dart';

import 'adjustment_settings.dart';

enum _Group {
  light('Ánh sáng', [
    Adjustment.brightness,
    Adjustment.contrast,
    Adjustment.exposure,
    Adjustment.highlights,
    Adjustment.shadows,
  ]),
  geometry('Cắt & xoay'),
  color('Màu sắc', [
    Adjustment.saturation,
    Adjustment.temperature,
    Adjustment.tint,
    Adjustment.vibrance,
  ]),
  details('Chi tiết', [
    Adjustment.sharpness,
    Adjustment.clarity,
    Adjustment.grain,
    Adjustment.vignette,
  ]),
  hsl('HSL'),
  rgb('RGB'),
  curves('Curves'),
  grading('Color Grading');

  const _Group(this.label, [this.controls = const []]);
  final String label;
  final List<Adjustment> controls;
}

class AdjustmentPanel extends StatefulWidget {
  const AdjustmentPanel({
    super.key,
    required this.settings,
    required this.onChanged,
    this.geometry,
    this.onGestureStart,
    this.onGestureEnd,
  });

  final Widget? geometry;
  final VoidCallback? onGestureStart;
  final VoidCallback? onGestureEnd;
  final AdjustmentSettings settings;
  final ValueChanged<AdjustmentSettings> onChanged;

  @override
  State<AdjustmentPanel> createState() => _AdjustmentPanelState();
}

class _AdjustmentPanelState extends State<AdjustmentPanel> {
  _Group group = _Group.light;
  HueBand band = HueBand.red;
  Channel curveChannel = Channel.composite;
  ToneRange tone = ToneRange.midtones;

  AdjustmentSettings get settings => widget.settings;

  @override
  Widget build(BuildContext context) => Column(
        children: [
          Expanded(
            child: KeyedSubtree(
              key: ValueKey(group),
              child: switch (group) {
                _Group.geometry => widget.geometry!,
                _Group.hsl => _hsl(),
                _Group.rgb => _rgb(),
                _Group.curves => _curves(),
                _Group.grading => _grading(),
                _ => ControlStrip(
                    [
                      for (final control in group.controls)
                        _slider(
                          control.label,
                          settings[control],
                          (value) => widget
                              .onChanged(settings.withBasic(control, value)),
                          icon: switch (control) {
                            Adjustment.brightness => Icons.wb_sunny_outlined,
                            Adjustment.contrast => Icons.contrast,
                            Adjustment.exposure => Icons.exposure,
                            Adjustment.highlights => Icons.light_mode,
                            Adjustment.shadows => Icons.dark_mode_outlined,
                            Adjustment.temperature => Icons.thermostat,
                            Adjustment.tint => Icons.colorize,
                            Adjustment.saturation => Icons.water_drop_outlined,
                            Adjustment.vibrance => Icons.palette_outlined,
                            Adjustment.sharpness => Icons.details,
                            Adjustment.clarity => Icons.center_focus_strong,
                            Adjustment.grain => Icons.grain,
                            Adjustment.vignette => Icons.vignette,
                          },
                          min: control.min,
                          format: control == Adjustment.exposure
                              ? (value) =>
                                  '${(value * 2).toStringAsFixed(2)} EV'
                              : null,
                        ),
                    ],
                  ),
              },
            ),
          ),
          Row(
            children: [
              Expanded(
                child: _choices(
                    _Group.values.where(
                        (g) => g != _Group.geometry || widget.geometry != null),
                    group,
                    (g) => g.label,
                    (value) => setState(() => group = value)),
              ),
              if (group != _Group.geometry)
                IconButton(
                  tooltip: 'Đặt lại điều chỉnh',
                  onPressed: () => widget.onChanged(const AdjustmentSettings()),
                  icon: const Icon(Icons.restart_alt, size: 20),
                  visualDensity: VisualDensity.compact,
                ),
            ],
          ),
        ],
      );

  Widget _choices<T>(Iterable<T> values, T selected, String Function(T) label,
          ValueChanged<T> onChanged,
          {Color Function(T)? swatch}) =>
      SizedBox(
        height: 41,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final value in values)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    label: Text(label(value),
                        style: const TextStyle(fontSize: 11)),
                    avatar: swatch == null
                        ? null
                        : CircleAvatar(
                            backgroundColor: swatch(value), radius: 7),
                    showCheckmark: swatch == null,
                    selected: selected == value,
                    onSelected: (_) => onChanged(value),
                    visualDensity: VisualDensity.compact,
                  ),
                ),
            ],
          ),
        ),
      );

  EditControl _slider(
    String label,
    double value,
    ValueChanged<double> onChanged, {
    IconData? icon,
    double min = -1,
    double max = 1,
    int divisions = 200,
    String Function(double)? format,
  }) =>
      (
        label: label,
        art: icon == null ? null : ToolArt(label, icon: icon, size: 32),
        slider: Row(
          children: [
            Expanded(
              child: Semantics(
                label: label,
                child: Slider(
                  min: min,
                  max: max,
                  value: value,
                  divisions: divisions,
                  onChanged: onChanged,
                  onChangeStart: (_) => widget.onGestureStart?.call(),
                  onChangeEnd: (_) => widget.onGestureEnd?.call(),
                  semanticFormatterCallback:
                      format ?? (v) => '${(v * 100).round()}',
                ),
              ),
            ),
            SizedBox(
              width: 58,
              child: Text(
                format?.call(value) ?? '${(value * 100).round()}',
                textAlign: TextAlign.end,
                style: const TextStyle(fontSize: 11),
              ),
            ),
          ],
        )
      );

  Widget _hsl() {
    final value = settings.hsl[band] ?? neutralHsl;
    void change({double? hue, double? saturation, double? lightness}) =>
        widget.onChanged(settings.withHsl(band, (
          hue: hue ?? value.hue,
          saturation: saturation ?? value.saturation,
          lightness: lightness ?? value.lightness,
        )));

    return Column(
      children: [
        Expanded(
          child: ControlStrip([
            _slider('Sắc độ', value.hue, (v) => change(hue: v),
                format: (v) => '${(v * 60).round()}°'),
            _slider('Bão hòa', value.saturation, (v) => change(saturation: v)),
            _slider('Độ sáng', value.lightness, (v) => change(lightness: v)),
          ]),
        ),
        _choices(HueBand.values, band, (b) => b.label,
            (selected) => setState(() => band = selected),
            swatch: (b) => HSVColor.fromAHSV(1, b.degrees, .75, .9).toColor()),
      ],
    );
  }

  static const channelColors = {
    Channel.red: Colors.redAccent,
    Channel.green: Colors.greenAccent,
    Channel.blue: Colors.lightBlueAccent,
  };

  Widget _rgb() => ControlStrip([
        for (final channel in channelColors.keys)
          _slider(
            channel.label,
            settings.rgb[channel] ?? 0,
            (value) => widget.onChanged(settings.withRgb(channel, value)),
          ),
      ]);

  Widget _grading() {
    final grade = settings.grading[tone] ?? neutralGrade;
    void change({double? hue, double? strength, double? lightness}) =>
        widget.onChanged(settings.withGrade(tone, (
          hue: hue ?? grade.hue,
          strength: strength ?? grade.strength,
          lightness: lightness ?? grade.lightness,
        )));

    return Column(
      children: [
        Expanded(
          child: ControlStrip([
            _slider('Màu phủ', grade.hue, (v) => change(hue: v),
                min: 0,
                max: 359,
                divisions: 359,
                format: (v) => '${v.round()}°'),
            _slider('Cường độ', grade.strength, (v) => change(strength: v),
                min: 0, divisions: 100),
            _slider('Độ sáng', grade.lightness, (v) => change(lightness: v)),
          ]),
        ),
        _choices(ToneRange.values, tone, (range) => range.label,
            (range) => setState(() => tone = range)),
      ],
    );
  }

  Widget _curves() {
    final curve = settings.curves[curveChannel] ?? const ToneCurve.identity();
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: _choices(Channel.values, curveChannel, (c) => c.label,
                  (channel) => setState(() => curveChannel = channel)),
            ),
            IconButton(
              tooltip: 'Đặt lại đường cong',
              onPressed: curve.isIdentity
                  ? null
                  : () => widget.onChanged(settings.withCurve(
                      curveChannel, const ToneCurve.identity())),
              icon: const Icon(Icons.replay, size: 18),
              visualDensity: VisualDensity.compact,
            ),
          ],
        ),
        Expanded(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: _CurveEditor(
                key: ValueKey(curveChannel),
                label: 'Đường cong ${curveChannel.label}',
                curve: curve,
                color: channelColors[curveChannel] ??
                    Theme.of(context).colorScheme.primary,
                onChanged: (value) =>
                    widget.onChanged(settings.withCurve(curveChannel, value)),
                onGestureStart: widget.onGestureStart,
                onGestureEnd: widget.onGestureEnd,
              ),
            ),
          ),
        ),
        const Padding(
          padding: EdgeInsets.only(top: 3),
          child: Text('Chạm để thêm, kéo để chỉnh, nhấn giữ để xóa điểm.',
              style: TextStyle(fontSize: 10)),
        ),
      ],
    );
  }
}

class _CurveEditor extends StatefulWidget {
  const _CurveEditor({
    super.key,
    required this.curve,
    required this.label,
    required this.color,
    required this.onChanged,
    this.onGestureStart,
    this.onGestureEnd,
  });
  final VoidCallback? onGestureStart;
  final VoidCallback? onGestureEnd;
  final ToneCurve curve;
  final String label;
  final Color color;
  final ValueChanged<ToneCurve> onChanged;

  @override
  State<_CurveEditor> createState() => _CurveEditorState();
}

class _CurveEditorState extends State<_CurveEditor> {
  static const margin = 8.0;
  static const spacing = .025;
  int? active;
  ToneCurve? dragCurve;

  Offset _position(CurvePoint point, Size size) => Offset(
      margin + point.input * size.width,
      margin + (1 - point.output) * size.height);

  int? _nearest(Offset position, Size size) {
    var radius = 18.0;
    int? nearest;
    for (final (index, point) in widget.curve.points.indexed) {
      final distance = (_position(point, size) - position).distance;
      if (distance <= radius) {
        radius = distance;
        nearest = index;
      }
    }
    return nearest;
  }

  CurvePoint _point(Offset position, Size size) => (
        input: ((position.dx - margin) / size.width).clamp(0.0, 1.0),
        output: (1 - (position.dy - margin) / size.height).clamp(0.0, 1.0),
      );

  ({int index, ToneCurve curve})? _insert(Offset position, Size size) {
    final points = [...widget.curve.points];
    final point = _point(position, size);
    final index = points.indexWhere((p) => p.input > point.input);
    if (index < 1 ||
        points[index].input - point.input < spacing ||
        point.input - points[index - 1].input < spacing) {
      return null;
    }
    points.insert(index, point);
    return (index: index, curve: ToneCurve(points));
  }

  void _startDrag(Offset position, Size size) {
    widget.onGestureStart?.call();
    final nearest = _nearest(position, size);
    if (nearest != null) {
      active = nearest;
      dragCurve = widget.curve;
      return;
    }
    final insertion = _insert(position, size);
    if (insertion != null) {
      active = insertion.index;
      dragCurve = insertion.curve;
      widget.onChanged(insertion.curve);
    }
  }

  void _endDrag() {
    widget.onGestureEnd?.call();
    active = null;
    dragCurve = null;
  }

  void _move(Offset position, Size size) {
    final index = active;
    final curve = dragCurve;
    if (index == null || curve == null) return;
    final points = [...curve.points];
    final point = _point(position, size);
    final input = switch (index) {
      0 => 0.0,
      _ when index == points.length - 1 => 1.0,
      _ => point.input.clamp(
          points[index - 1].input + spacing, points[index + 1].input - spacing),
    };
    points[index] = (input: input, output: point.output);
    final updated = ToneCurve(points);
    dragCurve = updated;
    widget.onChanged(updated);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, bounds) {
          final size =
              Size(bounds.maxWidth - margin * 2, bounds.maxHeight - margin * 2);
          if (size.isEmpty) return const SizedBox.expand();
          return Semantics(
            container: true,
            label: widget.label,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              dragStartBehavior: DragStartBehavior.down,
              onTapUp: (details) {
                if (_nearest(details.localPosition, size) != null) return;
                final insertion = _insert(details.localPosition, size);
                if (insertion != null) widget.onChanged(insertion.curve);
              },
              onPanStart: (details) => _startDrag(details.localPosition, size),
              onPanUpdate: (details) => _move(details.localPosition, size),
              onPanEnd: (_) => _endDrag(),
              onPanCancel: _endDrag,
              onLongPressStart: (details) {
                final index = _nearest(details.localPosition, size);
                if (index == null ||
                    index == 0 ||
                    index == widget.curve.points.length - 1) {
                  return;
                }
                final points = [...widget.curve.points]..removeAt(index);
                widget.onChanged(ToneCurve(points));
              },
              child: CustomPaint(
                painter: _CurvePainter(widget.curve, widget.color),
                child: const SizedBox.expand(),
              ),
            ),
          );
        },
      );
}

class _CurvePainter extends CustomPainter {
  const _CurvePainter(this.curve, this.color);
  final ToneCurve curve;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const inset = _CurveEditorState.margin;
    final graph =
        Rect.fromLTRB(inset, inset, size.width - inset, size.height - inset);
    Offset position(double input, double output) => Offset(
        graph.left + input * graph.width, graph.bottom - output * graph.height);

    final grid = Paint()
      ..color = Colors.white24
      ..style = PaintingStyle.stroke;
    canvas.drawRect(graph, grid);
    canvas.drawLine(graph.bottomLeft, graph.topRight, grid);
    for (var i = 1; i < 4; i++) {
      canvas.drawLine(position(i / 4, 0), position(i / 4, 1), grid);
      canvas.drawLine(position(0, i / 4), position(1, i / 4), grid);
    }
    final start = position(0, curve.sample(0));
    final path = Path()..moveTo(start.dx, start.dy);
    for (var i = 1; i <= 96; i++) {
      final point = position(i / 96, curve.sample(i / 96));
      path.lineTo(point.dx, point.dy);
    }
    canvas.drawPath(
        path,
        Paint()
          ..color = color
          ..strokeWidth = 2
          ..style = PaintingStyle.stroke);
    for (final point in curve.points) {
      final center = position(point.input, point.output);
      canvas.drawCircle(center, 5, Paint()..color = Colors.black);
      canvas.drawCircle(center, 3.5, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(covariant _CurvePainter oldDelegate) =>
      oldDelegate.curve != curve || oldDelegate.color != color;
}
