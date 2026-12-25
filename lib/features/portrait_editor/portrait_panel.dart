import '../control_strip.dart';
import '../tool_art.dart';
import 'package:flutter/material.dart';

import 'portrait_settings.dart';

enum PortraitSection { face, skin, makeup, body, hair, shape }

class PortraitPanel extends StatefulWidget {
  const PortraitPanel({
    super.key,
    required this.section,
    required this.edits,
    required this.faceCount,
    required this.selectedFace,
    required this.detecting,
    required this.hasSubject,
    required this.onDetect,
    required this.onFaceSelected,
    required this.onChanged,
    required this.onGestureStart,
    required this.onGestureEnd,
    this.onBeautyChanged,
    this.onShape,
    this.shapeControls,
    this.hairBrushAdds,
    this.onHairBrush,
    this.defaultSmoothing = 0,
    this.markingSpots = false,
    this.onToggleSpots,
  });

  final PortraitSection section;
  final PortraitEdits edits;
  final int faceCount, selectedFace;
  final bool detecting, hasSubject;
  final VoidCallback onDetect, onGestureStart, onGestureEnd;
  final ValueChanged<int> onFaceSelected;
  final ValueChanged<PortraitEdits> onChanged;
  final ValueChanged<bool>? onBeautyChanged;
  final VoidCallback? onShape;
  final Widget? shapeControls;
  final bool? hairBrushAdds;
  final ValueChanged<bool?>? onHairBrush;
  final double defaultSmoothing;
  final bool markingSpots;
  final VoidCallback? onToggleSpots;

  @override
  State<PortraitPanel> createState() => _PortraitPanelState();
}

class _PortraitPanelState extends State<PortraitPanel> {
  bool get body => widget.section == PortraitSection.body;
  FaceEdits get face => widget.edits.face(widget.selectedFace);

  void changeFace(FaceEdits value) =>
      widget.onChanged(widget.edits.withFace(widget.selectedFace, value));

  @override
  Widget build(BuildContext context) {
    final shaping = widget.section == PortraitSection.shape;
    final tabs = <Widget>[
      if (widget.onBeautyChanged != null &&
          (widget.section == PortraitSection.skin ||
              widget.section == PortraitSection.makeup ||
              shaping)) ...[
        _chip('Da', widget.section == PortraitSection.skin,
            () => widget.onBeautyChanged!(false)),
        if (widget.onShape != null)
          _chip('Điều chỉnh hình dáng', shaping, widget.onShape!),
        _chip('Trang điểm', widget.section == PortraitSection.makeup,
            () => widget.onBeautyChanged!(true)),
      ],
    ];
    if (shaping) {
      return Column(
          children: [Expanded(child: widget.shapeControls!), _rail(tabs)]);
    }
    if (body ? !widget.hasSubject : widget.faceCount == 0) {
      final label = body ? 'Nhận diện chủ thể' : 'Nhận diện khuôn mặt';
      return Column(children: [
        Expanded(
            child: Center(
          child: FilledButton.icon(
            onPressed: widget.detecting ? null : widget.onDetect,
            icon: widget.detecting
                ? const SizedBox.square(
                    dimension: 14,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : Icon(body
                    ? Icons.accessibility_new
                    : Icons.face_retouching_natural),
            label: Text(widget.detecting ? 'Đang nhận diện…' : label),
          ),
        )),
        if (tabs.isNotEmpty) _rail(tabs)
      ]);
    }

    final options = switch (widget.section) {
      PortraitSection.face => faceOptions,
      PortraitSection.skin => skinOptions,
      PortraitSection.makeup => makeupOptions,
      _ => const <String, List<PortraitOption>>{},
    };
    final extras = <Widget>[
      ...tabs,
      if (!body && widget.faceCount > 1)
        for (var i = 0; i < widget.faceCount; i++)
          _chip('Người ${i + 1}', i == widget.selectedFace,
              () => widget.onFaceSelected(i)),
      if (body)
        _chip(
            'Bảo vệ nền',
            widget.edits.protectBackground,
            () => widget.onChanged(widget.edits
                .copyWith(protectBackground: !widget.edits.protectBackground))),
      if (widget.section == PortraitSection.makeup)
        for (final look in MakeupLook.values)
          ActionChip(
              label: Text(look.label),
              onPressed: () => changeFace(face.withLook(look)),
              visualDensity: VisualDensity.compact),
      if (widget.section == PortraitSection.skin)
        _chip(
            widget.markingSpots
                ? 'Chạm vào khuyết điểm trên ảnh'
                : 'Chấm xóa khuyết điểm',
            widget.markingSpots,
            () => widget.onToggleSpots?.call()),
      if (widget.section == PortraitSection.hair) ..._hairExtras(),
    ];
    return Column(children: [
      Expanded(
          child: ControlStrip([
        if (body) ..._bodyControls(),
        for (final option in [
          ...options.values.expand((items) => items),
          if (widget.section == PortraitSection.hair) ...hairOptions
        ])
          _slider(
              option.label,
              option.key == 'skin.smooth'
                  ? face.values[option.key] ?? widget.defaultSmoothing
                  : face[option.key],
              (value) => changeFace(face.withValue(option.key, value)),
              feature: option.key,
              signed: option.signed),
      ])),
      if (extras.isNotEmpty) _rail(extras),
    ]);
  }

  List<EditControl> _bodyControls() => [
        for (final option in bodyOptions)
          _slider(
              option.label,
              widget.edits.body[option.key] ?? 0,
              (value) =>
                  widget.onChanged(widget.edits.withBody(option.key, value)),
              feature: option.key,
              signed: option.signed),
        _slider(
            'Vị trí eo',
            widget.edits.waistPosition,
            (value) =>
                widget.onChanged(widget.edits.copyWith(waistPosition: value)),
            feature: 'body.waistPosition',
            min: .25,
            max: .7),
        _slider(
            'Điểm bắt đầu chân',
            widget.edits.legPosition,
            (value) =>
                widget.onChanged(widget.edits.copyWith(legPosition: value)),
            feature: 'body.legPosition',
            min: .38,
            max: .8),
      ];

  List<Widget> _hairExtras() => [
        _chip(
            'Chỉnh vùng tóc',
            widget.hairBrushAdds == true,
            () => widget.onHairBrush
                ?.call(widget.hairBrushAdds == true ? null : true)),
        _chip(
            'Xóa vùng tô',
            widget.hairBrushAdds == false,
            () => widget.onHairBrush
                ?.call(widget.hairBrushAdds == false ? null : false)),
        if (face.hairStrokes.isNotEmpty)
          ActionChip(
              label: const Text('Đặt lại vùng'),
              onPressed: () =>
                  changeFace(face.copyWith(hairStrokes: const []))),
        for (final style in HairStyle.values)
          _chip(style.label, face.style == style,
              () => changeFace(face.copyWith(style: style))),
        for (final entry in const {
          'Nâu hạt dẻ': 0x7d4035,
          'Nâu vàng': 0xc58a4c,
          'Đỏ rượu': 0x8b2940,
          'Tím khói': 0x805994,
          'Xanh đen': 0x365075,
          'Xám bạc': 0xb0b5c0,
        }.entries)
          IconButton(
            tooltip: entry.key,
            onPressed: () => changeFace(face
                .copyWith(hairColor: entry.value)
                .withValue('hair.color',
                    face['hair.color'] == 0 ? .7 : face['hair.color'])),
            icon: CircleAvatar(
              backgroundColor: Color(0xff000000 | entry.value),
              foregroundColor: Colors.white,
              radius: 13,
              child: entry.value == face.hairColor && face['hair.color'] > 0
                  ? const Icon(Icons.check, size: 15)
                  : null,
            ),
          ),
      ];

  Widget _chip(String label, bool selected, VoidCallback onTap) => ChoiceChip(
        label: Text(label, style: const TextStyle(fontSize: 11)),
        showCheckmark: false,
        selected: selected,
        onSelected: (_) => onTap(),
        visualDensity: VisualDensity.compact,
      );

  Widget _rail(List<Widget> children) => SizedBox(
        height: 40,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: [
            for (final child in children)
              Padding(padding: const EdgeInsets.only(right: 6), child: child),
          ]),
        ),
      );

  EditControl _slider(
          String label, double value, ValueChanged<double> onChanged,
          {required String feature,
          bool signed = false,
          double? min,
          double max = 1}) =>
      (
        label: label,
        art: ToolArt(feature, size: 30),
        slider: Row(children: [
          Expanded(
            child: Semantics(
              label: label,
              child: Slider(
                min: min ?? (signed ? -1 : 0),
                max: max,
                value: value,
                onChanged: onChanged,
                onChangeStart: (_) => widget.onGestureStart(),
                onChangeEnd: (_) => widget.onGestureEnd(),
              ),
            ),
          ),
          SizedBox(
              width: 27,
              child: Text('${(value * 100).round()}',
                  textAlign: TextAlign.end,
                  style: const TextStyle(fontSize: 10))),
        ])
      );
}
