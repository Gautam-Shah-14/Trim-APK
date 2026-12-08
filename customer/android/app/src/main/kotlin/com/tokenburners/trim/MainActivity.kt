package com.tokenburners.trim

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val channelName = "com.tokenburners.trim/face_landmarker"
    private var helper: FaceLandmarkerHelper? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "detect" -> {
                        val path = call.argument<String>("path")
                        if (path == null) {
                            result.error("INVALID_ARG", "Missing 'path'", null)
                            return@setMethodCallHandler
                        }
                        try {
                            if (helper == null) {
                                helper = FaceLandmarkerHelper(this@MainActivity)
                            }
                            val detection = helper!!.detect(path)
                            result.success(detection)
                        } catch (e: Exception) {
                            result.error("DETECTION_FAILED", e.message, e.stackTraceToString())
                        }
                    }
                    "detectFromBytes" -> {
                        val bytes = call.argument<ByteArray>("bytes")
                        if (bytes == null) {
                            result.error("INVALID_ARG", "Missing 'bytes'", null)
                            return@setMethodCallHandler
                        }
                        try {
                            if (helper == null) {
                                helper = FaceLandmarkerHelper(this@MainActivity)
                            }
                            result.success(helper!!.detectFromBytes(bytes))
                        } catch (e: Exception) {
                            result.error("DETECTION_FAILED", e.message, e.stackTraceToString())
                        }
                    }
                    "close" -> {
                        helper?.close()
                        helper = null
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    override fun onDestroy() {
        helper?.close()
        helper = null
        super.onDestroy()
    }
}
