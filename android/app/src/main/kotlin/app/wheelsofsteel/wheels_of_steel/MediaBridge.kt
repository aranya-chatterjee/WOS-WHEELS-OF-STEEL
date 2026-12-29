package app.wheelsofsteel.wheels_of_steel

import android.annotation.SuppressLint
import android.content.ComponentName
import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.media.MediaMetadata
import android.media.session.MediaController
import android.media.session.MediaSessionManager
import android.media.session.PlaybackState
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.provider.Settings
import android.util.Log
import java.io.ByteArrayOutputStream
import kotlin.math.max
import kotlin.math.min

/** Follows whichever app is playing. All state lives on the main thread. */
@SuppressLint("StaticFieldLeak") // Only ever holds the application context.
object MediaBridge {
    private const val TAG = "WheelsOfSteel"
    private const val ART_SIZE = 512

    private val main = Handler(Looper.getMainLooper())
    private var context: Context? = null
    private var manager: MediaSessionManager? = null
    private var sessions: List<MediaController> = emptyList()
    private var current: MediaController? = null

    private var artKey: String? = null
    var art: Bitmap? = null
        private set
    private var artBytes: ByteArray? = null

    /** The Flutter screen, while it is open. */
    var onChange: ((Map<String, Any?>) -> Unit)? = null

    private val sessionsChanged = MediaSessionManager.OnActiveSessionsChangedListener { adopt(it.orEmpty()) }

    private val callback = object : MediaController.Callback() {
        override fun onPlaybackStateChanged(state: PlaybackState?) = choose()
        override fun onMetadataChanged(metadata: MediaMetadata?) = choose()
        override fun onSessionDestroyed() = refresh()
    }

    private fun component(c: Context) = ComponentName(c, MediaAccessService::class.java)

    fun hasAccess(c: Context): Boolean =
        Settings.Secure.getString(c.contentResolver, "enabled_notification_listeners")
            .orEmpty().split(':')
            .any { ComponentName.unflattenFromString(it) == component(c) }

    /** Safe to call repeatedly, and from a widget tap in a fresh process. */
    fun start(c: Context) {
        val app = c.applicationContext
        context = app
        if (!hasAccess(app)) return stop()
        try {
            if (manager == null) {
                val m = app.getSystemService(MediaSessionManager::class.java)
                m.addOnActiveSessionsChangedListener(sessionsChanged, component(app), main)
                manager = m
            }
            refresh()
        } catch (e: SecurityException) {
            Log.w(TAG, "Media access is not ready yet", e)
            stop()
        }
    }

    fun stop() {
        manager?.removeOnActiveSessionsChangedListener(sessionsChanged)
        manager = null
        adopt(emptyList())
    }

    private fun refresh() {
        val c = context ?: return
        try {
            adopt(manager?.getActiveSessions(component(c)).orEmpty())
        } catch (e: SecurityException) {
            Log.w(TAG, "Media access was withdrawn", e)
            stop()
        }
    }

    private fun adopt(next: List<MediaController>) {
        sessions.forEach { it.unregisterCallback(callback) }
        sessions = next.filter { it.packageName != context?.packageName }
        sessions.forEach { it.registerCallback(callback, main) }
        choose()
    }

    /** Prefer what is playing, then what we were already showing, then Android's order. */
    private fun choose() {
        val usable = sessions.filter { it.metadata != null }
        current = usable.firstOrNull { it.sessionToken == current?.sessionToken && playing(it) }
            ?: usable.firstOrNull { playing(it) }
            ?: usable.firstOrNull { it.sessionToken == current?.sessionToken }
            ?: usable.firstOrNull()
        loadArt()
        publish()
    }

    private fun playing(c: MediaController) = when (c.playbackState?.state) {
        PlaybackState.STATE_PLAYING, PlaybackState.STATE_BUFFERING -> true
        else -> false
    }

    private fun publish() {
        val c = context ?: return
        onChange?.invoke(snapshot(c))
        TurntableWidget.updateAll(c)
    }

    val isPlaying get() = current?.let(::playing) ?: false
    val title get() = text(MediaMetadata.METADATA_KEY_TITLE, MediaMetadata.METADATA_KEY_DISPLAY_TITLE)
    val artist
        get() = text(
            MediaMetadata.METADATA_KEY_ARTIST,
            MediaMetadata.METADATA_KEY_ALBUM_ARTIST,
            MediaMetadata.METADATA_KEY_DISPLAY_SUBTITLE,
        )
    val hasTrack get() = current != null

    private fun text(vararg keys: String): String {
        val m = current?.metadata ?: return ""
        return keys.firstNotNullOfOrNull { k -> m.getText(k)?.toString()?.takeIf(String::isNotBlank) }.orEmpty()
    }

    fun snapshot(c: Context): Map<String, Any?> = mapOf("access" to hasAccess(c), "track" to track(c))

    private fun track(c: Context): Map<String, Any?>? {
        val session = current ?: return null
        val state = session.playbackState
        val actions = state?.actions ?: 0
        val speed = state?.playbackSpeed?.takeIf { it > 0 } ?: 1f
        var position = state?.position ?: 0
        // Only a truly playing track moves on; a buffering one stands still.
        if (state?.state == PlaybackState.STATE_PLAYING && state.lastPositionUpdateTime > 0) {
            position += ((SystemClock.elapsedRealtime() - state.lastPositionUpdateTime) * speed).toLong()
        }
        return mapOf(
            "title" to title,
            "artist" to artist,
            "album" to text(MediaMetadata.METADATA_KEY_ALBUM),
            "source" to appName(c, session.packageName),
            "art" to artBytes,
            "position" to position,
            "duration" to (session.metadata?.getLong(MediaMetadata.METADATA_KEY_DURATION) ?: 0),
            "playing" to playing(session),
            "speed" to speed.toDouble(),
            "canSeek" to (actions and PlaybackState.ACTION_SEEK_TO != 0L),
            "canSkipNext" to (actions and PlaybackState.ACTION_SKIP_TO_NEXT != 0L),
            "canSkipPrevious" to (actions and PlaybackState.ACTION_SKIP_TO_PREVIOUS != 0L),
        )
    }

    private fun appName(c: Context, pkg: String): String = when (pkg) {
        "com.spotify.music" -> "Spotify"
        "com.apple.android.music" -> "Apple Music"
        "com.google.android.apps.youtube.music" -> "YouTube Music"
        else -> runCatching {
            val pm = c.packageManager
            pm.getApplicationLabel(pm.getApplicationInfo(pkg, 0)).toString()
        }.getOrDefault("another app")
    }

    private fun loadArt() {
        val m = current?.metadata
        val bitmap = m?.getBitmap(MediaMetadata.METADATA_KEY_ALBUM_ART)
            ?: m?.getBitmap(MediaMetadata.METADATA_KEY_ART)
            ?: m?.getBitmap(MediaMetadata.METADATA_KEY_DISPLAY_ICON)
        val uri = m?.getString(MediaMetadata.METADATA_KEY_ALBUM_ART_URI)
            ?: m?.getString(MediaMetadata.METADATA_KEY_ART_URI)
        // Includes the bitmap id: some apps send the title first and the cover later.
        val key = if (m == null) null else "$title|$artist|${bitmap?.generationId}|$uri"
        if (key == artKey) return
        artKey = key
        setArt(null)
        when {
            bitmap != null -> setArt(scaled(bitmap))
            uri != null && uri.startsWith("content:") -> Thread {
                val loaded = runCatching {
                    context?.contentResolver?.openInputStream(Uri.parse(uri))?.use(BitmapFactory::decodeStream)
                }.getOrNull()?.let(::scaled)
                main.post {
                    if (key == artKey && loaded != null) {
                        setArt(loaded)
                        publish()
                    }
                }
            }.start()
        }
    }

    private fun setArt(b: Bitmap?) {
        art = b
        artBytes = b?.let {
            ByteArrayOutputStream().also { out -> it.compress(Bitmap.CompressFormat.JPEG, 88, out) }.toByteArray()
        }
    }

    private fun scaled(b: Bitmap): Bitmap {
        val soft = if (b.config == Bitmap.Config.HARDWARE) b.copy(Bitmap.Config.ARGB_8888, false) else b
        val k = min(1f, ART_SIZE.toFloat() / min(soft.width, soft.height))
        return Bitmap.createScaledBitmap(
            soft, max(1, (soft.width * k).toInt()), max(1, (soft.height * k).toInt()), true)
    }

    /** Returns false when there is nothing to control. */
    fun command(name: String, value: Long = 0): Boolean {
        val controls = current?.transportControls ?: return false
        when (name) {
            "play" -> controls.play()
            "pause" -> controls.pause()
            "toggle" -> if (isPlaying) controls.pause() else controls.play()
            "next" -> controls.skipToNext()
            "previous" -> controls.skipToPrevious()
            "seek" -> controls.seekTo(value)
            else -> return false
        }
        return true
    }
}
