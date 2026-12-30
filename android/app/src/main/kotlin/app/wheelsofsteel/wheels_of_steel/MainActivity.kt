package app.wheelsofsteel.wheels_of_steel

import android.Manifest
import android.content.ActivityNotFoundException
import android.content.Intent
import android.content.pm.PackageManager
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val beatMeter = BeatMeter()
    private var soundAnswer: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        EventChannel(messenger, "wheels_of_steel/now_playing").setStreamHandler(
            object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
                    MediaBridge.onChange = { events.success(it) }
                    MediaBridge.start(applicationContext)
                }

                override fun onCancel(arguments: Any?) {
                    MediaBridge.onChange = null
                }
            })
        EventChannel(messenger, "wheels_of_steel/beat").setStreamHandler(
            object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
                    if (!canHear() || !beatMeter.start { events.success(it) }) {
                        events.error("unavailable", "This device can't measure the music.", null)
                    }
                }

                override fun onCancel(arguments: Any?) = beatMeter.stop()
            })
        MethodChannel(messenger, "wheels_of_steel/commands").setMethodCallHandler(::onCommand)
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        MediaBridge.onChange = null
        beatMeter.stop()
        super.cleanUpFlutterEngine(flutterEngine)
    }

    /** Coming back from Settings, so pick up access that was just granted or removed. */
    override fun onResume() {
        super.onResume()
        MediaBridge.start(applicationContext)
    }

    private fun canHear() =
        checkSelfPermission(Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED

    private fun requestSound(result: MethodChannel.Result) {
        if (canHear()) return result.success(true)
        soundAnswer?.success(false)
        soundAnswer = result
        requestPermissions(arrayOf(Manifest.permission.RECORD_AUDIO), SOUND_REQUEST)
    }

    override fun onRequestPermissionsResult(code: Int, permissions: Array<out String>, results: IntArray) {
        super.onRequestPermissionsResult(code, permissions, results)
        if (code != SOUND_REQUEST) return
        soundAnswer?.success(canHear())
        soundAnswer = null
    }

    private companion object {
        const val SOUND_REQUEST = 7
    }

    private fun answer(result: MethodChannel.Result, ok: Boolean) =
        if (ok) result.success(null)
        else result.error("refused", "The music app did not accept that.", null)

    /** [how] is what the music app did, or null if it did nothing. */
    private fun answer(result: MethodChannel.Result, how: String?) =
        if (how != null) result.success(how) else answer(result, false)

    private fun onCommand(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "requestAccess" -> try {
                startActivity(Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS))
                result.success(null)
            } catch (e: ActivityNotFoundException) {
                result.error("no_settings", "This device has no notification access screen.", null)
            }
            "requestSound" -> requestSound(result)
            "setWidgetStyle" -> {
                TurntableWidget.saveStyle(
                    this,
                    call.argument<Number>("plinth")!!.toInt(),
                    call.argument<Number>("vinyl")!!.toInt(),
                    call.argument<Number>("ink")!!.toInt(),
                )
                result.success(null)
            }
            "select" -> {
                MediaBridge.select(call.arguments as? String)
                result.success(null)
            }
            "start" -> answer(result, MediaBridge.start(this, call.arguments as String))
            "search" -> MediaBridge.search(this, call.arguments as String) { answer(result, it) }
            "install" -> answer(result, MediaBridge.install(this, call.arguments as String))
            "report" -> result.success(MediaBridge.report(this))
            "playUpNext" -> answer(
                result, (call.arguments as String).toLongOrNull()?.let(MediaBridge::playUpNext) ?: false)
            "playAgain" -> MediaBridge.search(
                this,
                listOf(call.argument<String>("title"), call.argument<String>("artist"))
                    .filterNot(String?::isNullOrBlank).joinToString(" "),
                call.argument<String>("source"),
            ) { answer(result, it) }
            else -> {
                val value = (call.arguments as? Number)?.toLong() ?: 0
                if (MediaBridge.command(call.method, value)) result.success(null)
                else result.error("nothing_playing", "There is nothing to control.", null)
            }
        }
    }
}
