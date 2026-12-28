package com.smartexam.grader.smart_exam_grader

import android.content.Intent
import android.net.Uri
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    private val emailChannel = "smart_exam_grader/email"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, emailChannel)
            .setMethodCallHandler { call, result ->
                if (call.method == "sendEmail") {
                    val to = call.argument<String>("to") ?: ""
                    val subject = call.argument<String>("subject") ?: ""
                    val body = call.argument<String>("body") ?: ""
                    val attachmentPath = call.argument<String>("attachmentPath")

                    try {
                        val launched = launchEmailIntent(to, subject, body, attachmentPath)
                        result.success(launched)
                    } catch (e: Exception) {
                        result.success(false)
                    }
                } else if (call.method == "openUrl") {
                    val url = call.argument<String>("url") ?: ""
                    try {
                        val intent = Intent(Intent.ACTION_VIEW, Uri.parse(url)).apply {
                            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        }
                        startActivity(intent)
                        result.success(true)
                    } catch (e: Exception) {
                        result.success(false)
                    }
                } else {
                    result.notImplemented()
                }
            }
    }

    private fun launchEmailIntent(
        to: String,
        subject: String,
        body: String,
        attachmentPath: String?,
    ): Boolean {
        val emailSelector = Intent(Intent.ACTION_SENDTO).apply {
            data = Uri.parse("mailto:")
        }

        val sendIntent = Intent(Intent.ACTION_SEND).apply {
            if (to.isNotBlank()) {
                putExtra(Intent.EXTRA_EMAIL, arrayOf(to.trim()))
            }
            putExtra(Intent.EXTRA_SUBJECT, subject)
            putExtra(Intent.EXTRA_TEXT, body)
            selector = emailSelector

            if (!attachmentPath.isNullOrBlank()) {
                val file = File(attachmentPath)
                if (file.exists()) {
                    val uri = FileProvider.getUriForFile(
                        this@MainActivity,
                        "${applicationContext.packageName}.emailfileprovider",
                        file,
                    )
                    putExtra(Intent.EXTRA_STREAM, uri)
                    addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                }
            }
        }

        return try {
            startActivity(Intent.createChooser(sendIntent, "إرسال عبر البريد الإلكتروني"))
            true
        } catch (_: Exception) {
            false
        }
    }
}
