package com.mediavault.app

import android.content.ContentValues
import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import com.yausername.ffmpeg.FFmpeg
import com.yausername.youtubedl_android.YoutubeDL
import com.yausername.youtubedl_android.YoutubeDLException
import com.yausername.youtubedl_android.YoutubeDLRequest
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileInputStream
import java.io.FileOutputStream
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private val shareChannelName = "com.mediavault.app/share"
    private val storageChannelName = "com.mediavault.app/storage"
    private val engineChannelName = "com.mediavault.app/engine"

    private var shareChannel: MethodChannel? = null
    private var engineChannel: MethodChannel? = null
    private var initialSharedText: String? = null

    private val executor = Executors.newCachedThreadPool()
    private val mainHandler = Handler(Looper.getMainLooper())

    @Volatile
    private var engineInitialized = false
    private val initLock = Any()

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        initialSharedText = extractSharedText(intent)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        shareChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, shareChannelName).apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "getInitialSharedText" -> {
                        val text = initialSharedText
                        initialSharedText = null
                        result.success(text)
                    }
                    else -> result.notImplemented()
                }
            }
        }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, storageChannelName).apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "saveToDownloads" -> {
                        val sourcePath = call.argument<String>("sourcePath")
                        val fileName = call.argument<String>("fileName")
                        val mimeType = call.argument<String>("mimeType") ?: "application/octet-stream"
                        if (sourcePath.isNullOrBlank() || fileName.isNullOrBlank()) {
                            result.error("INVALID_ARGS", "sourcePath and fileName are required.", null)
                            return@setMethodCallHandler
                        }
                        executor.execute {
                            try {
                                val savedPath = saveFileToDownloads(File(sourcePath), fileName, mimeType)
                                mainHandler.post { result.success(savedPath) }
                            } catch (e: Exception) {
                                mainHandler.post {
                                    result.error("SAVE_FAILED", e.message ?: "Failed to save file.", null)
                                }
                            }
                        }
                    }
                    else -> result.notImplemented()
                }
            }
        }

        engineChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, engineChannelName).apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "initEngine" -> {
                        executor.execute {
                            try {
                                ensureEngineInit()
                                val ver = YoutubeDL.version(applicationContext) ?: "bundled"
                                mainHandler.post {
                                    result.success(
                                        mapOf(
                                            "ready" to true,
                                            "version" to ver,
                                            "ffmpeg" to true
                                        )
                                    )
                                }
                            } catch (e: Exception) {
                                mainHandler.post {
                                    result.error(
                                        "INIT_FAILED",
                                        e.message ?: "Failed to initialize on-device yt-dlp engine.",
                                        null
                                    )
                                }
                            }
                        }
                    }

                    "updateEngine" -> {
                        executor.execute {
                            try {
                                ensureEngineInit()
                                val status = YoutubeDL.updateYoutubeDL(
                                    applicationContext,
                                    YoutubeDL.UpdateChannel.STABLE
                                )
                                val ver = YoutubeDL.version(applicationContext) ?: "bundled"
                                mainHandler.post {
                                    result.success(
                                        mapOf(
                                            "status" to (status?.name ?: "UNKNOWN"),
                                            "version" to ver
                                        )
                                    )
                                }
                            } catch (e: Exception) {
                                mainHandler.post {
                                    result.error(
                                        "UPDATE_FAILED",
                                        e.message ?: "Failed to update yt-dlp engine.",
                                        null
                                    )
                                }
                            }
                        }
                    }

                    "inspectUrl" -> {
                        val url = call.argument<String>("url")
                        val cookiesPath = call.argument<String>("cookiesPath")
                        if (url.isNullOrBlank()) {
                            result.error("INVALID_ARGS", "url is required.", null)
                            return@setMethodCallHandler
                        }
                        executor.execute {
                            try {
                                ensureEngineInit()
                                val request = YoutubeDLRequest(url).apply {
                                    addOption("--dump-single-json")
                                    addOption("--no-warnings")
                                    addOption("--no-check-formats")
                                    addOption("--no-playlist")
                                    if (!cookiesPath.isNullOrBlank() && File(cookiesPath).exists()) {
                                        addOption("--cookies", cookiesPath)
                                    }
                                }
                                val response = YoutubeDL.execute(request)
                                val out = response.out?.trim() ?: ""
                                if (out.isEmpty()) {
                                    throw IllegalStateException(
                                        response.err?.takeIf { it.isNotBlank() }
                                            ?: "Could not extract media info from this link."
                                    )
                                }
                                mainHandler.post { result.success(out) }
                            } catch (e: Exception) {
                                mainHandler.post {
                                    result.error(
                                        "INSPECT_FAILED",
                                        e.message ?: "Failed to inspect URL.",
                                        null
                                    )
                                }
                            }
                        }
                    }

                    "downloadMedia" -> {
                        val jobId = call.argument<String>("jobId") ?: ""
                        val url = call.argument<String>("url") ?: ""
                        val outputDir = call.argument<String>("outputDir") ?: ""
                        val safeStem = call.argument<String>("safeStem") ?: "mediavault_item"
                        val formatSelector = call.argument<String>("formatSelector") ?: "bv*+ba/b"
                        val audioBitrate = call.argument<String>("audioBitrate")
                        val downloadSubtitles = call.argument<Boolean>("downloadSubtitles") ?: false
                        val cookiesPath = call.argument<String>("cookiesPath")

                        if (jobId.isBlank() || url.isBlank() || outputDir.isBlank()) {
                            result.error("INVALID_ARGS", "jobId, url, and outputDir are required.", null)
                            return@setMethodCallHandler
                        }

                        executor.execute {
                            try {
                                ensureEngineInit()
                                val outFolder = File(outputDir)
                                if (!outFolder.exists()) outFolder.mkdirs()

                                fun buildRequest(hlsFallback: Boolean): YoutubeDLRequest {
                                    return YoutubeDLRequest(url).apply {
                                        addOption("-o", "${outFolder.absolutePath}/$safeStem.%(ext)s")
                                        addOption("--restrict-filenames")
                                        addOption("--no-warnings")
                                        addOption("--retries", 3)
                                        addOption("--fragment-retries", 3)
                                        if (!cookiesPath.isNullOrBlank() && File(cookiesPath).exists()) {
                                            addOption("--cookies", cookiesPath)
                                        }
                                        if (!audioBitrate.isNullOrBlank()) {
                                            addOption("-f", "ba/b")
                                            addOption("-x")
                                            addOption("--audio-format", "mp3")
                                            addOption("--audio-quality", "${audioBitrate}K")
                                        } else {
                                            addOption("-f", formatSelector)
                                            addOption(
                                                "--format-sort",
                                                if (hlsFallback) "res,fps,proto:m3u8" else "res,fps"
                                            )
                                            addOption("--merge-output-format", "mp4")
                                            if (downloadSubtitles) {
                                                addOption("--write-subs")
                                                addOption("--write-auto-subs")
                                                addOption("--sub-langs", "en.*,en")
                                                addOption("--sub-format", "srt/vtt/best")
                                            }
                                        }
                                        if (hlsFallback) {
                                            addOption("--no-cache-dir")
                                        }
                                    }
                                }

                                val progressCallback: (Float, Long, String) -> Unit = { progress, eta, line ->
                                    mainHandler.post {
                                        engineChannel?.invokeMethod(
                                            "onProgress",
                                            mapOf(
                                                "jobId" to jobId,
                                                "percent" to progress.toDouble(),
                                                "eta" to eta,
                                                "line" to line
                                            )
                                        )
                                    }
                                }

                                try {
                                    YoutubeDL.execute(buildRequest(hlsFallback = false), jobId, progressCallback)
                                } catch (e: YoutubeDLException) {
                                    val msg = (e.message ?: "").lowercase()
                                    if (msg.contains("403") || msg.contains("forbidden")) {
                                        outFolder.listFiles()?.forEach { f ->
                                            if (f.isFile) f.delete()
                                        }
                                        YoutubeDL.execute(buildRequest(hlsFallback = true), jobId, progressCallback)
                                    } else {
                                        throw e
                                    }
                                }

                                val produced = outFolder.listFiles()
                                    ?.filter { it.isFile }
                                    ?.sortedBy { it.name }
                                    ?.map { it.absolutePath }
                                    ?: emptyList()

                                if (produced.isEmpty()) {
                                    throw IllegalStateException("Download completed but no file was created.")
                                }
                                mainHandler.post { result.success(produced) }
                            } catch (e: Exception) {
                                mainHandler.post {
                                    result.error(
                                        "DOWNLOAD_FAILED",
                                        e.message ?: "Download failed.",
                                        null
                                    )
                                }
                            }
                        }
                    }

                    "cancelDownload" -> {
                        val jobId = call.argument<String>("jobId") ?: ""
                        val destroyed = if (jobId.isNotBlank()) {
                            YoutubeDL.destroyProcessById(jobId)
                        } else {
                            false
                        }
                        result.success(destroyed)
                    }

                    else -> result.notImplemented()
                }
            }
        }
    }

    private fun ensureEngineInit() {
        if (engineInitialized) return
        synchronized(initLock) {
            if (engineInitialized) return
            YoutubeDL.init(applicationContext)
            FFmpeg.init(applicationContext)
            engineInitialized = true
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val shared = extractSharedText(intent)
        if (!shared.isNullOrBlank()) {
            shareChannel?.invokeMethod("onSharedText", shared)
        }
    }

    override fun onDestroy() {
        executor.shutdownNow()
        super.onDestroy()
    }

    private fun extractSharedText(intent: Intent?): String? {
        if (intent?.action == Intent.ACTION_SEND && intent.type == "text/plain") {
            return intent.getStringExtra(Intent.EXTRA_TEXT)?.trim()?.takeIf { it.isNotEmpty() }
        }
        return null
    }

    private fun saveFileToDownloads(source: File, fileName: String, mimeType: String): String {
        if (!source.exists()) {
            throw IllegalStateException("Downloaded file was not found.")
        }
        val safeName = fileName.replace(Regex("[^a-zA-Z0-9._-]"), "_")

        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val relativePath = "${Environment.DIRECTORY_DOWNLOADS}/MediaVault"
            val values = ContentValues().apply {
                put(MediaStore.Downloads.DISPLAY_NAME, safeName)
                put(MediaStore.Downloads.MIME_TYPE, mimeType)
                put(MediaStore.Downloads.RELATIVE_PATH, relativePath)
                put(MediaStore.Downloads.IS_PENDING, 1)
            }
            val resolver = applicationContext.contentResolver
            val uri = resolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values)
                ?: throw IllegalStateException("Could not create MediaStore entry.")
            resolver.openOutputStream(uri)?.use { outStream ->
                FileInputStream(source).use { inStream -> inStream.copyTo(outStream) }
            } ?: throw IllegalStateException("Could not open MediaStore output stream.")

            values.clear()
            values.put(MediaStore.Downloads.IS_PENDING, 0)
            resolver.update(uri, values, null, null)
            "Downloads/MediaVault/$safeName"
        } else {
            @Suppress("DEPRECATION")
            val downloadsDir = File(
                Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS),
                "MediaVault"
            )
            if (!downloadsDir.exists()) downloadsDir.mkdirs()
            val target = File(downloadsDir, safeName)
            FileInputStream(source).use { inStream ->
                FileOutputStream(target).use { outStream -> inStream.copyTo(outStream) }
            }
            target.absolutePath
        }
    }
}
