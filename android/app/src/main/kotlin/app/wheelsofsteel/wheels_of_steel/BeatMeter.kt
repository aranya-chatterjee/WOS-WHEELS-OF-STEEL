package app.wheelsofsteel.wheels_of_steel

import android.media.audiofx.Visualizer
import android.os.Handler
import android.os.HandlerThread
import android.os.Looper
import android.os.SystemClock
import android.util.Log
import kotlin.math.hypot
import kotlin.math.max
import kotlin.math.pow

/**
 * Measures how loud the phone's own output is, for the beat glow. It taps the
 * speaker mix, not the microphone, and keeps nothing but two numbers at a time.
 */
class BeatMeter {
    private val main = Handler(Looper.getMainLooper())
    private var thread: HandlerThread? = null
    @Volatile private var visualizer: Visualizer? = null

    /** Sends (seconds, bass, level) on the main thread. False if unsupported. */
    fun start(onSample: (DoubleArray) -> Unit): Boolean {
        stop()
        val v = try {
            Visualizer(0).apply {
                captureSize = Visualizer.getCaptureSizeRange()[1].coerceAtMost(1024)
                // Keeps detail at low volume; loudness comes from the RMS instead.
                scalingMode = Visualizer.SCALING_MODE_NORMALIZED
                measurementMode = Visualizer.MEASUREMENT_MODE_PEAK_RMS
                enabled = true
            }
        } catch (e: RuntimeException) {
            // Some phones don't allow this, or another app is already using it.
            Log.w("WheelsOfSteel", "Can't measure the music", e)
            return false
        }
        val worker = HandlerThread("beat").apply { start() }
        visualizer = v
        thread = worker
        val fft = ByteArray(v.captureSize)
        val loudness = Visualizer.MeasurementPeakRms()
        val hertzPerBin = v.samplingRate / 1000.0 / v.captureSize
        val handler = Handler(worker.looper)
        handler.post(object : Runnable {
            var last = SystemClock.elapsedRealtimeNanos()

            override fun run() {
                if (visualizer !== v) return
                val sample = try {
                    if (v.getFft(fft) != Visualizer.SUCCESS) null else {
                        var bass = 0.0
                        for (bin in 1 until fft.size / 2) {
                            if (bin * hertzPerBin > 160) break
                            bass = max(bass, hypot(fft[2 * bin].toDouble(), fft[2 * bin + 1].toDouble()))
                        }
                        v.getMeasurementPeakRms(loudness)
                        // Hundredths of a decibel, down to -96 dB for silence.
                        val level = if (loudness.mRms <= -9000) 0.0 else 10.0.pow(loudness.mRms / 2000.0)
                        val now = SystemClock.elapsedRealtimeNanos()
                        val seconds = (now - last) / 1e9
                        last = now
                        doubleArrayOf(seconds, if (level == 0.0) 0.0 else bass / 128, level)
                    }
                } catch (e: IllegalStateException) {
                    return // Released while we were measuring.
                }
                if (sample != null) main.post { if (visualizer === v) onSample(sample) }
                handler.postDelayed(this, 22)
            }
        })
        return true
    }

    fun stop() {
        val v = visualizer ?: return
        visualizer = null
        thread?.quitSafely()
        thread?.join(200)
        thread = null
        v.release()
    }
}
