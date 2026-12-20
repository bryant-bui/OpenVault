package io.openvault.app.share

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Matrix
import android.graphics.Paint
import android.graphics.RectF
import android.graphics.Typeface
import android.graphics.pdf.PdfDocument
import android.media.ExifInterface
import android.os.Bundle
import android.os.CancellationSignal
import android.os.ParcelFileDescriptor
import android.print.PageRange
import android.print.PrintAttributes
import android.print.PrintDocumentAdapter
import android.print.PrintDocumentInfo
import android.text.Layout
import android.text.StaticLayout
import android.text.TextPaint
import java.io.ByteArrayInputStream
import java.io.ByteArrayOutputStream
import java.io.FileOutputStream
import kotlin.math.max
import kotlin.math.min

enum class DocumentPrintKind { PDF, IMAGE, TEXT }

/**
 * Prints one decrypted Vault+ document from RAM. The adapter owns
 * its byte copy and zeroes it in [onFinish] (also when a newer
 * print or a Vault+ lock replaces it via [DocumentExport]).
 *
 * PDF bytes stream to the spooler unchanged. Images are decoded,
 * EXIF-rotated and fitted to one white page. Text/notes are
 * paginated with the system typeface (Vietnamese diacritics) into
 * an A4-style document honouring the chosen media size/margins.
 * Nothing is written to a file by OpenVault; once pages reach the
 * print spooler they are outside OpenVault's control.
 */
class DocumentPrintAdapter(
    private val bytes: ByteArray,
    private val kind: DocumentPrintKind,
    /** Known PDF page count; null = unknown (API 28-29, no memfd). */
    private val pdfPageCount: Int?,
) : PrintDocumentAdapter() {

    @Volatile
    private var wiped = false

    private var attributes: PrintAttributes? = null
    private var textLayout: StaticLayout? = null
    private var textPageStarts: List<Int> = emptyList()
    private var textPageWidth = 0
    private var textPageHeight = 0
    private var textMargin = 0

    /** Zeroes the owned copy. Idempotent; safe from any thread. */
    fun wipe() {
        if (!wiped) {
            wiped = true
            bytes.fill(0)
        }
        textLayout = null
        textPageStarts = emptyList()
    }

    override fun onFinish() {
        DocumentExport.onPrintFinished(this)
        wipe()
    }

    override fun onLayout(
        oldAttributes: PrintAttributes?,
        newAttributes: PrintAttributes,
        cancellationSignal: CancellationSignal?,
        callback: LayoutResultCallback,
        extras: Bundle?,
    ) {
        if (wiped) {
            callback.onLayoutFailed(null)
            return
        }
        if (cancellationSignal?.isCanceled == true) {
            callback.onLayoutCancelled()
            return
        }
        attributes = newAttributes
        val pageCount = when (kind) {
            DocumentPrintKind.PDF ->
                pdfPageCount ?: PrintDocumentInfo.PAGE_COUNT_UNKNOWN
            DocumentPrintKind.IMAGE -> 1
            DocumentPrintKind.TEXT -> {
                if (!layoutText(newAttributes)) {
                    callback.onLayoutFailed(null)
                    return
                }
                textPageStarts.size.coerceAtLeast(1)
            }
        }
        val info = PrintDocumentInfo.Builder(JOB_NAME)
            .setContentType(
                when (kind) {
                    DocumentPrintKind.IMAGE ->
                        PrintDocumentInfo.CONTENT_TYPE_PHOTO
                    else -> PrintDocumentInfo.CONTENT_TYPE_DOCUMENT
                },
            )
            .setPageCount(pageCount)
            .build()
        callback.onLayoutFinished(info, oldAttributes != newAttributes)
    }

    override fun onWrite(
        pages: Array<out PageRange>,
        destination: ParcelFileDescriptor,
        cancellationSignal: CancellationSignal?,
        callback: WriteResultCallback,
    ) {
        if (wiped) {
            callback.onWriteFailed(null)
            return
        }
        try {
            val output: ByteArray? = when (kind) {
                // Stream the decrypted PDF unchanged. The spooler
                // receives the whole document; a page-range choice
                // in the print UI is not extracted page-by-page.
                DocumentPrintKind.PDF -> null
                DocumentPrintKind.IMAGE -> renderImagePdf()
                DocumentPrintKind.TEXT -> renderTextPdf()
            }
            if (cancellationSignal?.isCanceled == true) {
                output?.fill(0)
                callback.onWriteCancelled()
                return
            }
            FileOutputStream(destination.fileDescriptor).use { stream ->
                if (output != null) {
                    try {
                        stream.write(output)
                    } finally {
                        output.fill(0)
                    }
                } else {
                    stream.write(bytes)
                }
                stream.flush()
            }
            callback.onWriteFinished(arrayOf(PageRange.ALL_PAGES))
        } catch (e: Exception) {
            // Never log document content or names here.
            callback.onWriteFailed(null)
        }
    }

    // --- page geometry (PDF points, 1/72 inch) ---

    private fun pageSize(attrs: PrintAttributes?): Pair<Int, Int> {
        val media = attrs?.mediaSize
        if (media != null && media.widthMils > 0 && media.heightMils > 0) {
            return Pair(
                (media.widthMils * 72 / 1000).coerceAtLeast(72),
                (media.heightMils * 72 / 1000).coerceAtLeast(72),
            )
        }
        return Pair(A4_WIDTH_PT, A4_HEIGHT_PT)
    }

    private fun margin(attrs: PrintAttributes?): Int {
        val minMargins = attrs?.minMargins
        val mils = if (minMargins != null) {
            max(
                max(minMargins.leftMils, minMargins.rightMils),
                max(minMargins.topMils, minMargins.bottomMils),
            )
        } else {
            0
        }
        // At least ~12.7mm; honour larger printer minimums.
        return max(36, mils * 72 / 1000)
    }

    // --- image ---

    private fun renderImagePdf(): ByteArray {
        val bitmap = decodeImage(bytes)
            ?: throw IllegalStateException("print_decode_failed")
        try {
            val (pageWidth, pageHeight) = pageSize(attributes)
            val margin = margin(attributes)
            val contentWidth = (pageWidth - margin * 2).coerceAtLeast(1)
            val contentHeight = (pageHeight - margin * 2).coerceAtLeast(1)
            val scale = min(
                contentWidth.toFloat() / bitmap.width,
                contentHeight.toFloat() / bitmap.height,
            )
            val drawWidth = bitmap.width * scale
            val drawHeight = bitmap.height * scale
            val left = margin + (contentWidth - drawWidth) / 2f
            val top = margin + (contentHeight - drawHeight) / 2f

            val document = PdfDocument()
            try {
                val page = document.startPage(
                    PdfDocument.PageInfo.Builder(pageWidth, pageHeight, 1)
                        .create(),
                )
                val canvas: Canvas = page.canvas
                canvas.drawColor(Color.WHITE)
                canvas.drawBitmap(
                    bitmap,
                    null,
                    RectF(left, top, left + drawWidth, top + drawHeight),
                    Paint(Paint.FILTER_BITMAP_FLAG),
                )
                document.finishPage(page)
                val out = ByteArrayOutputStream()
                document.writeTo(out)
                return out.toByteArray()
            } finally {
                document.close()
            }
        } finally {
            bitmap.recycle()
        }
    }

    companion object {
        /** Generic on purpose: never the document title. */
        const val JOB_NAME = "OpenVault document"

        private const val A4_WIDTH_PT = 595
        private const val A4_HEIGHT_PT = 842
        private const val MAX_IMAGE_DIMENSION = 4096
        private const val MAX_IMAGE_PIXELS = 24_000_000L

        /**
         * Decodes (first frame for GIF) with downsampling for very
         * large images and applies EXIF orientation. Returns null
         * when the platform codec cannot decode the bytes (e.g.
         * HEIC/WebP variants on some devices) so callers can fail
         * cleanly instead of printing a blank page.
         */
        fun decodeImage(bytes: ByteArray): Bitmap? {
            val bounds = BitmapFactory.Options().apply {
                inJustDecodeBounds = true
            }
            BitmapFactory.decodeByteArray(bytes, 0, bytes.size, bounds)
            if (bounds.outWidth <= 0 || bounds.outHeight <= 0) return null
            var sample = 1
            while (
                bounds.outWidth / sample > MAX_IMAGE_DIMENSION ||
                bounds.outHeight / sample > MAX_IMAGE_DIMENSION ||
                (bounds.outWidth / sample).toLong() *
                (bounds.outHeight / sample) > MAX_IMAGE_PIXELS
            ) {
                sample *= 2
            }
            val options = BitmapFactory.Options().apply {
                inSampleSize = sample
            }
            val decoded = BitmapFactory.decodeByteArray(
                bytes,
                0,
                bytes.size,
                options,
            ) ?: return null
            return applyExifOrientation(bytes, decoded)
        }

        private fun applyExifOrientation(
            bytes: ByteArray,
            bitmap: Bitmap,
        ): Bitmap {
            val orientation = try {
                ExifInterface(ByteArrayInputStream(bytes)).getAttributeInt(
                    ExifInterface.TAG_ORIENTATION,
                    ExifInterface.ORIENTATION_NORMAL,
                )
            } catch (e: Exception) {
                ExifInterface.ORIENTATION_NORMAL
            }
            val matrix = Matrix()
            when (orientation) {
                ExifInterface.ORIENTATION_FLIP_HORIZONTAL ->
                    matrix.postScale(-1f, 1f)
                ExifInterface.ORIENTATION_ROTATE_180 ->
                    matrix.postRotate(180f)
                ExifInterface.ORIENTATION_FLIP_VERTICAL ->
                    matrix.postScale(1f, -1f)
                ExifInterface.ORIENTATION_TRANSPOSE -> {
                    matrix.postRotate(90f)
                    matrix.postScale(-1f, 1f)
                }
                ExifInterface.ORIENTATION_ROTATE_90 ->
                    matrix.postRotate(90f)
                ExifInterface.ORIENTATION_TRANSVERSE -> {
                    matrix.postRotate(270f)
                    matrix.postScale(-1f, 1f)
                }
                ExifInterface.ORIENTATION_ROTATE_270 ->
                    matrix.postRotate(270f)
                else -> return bitmap
            }
            return try {
                val rotated = Bitmap.createBitmap(
                    bitmap,
                    0,
                    0,
                    bitmap.width,
                    bitmap.height,
                    matrix,
                    true,
                )
                if (rotated !== bitmap) bitmap.recycle()
                rotated
            } catch (e: Exception) {
                bitmap
            }
        }
    }

    // --- text ---

    private fun layoutText(attrs: PrintAttributes): Boolean {
        return try {
            val (pageWidth, pageHeight) = pageSize(attrs)
            val margin = margin(attrs)
            val contentWidth = (pageWidth - margin * 2).coerceAtLeast(1)
            val contentHeight = (pageHeight - margin * 2).coerceAtLeast(1)
            val text = String(bytes, Charsets.UTF_8)
            val paint = TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
                color = Color.BLACK
                textSize = 11f
                typeface = Typeface.DEFAULT
            }
            val layout = StaticLayout.Builder
                .obtain(text, 0, text.length, paint, contentWidth)
                .setAlignment(Layout.Alignment.ALIGN_NORMAL)
                .setLineSpacing(0f, 1.25f)
                .setIncludePad(false)
                .build()
            // Split into pages at line boundaries.
            val starts = mutableListOf(0)
            var pageStartY = 0
            for (line in 0 until layout.lineCount) {
                val lineBottom = layout.getLineBottom(line)
                if (lineBottom - pageStartY > contentHeight &&
                    layout.getLineTop(line) > pageStartY
                ) {
                    starts.add(layout.getLineTop(line))
                    pageStartY = layout.getLineTop(line)
                }
            }
            textLayout = layout
            textPageStarts = starts
            textPageWidth = pageWidth
            textPageHeight = pageHeight
            textMargin = margin
            true
        } catch (e: Exception) {
            false
        }
    }

    private fun renderTextPdf(): ByteArray {
        val layout = textLayout
            ?: throw IllegalStateException("print_layout_failed")
        val document = PdfDocument()
        try {
            val starts = textPageStarts.ifEmpty { listOf(0) }
            for ((index, startY) in starts.withIndex()) {
                val endY = starts.getOrNull(index + 1) ?: layout.height
                val page = document.startPage(
                    PdfDocument.PageInfo.Builder(
                        textPageWidth,
                        textPageHeight,
                        index + 1,
                    ).create(),
                )
                val canvas: Canvas = page.canvas
                canvas.drawColor(Color.WHITE)
                canvas.save()
                canvas.translate(textMargin.toFloat(), textMargin.toFloat())
                canvas.clipRect(
                    0f,
                    0f,
                    (textPageWidth - textMargin * 2).toFloat(),
                    (endY - startY).toFloat(),
                )
                canvas.translate(0f, -startY.toFloat())
                layout.draw(canvas)
                canvas.restore()
                document.finishPage(page)
            }
            val out = ByteArrayOutputStream()
            document.writeTo(out)
            return out.toByteArray()
        } finally {
            document.close()
        }
    }
}
