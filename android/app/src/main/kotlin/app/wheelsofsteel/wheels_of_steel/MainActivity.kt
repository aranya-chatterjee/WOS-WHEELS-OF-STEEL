package app.wheelsofsteel.wheels_of_steel

import android.content.ActivityNotFoundException
import android.content.Intent
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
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
        MethodChannel(messenger, "wheels_of_steel/commands").setMethodCallHandler(::onCommand)
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        MediaBridge.onChange = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    /** Coming back from Settings, so pick up access that was just granted or removed. */
    override fun onResume() {
        super.onResume()
        MediaBridge.start(applicationContext)
    }

    private fun onCommand(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "requestAccess" -> try {
                startActivity(Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS))
                result.success(null)
            } catch (e: ActivityNotFoundException) {
                result.error("no_settings", "This device has no notification access screen.", null)
            }
            "setWidgetStyle" -> {
                TurntableWidget.saveStyle(
                    this,
                    call.argument<Number>("plinth")!!.toInt(),
                    call.argument<Number>("vinyl")!!.toInt(),
                    call.argument<Number>("ink")!!.toInt(),
                )
                result.success(null)
            }
            else -> {
                val value = (call.arguments as? Number)?.toLong() ?: 0
                if (MediaBridge.command(call.method, value)) result.success(null)
                else result.error("nothing_playing", "There is nothing to control.", null)
            }
        }
    }
}
