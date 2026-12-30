package app.wheelsofsteel.wheels_of_steel

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.media.MediaDescription
import android.net.Uri
import android.os.Handler
import android.util.LruCache
import java.io.ByteArrayOutputStream
import java.io.InputStream
import java.net.HttpURLConnection
import java.net.URL
import java.util.concurrent.Executors

/**
 * Finds the cover a music app means, whether it hands over the picture, keeps
 * it on the phone, or only gives a web address.
 */
class Covers(private val main: Handler, private val onLoaded: () -> Unit) {
    private val small = LruCache<String, ByteArray>(80)
    private val failures = HashMap<String, Int>()
    private val loading = HashSet<String>()
    private val loader = Executors.newFixedThreadPool(3)

    /** The cover for the shelf, or null while it is on its way. */
    fun of(c: Context, about: MediaDescription): ByteArray? {
        about.iconBitmap?.let { bitmap ->
            val key = "bitmap ${bitmap.generationId}"
            return small.get(key) ?: shrink(bitmap)?.also { small.put(key, it) }
        }
        val address = addressOf(about) ?: return null
        small.get(address)?.let { return it }
        if ((failures[address] ?: 0) >= 3 || !loading.add(address)) return null
        load(c, address) { bitmap ->
            loading.remove(address)
            val bytes = bitmap?.let(::shrink)
            if (bytes == null) {
                failures[address] = (failures[address] ?: 0) + 1
            } else {
                small.put(address, bytes)
                onLoaded()
            }
        }
        return null
    }

    private fun addressOf(about: MediaDescription): String? {
        about.iconUri?.let { return it.toString() }
        val extras = about.extras ?: return null
        // Some apps tuck it away here instead.
        return listOf(
            "android.media.metadata.ALBUM_ART_URI",
            "android.media.metadata.ART_URI",
            "android.media.metadata.DISPLAY_ICON_URI",
        ).firstNotNullOfOrNull { runCatching { extras.getString(it) }.getOrNull() }
    }

    /** Loads a picture off the main thread and answers on it. */
    fun load(c: Context, address: String, done: (Bitmap?) -> Unit) {
        val app = c.applicationContext
        loader.execute {
            val bitmap = runCatching { read(app, address) }.getOrNull()
            main.post { done(bitmap) }
        }
    }

    private fun read(c: Context, address: String): Bitmap? = when (Uri.parse(address).scheme) {
        "content", "android.resource" ->
            c.contentResolver.openInputStream(Uri.parse(address))?.use(BitmapFactory::decodeStream)
        "https" -> {
            val connection = URL(address).openConnection() as HttpURLConnection
            connection.connectTimeout = 6000
            connection.readTimeout = 6000
            try {
                val bytes = connection.inputStream.use { limited(it) }
                bytes?.let { BitmapFactory.decodeByteArray(it, 0, it.size) }
            } finally {
                connection.disconnect()
            }
        }
        else -> null
    }

    /** Reads at most [LIMIT] bytes, or gives up. */
    private fun limited(input: InputStream): ByteArray? {
        val out = ByteArrayOutputStream()
        val buffer = ByteArray(16 * 1024)
        while (true) {
            val n = input.read(buffer)
            if (n < 0) return out.toByteArray()
            out.write(buffer, 0, n)
            if (out.size() > LIMIT) return null
        }
    }

    private fun shrink(b: Bitmap): ByteArray? = runCatching {
        val soft = if (b.config == Bitmap.Config.HARDWARE) b.copy(Bitmap.Config.ARGB_8888, false) else b
        val k = (360f / minOf(soft.width, soft.height)).coerceAtMost(1f)
        val scaled = Bitmap.createScaledBitmap(
            soft, (soft.width * k).toInt().coerceAtLeast(1), (soft.height * k).toInt().coerceAtLeast(1), true)
        ByteArrayOutputStream().also { scaled.compress(Bitmap.CompressFormat.JPEG, 85, it) }.toByteArray()
    }.getOrNull()

    private companion object {
        const val LIMIT = 4 * 1024 * 1024
    }
}
