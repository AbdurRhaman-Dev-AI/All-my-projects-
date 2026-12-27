package com.schoolresult.manager.school_result_manager

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Rect
import android.graphics.RectF
import android.graphics.Typeface
import android.graphics.pdf.PdfDocument
import android.text.Layout
import android.text.StaticLayout
import android.text.TextPaint
import io.flutter.FlutterInjector
import java.io.File
import java.io.FileOutputStream
import kotlin.math.max
import kotlin.math.min

object PdfGenerator {

    private const val PRIMARY_COLOR = "#0D6E6E"
    private const val PRIMARY_LIGHT = "#E6F2F2"
    private const val ACCENT_COLOR = "#D97706"
    private const val BORDER_COLOR = "#CBD5E1"
    private const val TEXT_DARK = "#0F172A"
    private const val TEXT_MUTED = "#475569"
    private const val FAIL_BG = "#FEE2E2"
    private const val FAIL_TEXT = "#B91C1C"
    private const val PASS_BG = "#DCFCE7"
    private const val PASS_TEXT = "#15803D"
    private const val ZEBRA_BG = "#F8FAFC"

    private data class Fonts(val regular: Typeface, val bold: Typeface)

    private fun loadFonts(context: Context): Fonts {
        return try {
            val loader = FlutterInjector.instance().flutterLoader()
            val regKey = loader.getLookupKeyForAsset("assets/fonts/NotoSansBengali-Regular.ttf")
            val boldKey = loader.getLookupKeyForAsset("assets/fonts/NotoSansBengali-Bold.ttf")
            val reg = Typeface.createFromAsset(context.assets, regKey)
            val bold = Typeface.createFromAsset(context.assets, boldKey)
            Fonts(reg, bold)
        } catch (_: Exception) {
            Fonts(Typeface.DEFAULT, Typeface.DEFAULT_BOLD)
        }
    }

    private fun loadBitmapSafely(path: String?, maxDim: Int = 256): Bitmap? {
        if (path.isNullOrBlank()) return null
        val file = File(path)
        if (!file.exists()) return null
        return try {
            val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
            BitmapFactory.decodeFile(path, bounds)
            var sample = 1
            while (bounds.outWidth / sample > maxDim * 2 || bounds.outHeight / sample > maxDim * 2) {
                sample *= 2
            }
            val opts = BitmapFactory.Options().apply { inSampleSize = sample }
            BitmapFactory.decodeFile(path, opts)
        } catch (_: Exception) {
            null
        }
    }

    private fun drawTextBox(
        canvas: Canvas,
        text: String,
        x: Float,
        y: Float,
        width: Float,
        paint: TextPaint,
        alignment: Layout.Alignment = Layout.Alignment.ALIGN_NORMAL
    ): Float {
        val w = max(10, width.toInt())
        val layout = StaticLayout.Builder.obtain(text, 0, text.length, paint, w)
            .setAlignment(alignment)
            .setIncludePad(false)
            .setLineSpacing(1.5f, 1.0f)
            .build()
        canvas.save()
        canvas.translate(x, y)
        layout.draw(canvas)
        canvas.restore()
        return layout.height.toFloat()
    }

    private fun measureTextHeight(text: String, width: Float, paint: TextPaint): Float {
        val w = max(10, width.toInt())
        val layout = StaticLayout.Builder.obtain(text, 0, text.length, paint, w)
            .setIncludePad(false)
            .setLineSpacing(1.5f, 1.0f)
            .build()
        return layout.height.toFloat()
    }

    private fun drawCellText(
        canvas: Canvas,
        text: String,
        rect: RectF,
        paint: TextPaint,
        alignment: Layout.Alignment = Layout.Alignment.ALIGN_CENTER,
        padX: Float = 4f
    ) {
        val availW = max(6f, rect.width() - padX * 2)
        val layout = StaticLayout.Builder.obtain(text, 0, text.length, paint, availW.toInt())
            .setAlignment(alignment)
            .setIncludePad(false)
            .setLineSpacing(0f, 1.0f)
            .build()
        val top = rect.top + (rect.height() - layout.height) / 2f
        canvas.save()
        canvas.clipRect(rect)
        canvas.translate(rect.left + padX, max(rect.top + 1f, top))
        layout.draw(canvas)
        canvas.restore()
    }

    private fun drawImageFitted(canvas: Canvas, bmp: Bitmap, box: RectF) {
        val bw = bmp.width.toFloat()
        val bh = bmp.height.toFloat()
        if (bw <= 0f || bh <= 0f) return
        val scale = min(box.width() / bw, box.height() / bh)
        val dw = bw * scale
        val dh = bh * scale
        val left = box.left + (box.width() - dw) / 2f
        val top = box.top + (box.height() - dh) / 2f
        canvas.drawBitmap(bmp, Rect(0, 0, bmp.width, bmp.height), RectF(left, top, left + dw, top + dh), null)
    }

    @Suppress("UNCHECKED_CAST")
    fun generateReportCardPdf(context: Context, args: Map<String, Any?>): String {
        val fonts = loadFonts(context)
        val pageW = 595 // A4 Portrait
        val pageH = 842
        val margin = 30f
        val contentW = pageW - margin * 2

        val doc = PdfDocument()
        val pageInfo = PdfDocument.PageInfo.Builder(pageW, pageH, 1).create()
        val page = doc.startPage(pageInfo)
        val canvas = page.canvas

        val bgPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.WHITE }
        canvas.drawRect(0f, 0f, pageW.toFloat(), pageH.toFloat(), bgPaint)

        // Outer decorative frame
        val framePaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.STROKE
            color = Color.parseColor(PRIMARY_COLOR)
            strokeWidth = 2f
        }
        canvas.drawRoundRect(RectF(14f, 14f, pageW - 14f, pageH - 14f), 8f, 8f, framePaint)
        framePaint.strokeWidth = 0.7f
        framePaint.color = Color.parseColor(BORDER_COLOR)
        canvas.drawRoundRect(RectF(19f, 19f, pageW - 19f, pageH - 19f), 6f, 6f, framePaint)

        var y = margin + 4f

        // Header banner
        val schoolName = args["schoolName"]?.toString() ?: ""
        val schoolAddress = args["schoolAddress"]?.toString() ?: ""
        val schoolEiin = args["schoolEiin"]?.toString() ?: ""
        val title = args["title"]?.toString() ?: "Report Card"
        val subtitle = args["subtitle"]?.toString() ?: ""
        val logoPath = args["logoPath"]?.toString()
        val logoBmp = loadBitmapSafely(logoPath, 160)

        val headerLeft = if (logoBmp != null) margin + 62f else margin
        val headerW = if (logoBmp != null) contentW - 62f else contentW
        if (logoBmp != null) {
            drawImageFitted(canvas, logoBmp, RectF(margin, y, margin + 52f, y + 52f))
        }

        val schoolPaint = TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
            typeface = fonts.bold
            textSize = 18f
            color = Color.parseColor(PRIMARY_COLOR)
        }
        val align = if (logoBmp != null) Layout.Alignment.ALIGN_CENTER else Layout.Alignment.ALIGN_CENTER
        y += drawTextBox(canvas, schoolName, headerLeft, y, headerW, schoolPaint, align) + 2f

        val addrPaint = TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
            typeface = fonts.regular
            textSize = 10f
            color = Color.parseColor(TEXT_MUTED)
        }
        if (schoolAddress.isNotBlank()) {
            y += drawTextBox(canvas, schoolAddress, headerLeft, y, headerW, addrPaint, align) + 1f
        }
        if (schoolEiin.isNotBlank()) {
            y += drawTextBox(canvas, schoolEiin, headerLeft, y, headerW, addrPaint, align) + 2f
        }

        y = max(y + 4f, margin + 60f)

        // Title pill
        val pillPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.parseColor(PRIMARY_COLOR) }
        val pillRect = RectF(margin + 90f, y, pageW - margin - 90f, y + 26f)
        canvas.drawRoundRect(pillRect, 13f, 13f, pillPaint)
        val pillTextPaint = TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
            typeface = fonts.bold
            textSize = 12f
            color = Color.WHITE
        }
        drawCellText(canvas, title, pillRect, pillTextPaint, Layout.Alignment.ALIGN_CENTER)
        y += 30f

        if (subtitle.isNotBlank()) {
            y += drawTextBox(canvas, subtitle, margin, y, contentW, addrPaint, Layout.Alignment.ALIGN_CENTER) + 6f
        }

        // Accent divider
        val divPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.parseColor(ACCENT_COLOR)
            strokeWidth = 1.5f
        }
        canvas.drawLine(margin, y, pageW - margin, y, divPaint)
        y += 10f

        // Student Info Card
        val studentInfo = args["studentInfo"] as? List<Map<String, Any?>> ?: emptyList()
        val photoBmp = loadBitmapSafely(args["studentPhotoPath"]?.toString(), 180)
        val infoBoxH = 74f
        val infoBoxRect = RectF(margin, y, pageW - margin, y + infoBoxH)
        val fillPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.parseColor(ZEBRA_BG) }
        val borderPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.STROKE
            color = Color.parseColor(BORDER_COLOR)
            strokeWidth = 0.8f
        }
        canvas.drawRoundRect(infoBoxRect, 6f, 6f, fillPaint)
        canvas.drawRoundRect(infoBoxRect, 6f, 6f, borderPaint)

        val infoTextW = if (photoBmp != null) contentW - 76f else contentW - 20f
        val colW = infoTextW / 2f
        val labelPaint = TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
            typeface = fonts.regular
            textSize = 9.5f
            color = Color.parseColor(TEXT_MUTED)
        }
        val valuePaint = TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
            typeface = fonts.bold
            textSize = 10f
            color = Color.parseColor(TEXT_DARK)
        }

        studentInfo.forEachIndexed { idx, item ->
            val col = idx % 2
            val row = idx / 2
            val ix = margin + 10f + col * colW
            val iy = y + 8f + row * 21f
            val lbl = item["label"]?.toString() ?: ""
            val v = item["value"]?.toString() ?: ""
            val fullText = if (lbl.isNotBlank()) "$lbl: " else ""
            val lw = min(colW * 0.45f, labelPaint.measureText(fullText) + 4f)
            drawTextBox(canvas, fullText, ix, iy, lw, labelPaint)
            drawTextBox(canvas, v, ix + lw, iy, colW - lw - 6f, valuePaint)
        }

        if (photoBmp != null) {
            val pRect = RectF(pageW - margin - 60f, y + 7f, pageW - margin - 8f, y + infoBoxH - 7f)
            canvas.drawRect(pRect, Paint().apply { color = Color.WHITE })
            drawImageFitted(canvas, photoBmp, pRect)
            canvas.drawRect(pRect, borderPaint)
        }
        y += infoBoxH + 14f

        // Marks table
        val headers = (args["columns"] as? List<String>) ?: emptyList()
        val rawWeights = (args["columnWeights"] as? List<Number>) ?: headers.map { 1.0 }
        val totalWeight = rawWeights.sumOf { it.toDouble() }.toFloat().coerceAtLeast(1f)
        val colWidths = rawWeights.map { (it.toFloat() / totalWeight) * contentW }
        val rows = (args["rows"] as? List<List<String>>) ?: emptyList()

        val headerH = 30f
        val rowH = 26f
        val thBg = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.parseColor(PRIMARY_COLOR) }
        val thText = TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
            typeface = fonts.bold
            textSize = 9.2f
            color = Color.WHITE
        }
        val cellText = TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
            typeface = fonts.regular
            textSize = 9.2f
            color = Color.parseColor(TEXT_DARK)
        }
        val cellBold = TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
            typeface = fonts.bold
            textSize = 9.2f
            color = Color.parseColor(TEXT_DARK)
        }
        val zebraPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.parseColor(ZEBRA_BG) }
        val failBgPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.parseColor(FAIL_BG) }

        var cx = margin
        canvas.drawRect(margin, y, margin + contentW, y + headerH, thBg)
        headers.forEachIndexed { idx, h ->
            val cw = colWidths[idx]
            val r = RectF(cx, y, cx + cw, y + headerH)
            drawCellText(
                canvas,
                h,
                r,
                thText,
                if (idx == 0) Layout.Alignment.ALIGN_NORMAL else Layout.Alignment.ALIGN_CENTER,
                padX = 5f
            )
            canvas.drawRect(r, Paint().apply {
                style = Paint.Style.STROKE
                color = Color.parseColor("#FFFFFF")
                alpha = 90
                strokeWidth = 0.6f
            })
            cx += cw
        }
        y += headerH

        rows.forEachIndexed { rIdx, rowCells ->
            val isFailRow = rowCells.any { it.trim().equals("F", ignoreCase = true) }
            val rBg = when {
                isFailRow -> failBgPaint
                rIdx % 2 == 1 -> zebraPaint
                else -> bgPaint
            }
            canvas.drawRect(margin, y, margin + contentW, y + rowH, rBg)
            cx = margin
            rowCells.forEachIndexed { cIdx, cellVal ->
                val cw = colWidths.getOrElse(cIdx) { 40f }
                val r = RectF(cx, y, cx + cw, y + rowH)
                val p = if (cIdx == 0 || cIdx >= rowCells.size - 2) cellBold else cellText
                if (cIdx == rowCells.size - 2 && cellVal.trim().equals("F", ignoreCase = true)) {
                    p.color = Color.parseColor(FAIL_TEXT)
                } else {
                    p.color = Color.parseColor(TEXT_DARK)
                }
                drawCellText(
                    canvas,
                    cellVal,
                    r,
                    p,
                    if (cIdx == 0) Layout.Alignment.ALIGN_NORMAL else Layout.Alignment.ALIGN_CENTER,
                    padX = 5f
                )
                canvas.drawRect(r, borderPaint)
                cx += cw
            }
            y += rowH
        }
        y += 14f

        // Summary KPI Cards
        val summaryItems = args["summaryItems"] as? List<Map<String, Any?>> ?: emptyList()
        val passed = args["passed"] as? Boolean ?: true
        val statusLabel = args["statusLabel"]?.toString() ?: if (passed) "Passed" else "Failed"
        if (summaryItems.isNotEmpty()) {
            val gap = 8f
            val cardW = (contentW - gap * (summaryItems.size - 1)) / summaryItems.size
            val cardH = 44f
            val cardFill = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.parseColor(PRIMARY_LIGHT) }
            val sLabel = TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
                typeface = fonts.regular
                textSize = 8.5f
                color = Color.parseColor(TEXT_MUTED)
            }
            val sVal = TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
                typeface = fonts.bold
                textSize = 12f
                color = Color.parseColor(PRIMARY_COLOR)
            }
            summaryItems.forEachIndexed { idx, s ->
                val sx = margin + idx * (cardW + gap)
                val sr = RectF(sx, y, sx + cardW, y + cardH)
                canvas.drawRoundRect(sr, 6f, 6f, cardFill)
                canvas.drawRoundRect(sr, 6f, 6f, borderPaint)
                drawTextBox(canvas, s["label"]?.toString() ?: "", sx + 4f, y + 7f, cardW - 8f, sLabel, Layout.Alignment.ALIGN_CENTER)
                drawTextBox(canvas, s["value"]?.toString() ?: "", sx + 4f, y + 21f, cardW - 8f, sVal, Layout.Alignment.ALIGN_CENTER)
            }
            y += cardH + 10f
        }

        // Result status bar
        val stRect = RectF(margin, y, pageW - margin, y + 26f)
        val stFill = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.parseColor(if (passed) PASS_BG else FAIL_BG)
        }
        val stText = TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
            typeface = fonts.bold
            textSize = 11.5f
            color = Color.parseColor(if (passed) PASS_TEXT else FAIL_TEXT)
        }
        canvas.drawRoundRect(stRect, 6f, 6f, stFill)
        drawCellText(canvas, statusLabel, stRect, stText, Layout.Alignment.ALIGN_CENTER)
        y += 38f

        // Grading scale legend box
        val scaleTitle = args["gradingScaleTitle"]?.toString() ?: ""
        val scaleLines = args["gradingScaleLines"]?.toString() ?: ""
        if (scaleLines.isNotBlank() && y < pageH - 140f) {
            val lTitlePaint = TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
                typeface = fonts.bold
                textSize = 9f
                color = Color.parseColor(TEXT_DARK)
            }
            val lBodyPaint = TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
                typeface = fonts.regular
                textSize = 8.2f
                color = Color.parseColor(TEXT_MUTED)
            }
            val h = measureTextHeight(scaleLines, contentW - 16f, lBodyPaint) + 24f
            val lr = RectF(margin, y, pageW - margin, y + h)
            canvas.drawRoundRect(lr, 6f, 6f, fillPaint)
            canvas.drawRoundRect(lr, 6f, 6f, borderPaint)
            drawTextBox(canvas, scaleTitle, margin + 8f, y + 5f, contentW - 16f, lTitlePaint)
            drawTextBox(canvas, scaleLines, margin + 8f, y + 18f, contentW - 16f, lBodyPaint)
            y += h + 10f
        }

        // Signatures at bottom
        val sigY = pageH - 82f
        val leftSig = args["classTeacherLabel"]?.toString() ?: "Class Teacher"
        val rightSig = args["headTeacherLabel"]?.toString() ?: "Head Teacher"
        val dateText = args["dateLabel"]?.toString() ?: ""
        val sigLinePaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.parseColor(TEXT_DARK)
            strokeWidth = 0.8f
        }
        val sigTextPaint = TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
            typeface = fonts.bold
            textSize = 9.5f
            color = Color.parseColor(TEXT_DARK)
        }
        // Left signature
        canvas.drawLine(margin + 16f, sigY, margin + 156f, sigY, sigLinePaint)
        drawTextBox(canvas, leftSig, margin + 16f, sigY + 4f, 140f, sigTextPaint, Layout.Alignment.ALIGN_CENTER)

        // Middle date
        if (dateText.isNotBlank()) {
            drawTextBox(canvas, dateText, margin + 170f, sigY + 4f, contentW - 340f, addrPaint, Layout.Alignment.ALIGN_CENTER)
        }

        // Right signature
        canvas.drawLine(pageW - margin - 156f, sigY, pageW - margin - 16f, sigY, sigLinePaint)
        drawTextBox(canvas, rightSig, pageW - margin - 156f, sigY + 4f, 140f, sigTextPaint, Layout.Alignment.ALIGN_CENTER)

        doc.finishPage(page)

        val outputPath = args["outputPath"]?.toString()
            ?: File(context.cacheDir, "report_card_${System.currentTimeMillis()}.pdf").absolutePath
        val outFile = File(outputPath)
        outFile.parentFile?.mkdirs()
        FileOutputStream(outFile).use { doc.writeTo(it) }
        doc.close()
        return outFile.absolutePath
    }

    @Suppress("UNCHECKED_CAST")
    fun generateTabulationPdf(context: Context, args: Map<String, Any?>): String {
        val fonts = loadFonts(context)
        val pageW = 842 // A4 Landscape
        val pageH = 595
        val margin = 24f
        val contentW = pageW - margin * 2

        val schoolName = args["schoolName"]?.toString() ?: ""
        val title = args["title"]?.toString() ?: "Tabulation Sheet"
        val subtitle = args["subtitle"]?.toString() ?: ""
        val summaryLine = args["summaryLine"]?.toString() ?: ""
        val headers = (args["columns"] as? List<String>) ?: emptyList()
        val rawWeights = (args["columnWeights"] as? List<Number>) ?: headers.map { 1.0 }
        val totalWeight = rawWeights.sumOf { it.toDouble() }.toFloat().coerceAtLeast(1f)
        val colWidths = rawWeights.map { (it.toFloat() / totalWeight) * contentW }
        val rows = (args["rows"] as? List<List<String>>) ?: emptyList()
        val pageFooterPrefix = args["pageLabel"]?.toString() ?: "Page"

        val thBg = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.parseColor(PRIMARY_COLOR) }
        val bgPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.WHITE }
        val zebraPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.parseColor(ZEBRA_BG) }
        val failBgPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.parseColor(FAIL_BG) }
        val borderPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.STROKE
            color = Color.parseColor(BORDER_COLOR)
            strokeWidth = 0.6f
        }
        val titlePaint = TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
            typeface = fonts.bold
            textSize = 15f
            color = Color.parseColor(PRIMARY_COLOR)
        }
        val subPaint = TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
            typeface = fonts.regular
            textSize = 9.5f
            color = Color.parseColor(TEXT_MUTED)
        }
        val thText = TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
            typeface = fonts.bold
            textSize = if (headers.size > 10) 7.5f else 8.5f
            color = Color.WHITE
        }
        val cellText = TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
            typeface = fonts.regular
            textSize = if (headers.size > 10) 7.3f else 8.2f
            color = Color.parseColor(TEXT_DARK)
        }
        val cellBold = TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
            typeface = fonts.bold
            textSize = if (headers.size > 10) 7.3f else 8.2f
            color = Color.parseColor(TEXT_DARK)
        }

        val doc = PdfDocument()
        val headerRowH = 30f
        val dataRowH = 22f
        val footerReserve = 34f
        val rowsPerPage = max(1, ((pageH - margin - 115f - headerRowH - footerReserve) / dataRowH).toInt())
        val totalPages = max(1, (rows.size + rowsPerPage - 1) / rowsPerPage)

        for (pIdx in 0 until totalPages) {
            val pageInfo = PdfDocument.PageInfo.Builder(pageW, pageH, pIdx + 1).create()
            val page = doc.startPage(pageInfo)
            val canvas = page.canvas
            canvas.drawRect(0f, 0f, pageW.toFloat(), pageH.toFloat(), bgPaint)

            var y = margin
            y += drawTextBox(canvas, schoolName, margin, y, contentW, titlePaint, Layout.Alignment.ALIGN_CENTER) + 1f
            y += drawTextBox(canvas, title, margin, y, contentW, TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
                typeface = fonts.bold
                textSize = 11.5f
                color = Color.parseColor(TEXT_DARK)
            }, Layout.Alignment.ALIGN_CENTER) + 1f
            if (subtitle.isNotBlank()) {
                y += drawTextBox(canvas, subtitle, margin, y, contentW, subPaint, Layout.Alignment.ALIGN_CENTER) + 2f
            }
            if (summaryLine.isNotBlank() && pIdx == 0) {
                y += drawTextBox(canvas, summaryLine, margin, y, contentW, TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
                    typeface = fonts.bold
                    textSize = 8.8f
                    color = Color.parseColor(PRIMARY_COLOR)
                }, Layout.Alignment.ALIGN_CENTER) + 4f
            } else {
                y += 4f
            }

            // Table header
            var cx = margin
            canvas.drawRect(margin, y, margin + contentW, y + headerRowH, thBg)
            headers.forEachIndexed { cIdx, h ->
                val cw = colWidths[cIdx]
                val r = RectF(cx, y, cx + cw, y + headerRowH)
                drawCellText(canvas, h, r, thText, Layout.Alignment.ALIGN_CENTER, padX = 2f)
                canvas.drawRect(r, Paint().apply {
                    style = Paint.Style.STROKE
                    color = Color.WHITE
                    alpha = 90
                    strokeWidth = 0.5f
                })
                cx += cw
            }
            y += headerRowH

            val start = pIdx * rowsPerPage
            val end = min(rows.size, start + rowsPerPage)
            for (rIdx in start until end) {
                val rowCells = rows[rIdx]
                val isFailRow = rowCells.any { it.trim().equals("F", ignoreCase = true) }
                val rBg = when {
                    isFailRow -> failBgPaint
                    rIdx % 2 == 1 -> zebraPaint
                    else -> bgPaint
                }
                canvas.drawRect(margin, y, margin + contentW, y + dataRowH, rBg)
                cx = margin
                rowCells.forEachIndexed { cIdx, valStr ->
                    val cw = colWidths.getOrElse(cIdx) { 30f }
                    val r = RectF(cx, y, cx + cw, y + dataRowH)
                    val p = if (cIdx == 0 || cIdx == 1 || cIdx >= rowCells.size - 3) cellBold else cellText
                    p.color = if (valStr.trim().equals("F", ignoreCase = true)) {
                        Color.parseColor(FAIL_TEXT)
                    } else {
                        Color.parseColor(TEXT_DARK)
                    }
                    drawCellText(
                        canvas,
                        valStr,
                        r,
                        p,
                        if (cIdx == 1) Layout.Alignment.ALIGN_NORMAL else Layout.Alignment.ALIGN_CENTER,
                        padX = 3f
                    )
                    canvas.drawRect(r, borderPaint)
                    cx += cw
                }
                y += dataRowH
            }

            // Footer
            val footerText = "$pageFooterPrefix ${pIdx + 1} / $totalPages"
            drawTextBox(canvas, footerText, margin, pageH - 22f, contentW, subPaint, Layout.Alignment.ALIGN_OPPOSITE)

            doc.finishPage(page)
        }

        val outputPath = args["outputPath"]?.toString()
            ?: File(context.cacheDir, "tabulation_${System.currentTimeMillis()}.pdf").absolutePath
        val outFile = File(outputPath)
        outFile.parentFile?.mkdirs()
        FileOutputStream(outFile).use { doc.writeTo(it) }
        doc.close()
        return outFile.absolutePath
    }
}
