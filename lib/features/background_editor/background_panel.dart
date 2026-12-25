import '../control_strip.dart';
import 'package:flutter/material.dart';

import '../adjustments/adjustment_panel.dart';
import '../adjustments/adjustment_settings.dart';
import 'background_settings.dart';

enum _Section {
  backdrop('Đổi nền'),
  effects('Hiệu ứng nền'),
  id('Ảnh thẻ'),
  layers('Chỉnh riêng');

  const _Section(this.label);
  final String label;
}

class BackgroundPanel extends StatefulWidget {
  const BackgroundPanel({
    super.key,
    required this.settings,
    required this.hasSubject,
    required this.detecting,
    required this.onSeparate,
    required this.onChange,
    required this.onChoosePhoto,
    required this.onIdPhoto,
    required this.onGestureStart,
    required this.onGestureEnd,
  });

  final BackgroundSettings settings;
  final bool hasSubject, detecting;
  final VoidCallback onSeparate, onChoosePhoto, onGestureStart, onGestureEnd;
  final ValueChanged<BackgroundSettings> onChange;
  final void Function(IdPhotoSize size, int color) onIdPhoto;

  @override
  State<BackgroundPanel> createState() => _BackgroundPanelState();
}

class _BackgroundPanelState extends State<BackgroundPanel> {
  static const colors = {
    'Trắng': 0xffffffff,
    'Xanh dương': 0xff237cc2,
    'Xanh nhạt': 0xffa6ccea,
    'Xám': 0xffdadada,
    'Kem': 0xfff5e5d7,
    'Hồng': 0xffeab4c3,
    'Đen': 0xff17171a,
  };

  _Section section = _Section.backdrop;
  bool editSubject = true;
  int idColor = 0xffffffff;
  BackgroundSettings get settings => widget.settings;

  @override
  Widget build(BuildContext context) {
    if (!widget.hasSubject) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            FilledButton.icon(
              onPressed: widget.detecting ? null : widget.onSeparate,
              icon: widget.detecting
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.person_remove_outlined),
              label: Text(widget.detecting
                  ? 'Đang tách người…'
                  : 'Tách người khỏi nền'),
            ),
            const Text('Tách người để thay nền hoặc chỉnh riêng từng phần.',
                textAlign: TextAlign.center, style: TextStyle(fontSize: 11)),
          ],
        ),
      );
    }

    return SizedBox(
        height: switch (section) {
          _Section.layers => 260,
          _Section.effects => 140,
          _Section.id => 172,
          _Section.backdrop => 198,
        },
        child: Column(children: [
          Expanded(
            child: KeyedSubtree(
              key: ValueKey(section),
              child: switch (section) {
                _Section.backdrop => _backdrops(),
                _Section.effects => _effects(),
                _Section.id => _idPhotos(),
                _Section.layers => _layers(),
              },
            ),
          ),
          Row(
            children: [
              for (final value in _Section.values)
                Expanded(
                  child: Semantics(
                    selected: section == value,
                    child: TextButton(
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 3, vertical: 6),
                        backgroundColor: section == value
                            ? Theme.of(context).colorScheme.secondaryContainer
                            : null,
                      ),
                      onPressed: () => setState(() => section = value),
                      child: Text(value.label,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 11)),
                    ),
                  ),
                ),
            ],
          ),
        ]));
  }

  Widget _rail(List<Widget> controls) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(children: [
          for (final item in controls)
            Padding(padding: const EdgeInsets.only(right: 6), child: item),
        ]),
      );

  Widget _swatches(
          Map<String, int> options, int? selected, ValueChanged<int> change) =>
      _rail([
        for (final entry in options.entries)
          IconButton(
            tooltip: entry.key,
            isSelected: selected == entry.value,
            onPressed: () => change(entry.value),
            icon: CircleAvatar(
              radius: 14,
              backgroundColor: Color(entry.value),
              foregroundColor:
                  ThemeData.estimateBrightnessForColor(Color(entry.value)) ==
                          Brightness.dark
                      ? Colors.white
                      : Colors.black,
              child: selected == entry.value
                  ? const Icon(Icons.check, size: 16)
                  : null,
            ),
          ),
      ]);

  Widget _backdrops() => ListView(children: [
        _rail([
          _mode(BackgroundMode.original, 'Nền gốc'),
          _mode(BackgroundMode.transparent, 'Trong suốt'),
          _mode(BackgroundMode.solid, 'Màu đơn sắc'),
          ChoiceChip(
            label: const Text('Ảnh khác'),
            avatar: const Icon(Icons.photo_library_outlined, size: 17),
            selected: settings.mode == BackgroundMode.photo,
            onSelected: (_) => widget.onChoosePhoto(),
          ),
        ]),
        _swatches(
            colors,
            settings.mode == BackgroundMode.solid ? settings.color : null,
            (color) => widget.onChange(
                settings.copyWith(mode: BackgroundMode.solid, color: color))),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: _chooseColor,
            icon: const Icon(Icons.colorize, size: 18),
            label: const Text('Màu tùy chỉnh'),
          ),
        ),
      ]);

  Future<void> _chooseColor() async {
    var input = (settings.color & 0xffffff).toRadixString(16).padLeft(6, '0');
    String? error;
    final color = await showDialog<int>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          title: const Text('Màu nền tùy chỉnh'),
          content: TextFormField(
            initialValue: input,
            textCapitalization: TextCapitalization.characters,
            decoration: InputDecoration(
                labelText: 'Mã màu hex', prefixText: '#', errorText: error),
            onChanged: (value) => update(() {
              input = value;
              error = null;
            }),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Hủy')),
            FilledButton(
              onPressed: () {
                final hex = input.trim().replaceFirst(RegExp(r'^#'), '');
                if (!RegExp(r'^[0-9a-fA-F]{6}$').hasMatch(hex)) {
                  update(() => error = 'Nhập 6 ký tự từ 0–9 hoặc A–F.');
                  return;
                }
                Navigator.pop(
                    dialogContext, 0xff000000 | int.parse(hex, radix: 16));
              },
              child: const Text('Áp dụng'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || color == null) return;
    widget
        .onChange(settings.copyWith(mode: BackgroundMode.solid, color: color));
  }

  Widget _mode(BackgroundMode value, String label) => ChoiceChip(
        label: Text(label),
        selected: settings.mode == value,
        onSelected: (_) {
          if (settings.mode != value) {
            widget.onChange(settings.copyWith(mode: value));
          }
        },
      );

  BackgroundMode get _visibleBackdrop =>
      settings.mode == BackgroundMode.transparent
          ? BackgroundMode.original
          : settings.mode;

  BackgroundMode get _defocusBackdrop => settings.mode == BackgroundMode.photo
      ? BackgroundMode.photo
      : BackgroundMode.original;

  Widget _effects() => ControlStrip([
        _slider(
            'Làm mờ hậu cảnh',
            settings.blur,
            (value) => widget.onChange(settings.copyWith(
                  blur: value,
                  mode: value > 0 ? _defocusBackdrop : settings.mode,
                ))),
        _slider(
            'Bokeh',
            settings.bokeh,
            (value) => widget.onChange(settings.copyWith(
                  bokeh: value,
                  mode: value > 0 ? _defocusBackdrop : settings.mode,
                ))),
        _slider('Viền chủ thể', settings.outline,
            (value) => widget.onChange(settings.copyWith(outline: value))),
        _slider('Bóng đổ', settings.shadow,
            (value) => widget.onChange(settings.copyWith(shadow: value))),
      ]);

  EditControl _slider(
          String label, double value, ValueChanged<double> change) =>
      (
        label: label,
        art: null,
        slider: Row(children: [
          Expanded(
            child: Slider(
              value: value,
              divisions: 100,
              onChanged: change,
              onChangeStart: (_) => widget.onGestureStart(),
              onChangeEnd: (_) => widget.onGestureEnd(),
              semanticFormatterCallback: (v) => '${(v * 100).round()}%',
            ),
          ),
          SizedBox(
              width: 36,
              child: Text('${(value * 100).round()}%',
                  style: const TextStyle(fontSize: 11),
                  textAlign: TextAlign.end)),
        ])
      );

  Widget _idPhotos() => ListView(children: [
        const Text('Chọn màu nền và kích cỡ để căn ảnh thẻ.'),
        _swatches(
          {'Trắng': colors['Trắng']!, 'Xanh dương': colors['Xanh dương']!},
          idColor,
          (value) => setState(() => idColor = value),
        ),
        _rail([
          for (final size in IdPhotoSize.values)
            ActionChip(
                label: Text(size.label),
                onPressed: () => widget.onIdPhoto(size, idColor)),
        ]),
      ]);

  Widget _layers() => Column(children: [
        Expanded(
          child: AdjustmentPanel(
            key: ValueKey(editSubject),
            settings: editSubject ? settings.subject : settings.backdrop,
            onChanged: (AdjustmentSettings value) {
              if (value ==
                  (editSubject ? settings.subject : settings.backdrop)) {
                return;
              }
              widget.onChange(editSubject
                  ? settings.copyWith(subject: value)
                  : settings.copyWith(
                      backdrop: value,
                      mode:
                          value.isNeutral ? settings.mode : _visibleBackdrop));
            },
            onGestureStart: widget.onGestureStart,
            onGestureEnd: widget.onGestureEnd,
          ),
        ),
        _rail([
          ChoiceChip(
            label: const Text('Chủ thể'),
            selected: editSubject,
            onSelected: (_) => setState(() => editSubject = true),
          ),
          ChoiceChip(
            label: const Text('Hậu cảnh'),
            selected: !editSubject,
            onSelected: (_) => setState(() => editSubject = false),
          ),
        ]),
      ]);
}
