import 'dart:js_interop';
import 'dart:typed_data';

@JS('lumieInpaint')
external JSPromise<JSFloat32Array> _predict(
    JSFloat32Array input, JSString url, JSString sha256);

Future<Float32List> runModel(
    Float32List input, String url, String sha256) async {
  return (await _predict(input.toJS, url.toJS, sha256.toJS).toDart).toDart;
}
