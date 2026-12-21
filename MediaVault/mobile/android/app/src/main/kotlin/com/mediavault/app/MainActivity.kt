package com.mediavault.app

import android.app.Activity
import android.content.ContentValues
import android.content.Intent
import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import android.media.MediaMuxer
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import androidx.documentfile.provider.DocumentFile
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileInputStream
import java.io.FileOutputStream
import java.nio.ByteBuffer
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private val shareChannelName = "com.mediavault.app/share"
    private val storageChannelName = "com.mediavault.app/storage"
    private val mediaChannelName = "com.mediavault.app/media"
    private val requestPickFolder = 4109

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

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, mediaChannelName).apply {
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
                                val merged = muxMp4(videoPath, audioPath, outputPath)
                                mainHandler.post { result.success(merged) }
                            } catch (e: Exception) {
                                mainHandler.post {
                                    result.error("MUX_FAILED", e.message ?: "Failed to merge video and audio.", null)
                                }
                            }
                        }
                    }
                    else -> result.notImplemented()
                }
            }
        }
    }

    private fun muxMp4(videoPath: String, audioPath: String, outputPath: String): String {
        val outFile = File(outputPath)
        outFile.parentFile?.let { if (!it.exists()) it.mkdirs() }
        if (outFile.exists()) outFile.delete()

        val videoExtractor = MediaExtractor()
        val audioExtractor = MediaExtractor()
        var muxer: MediaMuxer? = null
        var muxerStarted = false

        try {
            videoExtractor.setDataSource(videoPath)
            audioExtractor.setDataSource(audioPath)

            val videoTrackIdx = findTrackIndex(videoExtractor, "video/")
            val audioTrackIdx = findTrackIndex(audioExtractor, "audio/")
            if (videoTrackIdx < 0) {
                throw IllegalStateException("No video track found to merge.")
            }

            videoExtractor.selectTrack(videoTrackIdx)
            val videoFormat = videoExtractor.getTrackFormat(videoTrackIdx)

            var audioFormat: MediaFormat? = null
            if (audioTrackIdx >= 0) {
                audioExtractor.selectTrack(audioTrackIdx)
                audioFormat = audioExtractor.getTrackFormat(audioTrackIdx)
            }

            muxer = MediaMuxer(outputPath, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
            val outVideoTrack = muxer.addTrack(videoFormat)
            val outAudioTrack = if (audioFormat != null) muxer.addTrack(audioFormat) else -1

            muxer.start()
            muxerStarted = true

            val buffer = ByteBuffer.allocate(2 * 1024 * 1024)
            val bufferInfo = MediaCodec.BufferInfo()

            copySamples(videoExtractor, muxer, outVideoTrack, buffer, bufferInfo)
            if (outAudioTrack >= 0) {
                copySamples(audioExtractor, muxer, outAudioTrack, buffer, bufferInfo)
            }
        } catch (e: Exception) {
            if (outFile.exists()) outFile.delete()
            throw e
        } finally {
            try {
                if (muxerStarted) {
                    muxer?.stop()
                }
            } catch (_: Exception) {
            }
            try {
                muxer?.release()
            } catch (_: Exception) {
            }
            try {
                videoExtractor.release()
            } catch (_: Exception) {
            }
            try {
                audioExtractor.release()
            } catch (_: Exception) {
            }
        }

        if (!outFile.exists() || outFile.length() <= 0L) {
            throw IllegalStateException("Merged video output file is empty.")
        }
        return outFile.absolutePath
    }

    private fun findTrackIndex(extractor: MediaExtractor, mimePrefix: String): Int {
        for (i in 0 until extractor.trackCount) {
            val format = extractor.getTrackFormat(i)
            val mime = format.getString(MediaFormat.KEY_MIME) ?: continue
            if (mime.startsWith(mimePrefix)) {
                return i
            }
        }
        return -1
    }

    private fun copySamples(
        extractor: MediaExtractor,
        muxer: MediaMuxer,
        outTrackIndex: Int,
        buffer: ByteBuffer,
        bufferInfo: MediaCodec.BufferInfo
    ) {
        var lastPts = 0L
        var firstSample = true
        while (true) {
            buffer.clear()
            val sampleSize = extractor.readSampleData(buffer, 0)
            if (sampleSize < 0) break

            var pts = extractor.sampleTime
            if (pts < 0L) pts = lastPts
            if (!firstSample && pts < lastPts) {
                pts = lastPts
            }
            lastPts = pts
            firstSample = false

            val sampleFlags = extractor.sampleFlags
            val codecFlags = if ((sampleFlags and MediaExtractor.SAMPLE_FLAG_SYNC) != 0) {
                MediaCodec.BUFFER_FLAG_KEY_FRAME
            } else {
                0
            }

            bufferInfo.offset = 0
            bufferInfo.size = sampleSize
            bufferInfo.presentationTimeUs = pts
            bufferInfo.flags = codecFlags

            muxer.writeSampleData(outTrackIndex, buffer, bufferInfo)
            extractor.advance()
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
