package com.nexory.garage

import android.content.ActivityNotFoundException
import android.content.ClipData
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

/** Own subclass so it cannot clash with the FileProviders plugins declare. */
class BillFileProvider : FileProvider()

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Called by ContactActions.whatsappPdf (lib/utils/contact_actions.dart).
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.nexory.garage/whatsapp")
            .setMethodCallHandler { call, result ->
                if (call.method != "sendPdf") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                try {
                    result.success(
                        sendPdf(
                            phone = call.argument<String>("phone")!!,
                            message = call.argument<String>("message")!!,
                            fileName = call.argument<String>("fileName")!!,
                            bytes = call.argument<ByteArray>("bytes")!!,
                        )
                    )
                } catch (e: Exception) {
                    result.error("send_failed", e.message, null)
                }
            }
    }

    /** Opens the chat with [phone] with the PDF attached; false if WhatsApp is not installed. */
    private fun sendPdf(phone: String, message: String, fileName: String, bytes: ByteArray): Boolean {
        val installed = listOf("com.whatsapp", "com.whatsapp.w4b").filter(::isInstalled)
        if (installed.isEmpty()) return false

        val uri = writeToCache(fileName, bytes)
        val intents = installed.map { app ->
            grantUriPermission(app, uri, Intent.FLAG_GRANT_READ_URI_PERMISSION)
            Intent(Intent.ACTION_SEND).apply {
                type = "application/pdf"
                setPackage(app)
                putExtra(Intent.EXTRA_STREAM, uri)
                putExtra(Intent.EXTRA_TEXT, message)
                // Not a documented extra: it opens this customer's chat. If WhatsApp
                // ever drops it, its own contact picker shows instead.
                if (phone.isNotEmpty()) putExtra("jid", "$phone@s.whatsapp.net")
                clipData = ClipData.newRawUri(fileName, uri)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
        }
        // Garages often have both WhatsApp and WhatsApp Business: let them choose.
        val intent = if (intents.size == 1) intents.first() else
            Intent.createChooser(intents.last(), null)
                .putExtra(Intent.EXTRA_INITIAL_INTENTS, arrayOf(intents.first()))
        return try {
            startActivity(intent)
            true
        } catch (_: ActivityNotFoundException) {
            false
        }
    }

    private fun writeToCache(fileName: String, bytes: ByteArray): Uri {
        val dir = File(cacheDir, "bills").apply { mkdirs() }
        // WhatsApp may still be reading the last one, so only clear old files.
        val dayAgo = System.currentTimeMillis() - 24 * 60 * 60 * 1000
        dir.listFiles()?.filter { it.lastModified() < dayAgo }?.forEach { it.delete() }
        val file = File(dir, File(fileName).name)
        file.writeBytes(bytes)
        return FileProvider.getUriForFile(this, "$packageName.bills", file)
    }

    private fun isInstalled(app: String): Boolean = try {
        packageManager.getPackageInfo(app, 0)
        true
    } catch (_: PackageManager.NameNotFoundException) {
        false
    }
}
