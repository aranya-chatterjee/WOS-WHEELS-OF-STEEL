package app.wheelsofsteel.wheels_of_steel

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.media.MediaDescription
import android.net.Uri
import android.os.Handler
import android.util.LruCache
import java.io.ByteArrayOutputStream
import java.util.concurrent.Executors

/**
 * Small covers for the shelf. Only uses pictures the music app hands over or
 * shares on the phone; it never fetches one from the internet.
 */
class QueueArt(private val main: Handler, private val onLoaded: () -> Unit) {
    private val covers = LruCache<String, ByteArray>(60)
    private val asked = HashSet<String>()
    private val loader = Executors.newSingleThreadExecutor()

    fun of(c: Context, about: MediaDescription): ByteArray? {
        val uri = about.iconUri
        val bitmap = about.iconBitmap
        val key = uri?.toString() ?: bitmap?.let { "bitmap ${it.generationId}" } ?: return null
        covers.get(key)?.let { return it }
        if (bitmap != null) return small(bitmap)?.also { covers.put(key, it) }
        if (uri?.scheme == "content" && asked.add(key)) {
            val app = c.applicationContext
            loader.execute {
                val bytes = load(app, uri)?.let(::small) ?: return@execute
                main.post {
                    covers.put(key, bytes)
                    onLoaded()
                }
            }
        }
        return null
    }

    private fun load(c: Context, uri: Uri): Bitmap? = runCatching {
        c.contentResolver.openInputStream(uri)?.use(BitmapFactory::decodeStream)
    }.getOrNull()

    private fun small(b: Bitmap): ByteArray? = runCatching {
        val soft = if (b.config == Bitmap.Config.HARDWARE) b.copy(Bitmap.Config.ARGB_8888, false) else b
        val k = (240f / minOf(soft.width, soft.height)).coerceAtMost(1f)
        val scaled = Bitmap.createScaledBitmap(
            soft, (soft.width * k).toInt().coerceAtLeast(1), (soft.height * k).toInt().coerceAtLeast(1), true)
        ByteArrayOutputStream().also { scaled.compress(Bitmap.CompressFormat.JPEG, 85, it) }.toByteArray()
    }.getOrNull()
}
