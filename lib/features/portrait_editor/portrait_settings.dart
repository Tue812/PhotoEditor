import 'dart:ui';
import 'shape_warp.dart';

class PortraitOption {
  const PortraitOption(this.key, this.label, {this.signed = false});
  final String key, label;
  final bool signed;
}

const faceOptions = <String, List<PortraitOption>>{
  'Khuôn mặt': [
    PortraitOption('Khuôn mặt|Thon thả', 'Thon mặt'),
    PortraitOption('Khuôn mặt|V-line', 'V-line'),
    PortraitOption('Khuôn mặt|Mặt nhỏ', 'Thu nhỏ mặt'),
    PortraitOption('Khuôn mặt|Độ rộng', 'Độ rộng mặt', signed: true),
    PortraitOption('face.balance', 'Cân đối tổng thể'),
  ],
  'Hàm và cằm': [
    PortraitOption('face.jaw', 'Thu gọn hàm'),
    PortraitOption('face.jawAngle', 'Góc hàm', signed: true),
    PortraitOption('Khuôn mặt|Cằm dài', 'Kéo dài / thu ngắn cằm', signed: true),
    PortraitOption('face.chinWidth', 'Độ rộng cằm', signed: true),
  ],
  'Má và trán': [
    PortraitOption('face.cheeks', 'Thu gọn má'),
    PortraitOption('face.cheekLift', 'Nâng gò má'),
    PortraitOption('face.foreheadHeight', 'Chiều cao trán', signed: true),
    PortraitOption('face.foreheadWidth', 'Chiều rộng trán', signed: true),
  ],
  'Mắt và mày': [
    PortraitOption('Mắt|Kích cỡ', 'To mắt', signed: true),
    PortraitOption('Mắt|Độ rộng', 'Kéo dài mắt', signed: true),
    PortraitOption('Mắt|Độ cao', 'Chiều cao mắt', signed: true),
    PortraitOption('Mắt|Khoảng cách', 'Khoảng cách mắt', signed: true),
    PortraitOption('Mắt|Nâng đuôi', 'Nâng / hạ đuôi mắt', signed: true),
    PortraitOption('Lông mày|Độ cao', 'Nâng / hạ lông mày', signed: true),
    PortraitOption('face.browGap', 'Khoảng cách lông mày', signed: true),
    PortraitOption('Lông mày|Độ cong', 'Độ cong lông mày', signed: true),
  ],
  'Mũi và môi': [
    PortraitOption('Mũi|Thu nhỏ', 'Thu nhỏ mũi'),
    PortraitOption('Mũi|Chiều dài', 'Chiều dài mũi', signed: true),
    PortraitOption('Mũi|Sống mũi', 'Nâng sống mũi', signed: true),
    PortraitOption('face.noseWings', 'Cánh mũi', signed: true),
    PortraitOption('Môi|Kích cỡ', 'Kích thước miệng', signed: true),
    PortraitOption('Môi|Độ rộng', 'Độ rộng miệng', signed: true),
    PortraitOption('Môi|Độ dày', 'Độ dày môi', signed: true),
    PortraitOption('face.philtrum', 'Kéo dài / thu ngắn nhân trung',
        signed: true),
  ],
  'Tỷ lệ': [
    PortraitOption('Tỷ lệ|Phần trên khuôn mặt', 'Phần trên khuôn mặt',
        signed: true),
    PortraitOption('Tỷ lệ|Phần giữa khuôn mặt', 'Phần giữa khuôn mặt',
        signed: true),
    PortraitOption('Tỷ lệ|Phần dưới khuôn mặt', 'Phần dưới khuôn mặt',
        signed: true),
  ],
};

const skinOptions = <String, List<PortraitOption>>{
  'Da': [
    PortraitOption('skin.smooth', 'Làm mịn da'),
    PortraitOption('skin.bright', 'Làm trắng da'),
    PortraitOption('skin.even', 'Làm đều màu da'),
    PortraitOption('skin.shine', 'Giảm bóng dầu'),
    PortraitOption('skin.texture', 'Giữ kết cấu da'),
  ],
  'Khuyết điểm': [
    PortraitOption('skin.acne', 'Giảm mụn'),
    PortraitOption('skin.freckles', 'Giảm tàn nhang'),
    PortraitOption('skin.wrinkles', 'Giảm nếp nhăn'),
    PortraitOption('skin.smileLines', 'Giảm rãnh cười'),
  ],
  'Mắt và răng': [
    PortraitOption('skin.circles', 'Giảm quầng thâm'),
    PortraitOption('skin.bags', 'Giảm bọng mắt'),
    PortraitOption('skin.eyes', 'Làm sáng mắt'),
    PortraitOption('skin.teeth', 'Làm trắng răng'),
  ],
};

const makeupOptions = <String, List<PortraitOption>>{
  'Môi và da': [
    PortraitOption('makeup.lips', 'Son môi'),
    PortraitOption('makeup.blush', 'Má hồng'),
    PortraitOption('makeup.foundation', 'Kem nền'),
    PortraitOption('makeup.highlight', 'Highlight'),
    PortraitOption('makeup.contour', 'Tạo khối'),
  ],
  'Mắt và mày': [
    PortraitOption('makeup.shadow', 'Phấn mắt'),
    PortraitOption('makeup.liner', 'Kẻ mắt'),
    PortraitOption('makeup.lashes', 'Lông mi'),
    PortraitOption('makeup.brows', 'Lông mày'),
    PortraitOption('makeup.contacts', 'Kính áp tròng'),
  ],
};

const bodyOptions = [
  PortraitOption('body.legs', 'Kéo dài chân', signed: true),
  PortraitOption('body.height', 'Chiều cao', signed: true),
  PortraitOption('body.waist', 'Thu nhỏ eo'),
  PortraitOption('body.shoulders', 'Kích thước vai', signed: true),
  PortraitOption('body.arms', 'Thu nhỏ bắp tay'),
  PortraitOption('body.legWidth', 'Kích thước chân', signed: true),
  PortraitOption('body.head', 'Tỷ lệ đầu / cơ thể', signed: true),
  PortraitOption('body.curve', 'Đường cong cơ thể', signed: true),
];

const hairOptions = [
  PortraitOption('hair.color', 'Cường độ màu'),
  PortraitOption('hair.thickness', 'Độ dày', signed: true),
  PortraitOption('hair.volume', 'Độ phồng', signed: true),
  PortraitOption('hair.line', 'Đường chân tóc', signed: true),
  PortraitOption('hair.flyaways', 'Giảm tóc con'),
  PortraitOption('hair.smooth', 'Làm mượt'),
  PortraitOption('hair.shine', 'Làm bóng'),
];

enum MakeupLook {
  natural('Tự nhiên', 0xc05865, 0x8f5a64, 0x735347, .38),
  rosy('Tông hồng', 0xc54475, 0xb44e85, 0xa56176, .6),
  evening('Sắc nét', 0xa73243, 0x714754, 0x353049, .82);

  const MakeupLook(
      this.label, this.lips, this.blush, this.shadow, this.strength);
  final String label;
  final int lips, blush, shadow;
  final double strength;
}

enum HairStyle {
  original('Giữ dáng'),
  shorter('Tóc ngắn hơn'),
  longer('Tóc dài hơn'),
  swept('Mái lệch'),
  lifted('Phồng đỉnh');

  const HairStyle(this.label);
  final String label;
}

class HairStroke {
  const HairStroke(this.points, {required this.add});
  final List<Offset> points;
  final bool add;
}

class FaceEdits {
  const FaceEdits({
    this.values = const {},
    this.look = MakeupLook.natural,
    this.hairColor = 0x7d4035,
    this.style = HairStyle.original,
    this.hairStrokes = const [],
    this.spots = const [],
  });

  final Map<String, double> values;
  final MakeupLook look;
  final int hairColor;
  final HairStyle style;
  final List<HairStroke> hairStrokes;
  final List<Offset> spots;

  double operator [](String key) => values[key] ?? 0;

  FaceEdits withValue(String key, double value) {
    final next = Map<String, double>.of(values);
    if (value == 0 && key != 'skin.smooth') {
      next.remove(key);
    } else {
      next[key] = value;
    }
    return copyWith(values: Map.unmodifiable(next));
  }

  FaceEdits withLook(MakeupLook value) {
    final strength = value.strength;
    return copyWith(
        look: value,
        values: Map.unmodifiable({
          ...values,
          'makeup.lips': strength,
          'makeup.blush': strength * .7,
          'makeup.foundation': strength * .42,
          'makeup.shadow': strength * .62,
          'makeup.liner': strength * .7,
          'makeup.lashes': strength * .55,
          'makeup.brows': strength * .5,
          'makeup.highlight': strength * .44,
          'makeup.contour': strength * .4,
        }));
  }

  FaceEdits copyWith({
    Map<String, double>? values,
    MakeupLook? look,
    int? hairColor,
    HairStyle? style,
    List<HairStroke>? hairStrokes,
    List<Offset>? spots,
  }) =>
      FaceEdits(
        values: values ?? this.values,
        look: look ?? this.look,
        hairColor: hairColor ?? this.hairColor,
        style: style ?? this.style,
        hairStrokes: hairStrokes ?? this.hairStrokes,
        spots: spots ?? this.spots,
      );

  bool get renders =>
      spots.isNotEmpty ||
      style != HairStyle.original ||
      values.entries.any(
        (entry) => entry.key != 'skin.texture' && entry.value != 0,
      );
}

class PortraitEdits {
  const PortraitEdits({
    this.faces = const {},
    this.body = const {},
    this.shapes = const [],
    this.protectBackground = true,
    this.waistPosition = .47,
    this.legPosition = .59,
  });

  final Map<int, FaceEdits> faces;
  final Map<String, double> body;
  final List<ShapeStroke> shapes;
  final bool protectBackground;
  final double waistPosition, legPosition;

  FaceEdits face(int index) => faces[index] ?? const FaceEdits();
  bool get renders =>
      shapes.isNotEmpty ||
      body.isNotEmpty ||
      faces.values.any((face) => face.renders);
  PortraitEdits withFace(int index, FaceEdits value) =>
      copyWith(faces: Map.unmodifiable({...faces, index: value}));
  PortraitEdits withBody(String key, double value) {
    final next = Map<String, double>.of(body);
    if (value == 0) {
      next.remove(key);
    } else {
      next[key] = value;
    }
    return copyWith(body: Map.unmodifiable(next));
  }

  PortraitEdits copyWith({
    Map<int, FaceEdits>? faces,
    Map<String, double>? body,
    List<ShapeStroke>? shapes,
    bool? protectBackground,
    double? waistPosition,
    double? legPosition,
  }) =>
      PortraitEdits(
        faces: faces ?? this.faces,
        body: body ?? this.body,
        shapes: shapes ?? this.shapes,
        protectBackground: protectBackground ?? this.protectBackground,
        waistPosition: waistPosition ?? this.waistPosition,
        legPosition: legPosition ?? this.legPosition,
      );
}
