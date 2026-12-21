import 'dart:typed_data';

import 'package:flutter/services.dart';

const _channel = MethodChannel('lumie/inpainting');

Future<Float32List> runModel(
    Float32List input, String url, String sha256) async {
  final result = await _channel.invokeMethod<Float32List>(
      'predict', {'input': input, 'url': url, 'sha256': sha256});
  if (result == null) throw StateError('No inpainting result');
  return result;
}
