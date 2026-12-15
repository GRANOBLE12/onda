package com.agran.onda

import android.app.PendingIntent
import android.content.ContentUris
import android.content.ContentValues
import android.media.MediaScannerConnection
import android.os.Bundle
import android.os.Environment
import android.content.Intent
import android.content.pm.PackageInstaller
import android.media.AudioDeviceInfo
import android.media.AudioManager
import android.net.Uri
import android.os.PowerManager
import android.provider.Settings
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.media.MediaMetadataRetriever
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import android.util.Size
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.IOException
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import java.util.concurrent.Executors

/**
 * Hereda de AudioServiceActivity (reproducción en segundo plano y Android Auto)
 * y expone el MediaStore de Android a Flutter por el canal "onda/media".
 * Todo el trabajo pesado corre en hilos aparte para no trabar la pantalla.
 */
class MainActivity : AudioServiceActivity() {
    private val executor = Executors.newFixedThreadPool(2)
    private val main = Handler(Looper.getMainLooper())

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "onda/system").setMethodCallHandler { call, result ->
            when (call.method) {
                "appVersion" -> {
                    val info = packageManager.getPackageInfo(packageName, 0)
                    @Suppress("DEPRECATION")
                    val code = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) info.longVersionCode else info.versionCode.toLong()
                    result.success(mapOf("name" to (info.versionName ?: ""), "code" to code))
                }
                "batteryUnrestricted" -> {
                    val pm = getSystemService(POWER_SERVICE) as PowerManager
                    result.success(pm.isIgnoringBatteryOptimizations(packageName))
                }
                "requestBatteryUnrestricted" -> {
                    // Ventana oficial de Android: "¿Permitir que Música se ejecute en segundo plano?"
                    val ok = tryStart(Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS, Uri.parse("package:$packageName")))
                    result.success(ok)
                }
                "openAppSettings" -> {
                    result.success(tryStart(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:$packageName"))))
                }
                "manufacturer" -> result.success(Build.MANUFACTURER ?: "")
                "tempDir" -> result.success(File(cacheDir, "descargas").apply { mkdirs() }.absolutePath)
                "takeSharedText" -> {
                    result.success(pendingShare)
                    pendingShare = null
                }
                "saveToMusic" -> {
                    val path = call.argument<String>("path")
                    val name = call.argument<String>("name") ?: "cancion.m4a"
                    val mime = call.argument<String>("mime") ?: "audio/mp4"
                    if (path == null) {
                        result.error("NO_PATH", "Falta el archivo", null)
                    } else {
                        executor.execute {
                            try {
                                val id = saveToMusic(File(path), name, mime)
                                main.post { result.success(id) }
                            } catch (e: Exception) {
                                main.post { result.error("SAVE_FAILED", e.message, null) }
                            }
                        }
                    }
                }
                "externalOutput" -> {
                    // ¿Sigue conectado un carro, casco o audífono como salida de audio?
                    val am = getSystemService(AUDIO_SERVICE) as AudioManager
                    val external = setOf(
                        AudioDeviceInfo.TYPE_BLUETOOTH_A2DP, AudioDeviceInfo.TYPE_BLUETOOTH_SCO,
                        AudioDeviceInfo.TYPE_WIRED_HEADSET, AudioDeviceInfo.TYPE_WIRED_HEADPHONES,
                        AudioDeviceInfo.TYPE_USB_HEADSET, AudioDeviceInfo.TYPE_USB_DEVICE,
                        AudioDeviceInfo.TYPE_BLE_HEADSET, AudioDeviceInfo.TYPE_BLE_SPEAKER,
                    )
                    val outs = am.getDevices(AudioManager.GET_DEVICES_OUTPUTS)
                    val found = outs.filter { it.type in external }
                    result.success(mapOf(
                        "connected" to found.isNotEmpty(),
                        "names" to found.joinToString(", ") { (it.productName ?: "").toString().ifBlank { "tipo ${it.type}" } },
                    ))
                }
                "updateWidget" -> {
                    val trackId = (call.argument<Number>("trackId") ?: -1).toLong()
                    val title = call.argument<String>("title")
                    val artist = call.argument<String>("artist")
                    val playing = call.argument<Boolean>("playing") ?: false
                    executor.execute {
                        try { MusicaWidget.save(applicationContext, trackId, title, artist, playing) } catch (e: Exception) { }
                    }
                    result.success(null)
                }
                "updatesDir" -> {
                    val dir = File(cacheDir, "updates").apply { mkdirs() }
                    result.success(dir.absolutePath)
                }
                "installApk" -> {
                    val path = call.argument<String>("path")
                    if (path == null) {
                        result.error("NO_PATH", "Falta el archivo", null)
                    } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && !packageManager.canRequestPackageInstalls()) {
                        // Android pide permitir que Onda instale actualizaciones (una sola vez).
                        startActivity(Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:$packageName")))
                        result.success("NEEDS_PERMISSION")
                    } else {
                        executor.execute {
                            try {
                                installApk(File(path))
                                main.post { result.success("STARTED") }
                            } catch (e: Exception) {
                                main.post { result.error("INSTALL_FAILED", e.message, null) }
                            }
                        }
                    }
                }
                else -> result.notImplemented()
            }
        }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "onda/media").setMethodCallHandler { call, result ->
            when (call.method) {
                "queryTracks" -> executor.execute {
                    try {
                        val list = queryTracks()
                        main.post { result.success(list) }
                    } catch (e: Exception) {
                        main.post { result.error("QUERY_FAILED", e.message, null) }
                    }
                }
                "artwork" -> {
                    val id = (call.argument<Number>("id") ?: 0).toLong()
                    val size = (call.argument<Number>("size") ?: 160).toInt()
                    executor.execute {
                        val bytes = try { artwork(id, size) } catch (e: Exception) { null }
                        main.post { result.success(bytes) }
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    // Formatos de música aceptados: MP3, M4A/AAC, FLAC, WAV y OGG/OPUS
    // (la música que se comparte por WhatsApp a veces llega en OPUS).
    private val musicMimeTypes = listOf(
        "audio/mpeg", "audio/mp3", "audio/mp4", "audio/x-m4a", "audio/m4a", "audio/aac",
        "audio/flac", "audio/x-flac", "audio/wav", "audio/x-wav",
        "audio/ogg", "audio/opus", "application/ogg",
    )

    // Carpetas que nunca son música: notas de voz, grabadoras, llamadas y tonos.
    // La música compartida por WhatsApp o Telegram (carpeta "WhatsApp Audio") sí se muestra;
    // el usuario puede ocultar cualquier carpeta desde Sonido › Carpetas de música.
    private val excludedPathParts = listOf(
        "voice notes", "voice", "notas de voz", "audio notes", "notas de audio",
        "recording", "recorder", "grabacion", "grabaciones", "grabadora", "grabadas",
        "callrec", "call_rec", "call recording", "/call/", "llamada",
        "ringtone", "notification", "alarm", "/sounds/", "tonos", "audiobook", "podcast",
        "whatsapp chat", "chat de whatsapp",
    )

    // Nombres de archivo que siempre son notas de voz:
    // "PTT-20260101-WA0001.opus" (WhatsApp) y "AUDIO-2025-08-18-18-50-12" (chat exportado).
    private val voiceNoteNames = listOf(
        Regex("^ptt-\\d{8}", RegexOption.IGNORE_CASE),
        Regex("audio-\\d{4}-\\d{2}-\\d{2}-\\d{2}-\\d{2}", RegexOption.IGNORE_CASE),
    )

    private fun queryTracks(): List<Map<String, Any?>> {
        val uri = MediaStore.Audio.Media.EXTERNAL_CONTENT_URI
        val usesRelativePath = Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q
        @Suppress("DEPRECATION")
        val pathColumn = if (usesRelativePath) MediaStore.Audio.Media.RELATIVE_PATH else MediaStore.Audio.Media.DATA
        val projection = arrayOf(
            MediaStore.Audio.Media._ID,
            MediaStore.Audio.Media.TITLE,
            MediaStore.Audio.Media.ARTIST,
            MediaStore.Audio.Media.ALBUM,
            MediaStore.Audio.Media.ALBUM_ID,
            MediaStore.Audio.Media.DURATION,
            MediaStore.Audio.Media.DATE_ADDED,
            MediaStore.Audio.Media.DISPLAY_NAME,
            pathColumn,
        )
        // Solo música de más de 30 segundos, en formatos de música y sin tonos ni alarmas.
        val placeholders = musicMimeTypes.joinToString(",") { "?" }
        val selection = buildString {
            append("${MediaStore.Audio.Media.IS_MUSIC} != 0")
            append(" AND ${MediaStore.Audio.Media.DURATION} >= 30000")
            append(" AND ${MediaStore.Audio.Media.IS_RINGTONE} = 0")
            append(" AND ${MediaStore.Audio.Media.IS_ALARM} = 0")
            append(" AND ${MediaStore.Audio.Media.IS_NOTIFICATION} = 0")
            append(" AND ${MediaStore.Audio.Media.IS_PODCAST} = 0")
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                append(" AND ${MediaStore.Audio.Media.IS_RECORDING} = 0")
            }
            append(" AND ${MediaStore.Audio.Media.MIME_TYPE} IN ($placeholders)")
        }
        val out = ArrayList<Map<String, Any?>>()
        contentResolver.query(uri, projection, selection, musicMimeTypes.toTypedArray(),
            "${MediaStore.Audio.Media.TITLE} COLLATE NOCASE ASC")?.use { c ->
            val iPath = c.getColumnIndexOrThrow(pathColumn)
            val iName = c.getColumnIndexOrThrow(MediaStore.Audio.Media.DISPLAY_NAME)
            val iId = c.getColumnIndexOrThrow(MediaStore.Audio.Media._ID)
            val iTitle = c.getColumnIndexOrThrow(MediaStore.Audio.Media.TITLE)
            val iArtist = c.getColumnIndexOrThrow(MediaStore.Audio.Media.ARTIST)
            val iAlbum = c.getColumnIndexOrThrow(MediaStore.Audio.Media.ALBUM)
            val iAlbumId = c.getColumnIndexOrThrow(MediaStore.Audio.Media.ALBUM_ID)
            val iDuration = c.getColumnIndexOrThrow(MediaStore.Audio.Media.DURATION)
            val iDate = c.getColumnIndexOrThrow(MediaStore.Audio.Media.DATE_ADDED)
            while (c.moveToNext()) {
                val path = "/" + (c.getString(iPath) ?: "").lowercase()
                if (excludedPathParts.any { path.contains(it) }) continue
                val fileName = c.getString(iName) ?: ""
                if (voiceNoteNames.any { it.containsMatchIn(fileName) }) continue
                val id = c.getLong(iId)
                val raw = c.getString(iPath) ?: ""
                val folder = if (usesRelativePath) raw.trimEnd('/') else raw.substringBeforeLast('/', "").substringAfter("/0/")
                out.add(
                    mapOf(
                        "id" to id,
                        "folder" to folder,
                        "title" to c.getString(iTitle),
                        "artist" to c.getString(iArtist),
                        "album" to c.getString(iAlbum),
                        "albumId" to c.getLong(iAlbumId),
                        "duration" to c.getLong(iDuration),
                        "dateAdded" to c.getLong(iDate),
                        "uri" to ContentUris.withAppendedId(uri, id).toString(),
                    )
                )
            }
        }
        return out
    }

    private fun tryStart(intent: Intent): Boolean = try {
        startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)); true
    } catch (e: Exception) {
        false
    }

    /** Instala la actualización con el instalador oficial de Android (pide confirmación al usuario). */
    private fun installApk(file: File) {
        val installer = packageManager.packageInstaller
        val params = PackageInstaller.SessionParams(PackageInstaller.SessionParams.MODE_FULL_INSTALL)
        params.setAppPackageName(packageName)
        val sessionId = installer.createSession(params)
        installer.openSession(sessionId).use { session ->
            file.inputStream().use { input ->
                session.openWrite("onda.apk", 0, file.length()).use { out ->
                    input.copyTo(out)
                    session.fsync(out)
                }
            }
            val intent = Intent(this, MainActivity::class.java).setAction(ACTION_INSTALL_STATUS)
            val flags = PendingIntent.FLAG_UPDATE_CURRENT or
                (if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) PendingIntent.FLAG_MUTABLE else 0)
            val pending = PendingIntent.getActivity(this, sessionId, intent, flags)
            session.commit(pending.intentSender)
        }
    }

    /** Texto compartido desde otra app (enlace de YouTube), esperando a que Flutter lo pida. */
    private var pendingShare: String? = null

    private fun captureShare(intent: Intent?) {
        if (intent?.action == Intent.ACTION_SEND && intent.type?.startsWith("text/") == true) {
            pendingShare = intent.getStringExtra(Intent.EXTRA_TEXT)
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        captureShare(intent)
    }

    /** Guarda el audio en Música/Musica, visible para cualquier reproductor. */
    private fun saveToMusic(src: File, name: String, mime: String): Long {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val values = ContentValues().apply {
                put(MediaStore.Audio.Media.DISPLAY_NAME, name)
                put(MediaStore.Audio.Media.MIME_TYPE, mime)
                put(MediaStore.Audio.Media.RELATIVE_PATH, "Music/Musica")
                put(MediaStore.Audio.Media.IS_PENDING, 1)
            }
            val collection = MediaStore.Audio.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
            val uri = contentResolver.insert(collection, values) ?: throw IOException("No se pudo crear el archivo")
            try {
                contentResolver.openOutputStream(uri)?.use { out -> src.inputStream().use { it.copyTo(out) } }
                    ?: throw IOException("No se pudo escribir el archivo")
                values.clear()
                values.put(MediaStore.Audio.Media.IS_PENDING, 0)
                contentResolver.update(uri, values, null, null)
            } catch (e: Exception) {
                contentResolver.delete(uri, null, null)
                throw e
            } finally {
                src.delete()
            }
            return ContentUris.parseId(uri)
        }
        @Suppress("DEPRECATION")
        val dir = File(Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_MUSIC), "Musica").apply { mkdirs() }
        val dest = File(dir, name)
        src.copyTo(dest, overwrite = true)
        src.delete()
        val latch = CountDownLatch(1)
        var id = -1L
        MediaScannerConnection.scanFile(this, arrayOf(dest.absolutePath), arrayOf(mime)) { _, uri ->
            if (uri != null) id = ContentUris.parseId(uri)
            latch.countDown()
        }
        latch.await(10, TimeUnit.SECONDS)
        return id
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        captureShare(intent)
        if (intent.action != ACTION_INSTALL_STATUS) return
        val status = intent.getIntExtra(PackageInstaller.EXTRA_STATUS, -999)
        if (status == PackageInstaller.STATUS_PENDING_USER_ACTION) {
            val confirm: Intent? = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                intent.getParcelableExtra(Intent.EXTRA_INTENT, Intent::class.java)
            } else {
                @Suppress("DEPRECATION")
                intent.getParcelableExtra(Intent.EXTRA_INTENT)
            }
            confirm?.let { startActivity(it.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) }
        }
    }

    companion object {
        private const val ACTION_INSTALL_STATUS = "com.agran.onda.INSTALL_STATUS"
    }

    private fun artwork(id: Long, size: Int): ByteArray? {
        val uri = ContentUris.withAppendedId(MediaStore.Audio.Media.EXTERNAL_CONTENT_URI, id)
        val bitmap: Bitmap? = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            contentResolver.loadThumbnail(uri, Size(size, size), null)
        } else {
            val retriever = MediaMetadataRetriever()
            try {
                retriever.setDataSource(this, uri)
                retriever.embeddedPicture?.let { raw ->
                    val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
                    BitmapFactory.decodeByteArray(raw, 0, raw.size, bounds)
                    var sample = 1
                    while (bounds.outWidth / (sample * 2) >= size && bounds.outHeight / (sample * 2) >= size) sample *= 2
                    val opts = BitmapFactory.Options().apply { inSampleSize = sample }
                    BitmapFactory.decodeByteArray(raw, 0, raw.size, opts)?.let { Bitmap.createScaledBitmap(it, size, size, true) }
                }
            } finally {
                retriever.release()
            }
        }
        bitmap ?: return null
        val os = ByteArrayOutputStream()
        bitmap.compress(Bitmap.CompressFormat.JPEG, 85, os)
        return os.toByteArray()
    }
}
