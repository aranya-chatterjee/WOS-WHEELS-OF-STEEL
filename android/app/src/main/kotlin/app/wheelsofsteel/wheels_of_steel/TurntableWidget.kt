package app.wheelsofsteel.wheels_of_steel

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Path
import android.graphics.Rect
import android.graphics.RectF
import android.view.View
import android.widget.RemoteViews

/** Home-screen deck. Redrawn whenever the music app reports a change. */
class TurntableWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        // start() redraws every widget; without access it does so with an empty deck.
        MediaBridge.start(context)
    }

    override fun onReceive(context: Context, intent: Intent) {
        val command = intent.action?.removePrefix(PREFIX)
        if (command == null || command == intent.action) return super.onReceive(context, intent)
        MediaBridge.start(context) // The process may have been restarted since the last tap.
        MediaBridge.command(command)
    }

    companion object {
        private const val PREFIX = "app.wheelsofsteel.widget."
        private const val SIZE = 360

        private fun prefs(c: Context) = c.getSharedPreferences("widget", Context.MODE_PRIVATE)

        fun saveStyle(c: Context, plinth: Int, vinyl: Int, ink: Int) {
            prefs(c).edit().putInt("plinth", plinth).putInt("vinyl", vinyl).putInt("ink", ink).apply()
            updateAll(c)
        }

        fun updateAll(c: Context) {
            val manager = AppWidgetManager.getInstance(c)
            val ids = manager.getAppWidgetIds(ComponentName(c, TurntableWidget::class.java))
            if (ids.isNotEmpty()) manager.updateAppWidget(ids, views(c))
        }

        private fun views(c: Context): RemoteViews {
            val p = prefs(c)
            val plinth = p.getInt("plinth", 0xFFFF6FB0.toInt())
            val ink = p.getInt("ink", 0xFF161218.toInt())
            val vinyl = p.getInt("vinyl", 0xFF141414.toInt())
            val v = RemoteViews(c.packageName, R.layout.turntable_widget)

            v.setInt(R.id.plinth, "setColorFilter", plinth)
            v.setImageViewBitmap(R.id.record, record(vinyl, plinth, MediaBridge.art))
            v.setTextColor(R.id.title, ink)
            v.setTextColor(R.id.artist, ink)
            val open = PendingIntent.getActivity(
                c, 0, Intent(c, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE)
            v.setOnClickPendingIntent(R.id.root, open)

            val live = MediaBridge.hasTrack
            v.setViewVisibility(R.id.controls, if (live) View.VISIBLE else View.GONE)
            if (!live) {
                val access = MediaBridge.hasAccess(c)
                v.setTextViewText(R.id.title, c.getString(
                    if (access) R.string.widget_nothing_playing else R.string.widget_not_connected))
                v.setTextViewText(R.id.artist, c.getString(
                    if (access) R.string.widget_start_song else R.string.widget_tap_to_connect))
                return v
            }
            if (MediaBridge.isAd) {
                v.setTextViewText(R.id.title, c.getString(R.string.widget_break))
                v.setTextViewText(R.id.artist, c.getString(R.string.widget_ad))
                v.setViewVisibility(R.id.controls, View.GONE)
                return v
            }
            v.setTextViewText(R.id.title, MediaBridge.title.ifEmpty { c.getString(R.string.widget_untitled) })
            v.setTextViewText(R.id.artist, MediaBridge.artist)
            val playing = MediaBridge.isPlaying
            v.setImageViewResource(R.id.toggle, if (playing) R.drawable.ic_pause else R.drawable.ic_play)
            v.setContentDescription(R.id.toggle,
                c.getString(if (playing) R.string.widget_pause else R.string.widget_play))
            for ((id, command) in listOf(
                R.id.previous to "previous", R.id.toggle to "toggle", R.id.next to "next")) {
                v.setInt(id, "setColorFilter", ink)
                v.setOnClickPendingIntent(id, PendingIntent.getBroadcast(
                    c, 0, Intent(c, TurntableWidget::class.java).setAction(PREFIX + command),
                    PendingIntent.FLAG_IMMUTABLE))
            }
            return v
        }

        private fun record(vinyl: Int, label: Int, art: Bitmap?): Bitmap {
            val out = Bitmap.createBitmap(SIZE, SIZE, Bitmap.Config.ARGB_8888)
            val canvas = Canvas(out)
            val paint = Paint(Paint.ANTI_ALIAS_FLAG or Paint.FILTER_BITMAP_FLAG)
            val m = SIZE / 2f
            paint.color = 0xFFC9CFD2.toInt()
            canvas.drawCircle(m, m, m, paint)
            paint.color = vinyl
            canvas.drawCircle(m, m, m * .95f, paint)
            paint.style = Paint.Style.STROKE
            paint.strokeWidth = 1f
            paint.color = if (Color.luminance(vinyl) < .3f) 0x24FFFFFF else 0x24000000
            for (i in 0 until 14) canvas.drawCircle(m, m, m * (.52f + i * .03f), paint)
            paint.style = Paint.Style.FILL

            val r = m * .46f
            val box = RectF(m - r, m - r, m + r, m + r)
            if (art == null) {
                paint.color = label
                canvas.drawOval(box, paint)
            } else {
                val side = minOf(art.width, art.height)
                val x = (art.width - side) / 2
                val y = (art.height - side) / 2
                canvas.save()
                canvas.clipPath(Path().apply { addOval(box, Path.Direction.CW) })
                canvas.drawBitmap(art, Rect(x, y, x + side, y + side), box, paint)
                canvas.restore()
            }
            paint.color = 0xFFDDE2E4.toInt()
            canvas.drawCircle(m, m, m * .03f, paint)
            return out
        }
    }
}
