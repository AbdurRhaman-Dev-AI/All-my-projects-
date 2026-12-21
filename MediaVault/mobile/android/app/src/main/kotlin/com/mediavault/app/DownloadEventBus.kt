package com.mediavault.app

import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.EventChannel

object DownloadEventBus {
    @Volatile
    var eventSink: EventChannel.EventSink? = null

    private val mainHandler = Handler(Looper.getMainLooper())

    fun emit(payload: Map<String, Any?>) {
        val sink = eventSink ?: return
        mainHandler.post {
            try {
                eventSink?.success(payload)
            } catch (_: Exception) {
                // UI may have detached between check and post.
            }
        }
    }
}
