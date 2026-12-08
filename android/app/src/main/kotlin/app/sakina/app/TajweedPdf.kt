package app.sakina.app

import android.graphics.Bitmap
import android.graphics.Color
import android.graphics.pdf.PdfRenderer
import android.os.ParcelFileDescriptor
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import kotlin.math.roundToInt

internal object TajweedPdf {
    fun register(messenger: BinaryMessenger, cacheDir: File, downloadDir: File) {
        MethodChannel(
            messenger, "sakina/tajweed_pdf", io.flutter.plugin.common.StandardMethodCodec.INSTANCE,
            messenger.makeBackgroundTaskQueue()
        ).setMethodCallHandler { call, result ->
            if (call.method != "page") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            try {
                val file = File(requireNotNull(call.argument<String>("path"))).canonicalFile
                val path = file.toPath()
                require(path.startsWith(cacheDir.canonicalFile.toPath()) ||
                    path.startsWith(downloadDir.canonicalFile.toPath()))
                val index = requireNotNull(call.argument<Int>("page"))
                ParcelFileDescriptor.open(file, ParcelFileDescriptor.MODE_READ_ONLY).use { fd ->
                    PdfRenderer(fd).use { pdf ->
                        require(index in 0 until pdf.pageCount)
                        pdf.openPage(index).use { page ->
                            val scale = 2100.0 / maxOf(page.width, page.height)
                            val bitmap = Bitmap.createBitmap(
                                (page.width * scale).roundToInt().coerceAtLeast(1),
                                (page.height * scale).roundToInt().coerceAtLeast(1),
                                Bitmap.Config.ARGB_8888,
                            )
                            try {
                                bitmap.eraseColor(Color.WHITE)
                                page.render(bitmap, null, null, PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)
                                val bytes = ByteArrayOutputStream()
                                bitmap.compress(Bitmap.CompressFormat.PNG, 100, bytes)
                                result.success(mapOf("pages" to pdf.pageCount, "image" to bytes.toByteArray()))
                            } finally {
                                bitmap.recycle()
                            }
                        }
                    }
                }
            } catch (_: Exception) {
                result.error("pdf_page", "Could not render the PDF page.", null)
            }
        }
    }
}
