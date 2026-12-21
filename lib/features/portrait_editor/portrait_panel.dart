import 'package:flutter/material.dart';

import 'portrait_settings.dart';

enum PortraitSection { face, skin, makeup, body, hair }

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
  final bool? hairBrushAdds;
  final ValueChanged<bool?>? onHairBrush;
  final double defaultSmoothing;
  final bool markingSpots;
  final VoidCallback? onToggleSpots;

  @override
  State<PortraitPanel> createState() => _PortraitPanelState();
}

class _PortraitPanelState extends State<PortraitPanel> {
  String? group;
  bool get body => widget.section == PortraitSection.body;
  FaceEdits get face => widget.edits.face(widget.selectedFace);

  void changeFace(FaceEdits value) =>
      widget.onChanged(widget.edits.withFace(widget.selectedFace, value));

  @override
  Widget build(BuildContext context) {
    if (body ? !widget.hasSubject : widget.faceCount == 0) {
      final label = body ? 'Nhận diện chủ thể' : 'Nhận diện khuôn mặt';
      return Center(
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
      );
    }

    final options = switch (widget.section) {
      PortraitSection.face => faceOptions,
      PortraitSection.skin => skinOptions,
      PortraitSection.makeup => makeupOptions,
      _ => const <String, List<PortraitOption>>{},
    };
    final selected =
        options.containsKey(group) ? group : options.keys.firstOrNull;
    return Column(children: [
      if (!body && widget.faceCount > 1)
        _rail([
          for (var i = 0; i < widget.faceCount; i++)
            _chip('Người ${i + 1}', i == widget.selectedFace,
                () => widget.onFaceSelected(i)),
        ]),
      if (options.length > 1)
        _rail([
          for (final key in options.keys)
            _chip(key, selected == key, () => setState(() => group = key)),
        ]),
      Expanded(
        child: KeyedSubtree(
          key: ValueKey((widget.section, selected, widget.selectedFace)),
          child: switch (widget.section) {
            PortraitSection.body => _bodyControls(),
            PortraitSection.hair => _hairControls(),
            _ => ListView(
                children: [
                  if (widget.section == PortraitSection.makeup)
                    _rail([
                      for (final look in MakeupLook.values)
                        ActionChip(
                          label: Text(look.label),
                          onPressed: () => changeFace(face.withLook(look)),
                        ),
                    ]),
                  if (widget.section == PortraitSection.skin &&
                      selected == 'Khuyết điểm')
                    _rail([
                      _chip(
                          widget.markingSpots
                              ? 'Chạm vào khuyết điểm trên ảnh'
                              : 'Chấm xóa khuyết điểm',
                          widget.markingSpots,
                          () => widget.onToggleSpots?.call()),
                    ]),
                  for (final option
                      in options[selected] ?? const <PortraitOption>[])
                    _slider(
                        option.label,
                        option.key == 'skin.smooth'
                            ? face.values[option.key] ?? widget.defaultSmoothing
                            : face[option.key],
                        (value) =>
                            changeFace(face.withValue(option.key, value)),
                        signed: option.signed),
                ],
              ),
          },
        ),
      ),
    ]);
  }

  Widget _bodyControls() => ListView(children: [
        SwitchListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: const Text('Bảo vệ nền'),
          value: widget.edits.protectBackground,
          onChanged: (value) =>
              widget.onChanged(widget.edits.copyWith(protectBackground: value)),
        ),
        for (final option in bodyOptions)
          _slider(
              option.label,
              widget.edits.body[option.key] ?? 0,
              (value) =>
                  widget.onChanged(widget.edits.withBody(option.key, value)),
              signed: option.signed),
        _slider(
            'Vị trí eo',
            widget.edits.waistPosition,
            (value) =>
                widget.onChanged(widget.edits.copyWith(waistPosition: value)),
            min: .25,
            max: .7),
        _slider(
            'Điểm bắt đầu chân',
            widget.edits.legPosition,
            (value) =>
                widget.onChanged(widget.edits.copyWith(legPosition: value)),
            min: .38,
            max: .8),
      ]);

  Widget _hairControls() => ListView(children: [
        _rail([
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
        ]),
        if (widget.hairBrushAdds != null)
          const Text('Kéo trên ảnh để tô hoặc xóa vùng tóc.',
              style: TextStyle(fontSize: 11)),
        _rail([
          for (final style in HairStyle.values)
            _chip(style.label, face.style == style,
                () => changeFace(face.copyWith(style: style))),
        ]),
        _rail([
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
        ]),
        for (final option in hairOptions)
          _slider(option.label, face[option.key],
              (value) => changeFace(face.withValue(option.key, value)),
              signed: option.signed),
      ]);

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

  Widget _slider(String label, double value, ValueChanged<double> onChanged,
          {bool signed = false, double? min, double max = 1}) =>
      Row(children: [
        SizedBox(
            width: 111,
            child: Text(label, style: const TextStyle(fontSize: 11))),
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
      ]);
}
