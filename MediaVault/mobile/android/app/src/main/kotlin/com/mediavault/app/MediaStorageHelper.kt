package com.mediavault.app

import android.content.ContentValues
import android.content.Context
import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import android.media.MediaMuxer
import android.media.MediaScannerConnection
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import androidx.documentfile.provider.DocumentFile
import java.io.File
import java.io.FileInputStream
import java.io.FileOutputStream
import java.io.InputStream
import java.io.OutputStream
import java.nio.ByteBuffer
import java.util.concurrent.Semaphore

object MediaStorageHelper {
    private const val PREFS_NAME = "mediavault_native"
    private const val KEY_VAULT_ROOT = "mv_vault_root_path"
    // Protect Android hardware MediaMuxer instances when 20 downloads finish together
    private val muxSemaphore = Semaphore(2, true)

    fun setVaultRootPath(context: Context, path: String) {
        val trimmed = path.trim()
        if (trimmed.isEmpty()) return
        context.applicationContext
            .getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .edit()
            .putString(KEY_VAULT_ROOT, trimmed)
            .apply()
        ensureVaultDirs(trimmed)
    }

    fun vaultRootPath(context: Context): String {
        val prefs = context.applicationContext
            .getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val saved = prefs.getString(KEY_VAULT_ROOT, null)
        val root = if (!saved.isNullOrBlank()) {
            saved
        } else {
            File(context.applicationContext.getDir("flutter", Context.MODE_PRIVATE), "mediavault")
                .absolutePath
        }
        ensureVaultDirs(root)
        return root
    }

    private fun ensureVaultDirs(root: String) {
        File(root).mkdirs()
        File(root, "media").mkdirs()
        File(root, "thumbnails").mkdirs()
    }

    fun formatTreeUriLabel(uri: Uri): String {
        val seg = uri.lastPathSegment ?: return "Custom Folder"
        val cleaned = if (seg.startsWith("primary:")) {
            "Internal / " + seg.removePrefix("primary:").replace("/", " / ")
        } else {
            seg.replace(":", " / ").replace("/", " / ")
        }
        return cleaned.trim().ifEmpty { "Custom Folder" }
    }

    fun mimeTypeFromPath(path: String): String {
        val lower = path.lowercase()
        return when {
            lower.endsWith(".mp4") -> "video/mp4"
            lower.endsWith(".webm") -> "video/webm"
            lower.endsWith(".mov") -> "video/quicktime"
            lower.endsWith(".mkv") -> "video/x-matroska"
            lower.endsWith(".ts") -> "video/mp2t"
            lower.endsWith(".mp3") -> "audio/mpeg"
            lower.endsWith(".m4a") -> "audio/mp4"
            lower.endsWith(".aac") -> "audio/aac"
            lower.endsWith(".ogg") -> "audio/ogg"
            lower.endsWith(".jpg") || lower.endsWith(".jpeg") -> "image/jpeg"
            lower.endsWith(".png") -> "image/png"
            lower.endsWith(".webp") -> "image/webp"
            lower.endsWith(".gif") -> "image/gif"
            lower.endsWith(".zip") -> "application/zip"
            else -> "application/octet-stream"
        }
    }

    // 256 KB buffer for fast multi-gigabyte MediaStore / SAF exports.
    private fun fastCopy(input: InputStream, output: OutputStream) {
        val buf = ByteArray(256 * 1024)
        while (true) {
            val read = input.read(buf)
            if (read < 0) break
            output.write(buf, 0, read)
        }
    }

    fun saveFileToDestination(
        context: Context,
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
        val resolver = context.applicationContext.contentResolver

        // Custom user-picked SAF folder (ignore blank or literal "null")
        val cleanTreeUri = customTreeUri?.trim()?.takeIf {
            it.isNotEmpty() && !it.equals("null", ignoreCase = true)
        }
        if (cleanTreeUri != null) {
            val treeUri = Uri.parse(cleanTreeUri)
            val tree = DocumentFile.fromTreeUri(context.applicationContext, treeUri)
                ?: throw IllegalStateException("Selected folder is no longer accessible.")
            val created = tree.createFile(mimeType, safeName)
                ?: throw IllegalStateException("Could not create file in selected folder.")
            resolver.openOutputStream(created.uri)?.use { outStream ->
                FileInputStream(source).use { inStream -> fastCopy(inStream, outStream) }
            } ?: throw IllegalStateException("Could not write to selected folder.")
            return "${formatTreeUriLabel(treeUri)} / $safeName"
        }

        // Default native Gallery / Music / Files folders so media appears immediately
        val typeLower = mediaType.lowercase()
        val isAudio = typeLower == "audio"
        val isImage = typeLower == "image" || typeLower == "carousel"
        val fallbackSubfolder = when {
            isAudio -> "Audio"
            isImage -> "Images"
            else -> "Videos"
        }

        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            try {
                val (collection, relativePath, displayPrefix) = when {
                    isAudio -> Triple(
                        MediaStore.Audio.Media.EXTERNAL_CONTENT_URI,
                        "${Environment.DIRECTORY_MUSIC}/MediaVault",
                        "Music/MediaVault"
                    )
                    isImage -> Triple(
                        MediaStore.Images.Media.EXTERNAL_CONTENT_URI,
                        "${Environment.DIRECTORY_PICTURES}/MediaVault",
                        "Pictures/MediaVault"
                    )
                    else -> Triple(
                        MediaStore.Video.Media.EXTERNAL_CONTENT_URI,
                        "${Environment.DIRECTORY_MOVIES}/MediaVault",
                        "Movies/MediaVault"
                    )
                }
                val values = ContentValues().apply {
                    put(MediaStore.MediaColumns.DISPLAY_NAME, safeName)
                    put(MediaStore.MediaColumns.MIME_TYPE, mimeType)
                    put(MediaStore.MediaColumns.RELATIVE_PATH, relativePath)
                    put(MediaStore.MediaColumns.IS_PENDING, 1)
                    if (isAudio) {
                        put(MediaStore.Audio.Media.IS_MUSIC, 1)
                    }
                }
                val uri = resolver.insert(collection, values)
                    ?: throw IllegalStateException("Could not create MediaStore entry.")
                resolver.openOutputStream(uri)?.use { outStream ->
                    FileInputStream(source).use { inStream -> fastCopy(inStream, outStream) }
                } ?: throw IllegalStateException("Could not open MediaStore output stream.")

                values.clear()
                values.put(MediaStore.MediaColumns.IS_PENDING, 0)
                resolver.update(uri, values, null, null)
                "$displayPrefix/$safeName"
            } catch (_: Exception) {
                // Fallback to Downloads/MediaVault if a rare codec/MIME is rejected
                val relativePath = "${Environment.DIRECTORY_DOWNLOADS}/MediaVault/$fallbackSubfolder"
                val values = ContentValues().apply {
                    put(MediaStore.Downloads.DISPLAY_NAME, safeName)
                    put(MediaStore.Downloads.MIME_TYPE, mimeType)
                    put(MediaStore.Downloads.RELATIVE_PATH, relativePath)
                    put(MediaStore.Downloads.IS_PENDING, 1)
                }
                val uri = resolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values)
                    ?: throw IllegalStateException("Could not create MediaStore entry.")
                resolver.openOutputStream(uri)?.use { outStream ->
                    FileInputStream(source).use { inStream -> fastCopy(inStream, outStream) }
                } ?: throw IllegalStateException("Could not open MediaStore output stream.")

                values.clear()
                values.put(MediaStore.Downloads.IS_PENDING, 0)
                resolver.update(uri, values, null, null)
                "Downloads/MediaVault/$fallbackSubfolder/$safeName"
            }
        } else {
            @Suppress("DEPRECATION")
            val (baseDir, displayPrefix) = when {
                isAudio -> Pair(
                    Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_MUSIC),
                    "Music/MediaVault"
                )
                isImage -> Pair(
                    Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_PICTURES),
                    "Pictures/MediaVault"
                )
                else -> Pair(
                    Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_MOVIES),
                    "Movies/MediaVault"
                )
            }
            val targetDir = File(baseDir, "MediaVault")
            if (!targetDir.exists()) targetDir.mkdirs()
            val target = File(targetDir, safeName)
            FileInputStream(source).use { inStream ->
                FileOutputStream(target).use { outStream -> fastCopy(inStream, outStream) }
            }
            try {
                MediaScannerConnection.scanFile(
                    context.applicationContext,
                    arrayOf(target.absolutePath),
                    arrayOf(mimeType),
                    null
                )
            } catch (_: Exception) {
            }
            "$displayPrefix/$safeName"
        }
    }

    fun muxMp4(videoPath: String, audioPath: String, outputPath: String): String {
        muxSemaphore.acquire()
        try {
            return muxMp4Internal(videoPath, audioPath, outputPath)
        } finally {
            muxSemaphore.release()
        }
    }

    private fun muxMp4Internal(videoPath: String, audioPath: String, outputPath: String): String {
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
                if (muxerStarted) muxer?.stop()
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

    fun extractAudioToM4a(videoPath: String, outputPath: String): String {
        muxSemaphore.acquire()
        try {
            return extractAudioToM4aInternal(videoPath, outputPath)
        } finally {
            muxSemaphore.release()
        }
    }

    private fun extractAudioToM4aInternal(videoPath: String, outputPath: String): String {
        val outFile = File(outputPath)
        outFile.parentFile?.let { if (!it.exists()) it.mkdirs() }
        if (outFile.exists()) outFile.delete()

        val extractor = MediaExtractor()
        var muxer: MediaMuxer? = null
        var muxerStarted = false

        try {
            extractor.setDataSource(videoPath)
            val audioTrackIdx = findTrackIndex(extractor, "audio/")
            if (audioTrackIdx < 0) {
                throw IllegalStateException("This video does not contain an audio track.")
            }

            extractor.selectTrack(audioTrackIdx)
            val audioFormat = extractor.getTrackFormat(audioTrackIdx)

            muxer = MediaMuxer(outputPath, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
            val outAudioTrack = muxer.addTrack(audioFormat)
            muxer.start()
            muxerStarted = true

            val buffer = ByteBuffer.allocate(1024 * 1024)
            val bufferInfo = MediaCodec.BufferInfo()
            copySamples(extractor, muxer, outAudioTrack, buffer, bufferInfo)
        } catch (e: Exception) {
            if (outFile.exists()) outFile.delete()
            throw e
        } finally {
            try {
                if (muxerStarted) muxer?.stop()
            } catch (_: Exception) {
            }
            try {
                muxer?.release()
            } catch (_: Exception) {
            }
            try {
                extractor.release()
            } catch (_: Exception) {
            }
        }

        if (!outFile.exists() || outFile.length() <= 0L) {
            throw IllegalStateException("Extracted audio output file is empty.")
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
}
