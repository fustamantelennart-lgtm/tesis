package com.example.campo_cnn

import android.util.Log
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Bitácora de evidencia CP01–CP18: una línea por evento del agente con
        // etiqueta fija, para filtrar con `adb logcat -s CAMPO_CNN_CP`.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "campo_cnn/evidencia")
            .setMethodCallHandler { call, result ->
                if (call.method == "log") {
                    Log.i(ETIQUETA, call.arguments as? String ?: "")
                    result.success(null)
                } else {
                    result.notImplemented()
                }
            }
    }

    companion object {
        const val ETIQUETA = "CAMPO_CNN_CP"
    }
}
