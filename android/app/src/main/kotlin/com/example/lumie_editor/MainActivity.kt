package com.example.lumie_editor

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMethodCodec

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        val context = applicationContext
        MethodChannel(
            messenger, "lumie/inpainting", StandardMethodCodec.INSTANCE,
            messenger.makeBackgroundTaskQueue(),
        ).setMethodCallHandler { call, result ->
            if (call.method != "predict") {
                result.notImplemented()
            } else {
                try {
                    result.success(
                        InpaintingModel.predict(
                            context,
                            requireNotNull(call.argument<FloatArray>("input")),
                            requireNotNull(call.argument<String>("url")),
                            requireNotNull(call.argument<String>("sha256")),
                        ),
                    )
                } catch (error: Exception) {
                    result.error("inpainting_failed", error.message, null)
                } catch (error: LinkageError) {
                    result.error("inpainting_runtime", error.message, null)
                }
            }
        }
    }
}
