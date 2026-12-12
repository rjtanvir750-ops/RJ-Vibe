package com.rjvibe.app

import android.app.PictureInPictureParams
import android.os.Build
import android.util.Rational
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "rjvibe/pip")
            .setMethodCallHandler { call, result ->
                if (call.method == "enterPip") {
                    var ok = false
                    try {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                            val params = PictureInPictureParams.Builder()
                                .setAspectRatio(Rational(16, 9))
                                .build()
                            ok = enterPictureInPictureMode(params)
                        }
                    } catch (e: Exception) {
                        ok = false
                    }
                    result.success(ok)
                } else {
                    result.notImplemented()
                }
            }
    }
}
