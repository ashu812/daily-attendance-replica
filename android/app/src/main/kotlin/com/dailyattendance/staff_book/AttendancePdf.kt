package com.dailyattendance.staff_book

import android.graphics.Color
import android.graphics.Paint
import android.graphics.Typeface
import android.graphics.pdf.PdfDocument
import android.text.Layout
import android.text.StaticLayout
import android.text.TextPaint
import java.io.File

internal object AttendancePdf {
    private const val pageWidth = 595
    private const val pageHeight = 842
    private const val margin = 42
    private val blue = Color.rgb(7, 82, 173)
    private val pale = Color.rgb(231, 240, 250)

    fun write(reports: List<Map<String, Any>>, file: File, appName: String) {
        val pdf = PdfDocument()
        try {
            val writer = Writer(pdf, appName)
            reports.forEach(writer::report)
            writer.finish()
            file.outputStream().use(pdf::writeTo)
        } finally {
            pdf.close()
        }
    }

    private class Writer(private val pdf: PdfDocument, private val appName: String) {
        private var page: PdfDocument.Page? = null
        private var pageNumber = 0
        private var y = margin
        private val canvas get() = requireNotNull(page).canvas

        fun finish() {
            val current = page ?: return
            canvas.drawLine(margin.toFloat(), 798f, (pageWidth - margin).toFloat(), 798f, Paint().apply { color = pale })
            draw("$appName   •   $pageNumber", margin, 807, pageWidth - margin * 2, 9f, Color.DKGRAY)
            pdf.finishPage(current)
            page = null
        }

        private fun start() {
            finish()
            pageNumber++
            page = pdf.startPage(PdfDocument.PageInfo.Builder(pageWidth, pageHeight, pageNumber).create())
            y = margin
        }

        private fun ensure(needed: Int) {
            if (page == null || y + needed > 784) start()
        }

        private fun textLayout(text: String, width: Int, size: Float, color: Int, bold: Boolean, align: Layout.Alignment): StaticLayout {
            val paint = TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
                textSize = size
                this.color = color
                typeface = Typeface.create("sans-serif", if (bold) Typeface.BOLD else Typeface.NORMAL)
            }
            return StaticLayout.Builder.obtain(text, 0, text.length, paint, width).setAlignment(align).build()
        }

        private fun draw(text: String, x: Int, top: Int, width: Int, size: Float, color: Int, bold: Boolean = false): Int {
            val rendered = textLayout(text, width, size, color, bold, Layout.Alignment.ALIGN_NORMAL)
            canvas.save()
            canvas.translate(x.toFloat(), top.toFloat())
            rendered.draw(canvas)
            canvas.restore()
            return rendered.height
        }

        private fun line(label: String, value: String, emphasize: Boolean = false) {
            val width = pageWidth - margin * 2
            val left = textLayout(label, width * 3 / 5, 11f, if (emphasize) blue else Color.DKGRAY, emphasize, Layout.Alignment.ALIGN_NORMAL)
            val right = textLayout(value, width * 2 / 5, 11f, if (emphasize) blue else Color.BLACK, emphasize, Layout.Alignment.ALIGN_OPPOSITE)
            val height = maxOf(left.height, right.height) + 12
            ensure(height)
            canvas.save()
            canvas.translate(margin.toFloat(), (y + 4).toFloat())
            left.draw(canvas)
            canvas.translate((width * 3 / 5).toFloat(), 0f)
            right.draw(canvas)
            canvas.restore()
            y += height
            canvas.drawLine(margin.toFloat(), y.toFloat(), (pageWidth - margin).toFloat(), y.toFloat(), Paint().apply { color = pale })
        }

        private fun section(title: String) {
            ensure(52)
            y += 15
            y += draw(title, margin, y, pageWidth - margin * 2, 14f, blue, true) + 6
        }

        private fun rows(report: Map<String, Any>, key: String): List<List<String>> =
            (report[key] as? List<*>)?.mapNotNull { (it as? List<*>)?.map { value -> value.toString() } }.orEmpty()

        fun report(report: Map<String, Any>) {
            start()
            canvas.drawRect(margin.toFloat(), y.toFloat(), (pageWidth - margin).toFloat(), (y + 60).toFloat(), Paint().apply { color = pale })
            val business = report["business"].toString()
            val titleHeight = draw(business, margin + 12, y + 8, pageWidth - margin * 2 - 24, 20f, blue, true)
            draw(report["period"].toString(), margin + 12, y + titleHeight + 10, pageWidth - margin * 2 - 24, 12f, blue)
            y += maxOf(68, titleHeight + 45)
            rows(report, "person").forEach { line(it.getOrElse(0) { "" }, it.getOrElse(1) { "" }) }
            section(report["summaryTitle"].toString())
            rows(report, "summary").forEach { line(it.getOrElse(0) { "" }, it.getOrElse(1) { "" }) }
            section(report["payTitle"].toString())
            val payments = rows(report, "pay")
            payments.forEachIndexed { index, row ->
                line(row.getOrElse(0) { "" }, row.getOrElse(1) { "" }, index == payments.lastIndex)
            }
            section(report["detailTitle"].toString())
            rows(report, "details").forEach { row ->
                line(row.getOrElse(0) { "" }, row.drop(1).filter { it.isNotBlank() }.joinToString("  ·  "))
            }
        }
    }
}
