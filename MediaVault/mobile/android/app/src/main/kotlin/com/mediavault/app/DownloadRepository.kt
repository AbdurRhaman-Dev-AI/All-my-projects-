package com.mediavault.app

import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.io.FileOutputStream

object DownloadRepository {
    private val lock = Any()

    private fun queueFile(vaultRoot: String): File = File(vaultRoot, "queue_history.json")
    private fun libraryFile(vaultRoot: String): File = File(vaultRoot, "library.json")

    private fun writeAtomic(target: File, content: String) {
        target.parentFile?.mkdirs()
        val tmp = File(target.parentFile, "${target.name}.tmp")
        FileOutputStream(tmp).use { out ->
            out.write(content.toByteArray(Charsets.UTF_8))
            out.flush()
            try {
                out.fd.sync()
            } catch (_: Exception) {
            }
        }
        if (!tmp.renameTo(target)) {
            tmp.copyTo(target, overwrite = true)
            tmp.delete()
        }
    }

    private fun readJsonArray(file: File): JSONArray {
        if (!file.exists()) return JSONArray()
        return try {
            val raw = file.readText(Charsets.UTF_8).trim()
            if (raw.isEmpty()) JSONArray() else JSONArray(raw)
        } catch (_: Exception) {
            JSONArray()
        }
    }

    fun loadQueueJobs(vaultRoot: String): MutableList<JSONObject> = synchronized(lock) {
        val arr = readJsonArray(queueFile(vaultRoot))
        val out = mutableListOf<JSONObject>()
        for (i in 0 until arr.length()) {
            val obj = arr.optJSONObject(i)
            if (obj != null) out.add(obj)
        }
        out
    }

    fun saveQueueJobs(vaultRoot: String, jobs: List<JSONObject>) = synchronized(lock) {
        val arr = JSONArray()
        for (job in jobs) arr.put(job)
        writeAtomic(queueFile(vaultRoot), arr.toString())
    }

    fun findQueueJob(vaultRoot: String, jobId: String): JSONObject? = synchronized(lock) {
        val jobs = loadQueueJobs(vaultRoot)
        jobs.firstOrNull { it.optString("job_id") == jobId }
    }

    fun upsertQueueJob(vaultRoot: String, job: JSONObject) = synchronized(lock) {
        val jobId = job.optString("job_id")
        val jobs = loadQueueJobs(vaultRoot)
        val idx = jobs.indexOfFirst { it.optString("job_id") == jobId }
        if (idx >= 0) {
            jobs[idx] = job
        } else {
            jobs.add(0, job)
        }
        saveQueueJobs(vaultRoot, jobs)
    }

    fun removeQueueJob(vaultRoot: String, jobId: String) = synchronized(lock) {
        val jobs = loadQueueJobs(vaultRoot).filterNot { it.optString("job_id") == jobId }
        saveQueueJobs(vaultRoot, jobs)
    }

    fun clearFinishedJobs(vaultRoot: String) = synchronized(lock) {
        val keep = loadQueueJobs(vaultRoot).filter { obj ->
            val status = obj.optString("status").lowercase()
            status == "queued" || status == "downloading" || status == "processing" || status == "paused"
        }
        saveQueueJobs(vaultRoot, keep)
    }

    fun appendLibraryItem(vaultRoot: String, itemJson: JSONObject) = synchronized(lock) {
        val arr = readJsonArray(libraryFile(vaultRoot))
        val id = itemJson.optString("id")
        val out = JSONArray()
        out.put(itemJson)
        for (i in 0 until arr.length()) {
            val existing = arr.optJSONObject(i) ?: continue
            if (existing.optString("id") != id) {
                out.put(existing)
            }
        }
        writeAtomic(libraryFile(vaultRoot), out.toString())
    }
}
