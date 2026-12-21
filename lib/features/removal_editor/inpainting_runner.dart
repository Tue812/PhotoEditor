import 'dart:typed_data';

import 'inpainting_platform.dart'
    if (dart.library.js_interop) 'inpainting_web.dart' as platform;

// LaMa weights, exported with fixed 512×512 input for CPU and WebAssembly.
const _modelUrl =
    'https://huggingface.co/g-ronimo/lama/resolve/7be723c/lama_512_int8.onnx';
const _modelSha256 =
    'cab19978adc306622fe37ef60d4a52103b99c98141d499c2a2366a7ed1255dbe';

Future<Float32List> runInpainting(Float32List input) =>
    platform.runModel(input, _modelUrl, _modelSha256);
