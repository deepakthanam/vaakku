package com.vaakku.app

import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var player: VoicePlayer? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val p = VoicePlayer(applicationContext).also { player = it }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "vaakku/audio").setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "start" -> {
                        p.start(call.argument<Int>("rate") ?: 24000, call.argument<Boolean>("speaker") ?: true)
                        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                    }
                    "play" -> p.play(call.arguments as ByteArray)
                    "flush" -> p.flush()
                    "speaker" -> p.setSpeaker(call.arguments as Boolean)
                    "stop" -> {
                        p.stop()
                        window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                    }
                    else -> return@setMethodCallHandler result.notImplemented()
                }
                result.success(null)
            } catch (e: Exception) {
                result.error("audio", e.message, null)
            }
        }
    }

    override fun onDestroy() {
        player?.stop()
        super.onDestroy()
    }
}
