package com.mediavault.app

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.net.wifi.WifiManager
import android.os.Build
import android.os.IBinder
import android.os.PowerManager
import android.os.StatFs
import androidx.core.app.NotificationCompat
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.io.FileOutputStream
import java.io.IOException
import java.io.RandomAccessFile
import java.net.HttpURLConnection
import java.net.URL
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.TimeZone
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean
import kotlin.math.max
import kotlin.math.min

class DownloadForegroundService : Service() {

    private class PausedException : Exception("Paused")
    private class CancelledException : Exception("Cancelled")
    private class InsufficientStorageException(message: String) : IOException(message)

    private class ActiveTask(
        val jobId: String,
        val paused: AtomicBoolean = AtomicBoolean(false),
        val cancelled: AtomicBoolean = AtomicBoolean(false),
        @Volatile var activeConn: HttpURLConnection? = null,
        @Volatile var activeConnSecondary: HttpURLConnection? = null
    ) {
        fun abortConnections() {
            try {
                activeConn?.disconnect()
            } catch (_: Exception) {
            }
            try {
                activeConnSecondary?.disconnect()
            } catch (_: Exception) {
            }
        }
    }

    companion object {
        private const val CHANNEL_PROGRESS = "mediavault_downloads"
        private const val CHANNEL_DONE = "mediavault_done"
        private const val NOTIF_PROGRESS_ID = 7101
        private const val ACTION_KICK = "com.mediavault.app.ACTION_KICK"
        private const val MAX_CONCURRENT = 20

        private val executor = Executors.newFixedThreadPool(MAX_CONCURRENT)
        private val activeTasks = ConcurrentHashMap<String, ActiveTask>()
        private val lastEmitMs = ConcurrentHashMap<String, Long>()
        private val lastDiskSaveMs = ConcurrentHashMap<String, Long>()
        private val lastNotifMs = ConcurrentHashMap<String, Long>()

        @Volatile
        private var lastGlobalNotifMs = 0L

        @Volatile
        private var instance: DownloadForegroundService? = null

        @Volatile
        private var wakeLock: PowerManager.WakeLock? = null

        @Volatile
        private var wifiLock: WifiManager.WifiLock? = null

        fun startServiceIfNeeded(context: Context) {
            val appCtx = context.applicationContext
            val intent = Intent(appCtx, DownloadForegroundService::class.java).apply {
                action = ACTION_KICK
            }
            try {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    appCtx.startForegroundService(intent)
                } else {
                    appCtx.startService(intent)
                }
            } catch (_: Exception) {
                try {
                    appCtx.startService(intent)
                } catch (_: Exception) {
                }
            }
        }

        fun enqueueJob(context: Context, jobMap: Map<String, Any?>) {
            val appCtx = context.applicationContext
            val root = MediaStorageHelper.vaultRootPath(appCtx)
            val jobJson = mapToJsonObject(jobMap)
            val jobId = jobJson.optString("job_id")
            if (jobId.isEmpty()) return

            jobJson.put("status", "queued")
            if (!jobJson.has("created_at") || jobJson.optString("created_at").isEmpty()) {
                jobJson.put("created_at", isoNow())
            }
            DownloadRepository.upsertQueueJob(root, jobJson)
            emitJobUpdate(jobJson)
            startServiceIfNeeded(appCtx)
            submitTask(appCtx, jobJson)
        }

        fun pauseJob(context: Context, jobId: String) {
            val appCtx = context.applicationContext
            val root = MediaStorageHelper.vaultRootPath(appCtx)
            val task = activeTasks[jobId]
            if (task != null) {
                task.paused.set(true)
                task.abortConnections()
            }
            val existing = DownloadRepository.findQueueJob(root, jobId)
            if (existing != null) {
                val st = existing.optString("status").lowercase()
                if (st == "queued" || st == "downloading" || st == "processing") {
                    existing.put("status", "paused")
                    existing.put("speed", JSONObject.NULL)
                    existing.put("eta", JSONObject.NULL)
                    DownloadRepository.upsertQueueJob(root, existing)
                    emitJobUpdate(existing)
                }
            }
            instance?.refreshNotificationOrStop()
        }

        fun resumeJob(
            context: Context,
            jobId: String,
            refreshedMap: Map<String, Any?>?
        ) {
            val appCtx = context.applicationContext
            val root = MediaStorageHelper.vaultRootPath(appCtx)
            if (activeTasks.containsKey(jobId)) return

            val jobJson = if (refreshedMap != null && refreshedMap.isNotEmpty()) {
                val fresh = mapToJsonObject(refreshedMap)
                fresh.put("job_id", jobId)
                val old = DownloadRepository.findQueueJob(root, jobId)
                if (old != null) {
                    if (!fresh.has("created_at") || fresh.optString("created_at").isEmpty()) {
                        fresh.put("created_at", old.optString("created_at", isoNow()))
                    }
                    if (fresh.optLong("downloaded_bytes", 0L) <= 0L) {
                        fresh.put("downloaded_bytes", old.optLong("downloaded_bytes", 0L))
                    }
                    if (fresh.optLong("total_bytes", 0L) <= 0L) {
                        fresh.put("total_bytes", old.optLong("total_bytes", 0L))
                    }
                    if (fresh.optDouble("percent", 0.0) <= 0.0) {
                        fresh.put("percent", old.optDouble("percent", 0.0))
                    }
                }
                fresh
            } else {
                DownloadRepository.findQueueJob(root, jobId) ?: return
            }

            jobJson.put("status", "queued")
            jobJson.put("error", JSONObject.NULL)
            jobJson.put("speed", JSONObject.NULL)
            jobJson.put("eta", JSONObject.NULL)
            DownloadRepository.upsertQueueJob(root, jobJson)
            emitJobUpdate(jobJson)
            startServiceIfNeeded(appCtx)
            submitTask(appCtx, jobJson)
        }

        fun cancelJob(context: Context, jobId: String) {
            val appCtx = context.applicationContext
            val root = MediaStorageHelper.vaultRootPath(appCtx)
            val task = activeTasks[jobId]
            if (task != null) {
                task.cancelled.set(true)
                task.abortConnections()
            }
            val mediaDir = File(root, "media/mv_$jobId")
            if (mediaDir.exists()) {
                try {
                    mediaDir.deleteRecursively()
                } catch (_: Exception) {
                }
            }
            val existing = DownloadRepository.findQueueJob(root, jobId)
            if (existing != null) {
                existing.put("status", "failed")
                existing.put("error", "Cancelled")
                existing.put("speed", JSONObject.NULL)
                existing.put("eta", JSONObject.NULL)
                DownloadRepository.upsertQueueJob(root, existing)
                emitJobUpdate(existing)
            }
            instance?.refreshNotificationOrStop()
        }

        fun removeJob(context: Context, jobId: String) {
            val appCtx = context.applicationContext
            val root = MediaStorageHelper.vaultRootPath(appCtx)
            val task = activeTasks[jobId]
            if (task != null) {
                task.cancelled.set(true)
                task.abortConnections()
            }
            DownloadRepository.removeQueueJob(root, jobId)
            DownloadEventBus.emit(mapOf("type" to "jobRemoved", "job_id" to jobId))
            instance?.refreshNotificationOrStop()
        }

        fun clearCompleted(context: Context) {
            val appCtx = context.applicationContext
            val root = MediaStorageHelper.vaultRootPath(appCtx)
            DownloadRepository.clearFinishedJobs(root)
            DownloadEventBus.emit(mapOf("type" to "historyCleared"))
        }

        fun getQueueSnapshot(context: Context): List<Map<String, Any?>> {
            val appCtx = context.applicationContext
            val root = MediaStorageHelper.vaultRootPath(appCtx)
            val jobs = DownloadRepository.loadQueueJobs(root)
            var mutated = false
            for (job in jobs) {
                val id = job.optString("job_id")
                val st = job.optString("status").lowercase()
                // Recover stale in-flight jobs after hard OS kill without losing .part files
                if ((st == "downloading" || st == "processing" || st == "queued") &&
                    !activeTasks.containsKey(id)
                ) {
                    job.put("status", "paused")
                    job.put("speed", JSONObject.NULL)
                    job.put("eta", JSONObject.NULL)
                    mutated = true
                }
            }
            if (mutated) {
                DownloadRepository.saveQueueJobs(root, jobs)
            }
            return jobs.map { jsonObjectToMap(it) }
        }

        private fun submitTask(appCtx: Context, jobJson: JSONObject) {
            val jobId = jobJson.optString("job_id")
            if (jobId.isEmpty()) return
            val task = ActiveTask(jobId)
            if (activeTasks.putIfAbsent(jobId, task) != null) return

            acquireLocks(appCtx)
            executor.execute {
                try {
                    runDownloadJob(appCtx, jobJson, task)
                } finally {
                    activeTasks.remove(jobId)
                    lastEmitMs.remove(jobId)
                    lastDiskSaveMs.remove(jobId)
                    lastNotifMs.remove(jobId)
                    if (activeTasks.isEmpty()) {
                        releaseLocks()
                    }
                    instance?.refreshNotificationOrStop()
                }
            }
        }

        @Synchronized
        private fun acquireLocks(context: Context) {
            try {
                if (wakeLock == null) {
                    val pm = context.getSystemService(Context.POWER_SERVICE) as PowerManager
                    wakeLock = pm.newWakeLock(
                        PowerManager.PARTIAL_WAKE_LOCK,
                        "MediaVault::DownloadWakeLock"
                    ).apply { setReferenceCounted(false) }
                }
                if (wakeLock?.isHeld == false) {
                    wakeLock?.acquire()
                }
            } catch (_: Exception) {
            }
            try {
                if (wifiLock == null) {
                    val wm = context.applicationContext.getSystemService(Context.WIFI_SERVICE) as WifiManager
                    val mode = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                        WifiManager.WIFI_MODE_FULL_LOW_LATENCY
                    } else {
                        @Suppress("DEPRECATION")
                        WifiManager.WIFI_MODE_FULL_HIGH_PERF
                    }
                    wifiLock = wm.createWifiLock(mode, "MediaVault::DownloadWifiLock").apply {
                        setReferenceCounted(false)
                    }
                }
                if (wifiLock?.isHeld == false) {
                    wifiLock?.acquire()
                }
            } catch (_: Exception) {
            }
        }

        @Synchronized
        private fun releaseLocks() {
            try {
                if (wakeLock?.isHeld == true) wakeLock?.release()
            } catch (_: Exception) {
            }
            try {
                if (wifiLock?.isHeld == true) wifiLock?.release()
            } catch (_: Exception) {
            }
        }

        private fun runDownloadJob(
            appCtx: Context,
            job: JSONObject,
            task: ActiveTask
        ) {
            val root = MediaStorageHelper.vaultRootPath(appCtx)
            val jobId = job.optString("job_id")
            val mediaId = "mv_$jobId"
            val outDir = File(root, "media/$mediaId")
            outDir.mkdirs()

            val spec = job.optJSONObject("download_spec") ?: JSONObject()
            val mode = spec.optString("mode", "video").lowercase()
            val videoUrl = spec.optCleanString("video_url")
            val audioUrl = spec.optCleanString("audio_url")
            val fileExt = spec.optString("file_ext", "mp4").ifBlank { "mp4" }
            val headers = jsonToStringMap(spec.optJSONObject("headers"))
            val imageUrls = jsonArrayToStrings(spec.optJSONArray("image_urls"))
            val caption = job.optString("caption", "MediaVault")
            val safeStem = buildSafeStem(caption, jobId)
            val autoExport = true
            val customTreeUri = spec.optCleanString("custom_tree_uri")
            val estimatedTotal = spec.optLong("estimated_size_bytes", 0L)
            val startedAtMs = System.currentTimeMillis()
            val priorBytes = job.optLong("downloaded_bytes", 0L)

            updateAndPersist(root, job) {
                put("status", "downloading")
                put("error", JSONObject.NULL)
            }
            instance?.refreshNotificationOrStop()

            try {
                checkState(task)
                val producedPaths = mutableListOf<String>()
                var mediaType = job.optString("media_type", "video")

                when (mode) {
                    "image" -> {
                        if (imageUrls.isEmpty()) {
                            throw IllegalStateException("No downloadable image URLs found.")
                        }
                        val totalCount = imageUrls.size
                        var doneBytes = 0L
                        for (i in 0 until totalCount) {
                            checkState(task)
                            val imgUrl = imageUrls[i]
                            val ext = guessImageExt(imgUrl, fileExt)
                            val suffix = if (totalCount > 1) "_${i + 1}" else ""
                            val finalFile = File(outDir, "$safeStem$suffix.$ext")
                            if (finalFile.exists() && finalFile.length() > 0L) {
                                doneBytes += finalFile.length()
                                producedPaths.add(finalFile.absolutePath)
                                val pct = ((i + 1).toDouble() / totalCount) * 100.0
                                emitProgress(
                                    root, job, task,
                                    percent = pct,
                                    downloaded = doneBytes,
                                    total = max(estimatedTotal, doneBytes),
                                    startedAtMs = startedAtMs,
                                    priorBytes = priorBytes,
                                    force = true
                                )
                                continue
                            }
                            val partFile = File(outDir, "$safeStem$suffix.$ext.part")
                            downloadFileWithResume(
                                urlStr = imgUrl,
                                partFile = partFile,
                                finalFile = finalFile,
                                headers = headers,
                                task = task,
                                isSecondary = false
                            ) { rec, tot ->
                                val ratio = if (tot > 0L) rec.toDouble() / tot else 0.0
                                val overallPct = ((i + ratio) / totalCount) * 100.0
                                emitProgress(
                                    root, job, task,
                                    percent = overallPct,
                                    downloaded = doneBytes + rec,
                                    total = if (estimatedTotal > 0L) estimatedTotal else 0L,
                                    startedAtMs = startedAtMs,
                                    priorBytes = priorBytes
                                )
                            }
                            if (finalFile.exists()) doneBytes += finalFile.length()
                            producedPaths.add(finalFile.absolutePath)
                        }
                        mediaType = if (producedPaths.size > 1) "carousel" else "image"
                    }

                    "audio" -> {
                        val url = audioUrl ?: videoUrl
                            ?: throw IllegalStateException("No downloadable audio URL found.")
                        val ext = fileExt.ifBlank { "m4a" }
                        val finalFile = File(outDir, "$safeStem.$ext")
                        val partFile = File(outDir, "_audio.part")
                        downloadMediaStream(
                            urlStr = url,
                            partFile = partFile,
                            finalFile = finalFile,
                            headers = headers,
                            task = task,
                            isSecondary = false
                        ) { rec, tot ->
                            val effectiveTot = max(tot, estimatedTotal)
                            val pct = if (effectiveTot > 0L) (rec.toDouble() / effectiveTot) * 100.0 else 50.0
                            emitProgress(
                                root, job, task,
                                percent = pct,
                                downloaded = rec,
                                total = effectiveTot,
                                startedAtMs = startedAtMs,
                                priorBytes = priorBytes
                            )
                        }
                        producedPaths.add(finalFile.absolutePath)
                        mediaType = "audio"
                    }

                    "audio_extract" -> {
                        val url = videoUrl ?: audioUrl
                            ?: throw IllegalStateException("No downloadable source video URL found.")
                        val tmpVideo = File(outDir, "_extract_src.mp4")
                        val partFile = File(outDir, "_extract_src.mp4.part")
                        val finalM4a = File(outDir, "$safeStem.m4a")
                        downloadMediaStream(
                            urlStr = url,
                            partFile = partFile,
                            finalFile = tmpVideo,
                            headers = headers,
                            task = task,
                            isSecondary = false
                        ) { rec, tot ->
                            val effectiveTot = max(tot, estimatedTotal)
                            val pct = if (effectiveTot > 0L) (rec.toDouble() / effectiveTot) * 90.0 else 45.0
                            emitProgress(
                                root, job, task,
                                percent = pct,
                                downloaded = rec,
                                total = effectiveTot,
                                startedAtMs = startedAtMs,
                                priorBytes = priorBytes
                            )
                        }
                        checkState(task)
                        updateAndPersist(root, job) {
                            put("status", "processing")
                            put("percent", 94.0)
                            put("speed", JSONObject.NULL)
                            put("eta", JSONObject.NULL)
                        }
                        instance?.refreshNotificationOrStop()
                        MediaStorageHelper.extractAudioToM4a(
                            tmpVideo.absolutePath,
                            finalM4a.absolutePath
                        )
                        tmpVideo.delete()
                        producedPaths.add(finalM4a.absolutePath)
                        mediaType = "audio"
                    }

                    "dual_mux" -> {
                        val vUrl = videoUrl
                            ?: throw IllegalStateException("Missing video stream URL.")
                        val aUrl = audioUrl
                            ?: throw IllegalStateException("Missing audio stream URL.")
                        val tmpVideo = File(outDir, "_video.tmp.mp4")
                        val partVideo = File(outDir, "_video.tmp.mp4.part")
                        val tmpAudio = File(outDir, "_audio.tmp.m4a")
                        val partAudio = File(outDir, "_audio.tmp.m4a.part")
                        val finalMp4 = File(outDir, "$safeStem.mp4")

                        var vRec = if (tmpVideo.exists()) tmpVideo.length() else partVideo.length()
                        var vTot = 0L
                        var aRec = if (tmpAudio.exists()) tmpAudio.length() else partAudio.length()
                        var aTot = 0L
                        val progressLock = Any()

                        fun reportCombined() {
                            synchronized(progressLock) {
                                val rec = vRec + aRec
                                val tot = max(vTot + aTot, estimatedTotal)
                                val pct = if (tot > 0L) (rec.toDouble() / tot) * 94.0 else 40.0
                                emitProgress(
                                    root, job, task,
                                    percent = pct,
                                    downloaded = rec,
                                    total = tot,
                                    startedAtMs = startedAtMs,
                                    priorBytes = priorBytes
                                )
                            }
                        }

                        var videoErr: Throwable? = null
                        var audioErr: Throwable? = null
                        val audioThread = Thread {
                            try {
                                if (!tmpAudio.exists() || tmpAudio.length() <= 0L) {
                                    downloadMediaStream(
                                        urlStr = aUrl,
                                        partFile = partAudio,
                                        finalFile = tmpAudio,
                                        headers = headers,
                                        task = task,
                                        isSecondary = true
                                    ) { rec, tot ->
                                        synchronized(progressLock) {
                                            aRec = rec
                                            if (tot > 0L) aTot = tot
                                        }
                                        reportCombined()
                                    }
                                } else {
                                    synchronized(progressLock) {
                                        aRec = tmpAudio.length()
                                        aTot = tmpAudio.length()
                                    }
                                }
                            } catch (t: Throwable) {
                                audioErr = t
                                if (t is PausedException || t is CancelledException) {
                                    task.abortConnections()
                                }
                            }
                        }
                        audioThread.start()

                        try {
                            if (!tmpVideo.exists() || tmpVideo.length() <= 0L) {
                                downloadMediaStream(
                                    urlStr = vUrl,
                                    partFile = partVideo,
                                    finalFile = tmpVideo,
                                    headers = headers,
                                    task = task,
                                    isSecondary = false
                                ) { rec, tot ->
                                    synchronized(progressLock) {
                                        vRec = rec
                                        if (tot > 0L) vTot = tot
                                    }
                                    reportCombined()
                                }
                            } else {
                                synchronized(progressLock) {
                                    vRec = tmpVideo.length()
                                    vTot = tmpVideo.length()
                                }
                            }
                        } catch (t: Throwable) {
                            videoErr = t
                            if (t is PausedException || t is CancelledException) {
                                task.abortConnections()
                            }
                        } finally {
                            audioThread.join()
                        }

                        if (task.cancelled.get()) throw CancelledException()
                        if (task.paused.get()) throw PausedException()
                        if (videoErr != null) throw videoErr!!
                        if (audioErr != null) throw audioErr!!

                        updateAndPersist(root, job) {
                            put("status", "processing")
                            put("percent", 96.5)
                            put("speed", JSONObject.NULL)
                            put("eta", JSONObject.NULL)
                        }
                        instance?.refreshNotificationOrStop()

                        MediaStorageHelper.muxMp4(
                            tmpVideo.absolutePath,
                            tmpAudio.absolutePath,
                            finalMp4.absolutePath
                        )
                        tmpVideo.delete()
                        tmpAudio.delete()
                        producedPaths.add(finalMp4.absolutePath)
                        mediaType = "video"
                    }

                    else -> {
                        val url = videoUrl
                            ?: throw IllegalStateException("No downloadable video URL found.")
                        val ext = fileExt.ifBlank { "mp4" }
                        val finalFile = File(outDir, "$safeStem.$ext")
                        val partFile = File(outDir, "_video.part")
                        downloadMediaStream(
                            urlStr = url,
                            partFile = partFile,
                            finalFile = finalFile,
                            headers = headers,
                            task = task,
                            isSecondary = false
                        ) { rec, tot ->
                            val effectiveTot = max(tot, estimatedTotal)
                            val pct = if (effectiveTot > 0L) (rec.toDouble() / effectiveTot) * 100.0 else 50.0
                            emitProgress(
                                root, job, task,
                                percent = pct,
                                downloaded = rec,
                                total = effectiveTot,
                                startedAtMs = startedAtMs,
                                priorBytes = priorBytes
                            )
                        }
                        producedPaths.add(finalFile.absolutePath)
                        mediaType = "video"
                    }
                }

                checkState(task)
                updateAndPersist(root, job) {
                    put("status", "processing")
                    put("percent", 99.0)
                    put("speed", JSONObject.NULL)
                    put("eta", JSONObject.NULL)
                }

                var totalSize = 0L
                for (p in producedPaths) {
                    val f = File(p)
                    if (f.exists()) totalSize += f.length()
                }
                if (totalSize <= 0L) {
                    throw IllegalStateException("Downloaded file was empty. Please try again.")
                }

                // Cache thumbnail locally
                val thumbPath = cacheThumbnail(
                    root = root,
                    mediaId = mediaId,
                    thumbnailUrl = job.optCleanString("thumbnail_url")?.takeIf { it.startsWith("http") },
                    localFiles = producedPaths,
                    mediaType = mediaType,
                    headers = headers
                )

                // Optional auto-export to Downloads/MediaVault or SAF folder
                val exported = mutableListOf<String>()
                if (autoExport) {
                    for (p in producedPaths) {
                        val f = File(p)
                        if (!f.exists()) continue
                        try {
                            val loc = MediaStorageHelper.saveFileToDestination(
                                context = appCtx,
                                source = f,
                                fileName = f.name,
                                mimeType = MediaStorageHelper.mimeTypeFromPath(f.name),
                                mediaType = mediaType,
                                customTreeUri = customTreeUri
                            )
                            exported.add(loc)
                        } catch (_: Exception) {
                            // Keep safely inside Vault even if export fails.
                        }
                    }
                }

                val platformNorm = normalizePlatform(
                    job.optString("platform"),
                    job.optString("source_domain")
                )
                val itemJson = JSONObject().apply {
                    put("id", mediaId)
                    put("platform", platformNorm)
                    put("source_domain", job.optString("source_domain"))
                    put("site_name", job.optString("site_name"))
                    put("original_url", job.optString("url"))
                    put("creator", job.optString("creator", "@unknown"))
                    put("caption", caption)
                    put("media_type", mediaType)
                    put("file_paths", JSONArray(producedPaths))
                    if (thumbPath != null) put("thumbnail_path", thumbPath) else put("thumbnail_path", JSONObject.NULL)
                    put("file_size", totalSize)
                    val res = job.optCleanString("resolution")
                    if (res != null) put("resolution", res) else put("resolution", JSONObject.NULL)
                    val dur = spec.optInt("duration", -1)
                    if (dur > 0) put("duration", dur) else put("duration", JSONObject.NULL)
                    put("tags", job.optJSONArray("tags") ?: JSONArray())
                    put("notes", job.optString("notes", ""))
                    put("exported_paths", JSONArray(exported))
                    put("created_at", isoNow())
                }
                DownloadRepository.appendLibraryItem(root, itemJson)

                updateAndPersist(root, job) {
                    put("status", "completed")
                    put("percent", 100.0)
                    put("downloaded_bytes", totalSize)
                    put("total_bytes", totalSize)
                    put("media_id", mediaId)
                    put("media_type", mediaType)
                    put("exported_paths", JSONArray(exported))
                    put("speed", JSONObject.NULL)
                    put("eta", JSONObject.NULL)
                    put("error", JSONObject.NULL)
                }

                DownloadEventBus.emit(mapOf("type" to "libraryUpdated", "media_id" to mediaId))
                instance?.postCompletedNotification(caption)
            } catch (_: PausedException) {
                updateAndPersist(root, job) {
                    put("status", "paused")
                    put("speed", JSONObject.NULL)
                    put("eta", JSONObject.NULL)
                }
            } catch (_: CancelledException) {
                if (outDir.exists()) {
                    try {
                        outDir.deleteRecursively()
                    } catch (_: Exception) {
                    }
                }
                updateAndPersist(root, job) {
                    put("status", "failed")
                    put("error", "Cancelled")
                    put("speed", JSONObject.NULL)
                    put("eta", JSONObject.NULL)
                }
            } catch (e: Throwable) {
                if (task.cancelled.get()) {
                    if (outDir.exists()) {
                        try {
                            outDir.deleteRecursively()
                        } catch (_: Exception) {
                        }
                    }
                    updateAndPersist(root, job) {
                        put("status", "failed")
                        put("error", "Cancelled")
                        put("speed", JSONObject.NULL)
                        put("eta", JSONObject.NULL)
                    }
                } else if (task.paused.get()) {
                    updateAndPersist(root, job) {
                        put("status", "paused")
                        put("speed", JSONObject.NULL)
                        put("eta", JSONObject.NULL)
                    }
                } else {
                    // Preserve .part files on transient failure so Resume picks up where it left off!
                    updateAndPersist(root, job) {
                        put("status", "failed")
                        put("error", humanizeError(e))
                        put("speed", JSONObject.NULL)
                        put("eta", JSONObject.NULL)
                    }
                }
            }
        }

        private fun checkState(task: ActiveTask) {
            if (task.cancelled.get()) throw CancelledException()
            if (task.paused.get()) throw PausedException()
        }

        private fun ensureFreeSpace(targetFile: File, requiredBytes: Long) {
            if (requiredBytes <= 0L) return
            try {
                val dir = targetFile.parentFile ?: targetFile
                if (!dir.exists()) dir.mkdirs()
                val stat = StatFs(dir.absolutePath)
                val avail = stat.availableBytes
                val safetyHeadroom = 50L * 1024L * 1024L // 50 MB buffer
                if (avail < requiredBytes + safetyHeadroom) {
                    throw InsufficientStorageException(
                        "Not enough storage space (needs ${formatBytes(requiredBytes)}, ${formatBytes(avail)} free)."
                    )
                }
            } catch (e: InsufficientStorageException) {
                throw e
            } catch (_: Exception) {
                // Ignore StatFs errors on unusual filesystems and proceed with streaming download.
            }
        }

        private fun downloadMediaStream(
            urlStr: String,
            partFile: File,
            finalFile: File,
            headers: Map<String, String>,
            task: ActiveTask,
            isSecondary: Boolean,
            onProgress: (received: Long, total: Long) -> Unit
        ) {
            val lower = urlStr.lowercase()
            if (lower.contains(".m3u8")) {
                downloadHlsPlaylist(urlStr, partFile, finalFile, headers, task, isSecondary, onProgress)
                return
            }
            if (lower.contains("googlevideo.com/")) {
                val totalLen = resolveGoogleVideoLength(urlStr, headers, task, isSecondary)
                if (totalLen != null && totalLen > 0L) {
                    downloadChunkedGoogleVideo(urlStr, partFile, finalFile, totalLen, headers, task, isSecondary, onProgress)
                    return
                }
            }
            downloadFileWithResume(urlStr, partFile, finalFile, headers, task, isSecondary, onProgress)
        }

        private fun openConnection(
            urlStr: String,
            headers: Map<String, String>,
            rangeHeader: String? = null
        ): HttpURLConnection {
            var currentUrl = urlStr
            repeat(8) {
                val conn = URL(currentUrl).openConnection() as HttpURLConnection
                conn.instanceFollowRedirects = false
                conn.connectTimeout = 30_000
                conn.readTimeout = 60_000
                conn.requestMethod = "GET"
                conn.setRequestProperty("Accept-Encoding", "identity")
                for ((k, v) in headers) {
                    conn.setRequestProperty(k, v)
                }
                if (rangeHeader != null) {
                    conn.setRequestProperty("Range", rangeHeader)
                }
                val code = conn.responseCode
                if (code in listOf(301, 302, 303, 307, 308)) {
                    val loc = conn.getHeaderField("Location")
                    conn.disconnect()
                    if (loc.isNullOrBlank()) throw IOException("Redirect without Location header.")
                    currentUrl = URL(URL(currentUrl), loc).toString()
                } else {
                    return conn
                }
            }
            throw IOException("Too many redirects.")
        }

        private fun setTaskConn(task: ActiveTask, conn: HttpURLConnection?, isSecondary: Boolean) {
            if (isSecondary) {
                task.activeConnSecondary = conn
            } else {
                task.activeConn = conn
            }
        }

        private fun downloadFileWithResume(
            urlStr: String,
            partFile: File,
            finalFile: File,
            headers: Map<String, String>,
            task: ActiveTask,
            isSecondary: Boolean,
            onProgress: (received: Long, total: Long) -> Unit
        ) {
            val maxAttempts = 6
            var attempt = 0
            while (attempt < maxAttempts) {
                checkState(task)
                attempt++
                val existing = if (partFile.exists()) partFile.length() else 0L
                var conn: HttpURLConnection? = null
                try {
                    conn = openConnection(
                        urlStr,
                        headers,
                        rangeHeader = if (existing > 0L) "bytes=$existing-" else null
                    )
                    setTaskConn(task, conn, isSecondary)
                    val code = conn.responseCode

                    // Detect HLS playlist returned without .m3u8 extension
                    val ctype = (conn.contentType ?: "").lowercase()
                    if (existing == 0L && (ctype.contains("mpegurl") || ctype.contains("m3u8"))) {
                        conn.disconnect()
                        setTaskConn(task, null, isSecondary)
                        downloadHlsPlaylist(urlStr, partFile, finalFile, headers, task, isSecondary, onProgress)
                        return
                    }

                    if (code == 416 && existing > 0L) {
                        // Already downloaded completely
                        conn.disconnect()
                        setTaskConn(task, null, isSecondary)
                        finalizePart(partFile, finalFile)
                        onProgress(existing, existing)
                        return
                    }

                    if (code == 403 || code == 404 || code == 401 || code == 410) {
                        throw HttpFatalException(code, "Download server returned HTTP $code.")
                    }
                    if (code !in 200..299) {
                        throw IOException("Download server returned HTTP $code.")
                    }

                    val append = (code == 206 && existing > 0L)
                    var offset = if (append) existing else 0L
                    val contentLen = conn.contentLengthLong
                    val totalLen = parseTotalLength(conn.getHeaderField("Content-Range"), contentLen, offset)
                    if (totalLen > offset) {
                        ensureFreeSpace(partFile, totalLen - offset)
                    }

                    RandomAccessFile(partFile, "rw").use { raf ->
                        if (!append) {
                            raf.setLength(0L)
                            raf.seek(0L)
                        } else {
                            raf.seek(offset)
                        }
                        val buf = ByteArray(64 * 1024)
                        conn.inputStream.use { input ->
                            while (true) {
                                checkState(task)
                                val read = input.read(buf)
                                if (read == -1) break
                                raf.write(buf, 0, read)
                                offset += read
                                onProgress(offset, max(totalLen, 0L))
                            }
                        }
                    }

                    if (offset <= 0L) {
                        throw IOException("Server closed connection before sending data.")
                    }
                    if (totalLen > 0L && offset < totalLen) {
                        throw IOException("Connection closed early ($offset / $totalLen bytes).")
                    }
                    finalizePart(partFile, finalFile)
                    onProgress(offset, max(totalLen, offset))
                    return
                } catch (e: PausedException) {
                    throw e
                } catch (e: CancelledException) {
                    throw e
                } catch (e: HttpFatalException) {
                    throw e
                } catch (e: InsufficientStorageException) {
                    throw e
                } catch (e: Throwable) {
                    checkState(task)
                    if (attempt >= maxAttempts) throw e
                    sleepBackoff(attempt, task)
                } finally {
                    try {
                        conn?.disconnect()
                    } catch (_: Exception) {
                    }
                    setTaskConn(task, null, isSecondary)
                }
            }
        }

        private fun resolveGoogleVideoLength(
            urlStr: String,
            headers: Map<String, String>,
            task: ActiveTask,
            isSecondary: Boolean
        ): Long? {
            val clenMatch = Regex("[?&]clen=(\\d+)").find(urlStr)
            clenMatch?.groupValues?.getOrNull(1)?.toLongOrNull()?.let {
                if (it > 0L) return it
            }
            var conn: HttpURLConnection? = null
            return try {
                conn = openConnection("$urlStr&range=0-0", headers)
                setTaskConn(task, conn, isSecondary)
                val cr = conn.getHeaderField("Content-Range")
                if (cr != null) {
                    Regex("/(\\d+)$").find(cr.trim())?.groupValues?.getOrNull(1)?.toLongOrNull()
                } else {
                    val cl = conn.contentLengthLong
                    if (cl > 1L) cl else null
                }
            } catch (_: Exception) {
                null
            } finally {
                try {
                    conn?.disconnect()
                } catch (_: Exception) {
                }
                setTaskConn(task, null, isSecondary)
            }
        }

        private fun downloadChunkedGoogleVideo(
            urlStr: String,
            partFile: File,
            finalFile: File,
            totalLen: Long,
            headers: Map<String, String>,
            task: ActiveTask,
            isSecondary: Boolean,
            onProgress: (received: Long, total: Long) -> Unit
        ) {
            val chunkSize = 4L * 1024L * 1024L // 4 MB chunks
            val maxChunkAttempts = 6
            var offset = if (partFile.exists()) min(partFile.length(), totalLen) else 0L

            if (offset >= totalLen && totalLen > 0L) {
                finalizePart(partFile, finalFile)
                onProgress(totalLen, totalLen)
                return
            }
            if (totalLen > offset) {
                ensureFreeSpace(partFile, totalLen - offset)
            }

            RandomAccessFile(partFile, "rw").use { raf ->
                while (offset < totalLen) {
                    checkState(task)
                    val end = min(offset + chunkSize - 1L, totalLen - 1L)
                    val chunkUrl = "$urlStr&range=$offset-$end"
                    var chunkDone = false

                    for (attempt in 1..maxChunkAttempts) {
                        checkState(task)
                        val chunkStart = offset
                        var written = 0L
                        var conn: HttpURLConnection? = null
                        try {
                            raf.seek(chunkStart)
                            conn = openConnection(chunkUrl, headers)
                            setTaskConn(task, conn, isSecondary)
                            val code = conn.responseCode
                            if (code == 403 || code == 404 || code == 401 || code == 410) {
                                throw HttpFatalException(code, "Download server returned HTTP $code.")
                            }
                            if (code !in 200..299) {
                                throw IOException("Download server returned HTTP $code.")
                            }
                            val buf = ByteArray(64 * 1024)
                            conn.inputStream.use { input ->
                                while (true) {
                                    checkState(task)
                                    val read = input.read(buf)
                                    if (read == -1) break
                                    raf.write(buf, 0, read)
                                    written += read
                                    onProgress(chunkStart + written, totalLen)
                                }
                            }
                            if (written <= 0L) {
                                throw IOException("Empty chunk stream from server.")
                            }
                            offset = chunkStart + written
                            chunkDone = true
                            break
                        } catch (e: PausedException) {
                            throw e
                        } catch (e: CancelledException) {
                            throw e
                        } catch (e: HttpFatalException) {
                            throw e
                        } catch (e: Throwable) {
                            checkState(task)
                            try {
                                raf.setLength(chunkStart)
                            } catch (_: Exception) {
                            }
                            if (attempt >= maxChunkAttempts) throw e
                            sleepBackoff(attempt, task)
                        } finally {
                            try {
                                conn?.disconnect()
                            } catch (_: Exception) {
                            }
                            setTaskConn(task, null, isSecondary)
                        }
                    }

                    if (!chunkDone) {
                        throw IOException("Failed to download video chunk after retries.")
                    }
                }
            }
            finalizePart(partFile, finalFile)
            onProgress(totalLen, totalLen)
        }

        private fun downloadHlsPlaylist(
            playlistUrl: String,
            partFile: File,
            finalFile: File,
            headers: Map<String, String>,
            task: ActiveTask,
            isSecondary: Boolean,
            onProgress: (received: Long, total: Long) -> Unit
        ) {
            val playlistText = fetchText(playlistUrl, headers, task, isSecondary)
            val base = URL(playlistUrl)

            // If master playlist, pick highest bandwidth variant
            val mediaPlaylistUrl = if (playlistText.contains("#EXT-X-STREAM-INF")) {
                val lines = playlistText.lines()
                var bestBw = -1L
                var bestUri: String? = null
                var i = 0
                while (i < lines.size) {
                    val line = lines[i].trim()
                    if (line.startsWith("#EXT-X-STREAM-INF")) {
                        val bw = Regex("BANDWIDTH=(\\d+)").find(line)?.groupValues?.getOrNull(1)?.toLongOrNull() ?: 0L
                        var j = i + 1
                        while (j < lines.size && lines[j].trim().isEmpty()) j++
                        if (j < lines.size && !lines[j].trim().startsWith("#")) {
                            if (bw >= bestBw) {
                                bestBw = bw
                                bestUri = URL(base, lines[j].trim()).toString()
                            }
                        }
                    }
                    i++
                }
                bestUri ?: throw IOException("No stream variants found in HLS playlist.")
            } else {
                playlistUrl
            }

            val mediaText = if (mediaPlaylistUrl == playlistUrl) {
                playlistText
            } else {
                fetchText(mediaPlaylistUrl, headers, task, isSecondary)
            }
            val mediaBase = URL(mediaPlaylistUrl)
            val segments = mutableListOf<String>()
            // Check optional EXT-X-MAP init segment (for fMP4 HLS)
            Regex("#EXT-X-MAP:URI=\"([^\"]+)\"").find(mediaText)?.groupValues?.getOrNull(1)?.let {
                segments.add(URL(mediaBase, it).toString())
            }
            for (raw in mediaText.lines()) {
                val line = raw.trim()
                if (line.isNotEmpty() && !line.startsWith("#")) {
                    segments.add(URL(mediaBase, line).toString())
                }
            }
            if (segments.isEmpty()) {
                throw IOException("HLS playlist contained no video segments.")
            }

            val stateFile = File("${partFile.absolutePath}.idx")
            var startIdx = if (stateFile.exists()) {
                stateFile.readText().trim().toIntOrNull() ?: 0
            } else {
                0
            }
            if (startIdx >= segments.size) {
                finalizePart(partFile, finalFile)
                stateFile.delete()
                onProgress(finalFile.length(), finalFile.length())
                return
            }

            RandomAccessFile(partFile, "rw").use { raf ->
                if (startIdx == 0) raf.setLength(0L)
                var totalWritten = raf.length()
                raf.seek(totalWritten)

                for (idx in startIdx until segments.size) {
                    checkState(task)
                    val segUrl = segments[idx]
                    val segStartPos = totalWritten
                    var done = false
                    for (attempt in 1..5) {
                        checkState(task)
                        var conn: HttpURLConnection? = null
                        try {
                            raf.seek(segStartPos)
                            conn = openConnection(segUrl, headers)
                            setTaskConn(task, conn, isSecondary)
                            val code = conn.responseCode
                            if (code !in 200..299) throw IOException("Segment HTTP $code")
                            val buf = ByteArray(64 * 1024)
                            var segBytes = 0L
                            conn.inputStream.use { input ->
                                while (true) {
                                    checkState(task)
                                    val r = input.read(buf)
                                    if (r == -1) break
                                    raf.write(buf, 0, r)
                                    segBytes += r
                                }
                            }
                            totalWritten = segStartPos + segBytes
                            stateFile.writeText((idx + 1).toString())
                            val estTotal = if (idx + 1 > 0) (totalWritten * segments.size) / (idx + 1) else 0L
                            onProgress(totalWritten, estTotal)
                            done = true
                            break
                        } catch (e: PausedException) {
                            throw e
                        } catch (e: CancelledException) {
                            throw e
                        } catch (e: Throwable) {
                            checkState(task)
                            raf.setLength(segStartPos)
                            if (attempt >= 5) throw e
                            sleepBackoff(attempt, task)
                        } finally {
                            try {
                                conn?.disconnect()
                            } catch (_: Exception) {
                            }
                            setTaskConn(task, null, isSecondary)
                        }
                    }
                    if (!done) throw IOException("Failed to download HLS segment $idx.")
                }
            }
            stateFile.delete()
            finalizePart(partFile, finalFile)
            onProgress(finalFile.length(), finalFile.length())
        }

        private fun fetchText(
            urlStr: String,
            headers: Map<String, String>,
            task: ActiveTask,
            isSecondary: Boolean
        ): String {
            var conn: HttpURLConnection? = null
            return try {
                conn = openConnection(urlStr, headers)
                setTaskConn(task, conn, isSecondary)
                val code = conn.responseCode
                if (code !in 200..299) throw IOException("HTTP $code while loading playlist.")
                conn.inputStream.bufferedReader(Charsets.UTF_8).use { it.readText() }
            } finally {
                try {
                    conn?.disconnect()
                } catch (_: Exception) {
                }
                setTaskConn(task, null, isSecondary)
            }
        }

        private fun finalizePart(partFile: File, finalFile: File) {
            if (finalFile.exists()) finalFile.delete()
            if (!partFile.renameTo(finalFile)) {
                partFile.copyTo(finalFile, overwrite = true)
                partFile.delete()
            }
        }

        private fun parseTotalLength(contentRange: String?, contentLength: Long, offset: Long): Long {
            if (!contentRange.isNullOrBlank()) {
                val m = Regex("/(\\d+)$").find(contentRange.trim())
                val parsed = m?.groupValues?.getOrNull(1)?.toLongOrNull()
                if (parsed != null && parsed > 0L) return parsed
            }
            return if (contentLength > 0L) offset + contentLength else 0L
        }

        private fun sleepBackoff(attempt: Int, task: ActiveTask) {
            val ms = min(8000L, 600L * (1L shl min(attempt - 1, 4)))
            var waited = 0L
            while (waited < ms) {
                checkState(task)
                val step = min(150L, ms - waited)
                Thread.sleep(step)
                waited += step
            }
        }

        private fun cacheThumbnail(
            root: String,
            mediaId: String,
            thumbnailUrl: String?,
            localFiles: List<String>,
            mediaType: String,
            headers: Map<String, String>
        ): String? {
            if ((mediaType == "image" || mediaType == "carousel") && localFiles.isNotEmpty()) {
                val first = File(localFiles.first())
                if (first.exists()) return first.absolutePath
            }
            if (thumbnailUrl != null && thumbnailUrl.startsWith("http")) {
                val dest = File(root, "thumbnails/$mediaId.jpg")
                dest.parentFile?.mkdirs()
                var conn: HttpURLConnection? = null
                try {
                    conn = openConnection(
                        thumbnailUrl,
                        headers + mapOf("Referrer-Policy" to "no-referrer")
                    )
                    if (conn.responseCode in 200..299) {
                        conn.inputStream.use { input ->
                            FileOutputStream(dest).use { out -> input.copyTo(out) }
                        }
                        if (dest.exists() && dest.length() > 0L) return dest.absolutePath
                    }
                } catch (_: Exception) {
                } finally {
                    try {
                        conn?.disconnect()
                    } catch (_: Exception) {
                    }
                }
            }
            return null
        }

        private fun emitProgress(
            root: String,
            job: JSONObject,
            task: ActiveTask,
            percent: Double,
            downloaded: Long,
            total: Long,
            startedAtMs: Long,
            priorBytes: Long,
            force: Boolean = false
        ) {
            if (task.paused.get() || task.cancelled.get()) return
            val jobId = job.optString("job_id")
            val now = System.currentTimeMillis()
            val prev = lastEmitMs[jobId] ?: 0L
            if (!force && percent < 99.0 && now - prev < 250L) return
            lastEmitMs[jobId] = now

            val elapsedSec = max(0.25, (now - startedAtMs) / 1000.0)
            val sessionBytes = max(0L, downloaded - priorBytes)
            val speedBps = sessionBytes / elapsedSec
            val speedStr = if (speedBps > 512.0) "${formatBytes(speedBps.toLong())}/s" else null
            val etaStr = if (total > downloaded && speedBps > 1024.0) {
                val remSec = ((total - downloaded) / speedBps).toLong()
                if (remSec in 1L..(7L * 86400L)) {
                    if (remSec >= 86400L) {
                        val d = remSec / 86400L
                        val h = (remSec % 86400L) / 3600L
                        "${d}d ${h}h"
                    } else {
                        val h = remSec / 3600
                        val m = (remSec % 3600) / 60
                        val s = remSec % 60
                        if (h > 0) "$h:${m.toString().padStart(2, '0')}:${s.toString().padStart(2, '0')}"
                        else "$m:${s.toString().padStart(2, '0')}"
                    }
                } else null
            } else null

            val clampedPct = percent.coerceIn(0.0, 99.5)
            synchronized(job) {
                job.put("status", "downloading")
                job.put("percent", clampedPct)
                job.put("downloaded_bytes", downloaded)
                if (total > 0L) job.put("total_bytes", total)
                if (speedStr != null) job.put("speed", speedStr) else job.put("speed", JSONObject.NULL)
                if (etaStr != null) job.put("eta", etaStr) else job.put("eta", JSONObject.NULL)
            }
            val prevDisk = lastDiskSaveMs[jobId] ?: 0L
            if (force || now - prevDisk >= 2000L) {
                lastDiskSaveMs[jobId] = now
                DownloadRepository.upsertQueueJob(root, job)
            }
            emitJobUpdate(job)

            val prevNotif = lastNotifMs[jobId] ?: 0L
            if (force || now - prevNotif >= 650L) {
                lastNotifMs[jobId] = now
                instance?.refreshNotificationOrStop()
            }
        }

        private fun updateAndPersist(
            root: String,
            job: JSONObject,
            block: JSONObject.() -> Unit
        ) {
            synchronized(job) {
                job.block()
            }
            DownloadRepository.upsertQueueJob(root, job)
            emitJobUpdate(job)
        }

        private fun emitJobUpdate(job: JSONObject) {
            val map = synchronized(job) { jsonObjectToMap(job) }
            DownloadEventBus.emit(mapOf("type" to "jobUpdate", "job" to map))
        }

        private fun normalizePlatform(raw: String, sourceDomain: String): String {
            val p = raw.trim().lowercase()
            val d = sourceDomain.trim().lowercase()
            return when {
                p == "instagram" || p.contains("instagram") || p == "instagr.am" || d.contains("instagram") || d.contains("instagr.am") -> "instagram"
                p == "pinterest" || p.contains("pinterest") || p == "pin.it" || d.contains("pinterest") || d.contains("pin.it") -> "pinterest"
                p == "youtube_shorts" -> "youtube_shorts"
                p == "youtube" || p.contains("youtube") || p == "youtu.be" || d.contains("youtube") || d.contains("youtu.be") -> "youtube"
                p == "tiktok" || p.contains("tiktok") || d.contains("tiktok") -> "tiktok"
                p == "facebook" || p.contains("facebook") || p == "fb.watch" || p == "fb.com" || d.contains("facebook") || d.contains("fb.watch") -> "facebook"
                p == "twitter" || p == "x" || p == "x.com" || p.contains("twitter") || d.contains("x.com") || d.contains("twitter") -> "twitter"
                p == "reddit" || p.contains("reddit") || d.contains("reddit") -> "reddit"
                p == "vimeo" || p.contains("vimeo") || d.contains("vimeo") -> "vimeo"
                p.isNotEmpty() -> p
                else -> "other"
            }
        }

        private fun buildSafeStem(caption: String, jobId: String): String {
            val rawStem = caption
                .replace(Regex("[^a-zA-Z0-9._-]+"), "_")
                .replace(Regex("^[._-]+|[._-]+$"), "")
            val baseStem = if (rawStem.isEmpty() || rawStem.startsWith("http")) {
                "mediavault"
            } else {
                rawStem.take(42)
            }
            val shortId = if (jobId.length > 8) jobId.takeLast(8) else jobId
            return "${baseStem}_$shortId"
        }

        private fun guessImageExt(url: String, fallback: String): String {
            val lower = url.lowercase()
            return when {
                lower.contains(".png") -> "png"
                lower.contains(".webp") -> "webp"
                lower.contains(".gif") -> "gif"
                lower.contains(".jpeg") || lower.contains(".jpg") -> "jpg"
                fallback.isNotBlank() -> fallback
                else -> "jpg"
            }
        }

        private fun formatBytes(bytes: Long): String {
            if (bytes <= 0L) return "0 B"
            val units = arrayOf("B", "KB", "MB", "GB", "TB")
            var v = bytes.toDouble()
            var idx = 0
            while (v >= 1024.0 && idx < units.size - 1) {
                v /= 1024.0
                idx++
            }
            return if (idx == 0) "${v.toInt()} B"
            else if (v >= 100.0) String.format(Locale.US, "%.0f %s", v, units[idx])
            else String.format(Locale.US, "%.1f %s", v, units[idx])
        }

        private fun humanizeError(e: Throwable): String {
            if (e is HttpFatalException) {
                return when (e.code) {
                    403 -> "Access denied (HTTP 403). Tap Resume to refresh link or pick another quality."
                    404 -> "Media not found (HTTP 404). Post may be deleted."
                    410 -> "Stream link expired (HTTP 410). Tap Resume to refresh."
                    else -> e.message ?: "Download server returned HTTP ${e.code}."
                }
            }
            val msg = e.message?.trim().orEmpty()
            return if (msg.isNotEmpty()) msg.take(220) else "Download failed. Tap Resume or Retry."
        }

        private fun isoNow(): String {
            val sdf = SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss.SSS'Z'", Locale.US)
            sdf.timeZone = TimeZone.getTimeZone("UTC")
            return sdf.format(Date())
        }

        private fun mapToJsonObject(map: Map<String, Any?>): JSONObject {
            val obj = JSONObject()
            for ((k, v) in map) {
                obj.put(k, toJsonValue(v))
            }
            return obj
        }

        private fun toJsonValue(v: Any?): Any {
            return when (v) {
                null -> JSONObject.NULL
                is Map<*, *> -> {
                    val obj = JSONObject()
                    for ((mk, mv) in v) {
                        if (mk != null) obj.put(mk.toString(), toJsonValue(mv))
                    }
                    obj
                }
                is List<*> -> {
                    val arr = JSONArray()
                    for (item in v) arr.put(toJsonValue(item))
                    arr
                }
                else -> v
            }
        }

        private fun jsonObjectToMap(obj: JSONObject): Map<String, Any?> {
            val map = linkedMapOf<String, Any?>()
            val keys = obj.keys()
            while (keys.hasNext()) {
                val k = keys.next()
                map[k] = fromJsonValue(obj.opt(k))
            }
            return map
        }

        private fun fromJsonValue(v: Any?): Any? {
            return when (v) {
                null, JSONObject.NULL -> null
                is JSONObject -> jsonObjectToMap(v)
                is JSONArray -> {
                    val list = mutableListOf<Any?>()
                    for (i in 0 until v.length()) list.add(fromJsonValue(v.opt(i)))
                    list
                }
                else -> v
            }
        }

        private fun JSONObject.optCleanString(key: String): String? {
            if (isNull(key)) return null
            val v = optString(key).trim()
            return if (v.isEmpty() || v.equals("null", ignoreCase = true)) null else v
        }

        private fun jsonToStringMap(obj: JSONObject?): Map<String, String> {
            if (obj == null) return emptyMap()
            val map = linkedMapOf<String, String>()
            val keys = obj.keys()
            while (keys.hasNext()) {
                val k = keys.next()
                val v = obj.optString(k)
                if (v.isNotEmpty()) map[k] = v
            }
            return map
        }

        private fun jsonArrayToStrings(arr: JSONArray?): List<String> {
            if (arr == null) return emptyList()
            val out = mutableListOf<String>()
            for (i in 0 until arr.length()) {
                val s = arr.optString(i)
                if (s.isNotBlank()) out.add(s)
            }
            return out
        }
    }

    private class HttpFatalException(val code: Int, message: String) : IOException(message)

    override fun onCreate() {
        super.onCreate()
        instance = this
        ensureChannels()
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        ensureChannels()
        startForegroundCompat(buildProgressNotification("Preparing downloads...", 0, true))
        refreshNotificationOrStop()
        return START_STICKY
    }

    override fun onDestroy() {
        if (instance === this) instance = null
        super.onDestroy()
    }

    private fun startForegroundCompat(notification: Notification) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            startForeground(
                NOTIF_PROGRESS_ID,
                notification,
                ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC
            )
        } else {
            startForeground(NOTIF_PROGRESS_ID, notification)
        }
    }

    private fun ensureChannels() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val progress = NotificationChannel(
            CHANNEL_PROGRESS,
            "MediaVault Downloads",
            NotificationManager.IMPORTANCE_LOW
        ).apply {
            description = "Active background download progress"
            setShowBadge(false)
        }
        val done = NotificationChannel(
            CHANNEL_DONE,
            "Completed Downloads",
            NotificationManager.IMPORTANCE_DEFAULT
        ).apply {
            description = "Notifications when downloads finish"
        }
        nm.createNotificationChannel(progress)
        nm.createNotificationChannel(done)
    }

    private fun openAppPendingIntent(): PendingIntent {
        val launch = Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        val flags = PendingIntent.FLAG_UPDATE_CURRENT or
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) PendingIntent.FLAG_IMMUTABLE else 0
        return PendingIntent.getActivity(this, 0, launch, flags)
    }

    private fun buildProgressNotification(
        title: String,
        percent: Int,
        indeterminate: Boolean,
        subText: String? = null
    ): Notification {
        val builder = NotificationCompat.Builder(this, CHANNEL_PROGRESS)
            .setSmallIcon(android.R.drawable.stat_sys_download)
            .setContentTitle(title)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setContentIntent(openAppPendingIntent())
            .setProgress(100, percent.coerceIn(0, 100), indeterminate)
            .setPriority(NotificationCompat.PRIORITY_LOW)
        if (!subText.isNullOrBlank()) {
            builder.setContentText(subText)
        }
        return builder.build()
    }

    private fun postCompletedNotification(caption: String) {
        try {
            val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            val notif = NotificationCompat.Builder(this, CHANNEL_DONE)
                .setSmallIcon(android.R.drawable.stat_sys_download_done)
                .setContentTitle("Download completed")
                .setContentText(caption.take(80))
                .setAutoCancel(true)
                .setContentIntent(openAppPendingIntent())
                .build()
            nm.notify((System.currentTimeMillis() and 0x7FFF).toInt() + 8000, notif)
        } catch (_: Exception) {
        }
    }

    private fun refreshNotificationOrStop() {
        val root = MediaStorageHelper.vaultRootPath(this)
        val activeIds = activeTasks.keys.toSet()
        if (activeIds.isEmpty()) {
            try {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                    stopForeground(STOP_FOREGROUND_REMOVE)
                } else {
                    @Suppress("DEPRECATION")
                    stopForeground(true)
                }
            } catch (_: Exception) {
            }
            stopSelf()
            return
        }

        val now = System.currentTimeMillis()
        if (now - lastGlobalNotifMs < 700L) return
        lastGlobalNotifMs = now

        val jobs = DownloadRepository.loadQueueJobs(root)
            .filter { activeIds.contains(it.optString("job_id")) }
        val count = activeIds.size
        var sumPct = 0.0
        var firstCaption = "Downloading..."
        var firstSpeed: String? = null
        for ((idx, j) in jobs.withIndex()) {
            sumPct += j.optDouble("percent", 0.0)
            if (idx == 0) {
                firstCaption = j.optString("caption", "Media").take(46)
                firstSpeed = j.optCleanString("speed")
            }
        }
        val avgPct = if (jobs.isNotEmpty()) (sumPct / jobs.size).toInt() else 0
        val title = if (count == 1) "Downloading: $firstCaption" else "Downloading $count items"
        val sub = if (count == 1) {
            listOfNotNull("$avgPct%", firstSpeed).joinToString(" · ")
        } else {
            "$avgPct% overall"
        }
        try {
            val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            nm.notify(
                NOTIF_PROGRESS_ID,
                buildProgressNotification(title, avgPct, avgPct <= 0, sub)
            )
        } catch (_: Exception) {
        }
    }
}
