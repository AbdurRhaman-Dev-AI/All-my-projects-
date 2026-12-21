package com.mediavault.app

import android.app.Activity
import android.content.ContentValues
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import androidx.documentfile.provider.DocumentFile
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
import java.net.HttpURLConnection
import java.net.URL
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private val shareChannelName = "com.mediavault.app/share"
    private val storageChannelName = "com.mediavault.app/storage"
    private val engineChannelName = "com.mediavault.app/engine"
    private val requestPickFolder = 4109

    private var shareChannel: MethodChannel? = null
    private var engineChannel: MethodChannel? = null
    private var initialSharedText: String? = null
    private var pendingFolderResult: MethodChannel.Result? = null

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
                    "pickFolder" -> {
                        if (pendingFolderResult != null) {
                            result.error("BUSY", "Folder picker is already open.", null)
                            return@setMethodCallHandler
                        }
                        pendingFolderResult = result
                        try {
                            val intent = Intent(Intent.ACTION_OPEN_DOCUMENT_TREE).apply {
                                addFlags(
                                    Intent.FLAG_GRANT_READ_URI_PERMISSION or
                                        Intent.FLAG_GRANT_WRITE_URI_PERMISSION or
                                        Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION or
                                        Intent.FLAG_GRANT_PREFIX_URI_PERMISSION
                                )
                            }
                            @Suppress("DEPRECATION")
                            startActivityForResult(intent, requestPickFolder)
                        } catch (e: Exception) {
                            pendingFolderResult = null
                            result.error("PICK_FAILED", e.message ?: "Could not open folder picker.", null)
                        }
                    }

                    "saveToDownloads" -> {
                        val sourcePath = call.argument<String>("sourcePath")
                        val fileName = call.argument<String>("fileName")
                        val mimeType = call.argument<String>("mimeType") ?: "application/octet-stream"
                        val mediaType = call.argument<String>("mediaType") ?: "video"
                        val customTreeUri = call.argument<String>("customTreeUri")
                        if (sourcePath.isNullOrBlank() || fileName.isNullOrBlank()) {
                            result.error("INVALID_ARGS", "sourcePath and fileName are required.", null)
                            return@setMethodCallHandler
                        }
                        executor.execute {
                            try {
                                val savedPath = saveFileToDestination(
                                    source = File(sourcePath),
                                    fileName = fileName,
                                    mimeType = mimeType,
                                    mediaType = mediaType,
                                    customTreeUri = customTreeUri
                                )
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
                                val ver = readSavedYtdlpVersion()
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
                                val version = updateYtdlpDirect()
                                mainHandler.post {
                                    result.success(
                                        mapOf(
                                            "status" to "DONE",
                                            "version" to version
                                        )
                                    )
                                }
                            } catch (e: Exception) {
                                mainHandler.post {
                                    result.error(
                                        "UPDATE_FAILED",
                                        e.message ?: "Could not download latest yt-dlp release.",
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
                                val out = runInspectWithFallback(url, cookiesPath)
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

                                val qjsArg = qjsRuntimeArg()

                                fun buildRequest(stage: Int): YoutubeDLRequest {
                                    return YoutubeDLRequest(url).apply {
                                        addOption("-o", "${outFolder.absolutePath}/$safeStem.%(ext)s")
                                        addOption("--restrict-filenames")
                                        addOption("--no-warnings")
                                        addOption("--socket-timeout", 15)
                                        addOption("--retries", 3)
                                        addOption("--fragment-retries", 3)
                                        addOption("--concurrent-fragments", 4)
                                        if (qjsArg != null) {
                                            addOption("--js-runtimes", qjsArg)
                                            addOption("--remote-components", "ejs:github")
                                        }
                                        if (!cookiesPath.isNullOrBlank() && File(cookiesPath).exists()) {
                                            addOption("--cookies", cookiesPath)
                                        }
                                        if (stage == 1) {
                                            addOption("--extractor-args", "youtube:player_client=android_sdkless")
                                            addOption("--no-cache-dir")
                                        } else if (stage == 2) {
                                            addOption("--no-cache-dir")
                                        }

                                        if (!audioBitrate.isNullOrBlank()) {
                                            val audioFmt = if (stage == 2) {
                                                "ba[protocol^=m3u8]/ba/b"
                                            } else {
                                                "ba/b"
                                            }
                                            addOption("-f", audioFmt)
                                            addOption("-x")
                                            addOption("--audio-format", "mp3")
                                            addOption("--audio-quality", "${audioBitrate}K")
                                        } else {
                                            val vidFmt = if (stage == 2) {
                                                "bv*[protocol^=m3u8]+ba[protocol^=m3u8]/b[protocol^=m3u8]/bv*+ba/b"
                                            } else {
                                                formatSelector
                                            }
                                            addOption("-f", vidFmt)
                                            addOption(
                                                "--format-sort",
                                                if (stage == 2) "res,fps,proto:m3u8" else "res,fps"
                                            )
                                            addOption("--merge-output-format", "mp4")
                                            if (downloadSubtitles) {
                                                addOption("--write-subs")
                                                addOption("--write-auto-subs")
                                                addOption("--sub-langs", "en.*,en")
                                                addOption("--sub-format", "srt/vtt/best")
                                            }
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

                                var lastError: Exception? = null
                                var succeeded = false
                                for (stage in 0..2) {
                                    if (stage > 0) {
                                        outFolder.listFiles()?.forEach { f ->
                                            if (f.isFile) f.delete()
                                        }
                                    }
                                    try {
                                        YoutubeDL.execute(buildRequest(stage), jobId, progressCallback)
                                        succeeded = true
                                        break
                                    } catch (e: YoutubeDLException) {
                                        lastError = e
                                        val msg = (e.message ?: "").lowercase()
                                        val retryable = msg.contains("403") ||
                                            msg.contains("forbidden") ||
                                            msg.contains("sign in") ||
                                            msg.contains("requested format") ||
                                            msg.contains("drm") ||
                                            msg.contains("nsig")
                                        if (!retryable) throw e
                                    }
                                }
                                if (!succeeded && lastError != null) throw lastError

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

    private fun qjsRuntimeArg(): String? {
        val qjs = File(applicationContext.applicationInfo.nativeLibraryDir, "libqjs.so")
        return if (qjs.exists()) "quickjs:${qjs.absolutePath}" else null
    }

    private fun readSavedYtdlpVersion(): String {
        val prefs = getSharedPreferences("mediavault_engine", MODE_PRIVATE)
        val saved = prefs.getString("ytdlp_version", null)
        if (!saved.isNullOrBlank()) return saved
        return YoutubeDL.version(applicationContext) ?: "bundled"
    }

    private fun updateYtdlpDirect(): String {
        var currentUrl = "https://github.com/yt-dlp/yt-dlp/releases/latest/download/yt-dlp"
        var conn: HttpURLConnection? = null
        var hops = 0
        var resolvedTag = "latest"

        while (hops < 6) {
            conn = (URL(currentUrl).openConnection() as HttpURLConnection).apply {
                instanceFollowRedirects = false
                connectTimeout = 15000
                readTimeout = 30000
                setRequestProperty("User-Agent", "MediaVault-Android/2.1.0")
            }
            val code = conn.responseCode
            if (code in 300..399) {
                val loc = conn.getHeaderField("Location")
                conn.disconnect()
                if (loc.isNullOrBlank()) throw IllegalStateException("Redirect missing Location header.")
                currentUrl = loc
                Regex("/download/([^/]+)/yt-dlp").find(loc)?.groupValues?.get(1)?.let {
                    resolvedTag = it
                }
                hops++
                continue
            }
            if (code != HttpURLConnection.HTTP_OK) {
                conn.disconnect()
                throw IllegalStateException("Download server returned HTTP $code.")
            }
            break
        }

        val activeConn = conn ?: throw IllegalStateException("Could not connect to yt-dlp release CDN.")
        val tempFile = File(cacheDir, "yt-dlp.tmp")
        try {
            activeConn.inputStream.use { input ->
                FileOutputStream(tempFile).use { output ->
                    input.copyTo(output)
                }
            }
        } finally {
            activeConn.disconnect()
        }

        if (!tempFile.exists() || tempFile.length() < 500_000L) {
            tempFile.delete()
            throw IllegalStateException("Downloaded yt-dlp binary was incomplete.")
        }

        val ytdlpDir = File(applicationContext.noBackupFilesDir, "youtubedl-android/yt-dlp")
        if (!ytdlpDir.exists()) ytdlpDir.mkdirs()
        val target = File(ytdlpDir, "yt-dlp")
        tempFile.copyTo(target, overwrite = true)
        target.setExecutable(true, false)
        tempFile.delete()

        getSharedPreferences("mediavault_engine", MODE_PRIVATE)
            .edit()
            .putString("ytdlp_version", resolvedTag)
            .apply()
        return resolvedTag
    }

    private fun runInspectWithFallback(url: String, cookiesPath: String?): String {
        val qjsArg = qjsRuntimeArg()
        var lastError: Exception? = null

        for (stage in 0..1) {
            val request = YoutubeDLRequest(url).apply {
                addOption("--dump-single-json")
                addOption("--no-warnings")
                addOption("--no-check-formats")
                addOption("--no-playlist")
                addOption("--socket-timeout", 15)
                if (qjsArg != null) {
                    addOption("--js-runtimes", qjsArg)
                    addOption("--remote-components", "ejs:github")
                }
                if (stage == 1) {
                    addOption("--extractor-args", "youtube:player_client=android_sdkless")
                }
                if (!cookiesPath.isNullOrBlank() && File(cookiesPath).exists()) {
                    addOption("--cookies", cookiesPath)
                }
            }
            try {
                val response = YoutubeDL.execute(request)
                val out = response.out?.trim() ?: ""
                if (out.isNotEmpty()) return out
                throw IllegalStateException(
                    response.err?.takeIf { it.isNotBlank() }
                        ?: "Could not extract media info from this link."
                )
            } catch (e: Exception) {
                lastError = e
                val msg = (e.message ?: "").lowercase()
                val retryable = msg.contains("403") ||
                    msg.contains("sign in") ||
                    msg.contains("nsig") ||
                    msg.contains("requested format")
                if (!retryable) throw e
            }
        }
        throw lastError ?: IllegalStateException("Failed to inspect URL.")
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

    @Suppress("DEPRECATION")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == requestPickFolder) {
            val pending = pendingFolderResult
            pendingFolderResult = null
            if (pending == null) return

            val treeUri: Uri? = if (resultCode == Activity.RESULT_OK) data?.data else null
            if (treeUri == null) {
                pending.success(null)
                return
            }
            try {
                val flags = Intent.FLAG_GRANT_READ_URI_PERMISSION or
                    Intent.FLAG_GRANT_WRITE_URI_PERMISSION
                contentResolver.takePersistableUriPermission(treeUri, flags)
            } catch (_: Exception) {
                // Best-effort persistable grant.
            }
            val label = formatTreeUriLabel(treeUri)
            pending.success(mapOf("uri" to treeUri.toString(), "label" to label))
        }
    }

    private fun formatTreeUriLabel(uri: Uri): String {
        val seg = uri.lastPathSegment ?: return "Custom Folder"
        val cleaned = if (seg.startsWith("primary:")) {
            "Internal / " + seg.removePrefix("primary:").replace("/", " / ")
        } else {
            seg.replace(":", " / ").replace("/", " / ")
        }
        return cleaned.trim().ifEmpty { "Custom Folder" }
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

    private fun saveFileToDestination(
        source: File,
        fileName: String,
        mimeType: String,
        mediaType: String,
        customTreeUri: String?
    ): String {
        if (!source.exists()) {
            throw IllegalStateException("Downloaded file was not found.")
        }
        val safeName = fileName.replace(Regex("[^a-zA-Z0-9._-]"), "_")

        // Custom user-picked SAF folder
        if (!customTreeUri.isNullOrBlank()) {
            val treeUri = Uri.parse(customTreeUri)
            val tree = DocumentFile.fromTreeUri(applicationContext, treeUri)
                ?: throw IllegalStateException("Selected folder is no longer accessible.")
            val created = tree.createFile(mimeType, safeName)
                ?: throw IllegalStateException("Could not create file in selected folder.")
            contentResolver.openOutputStream(created.uri)?.use { outStream ->
                FileInputStream(source).use { inStream -> inStream.copyTo(outStream) }
            } ?: throw IllegalStateException("Could not write to selected folder.")
            return "${formatTreeUriLabel(treeUri)} / $safeName"
        }

        // Default organized MediaStore subfolders
        val subfolder = when (mediaType.lowercase()) {
            "audio" -> "Audio"
            "image", "carousel" -> "Images"
            else -> "Videos"
        }

        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val relativePath = "${Environment.DIRECTORY_DOWNLOADS}/MediaVault/$subfolder"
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
            "Downloads/MediaVault/$subfolder/$safeName"
        } else {
            @Suppress("DEPRECATION")
            val downloadsDir = File(
                Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS),
                "MediaVault/$subfolder"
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
