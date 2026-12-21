package com.mediavault.app

import android.Manifest
import android.app.Activity
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private val shareChannelName = "com.mediavault.app/share"
    private val storageChannelName = "com.mediavault.app/storage"
    private val mediaChannelName = "com.mediavault.app/media"
    private val downloadsChannelName = "com.mediavault.app/downloads"
    private val downloadsEventsChannelName = "com.mediavault.app/downloads_events"
    private val requestPickFolder = 4109
    private val requestPostNotifications = 4110

    private var shareChannel: MethodChannel? = null
    private var initialSharedText: String? = null
    private var pendingFolderResult: MethodChannel.Result? = null

    private val executor = Executors.newCachedThreadPool()
    private val mainHandler = Handler(Looper.getMainLooper())

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        initialSharedText = extractSharedText(intent)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger

        shareChannel = MethodChannel(messenger, shareChannelName).apply {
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

        MethodChannel(messenger, storageChannelName).apply {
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
                                val savedPath = MediaStorageHelper.saveFileToDestination(
                                    context = applicationContext,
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

        MethodChannel(messenger, mediaChannelName).apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "muxVideoAudio" -> {
                        val videoPath = call.argument<String>("videoPath")
                        val audioPath = call.argument<String>("audioPath")
                        val outputPath = call.argument<String>("outputPath")
                        if (videoPath.isNullOrBlank() || audioPath.isNullOrBlank() || outputPath.isNullOrBlank()) {
                            result.error("INVALID_ARGS", "videoPath, audioPath, and outputPath are required.", null)
                            return@setMethodCallHandler
                        }
                        executor.execute {
                            try {
                                val merged = MediaStorageHelper.muxMp4(videoPath, audioPath, outputPath)
                                mainHandler.post { result.success(merged) }
                            } catch (e: Exception) {
                                mainHandler.post {
                                    result.error("MUX_FAILED", e.message ?: "Failed to merge video and audio.", null)
                                }
                            }
                        }
                    }

                    "extractAudioFromVideo" -> {
                        val videoPath = call.argument<String>("videoPath")
                        val outputPath = call.argument<String>("outputPath")
                        if (videoPath.isNullOrBlank() || outputPath.isNullOrBlank()) {
                            result.error("INVALID_ARGS", "videoPath and outputPath are required.", null)
                            return@setMethodCallHandler
                        }
                        executor.execute {
                            try {
                                val extracted = MediaStorageHelper.extractAudioToM4a(videoPath, outputPath)
                                mainHandler.post { result.success(extracted) }
                            } catch (e: Exception) {
                                mainHandler.post {
                                    result.error("EXTRACT_FAILED", e.message ?: "Failed to extract audio.", null)
                                }
                            }
                        }
                    }
                    else -> result.notImplemented()
                }
            }
        }

        MethodChannel(messenger, downloadsChannelName).apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "initVaultRoot" -> {
                        val rootPath = call.argument<String>("rootPath")
                        if (!rootPath.isNullOrBlank()) {
                            MediaStorageHelper.setVaultRootPath(applicationContext, rootPath)
                        }
                        result.success(MediaStorageHelper.vaultRootPath(applicationContext))
                    }

                    "requestNotificationPermission" -> {
                        requestNotificationPermissionIfNeeded()
                        result.success(true)
                    }

                    "enqueueDownload" -> {
                        val payload = call.arguments as? Map<String, Any?>
                        if (payload == null) {
                            result.error("INVALID_ARGS", "Download payload required.", null)
                            return@setMethodCallHandler
                        }
                        DownloadForegroundService.enqueueJob(applicationContext, payload)
                        result.success(true)
                    }

                    "pauseDownload" -> {
                        val jobId = call.argument<String>("jobId")
                        if (jobId.isNullOrBlank()) {
                            result.error("INVALID_ARGS", "jobId required.", null)
                            return@setMethodCallHandler
                        }
                        DownloadForegroundService.pauseJob(applicationContext, jobId)
                        result.success(true)
                    }

                    "resumeDownload" -> {
                        val jobId = call.argument<String>("jobId")
                        if (jobId.isNullOrBlank()) {
                            result.error("INVALID_ARGS", "jobId required.", null)
                            return@setMethodCallHandler
                        }
                        val refreshed = call.argument<Map<String, Any?>>("refreshedPayload")
                        DownloadForegroundService.resumeJob(applicationContext, jobId, refreshed)
                        result.success(true)
                    }

                    "cancelDownload" -> {
                        val jobId = call.argument<String>("jobId")
                        if (jobId.isNullOrBlank()) {
                            result.error("INVALID_ARGS", "jobId required.", null)
                            return@setMethodCallHandler
                        }
                        DownloadForegroundService.cancelJob(applicationContext, jobId)
                        result.success(true)
                    }

                    "removeJob" -> {
                        val jobId = call.argument<String>("jobId")
                        if (jobId.isNullOrBlank()) {
                            result.error("INVALID_ARGS", "jobId required.", null)
                            return@setMethodCallHandler
                        }
                        DownloadForegroundService.removeJob(applicationContext, jobId)
                        result.success(true)
                    }

                    "clearCompleted" -> {
                        DownloadForegroundService.clearCompleted(applicationContext)
                        result.success(true)
                    }

                    "getQueueSnapshot" -> {
                        executor.execute {
                            val snapshot = DownloadForegroundService.getQueueSnapshot(applicationContext)
                            mainHandler.post { result.success(snapshot) }
                        }
                    }

                    else -> result.notImplemented()
                }
            }
        }

        EventChannel(messenger, downloadsEventsChannelName).setStreamHandler(
            object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    DownloadEventBus.eventSink = events
                }

                override fun onCancel(arguments: Any?) {
                    DownloadEventBus.eventSink = null
                }
            }
        )
    }

    private fun requestNotificationPermissionIfNeeded() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            val granted = ContextCompat.checkSelfPermission(
                this,
                Manifest.permission.POST_NOTIFICATIONS
            ) == PackageManager.PERMISSION_GRANTED
            if (!granted) {
                try {
                    ActivityCompat.requestPermissions(
                        this,
                        arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                        requestPostNotifications
                    )
                } catch (_: Exception) {
                }
            }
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
            val label = MediaStorageHelper.formatTreeUriLabel(treeUri)
            pending.success(mapOf("uri" to treeUri.toString(), "label" to label))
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
        // Detach UI event sink only; NEVER stop DownloadForegroundService!
        DownloadEventBus.eventSink = null
        executor.shutdownNow()
        super.onDestroy()
    }

    private fun extractSharedText(intent: Intent?): String? {
        if (intent?.action == Intent.ACTION_SEND && intent.type == "text/plain") {
            return intent.getStringExtra(Intent.EXTRA_TEXT)?.trim()?.takeIf { it.isNotEmpty() }
        }
        return null
    }
}
