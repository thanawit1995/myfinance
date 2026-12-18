package com.myfinance.myfinance

import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream

class MainActivity : FlutterFragmentActivity() {
    private val channelName = "com.myfinance.myfinance/share_intent"
    private var methodChannel: MethodChannel? = null
    private var pendingSharedImage: Map<String, String>? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        extractSharedImageIntent(intent, notifyLive = false)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        extractSharedImageIntent(intent, notifyLive = true)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        methodChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName).also { ch ->
            ch.setMethodCallHandler { call, result ->
                if (call.method == "consumeInitialSharedImage") {
                    result.success(pendingSharedImage)
                    pendingSharedImage = null
                } else {
                    result.notImplemented()
                }
            }
        }
    }

    private fun extractSharedImageIntent(intent: Intent?, notifyLive: Boolean) {
        if (intent == null) return
        if (intent.action != Intent.ACTION_SEND) return
        val type = intent.type ?: ""
        if (!type.startsWith("image/")) return

        val uri: Uri? = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            intent.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
        } else {
            @Suppress("DEPRECATION")
            intent.getParcelableExtra(Intent.EXTRA_STREAM)
        }
        if (uri == null) return

        val copied = copyUriToTempCache(uri, type) ?: return
        if (notifyLive && methodChannel != null) {
            methodChannel?.invokeMethod("onSharedImage", copied)
        } else {
            pendingSharedImage = copied
        }
    }

    private fun copyUriToTempCache(uri: Uri, fallbackMime: String): Map<String, String>? {
        return try {
            val resolvedMime = contentResolver.getType(uri) ?: fallbackMime
            val outFile = File(cacheDir, "shared_slip_${System.currentTimeMillis()}.img")
            val maxBytes = 15L * 1024L * 1024L // 15 MB safety limit
            var totalBytes = 0L

            contentResolver.openInputStream(uri)?.use { input ->
                FileOutputStream(outFile).use { output ->
                    val buffer = ByteArray(8192)
                    while (true) {
                        val read = input.read(buffer)
                        if (read <= 0) break
                        totalBytes += read
                        if (totalBytes > maxBytes) {
                            outFile.delete()
                            return null
                        }
                        output.write(buffer, 0, read)
                    }
                }
            } ?: return null

            if (totalBytes <= 0L) {
                outFile.delete()
                return null
            }

            mapOf(
                "path" to outFile.absolutePath,
                "mimeType" to resolvedMime,
            )
        } catch (_: Exception) {
            null
        }
    }
}
