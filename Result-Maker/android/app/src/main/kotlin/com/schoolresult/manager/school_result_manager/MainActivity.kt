package com.schoolresult.manager.school_result_manager

import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterFragmentActivity() {
    companion object {
        private const val PDF_CHANNEL = "com.schoolresult.manager/pdf"
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, PDF_CHANNEL)
            .setMethodCallHandler { call, result ->
                Thread {
                    try {
                        when (call.method) {
                            "generateReportCardPdf" -> {
                                @Suppress("UNCHECKED_CAST")
                                val args = call.arguments as Map<String, Any?>
                                val path = PdfGenerator.generateReportCardPdf(this, args)
                                runOnUiThread { result.success(path) }
                            }
                            "generateTabulationPdf" -> {
                                @Suppress("UNCHECKED_CAST")
                                val args = call.arguments as Map<String, Any?>
                                val path = PdfGenerator.generateTabulationPdf(this, args)
                                runOnUiThread { result.success(path) }
                            }
                            else -> runOnUiThread { result.notImplemented() }
                        }
                    } catch (e: Exception) {
                        runOnUiThread {
                            result.error("PDF_ERROR", e.localizedMessage ?: e.toString(), null)
                        }
                    }
                }.start()
            }
    }
}
