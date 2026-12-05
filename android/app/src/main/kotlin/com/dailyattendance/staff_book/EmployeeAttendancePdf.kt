package com.dailyattendance.staff_book

import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Typeface
import android.graphics.pdf.PdfDocument
import android.text.Layout
import android.text.StaticLayout
import android.text.TextPaint
import java.io.File

internal object EmployeeAttendancePdf {
    private const val a4Width = 595.2756f
    private const val a4Height = 841.8898f
    private const val margin = 32f
    private const val right = a4Width - margin
    private const val contentWidth = right - margin
    private const val bottom = a4Height - margin
    private const val cardPadding = 12f
    private const val headerPadding = 16f
    private const val corner = 8f
    private const val sectionGap = 20f
    private const val titleGap = 8f
    private const val bodySize = 12f
    private const val titleSize = 16f
    private val blue = Color.rgb(21, 101, 192)
    private val green = Color.rgb(76, 175, 80)
    private val red = Color.rgb(244, 67, 54)
    private val orange = Color.rgb(255, 152, 0)
    private val gray = Color.rgb(97, 97, 97)
    private val footerGray = Color.rgb(117, 117, 117)
    private val borderGray = Color.rgb(189, 189, 189)
    private val fillGray = Color.rgb(245, 245, 245)
    private val tableHeaderGray = Color.rgb(238, 238, 238)

    fun write(report: Map<String, Any>, file: File, font: Typeface) {
        val document = PdfDocument()
        val writer = Writer(document, font)
        try {
            writer.write(report)
            writer.finish()
            file.outputStream().use(document::writeTo)
        } finally {
            writer.finish()
            document.close()
        }
    }

    private class Writer(private val document: PdfDocument, font: Typeface) {
        private val textPaint = TextPaint(
            Paint.ANTI_ALIAS_FLAG or Paint.SUBPIXEL_TEXT_FLAG or Paint.LINEAR_TEXT_FLAG,
        ).apply {
            typeface = font
            hinting = Paint.HINTING_OFF
            fontFeatureSettings = "'kern' 0, 'liga' 0, 'clig' 0"
        }
        private val measuredAdvance = FloatArray(1)
        private val shapePaint = Paint(Paint.ANTI_ALIAS_FLAG)
        private var page: PdfDocument.Page? = null
        private var pageNumber = 0
        private var y = margin
        private val canvas: Canvas get() = requireNotNull(page).canvas

        fun finish() {
            val finished = page ?: return
            document.finishPage(finished)
            page = null
        }

        private fun start() {
            finish()
            pageNumber++
            page = document.startPage(PdfDocument.PageInfo.Builder(595, 842, pageNumber).create())
            y = margin
        }

        private fun ensure(height: Float) {
            if (page == null || y + height > bottom) start()
        }

        fun write(report: Map<String, Any>) {
            start()
            header(report.text("title"), report.text("period"), report.text("generated"))
            y += sectionGap
            person(report.text("personTitle"), report.rows("person"))
            y += sectionGap
            summary(report.text("summaryTitle"), report.rows("summary"))
            y += sectionGap
            payment(report.text("payTitle"), report.rows("pay"))
            y += sectionGap
            val details = report.rows("details")
            if (details.isNotEmpty()) {
                details(report.text("detailTitle"), report.strings("detailColumns"), details)
            }
            ensure(40f)
            y += 40f
            ensure(height(10f))
            draw(report.text("footer"), a4Width / 2f, y, 10f, footerGray, Paint.Align.CENTER)
        }

        private fun header(title: String, period: String, generated: String) {
            val left = margin + headerPadding
            val innerRight = right - headerPadding
            val available = innerRight - left
            val leftWidth = width(title, 24f)
            val periodWidth = width(period, 18f)
            val sameRow = leftWidth + 12f + periodWidth <= available
            val titleLines = wrap(title, 24f, available)
            val periodLines = wrap(period, 18f, available)
            val generatedLines = wrap(generated, bodySize, available)
            val topHeight = if (sameRow) height(24f) else {
                titleLines.size * height(24f) + 4f + periodLines.size * height(18f)
            }
            val cardHeight = headerPadding * 2 + topHeight + titleGap + generatedLines.size * height(bodySize)
            roundBox(y, cardHeight, blue, 2f)
            val top = y + headerPadding
            drawLines(titleLines, left, top, 24f, blue)
            val periodTop = if (sameRow) top + (topHeight - height(18f)) / 2f else {
                top + titleLines.size * height(24f) + 4f
            }
            drawLines(periodLines, innerRight, periodTop, 18f, align = Paint.Align.RIGHT)
            drawLines(generatedLines, left, top + topHeight + titleGap, bodySize, gray)
            y += cardHeight
        }

        private fun person(title: String, rows: List<List<String>>) {
            val left = margin + cardPadding
            val available = contentWidth - cardPadding * 2
            val labels = rows.map { row -> row.cell(0).let { if (it.endsWith(':')) it else "$it:" } }
            val values = rows.mapIndexed { index, row ->
                wrap(row.cell(1), bodySize, available - width(labels[index], bodySize) - 8f)
            }
            val titleLines = wrap(title, titleSize, available)
            val headingHeight = titleLines.size * height(titleSize)
            val cardHeight = cardPadding * 2 + headingHeight + titleGap +
                values.sumOf { (it.size * height(bodySize) + 4f).toDouble() }.toFloat()
            ensure(cardHeight)
            roundBox(y, cardHeight, fillGray)
            drawLines(titleLines, left, y + cardPadding, titleSize)
            var top = y + cardPadding + headingHeight + titleGap
            for (index in rows.indices) {
                val label = labels[index]
                draw(label, left, top + 2f, bodySize)
                drawLines(values[index], left + width(label, bodySize) + 8f, top + 2f, bodySize)
                top += values[index].size * height(bodySize) + 4f
            }
            y += cardHeight
        }

        private fun summary(title: String, rows: List<List<String>>) {
            val cardHeight = cardPadding * 2 + height(20f) + height(bodySize)
            section(title, cardHeight)
            roundBox(y, cardHeight, borderGray, 1f)
            if (rows.isNotEmpty()) {
                val widths = rows.map { maxOf(width(it.cell(0), bodySize), width(it.cell(1), 20f)) }
                val available = contentWidth - cardPadding * 2
                val free = (available - widths.sum()) / rows.size
                var x = margin + cardPadding
                for ((index, row) in rows.withIndex()) {
                    val boxWidth = if (free >= 0) widths[index] + free else available / rows.size
                    val center = x + boxWidth / 2f
                    val color = when (row.cell(2)) {
                        "present" -> green
                        "absent" -> red
                        "overtime" -> orange
                        else -> blue
                    }
                    draw(row.cell(1), center, y + cardPadding, 20f, color, Paint.Align.CENTER, boxWidth)
                    draw(row.cell(0), center, y + cardPadding + height(20f), bodySize, align = Paint.Align.CENTER, maxWidth = boxWidth)
                    x += boxWidth
                }
            }
            y += cardHeight
        }

        private fun payment(title: String, rows: List<List<String>>) {
            val sizes = rows.map { if (it.cell(2) in listOf("total", "net")) 14f else bodySize }
            val cardHeight = cardPadding * 2 + sizes.sumOf { (height(it) + 8f).toDouble() }.toFloat() +
                (rows.size - 1).coerceAtLeast(0) * 16f
            section(title, cardHeight)
            roundBox(y, cardHeight, borderGray, 1f)
            val left = margin + cardPadding
            val innerRight = right - cardPadding
            var top = y + cardPadding
            for ((index, row) in rows.withIndex()) {
                val role = row.cell(2)
                val size = sizes[index]
                val labelColor = if (role == "net") blue else Color.BLACK
                val valueColor = if (role == "negative") red else labelColor
                val value = row.cell(1)
                val maxLabelWidth = innerRight - left - width(value, size) - 10f
                draw(row.cell(0), left, top + 4f, size, labelColor, maxWidth = maxLabelWidth)
                draw(value, innerRight, top + 4f, size, valueColor, Paint.Align.RIGHT)
                top += height(size) + 8f
                if (index < rows.lastIndex) {
                    val beforeNet = rows[index + 1].cell(2) == "net"
                    val thickness = if (beforeNet) 2f else 1f
                    val lineY = top + if (beforeNet) 9f else 8.5f
                    stroke(left, lineY, innerRight, lineY, Color.BLACK, thickness)
                    top += 16f
                }
            }
            y += cardHeight
        }

        private fun details(title: String, columns: List<String>, rows: List<List<String>>) {
            if (columns.isEmpty()) return
            val padding = 8f
            val rowSize = 11f
            val naturalWidths = columns.mapIndexed { index, column ->
                maxOf(width(column, bodySize), rows.maxOf { width(it.cell(index), rowSize) }) + padding * 2
            }
            val columnScale = contentWidth / naturalWidths.sum()
            val widths = naturalWidths.map { it * columnScale }
            val edges = widths.scan(margin, Float::plus)
            val header = gridRow(columns, widths, bodySize, padding)
            val body = rows.map { gridRow(it, widths, rowSize, padding) }

            section(title, 0f)
            var index = 0
            while (index < body.size) {
                ensure(header.height + body[index].height)
                val tableTop = y
                shapePaint.color = tableHeaderGray
                shapePaint.style = Paint.Style.FILL
                canvas.drawRect(margin, y, right, y + header.height, shapePaint)
                drawGridRow(header, edges, padding)
                do {
                    stroke(margin, y, right, y, borderGray, 1f)
                    drawGridRow(body[index], edges, padding)
                    index++
                } while (index < body.size && y + body[index].height <= bottom)
                shapePaint.color = borderGray
                shapePaint.style = Paint.Style.STROKE
                shapePaint.strokeWidth = 1f
                canvas.drawRect(margin, tableTop, right, y, shapePaint)
                for (edge in edges.subList(1, edges.lastIndex)) {
                    stroke(edge, tableTop, edge, y, borderGray, 1f)
                }
            }
        }

        private data class GridRow(val cells: List<List<String>>, val size: Float, val height: Float)

        private fun gridRow(values: List<String>, widths: List<Float>, size: Float, padding: Float): GridRow {
            val cells = widths.mapIndexed { index, width ->
                wrap(values.cell(index), size, width - padding * 2)
            }
            return GridRow(cells, size, cells.maxOf { it.size } * height(size) + padding * 2)
        }

        private fun drawGridRow(row: GridRow, edges: List<Float>, padding: Float) {
            row.cells.forEachIndexed { index, lines ->
                drawLines(lines, edges[index] + padding, y + padding, row.size)
            }
            y += row.height
        }

        private fun section(title: String, followingHeight: Float) {
            val lines = wrap(title, titleSize, contentWidth)
            val headingHeight = lines.size * height(titleSize) + titleGap
            ensure(headingHeight + followingHeight)
            drawLines(lines, margin, y, titleSize)
            y += headingHeight
        }

        private fun roundBox(top: Float, height: Float, color: Int, strokeWidth: Float = 0f) {
            shapePaint.color = color
            shapePaint.strokeWidth = strokeWidth
            shapePaint.style = if (strokeWidth == 0f) Paint.Style.FILL else Paint.Style.STROKE
            canvas.drawRoundRect(margin, top, right, top + height, corner, corner, shapePaint)
        }

        private fun stroke(x: Float, y: Float, xEnd: Float, yEnd: Float, color: Int, thickness: Float) {
            shapePaint.color = color
            shapePaint.style = Paint.Style.STROKE
            shapePaint.strokeWidth = thickness
            canvas.drawLine(x, y, xEnd, yEnd, shapePaint)
        }

        private fun drawLines(
            lines: List<String>, x: Float, y: Float, size: Float,
            color: Int = Color.BLACK, align: Paint.Align = Paint.Align.LEFT
        ) {
            lines.forEachIndexed { index, line -> draw(line, x, y + index * height(size), size, color, align) }
        }

        private fun draw(
            value: String, x: Float, y: Float, size: Float, color: Int = Color.BLACK,
            align: Paint.Align = Paint.Align.LEFT, maxWidth: Float = Float.POSITIVE_INFINITY
        ) {
            textPaint.textSize = size
            textPaint.textAlign = align
            textPaint.color = color
            if (maxWidth.isFinite()) {
                val measured = width(value, size)
                if (measured > maxWidth) {
                    textPaint.textScaleX = (maxWidth / measured).coerceAtLeast(0.01f)
                }
            }
            canvas.drawText(value, x, y + size * 1.069f, textPaint)
            textPaint.textScaleX = 1f
        }

        private fun width(value: String, size: Float): Float {
            if (value.isEmpty()) return 0f
            textPaint.textSize = size
            // Paint.measureText rounds up, which shifts adjacent PDF cells.
            textPaint.breakText(value, true, Float.MAX_VALUE, measuredAdvance)
            return measuredAdvance[0]
        }

        private fun wrap(value: String, size: Float, available: Float): List<String> {
            if (!value.contains('\n') && width(value, size) <= available) return listOf(value)
            textPaint.textSize = size
            textPaint.textAlign = Paint.Align.LEFT
            val layout = StaticLayout.Builder.obtain(value, 0, value.length, textPaint, available.toInt().coerceAtLeast(1))
                .setAlignment(Layout.Alignment.ALIGN_NORMAL)
                .setIncludePad(false)
                .build()
            return List(layout.lineCount) { value.substring(layout.getLineStart(it), layout.getLineEnd(it)).trimEnd() }
                .ifEmpty { listOf("") }
        }

        // The report's Noto Sans line box includes 106.9% ascent and 29.3% descent.
        private fun height(size: Float) = size * 1.362f
    }

    private fun List<String>.cell(index: Int) = getOrElse(index) { "" }
    private fun Map<String, Any>.text(key: String) = get(key)?.toString().orEmpty()
    private fun Map<String, Any>.strings(key: String): List<String> = (get(key) as? List<*>)?.map { it.toString() }.orEmpty()
    private fun Map<String, Any>.rows(key: String): List<List<String>> =
        (get(key) as? List<*>)?.mapNotNull { (it as? List<*>)?.map { cell -> cell.toString() } }.orEmpty()
}
