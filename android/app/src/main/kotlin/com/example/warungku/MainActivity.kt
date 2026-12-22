package com.example.warungku

import android.content.Intent
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "warungku/export",
        ).setMethodCallHandler { call, result ->
            if (call.method != "shareFile") {
                result.notImplemented()
                return@setMethodCallHandler
            }

            try {
                val bytes = call.argument<ByteArray>("bytes")
                    ?: throw IllegalArgumentException("Data file tidak tersedia")
                val fileName = call.argument<String>("fileName")
                    ?: throw IllegalArgumentException("Nama file tidak tersedia")
                val mimeType = call.argument<String>("mimeType") ?: "*/*"
                val subject = call.argument<String>("subject") ?: "Laporan Warungku"
                val text = call.argument<String>("text") ?: ""

                val exportDirectory = File(cacheDir, "exports").apply {
                    if (!exists()) mkdirs()
                }
                val exportFile = File(exportDirectory, fileName)
                exportFile.writeBytes(bytes)

                val uri = FileProvider.getUriForFile(
                    this,
                    "$packageName.fileprovider",
                    exportFile,
                )
                val shareIntent = Intent(Intent.ACTION_SEND).apply {
                    type = mimeType
                    putExtra(Intent.EXTRA_STREAM, uri)
                    putExtra(Intent.EXTRA_SUBJECT, subject)
                    putExtra(Intent.EXTRA_TEXT, text)
                    addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                }

                startActivity(
                    Intent.createChooser(shareIntent, "Bagikan laporan"),
                )
                result.success(null)
            } catch (error: Exception) {
                result.error(
                    "share_failed",
                    error.message ?: "Gagal membagikan laporan",
                    null,
                )
            }
        }
    }
}
