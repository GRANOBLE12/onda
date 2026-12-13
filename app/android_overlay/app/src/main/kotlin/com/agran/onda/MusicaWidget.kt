package com.agran.onda

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.ContentUris
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.PorterDuff
import android.graphics.PorterDuffXfermode
import android.graphics.RectF
import android.media.MediaMetadataRetriever
import android.os.Build
import android.provider.MediaStore
import android.util.Size
import android.view.KeyEvent
import android.widget.RemoteViews

/**
 * Widget de la pantalla de inicio. Muestra la canción actual y manda los botones
 * al reproductor como si fueran los botones de un audífono Bluetooth, así funciona
 * aunque la app esté cerrada.
 */
class MusicaWidget : AppWidgetProvider() {

    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        val pending = goAsync()
        Thread {
            try {
                render(context)
            } finally {
                pending.finish()
            }
        }.start()
    }

    companion object {
        private const val PREFS = "musica_widget"

        /** La app avisa qué está sonando. Se llama desde un hilo aparte. */
        fun save(context: Context, trackId: Long, title: String?, artist: String?, playing: Boolean) {
            context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit()
                .putLong("trackId", trackId)
                .putString("title", title)
                .putString("artist", artist)
                .putBoolean("playing", playing)
                .apply()
            render(context)
        }

        fun render(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            val ids = manager.getAppWidgetIds(ComponentName(context, MusicaWidget::class.java))
            if (ids.isEmpty()) return

            val p = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            val playing = p.getBoolean("playing", false)
            val trackId = p.getLong("trackId", -1L)
            val views = RemoteViews(context.packageName, R.layout.musica_widget)

            views.setTextViewText(R.id.widget_title, p.getString("title", null) ?: "Música")
            views.setTextViewText(R.id.widget_artist, p.getString("artist", null) ?: "Toca para abrir")
            views.setImageViewResource(R.id.widget_play, if (playing) R.drawable.ic_w_pause else R.drawable.ic_w_play)
            views.setContentDescription(R.id.widget_play, if (playing) "Pausar" else "Reproducir")

            val art = if (trackId > 0) try { loadArt(context, trackId) } catch (e: Exception) { null } else null
            if (art != null) views.setImageViewBitmap(R.id.widget_art, art)
            else views.setImageViewResource(R.id.widget_art, R.mipmap.ic_launcher)

            val open = PendingIntent.getActivity(
                context, 0,
                Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
            )
            views.setOnClickPendingIntent(R.id.widget_root, open)
            views.setOnClickPendingIntent(R.id.widget_art, open)
            views.setOnClickPendingIntent(R.id.widget_prev, mediaButton(context, KeyEvent.KEYCODE_MEDIA_PREVIOUS, 11))
            views.setOnClickPendingIntent(R.id.widget_play, mediaButton(context, KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE, 12))
            views.setOnClickPendingIntent(R.id.widget_next, mediaButton(context, KeyEvent.KEYCODE_MEDIA_NEXT, 13))

            manager.updateAppWidget(ids, views)
        }

        /** El mismo mensaje que manda un audífono al tocar su botón. */
        private fun mediaButton(context: Context, keyCode: Int, request: Int): PendingIntent {
            val intent = Intent(Intent.ACTION_MEDIA_BUTTON)
                .setComponent(ComponentName(context, "com.ryanheise.audioservice.MediaButtonReceiver"))
                .putExtra(Intent.EXTRA_KEY_EVENT, KeyEvent(KeyEvent.ACTION_DOWN, keyCode))
            return PendingIntent.getBroadcast(
                context, request, intent,
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
            )
        }

        private fun loadArt(context: Context, id: Long): Bitmap? {
            val size = 216
            val uri = ContentUris.withAppendedId(MediaStore.Audio.Media.EXTERNAL_CONTENT_URI, id)
            val raw: Bitmap? = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                context.contentResolver.loadThumbnail(uri, Size(size, size), null)
            } else {
                val r = MediaMetadataRetriever()
                try {
                    r.setDataSource(context, uri)
                    r.embeddedPicture?.let { b -> BitmapFactory.decodeByteArray(b, 0, b.size) }
                } finally {
                    r.release()
                }
            }
            return raw?.let { rounded(Bitmap.createScaledBitmap(it, size, size, true), size * 0.18f) }
        }

        /** Esquinas redondeadas, como en la app. */
        private fun rounded(src: Bitmap, radius: Float): Bitmap {
            val out = Bitmap.createBitmap(src.width, src.height, Bitmap.Config.ARGB_8888)
            val canvas = Canvas(out)
            val paint = Paint(Paint.ANTI_ALIAS_FLAG)
            canvas.drawRoundRect(RectF(0f, 0f, src.width.toFloat(), src.height.toFloat()), radius, radius, paint)
            paint.xfermode = PorterDuffXfermode(PorterDuff.Mode.SRC_IN)
            canvas.drawBitmap(src, 0f, 0f, paint)
            return out
        }
    }
}
