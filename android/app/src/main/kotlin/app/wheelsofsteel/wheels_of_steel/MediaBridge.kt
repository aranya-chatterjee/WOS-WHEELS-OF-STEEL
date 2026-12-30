package app.wheelsofsteel.wheels_of_steel

import android.annotation.SuppressLint
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.media.MediaMetadata
import android.media.session.MediaController
import android.media.session.MediaSession
import android.media.session.MediaSessionManager
import android.media.session.PlaybackState
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.app.SearchManager
import android.provider.MediaStore
import android.view.KeyEvent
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

    /** The music apps we know how to start, by package. */
    private val known = linkedMapOf(
        "com.spotify.music" to "Spotify",
        "com.apple.android.music" to "Apple Music",
        "com.google.android.apps.youtube.music" to "YouTube Music",
    )

    /** Only follow this app, or any app if null. */
    private var selected: String? = null

    /** The app we are waiting for, so we can press play once it is up. */
    private var starting: String? = null

    private val queueArt = QueueArt(main) { publish() }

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
        override fun onQueueChanged(queue: MutableList<MediaSession.QueueItem>?) = publish()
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
        val usable = sessions.filter {
            it.metadata != null && (selected == null || it.packageName == selected)
        }
        current = usable.firstOrNull { it.sessionToken == current?.sessionToken && playing(it) }
            ?: usable.firstOrNull { playing(it) }
            ?: usable.firstOrNull { it.sessionToken == current?.sessionToken }
            ?: usable.firstOrNull()
        pressPlayWhenReady()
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

    fun snapshot(c: Context): Map<String, Any?> = mapOf(
        "access" to hasAccess(c),
        "track" to track(c),
        "sources" to known.filterKeys { installed(c, it) }.map { (id, name) -> mapOf("id" to id, "name" to name) },
        "upNext" to upNext(c),
        "canSearch" to (searchTarget(c) != null),
    )

    private fun installed(c: Context, pkg: String) =
        runCatching { c.packageManager.getPackageInfo(pkg, 0) }.isSuccess

    /** What the app says comes after the current track. Not every app shares this. */
    private fun upNext(c: Context): List<Map<String, Any?>> {
        val session = current ?: return emptyList()
        val queue = session.queue.orEmpty()
        val active = session.playbackState?.activeQueueItemId ?: return emptyList()
        val at = queue.indexOfFirst { it.queueId == active }
        if (at < 0) return emptyList()
        return queue.drop(at + 1).take(15).map {
            val about = it.description
            mapOf(
                "id" to it.queueId.toString(),
                "title" to about.title?.toString().orEmpty(),
                "artist" to about.subtitle?.toString().orEmpty(),
                "art" to queueArt.of(c, about),
            )
        }.filter { it["title"] != "" }
    }

    /**
     * True during an advertisement. Players mark these with a flag that is not
     * in the framework's own list of keys; Spotify's track address says so too.
     */
    val isAd: Boolean
        get() {
            val m = current?.metadata ?: return false
            if (m.getLong("android.media.metadata.ADVERTISEMENT") == 1L) return true
            val id = m.getString(MediaMetadata.METADATA_KEY_MEDIA_ID).orEmpty()
            if (id.startsWith("spotify:")) return id.startsWith("spotify:ad:")
            return current?.packageName == "com.spotify.music" && title == "Advertisement"
        }

    fun select(pkg: String?) {
        selected = pkg
        starting = null
        choose()
    }

    /**
     * Gets [pkg] playing. A player that is still around only needs a nudge. One
     * that is fully closed has to be opened, which Android does on screen.
     */
    fun start(c: Context, pkg: String): Boolean {
        val session = sessions.firstOrNull { it.packageName == pkg }
        if (session != null && session.metadata != null) {
            session.transportControls.play()
            return true
        }
        if (!installed(c, pkg)) return false
        starting = pkg
        val app = c.applicationContext
        pressPlayKey(app, pkg)
        main.postDelayed({
            if (starting == pkg && sessions.none { it.packageName == pkg && playing(it) }) open(app, pkg)
        }, 2500)
        main.postDelayed({ if (starting == pkg) starting = null }, 25_000)
        return true
    }

    /** The same message a headphone button sends, addressed to one app. */
    private fun pressPlayKey(c: Context, pkg: String) {
        val button = Intent(Intent.ACTION_MEDIA_BUTTON).setPackage(pkg)
        val receiver = c.packageManager.queryBroadcastReceivers(button, 0).firstOrNull()?.activityInfo ?: return
        for (action in listOf(KeyEvent.ACTION_DOWN, KeyEvent.ACTION_UP)) {
            c.sendBroadcast(
                Intent(button)
                    .setComponent(ComponentName(receiver.packageName, receiver.name))
                    .putExtra(Intent.EXTRA_KEY_EVENT, KeyEvent(action, KeyEvent.KEYCODE_MEDIA_PLAY)))
        }
    }

    private fun open(c: Context, pkg: String) {
        val intent = c.packageManager.getLaunchIntentForPackage(pkg) ?: return
        launch(c, intent)
    }

    private fun launch(c: Context, intent: Intent): Boolean = try {
        c.startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        true
    } catch (e: RuntimeException) {
        Log.w(TAG, "Can't open the music app", e)
        false
    }

    private fun pressPlayWhenReady() {
        val pkg = starting ?: return
        val session = sessions.firstOrNull { it.packageName == pkg } ?: return
        if (playing(session)) {
            starting = null
        } else if (session.playbackState != null) {
            starting = null
            session.transportControls.play()
        }
    }

    private fun searchIntent(pkg: String, words: String) =
        Intent(MediaStore.INTENT_ACTION_MEDIA_PLAY_FROM_SEARCH)
            .setPackage(pkg)
            .putExtra(MediaStore.EXTRA_MEDIA_FOCUS, "vnd.android.cursor.item/*")
            .putExtra(SearchManager.QUERY, words)

    private fun searchTarget(c: Context): String? {
        val pkg = selected ?: current?.packageName ?: return null
        val session = sessions.firstOrNull { it.packageName == pkg }
        val direct = (session?.playbackState?.actions ?: 0) and PlaybackState.ACTION_PLAY_FROM_SEARCH != 0L
        return pkg.takeIf { direct || searchIntent(it, "").resolveActivity(c.packageManager) != null }
    }

    /** Asks the app to find and play something, opening it only if it must be. */
    fun search(c: Context, words: String, from: String? = null): Boolean {
        val pkg = from ?: searchTarget(c) ?: return false
        val session = sessions.firstOrNull { it.packageName == pkg }
        val actions = session?.playbackState?.actions ?: 0
        if (session != null && actions and PlaybackState.ACTION_PLAY_FROM_SEARCH != 0L) {
            session.transportControls.playFromSearch(words, null)
            return true
        }
        return launch(c, searchIntent(pkg, words))
    }

    fun playUpNext(id: Long): Boolean {
        val controls = current?.transportControls ?: return false
        controls.skipToQueueItem(id)
        return true
    }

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
            "ad" to isAd,
            "id" to session.metadata?.getString(MediaMetadata.METADATA_KEY_MEDIA_ID).orEmpty(),
            "sourceId" to session.packageName,
            "canReplay" to (searchIntent(session.packageName, "").resolveActivity(c.packageManager) != null ||
                actions and PlaybackState.ACTION_PLAY_FROM_SEARCH != 0L),
            "speed" to speed.toDouble(),
            "canSeek" to (actions and PlaybackState.ACTION_SEEK_TO != 0L),
            "canSkipNext" to (actions and PlaybackState.ACTION_SKIP_TO_NEXT != 0L),
            "canSkipPrevious" to (actions and PlaybackState.ACTION_SKIP_TO_PREVIOUS != 0L),
        )
    }

    private fun appName(c: Context, pkg: String): String = known[pkg] ?: runCatching {
        val pm = c.packageManager
        pm.getApplicationLabel(pm.getApplicationInfo(pkg, 0)).toString()
    }.getOrDefault("another app")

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
