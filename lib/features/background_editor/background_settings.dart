import 'dart:typed_data';

import '../adjustments/adjustment_settings.dart';

enum BackgroundMode { original, transparent, solid, photo }

typedef BackgroundPhoto = ({Uint8List original, Uint8List preview});

class BackgroundSettings {
  const BackgroundSettings({
    this.mode = BackgroundMode.original,
    this.color = 0xffffffff,
    this.photo,
    this.blur = 0,
    this.bokeh = 0,
    this.outline = 0,
    this.shadow = 0,
    this.subject = const AdjustmentSettings(),
    this.backdrop = const AdjustmentSettings(),
  });

  final BackgroundMode mode;
  final int color;
  final BackgroundPhoto? photo;
  final double blur, bokeh, outline, shadow;
  final AdjustmentSettings subject, backdrop;

  bool get isNeutral =>
      mode == BackgroundMode.original &&
      blur == 0 &&
      bokeh == 0 &&
      outline == 0 &&
      shadow == 0 &&
      subject.isNeutral &&
      backdrop.isNeutral;

  BackgroundSettings copyWith({
    BackgroundMode? mode,
    int? color,
    BackgroundPhoto? photo,
    double? blur,
    double? bokeh,
    double? outline,
    double? shadow,
    AdjustmentSettings? subject,
    AdjustmentSettings? backdrop,
  }) =>
      BackgroundSettings(
        mode: mode ?? this.mode,
        color: color ?? this.color,
        photo: photo ?? this.photo,
        blur: blur ?? this.blur,
        bokeh: bokeh ?? this.bokeh,
        outline: outline ?? this.outline,
        shadow: shadow ?? this.shadow,
        subject: subject ?? this.subject,
        backdrop: backdrop ?? this.backdrop,
      );
}

enum IdPhotoSize {
  threeByFour('3 × 4 cm', 354, 472, 3, 4),
  fourBySix('4 × 6 cm', 472, 708, 2, 3),
  twoInches('2 × 2 inch', 600, 600, 1, 1);

  const IdPhotoSize(
      this.label, this.width, this.height, this.ratioWidth, this.ratioHeight);
  final String label;
  final int width, height, ratioWidth, ratioHeight;
}

class PersonMask {
  PersonMask(Float32List confidence, this.width, this.height)
      : opacity = Float32List.fromList(
          confidence.map((c) => ((c - .18) / .64).clamp(0.0, 1.0)).toList(),
        );

  PersonMask.fromOpacity(this.opacity, this.width, this.height)
      : assert(opacity.length == width * height);

  final Float32List opacity;
  final int width, height;

  bool get hasSubject {
    var count = 0;
    final minimum = (width * height / 250).ceil();
    for (final alpha in opacity) {
      if (alpha >= .7 && ++count >= minimum) return true;
    }
    return false;
  }

  double sample(double u, double v) {
    final x = (u * width - .5).clamp(0.0, width - 1.0);
    final y = (v * height - .5).clamp(0.0, height - 1.0);
    final x0 = x.floor(), y0 = y.floor();
    final a = opacity[y0 * width + x0];
    final b = opacity[y0 * width + x.ceil()];
    final c = opacity[y.ceil() * width + x0];
    final d = opacity[y.ceil() * width + x.ceil()];
    final top = a + (b - a) * (x - x0);
    final bottom = c + (d - c) * (x - x0);
    return top + (bottom - top) * (y - y0);
  }
}
