enum Adjustment {
  brightness('Độ sáng'),
  contrast('Độ tương phản'),
  exposure('Độ phơi sáng'),
  saturation('Độ bão hòa'),
  highlights('Vùng sáng'),
  shadows('Vùng tối'),
  temperature('Nhiệt độ màu'),
  tint('Sắc thái màu'),
  vibrance('Độ rực màu'),
  sharpness('Độ sắc nét', min: 0),
  clarity('Độ rõ nét'),
  grain('Hạt nhiễu', min: 0),
  vignette('Tối viền', min: 0);

  const Adjustment(this.label, {this.min = -1});
  final String label;
  final double min;
}

enum HueBand {
  red('Đỏ', 0),
  orange('Cam', 30),
  yellow('Vàng', 60),
  green('Lục', 120),
  aqua('Lam lục', 180),
  blue('Lam', 225),
  purple('Tím', 270),
  magenta('Hồng tím', 315);

  const HueBand(this.label, this.degrees);
  final String label;
  final double degrees;
}

enum Channel {
  composite('RGB'),
  red('Đỏ'),
  green('Lục'),
  blue('Lam');

  const Channel(this.label);
  final String label;
}

enum ToneRange {
  shadows('Vùng tối'),
  midtones('Trung gian'),
  highlights('Vùng sáng');

  const ToneRange(this.label);
  final String label;
}

typedef HslAdjustment = ({double hue, double saturation, double lightness});
typedef GradeAdjustment = ({double hue, double strength, double lightness});

const neutralHsl = (hue: 0.0, saturation: 0.0, lightness: 0.0);
const neutralGrade = (hue: 0.0, strength: 0.0, lightness: 0.0);

class AdjustmentSettings {
  const AdjustmentSettings._({
    this.basic = const {},
    this.hsl = const {},
    this.rgb = const {},
    this.curves = const {},
    this.grading = const {},
  });

  const AdjustmentSettings() : this._();

  final Map<Adjustment, double> basic;
  final Map<HueBand, HslAdjustment> hsl;
  final Map<Channel, double> rgb;
  final Map<Channel, ToneCurve> curves;
  final Map<ToneRange, GradeAdjustment> grading;

  bool get isNeutral =>
      basic.isEmpty &&
      hsl.isEmpty &&
      rgb.isEmpty &&
      curves.isEmpty &&
      grading.values
          .every((value) => value.strength == 0 && value.lightness == 0);

  double operator [](Adjustment adjustment) => basic[adjustment] ?? 0;

  AdjustmentSettings withBasic(Adjustment adjustment, double value) =>
      _copy(basic: _update(basic, adjustment, value == 0 ? null : value));

  AdjustmentSettings withHsl(HueBand band, HslAdjustment value) =>
      _copy(hsl: _update(hsl, band, value == neutralHsl ? null : value));

  AdjustmentSettings withRgb(Channel channel, double value) =>
      _copy(rgb: _update(rgb, channel, value == 0 ? null : value));

  AdjustmentSettings withCurve(Channel channel, ToneCurve value) =>
      _copy(curves: _update(curves, channel, value.isIdentity ? null : value));

  AdjustmentSettings withGrade(ToneRange range, GradeAdjustment value) => _copy(
      grading: _update(grading, range, value == neutralGrade ? null : value));

  AdjustmentSettings _copy({
    Map<Adjustment, double>? basic,
    Map<HueBand, HslAdjustment>? hsl,
    Map<Channel, double>? rgb,
    Map<Channel, ToneCurve>? curves,
    Map<ToneRange, GradeAdjustment>? grading,
  }) =>
      AdjustmentSettings._(
        basic: basic ?? this.basic,
        hsl: hsl ?? this.hsl,
        rgb: rgb ?? this.rgb,
        curves: curves ?? this.curves,
        grading: grading ?? this.grading,
      );

  static Map<K, V> _update<K, V>(Map<K, V> map, K key, V? value) {
    final next = Map<K, V>.of(map);
    if (value == null) {
      next.remove(key);
    } else {
      next[key] = value;
    }
    return Map.unmodifiable(next);
  }
}

typedef CurvePoint = ({double input, double output});

class ToneCurve {
  ToneCurve(Iterable<CurvePoint> points) : points = List.unmodifiable(points);
  const ToneCurve.identity()
      : points = const [(input: 0, output: 0), (input: 1, output: 1)];

  final List<CurvePoint> points;
  bool get isIdentity =>
      points.length == 2 && points.first.output == 0 && points.last.output == 1;

  double _slope(int segment) {
    final a = points[segment], b = points[segment + 1];
    return (b.output - a.output) / (b.input - a.input);
  }

  double _tangent(int index) {
    if (index == 0) return _slope(0);
    if (index == points.length - 1) return _slope(index - 1);
    final before = _slope(index - 1), after = _slope(index);
    return before * after <= 0 ? 0 : 2 * before * after / (before + after);
  }

  double sample(double input) {
    final x = input.clamp(0.0, 1.0);
    var i = 0;
    while (i < points.length - 2 && points[i + 1].input < x) {
      i++;
    }
    final a = points[i], b = points[i + 1];
    final width = b.input - a.input;
    final t = (x - a.input) / width;
    final t2 = t * t, t3 = t2 * t;
    // Cubic Hermite interpolation with tangents that avoid overshoot at extrema.
    return (2 * t3 - 3 * t2 + 1) * a.output +
        (t3 - 2 * t2 + t) * width * _tangent(i) +
        (-2 * t3 + 3 * t2) * b.output +
        (t3 - t2) * width * _tangent(i + 1);
  }
}
