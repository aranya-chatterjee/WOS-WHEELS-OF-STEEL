package app.wheelsofsteel.wheels_of_steel

import android.annotation.SuppressLint
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.os.Build
import android.graphics.Bitmap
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
    private const val YOUTUBE_MUSIC = "com.google.android.apps.youtube.music"

    private val main = Handler(Looper.getMainLooper())
    private var context: Context? = null
    private var manager: MediaSessionManager? = null
    private var sessions: List<MediaController> = emptyList()
    private var current: MediaController? = null

    /** The music apps we know how to start, by package. */
    private val known = linkedMapOf(
        "com.spotify.music" to "Spotify",
        "com.apple.android.music" to "Apple Music",
        YOUTUBE_MUSIC to "YouTube Music",
    )

    /** Only follow this app, or any app if null. */
    private var selected: String? = null

    /** The app we are waiting for, so we can press play once it is up. */
    private var starting: String? = null

    private val covers = Covers(main) { publish() }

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
        "sources" to sources(c),
        "upNext" to upNext(c),
        "canSearch" to (searchTarget(c) != null),
    )

    /**
     * The big three always, so it is clear they are supported even when missing,
     * then every other music app on the phone.
     */
    private fun sources(c: Context): List<Map<String, Any>> {
        val listed = known.map { (id, name) ->
            mapOf("id" to id, "name" to name, "installed" to installed(c, id))
        }.sortedByDescending { it["installed"] as Boolean }
        return listed + others(c).map { mapOf("id" to it, "name" to appName(c, it), "installed" to true) }
    }

    /** Looking through every app takes a moment, so only do it now and then. */
    private var others: List<String> = emptyList()
    private var othersAt = 0L

    private fun others(c: Context): List<String> {
        val now = SystemClock.elapsedRealtime()
        if (othersAt == 0L || now - othersAt > 30_000) {
            othersAt = now
            val pm = c.packageManager
            val players = pm.queryIntentServices(Intent("android.media.browse.MediaBrowserService"), 0)
                .map { it.serviceInfo.applicationInfo }
            val searchable = pm.queryIntentActivities(Intent(MediaStore.INTENT_ACTION_MEDIA_PLAY_FROM_SEARCH), 0)
                .map { it.activityInfo.packageName }.toSet()
            others = players.asSequence()
                .filter { it.packageName in searchable || isAudio(it) }
                .map { it.packageName }
                .distinct()
                .filter { it != c.packageName && it !in known && pm.getLaunchIntentForPackage(it) != null }
                .sortedBy { appName(c, it).lowercase() }
                .toList()
        }
        return others
    }

    private fun isAudio(app: ApplicationInfo) =
        Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && app.category == ApplicationInfo.CATEGORY_AUDIO

    /** Shows an app that isn't installed yet in the Play Store. */
    fun install(c: Context, pkg: String): Boolean =
        launch(c, Intent(Intent.ACTION_VIEW, Uri.parse("market://details?id=$pkg"))) ||
            launch(c, Intent(Intent.ACTION_VIEW, Uri.parse("https://play.google.com/store/apps/details?id=$pkg")))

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
                "art" to covers.of(c, about),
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

    /**
     * Asks the app to find and play something. Answers "playing" if it did, or
     * "opened" if the app had to be shown for the user to pick from the results.
     */
    fun search(c: Context, words: String, from: String? = null, done: (String?) -> Unit) {
        val pkg = from ?: searchTarget(c) ?: return done(null)
        val session = sessions.firstOrNull { it.packageName == pkg }
        val actions = session?.playbackState?.actions ?: 0
        // YouTube Music says it can do this, and then doesn't.
        val direct = session != null && pkg != YOUTUBE_MUSIC &&
            actions and PlaybackState.ACTION_PLAY_FROM_SEARCH != 0L
        if (!direct) return done(if (openSearch(c, pkg, words)) "opened" else null)
        val before = trackOf(session!!)
        session.transportControls.playFromSearch(words, null)
        var checks = 0
        // Others may do the same, so make sure something happened.
        val check = object : Runnable {
            override fun run() {
                val now = sessions.firstOrNull { it.packageName == pkg }
                when {
                    now != null && playing(now) && trackOf(now) != before -> done("playing")
                    ++checks < 8 -> main.postDelayed(this, 400)
                    else -> done(if (openSearch(c, pkg, words)) "opened" else null)
                }
            }
        }
        main.postDelayed(check, 400)
    }

    private fun trackOf(session: MediaController) = session.metadata?.let {
        "${it.getText(MediaMetadata.METADATA_KEY_TITLE)}|${it.getText(MediaMetadata.METADATA_KEY_ARTIST)}"
    }

    private fun openSearch(c: Context, pkg: String, words: String): Boolean {
        val page = when (pkg) {
            YOUTUBE_MUSIC -> "https://music.youtube.com/search?q="
            "com.spotify.music" -> "spotify:search:"
            else -> null
        }?.let { Intent(Intent.ACTION_VIEW, Uri.parse(it + Uri.encode(words))).setPackage(pkg) }
        return (page != null && launch(c, page)) || launch(c, searchIntent(pkg, words))
    }

    /** What a music app shares with us, for bug reports. Holds no song names. */
    fun report(c: Context): String = buildString {
        appendLine("Android ${Build.VERSION.RELEASE}, ${Build.MANUFACTURER} ${Build.MODEL}")
        appendLine("Access: ${hasAccess(c)}, chosen: ${selected ?: "any"}")
        appendLine("Apps: " + sources(c).joinToString { "${it["id"]}${if (it["installed"] == true) "" else " (missing)"}" })
        for (s in sessions) {
            val state = s.playbackState
            val queue = s.queue.orEmpty()
            val first = queue.firstOrNull()?.description
            appendLine("${s.packageName}: state ${state?.state}, actions ${state?.actions}")
            appendLine("  keys: ${s.metadata?.keySet()?.sorted()?.joinToString { it.substringAfterLast('.') }}")
            appendLine("  queue: ${queue.size}, active ${queue.indexOfFirst { it.queueId == state?.activeQueueItemId }}")
            appendLine("  first cover: bitmap ${first?.iconBitmap != null}, address ${first?.iconUri?.scheme}, " +
                "extras ${first?.extras?.keySet()?.joinToString()}")
        }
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
            ?: m?.getString(MediaMetadata.METADATA_KEY_DISPLAY_ICON_URI)
        // Includes the bitmap id: some apps send the title first and the cover later.
        val key = if (m == null) null else "$title|$artist|${bitmap?.generationId}|$uri"
        if (key == artKey) return
        artKey = key
        setArt(null)
        when {
            bitmap != null -> setArt(scaled(bitmap))
            uri != null -> context?.let { c ->
                covers.load(c, uri) { loaded ->
                    if (key == artKey && loaded != null) {
                        setArt(scaled(loaded))
                        publish()
                    }
                }
            }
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
