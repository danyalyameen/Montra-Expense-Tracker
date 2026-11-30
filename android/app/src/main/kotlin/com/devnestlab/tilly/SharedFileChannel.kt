package com.devnestlab.tilly

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.OpenableColumns
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/**
 * Statement files shared with Tilly ("Share" or "Open with" on an email
 * attachment or a downloaded file). The app takes the file and opens the
 * import screen with it. Files larger than [MAX_BYTES] are refused.
 */
class SharedFileChannel(private val activity: Activity, messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "tilly/shared_file")
    private var pending: Map<String, Any>? = null

    init {
        channel.setMethodCallHandler { call, result ->
            if (call.method == "take") {
                result.success(pending)
                pending = null
            } else {
                result.notImplemented()
            }
        }
    }

    /** Reads the file of [intent], if it carries one. True when it did. */
    fun handle(intent: Intent?, notify: Boolean): Boolean {
        val uri = uriOf(intent) ?: return false
        val file = read(uri) ?: return false
        pending = file
        if (notify) channel.invokeMethod("incoming", null)
        return true
    }

    private fun uriOf(intent: Intent?): Uri? {
        if (intent == null) return null
        return when (intent.action) {
            Intent.ACTION_VIEW -> intent.data?.takeIf { it.scheme == "content" || it.scheme == "file" }
            Intent.ACTION_SEND ->
                if (Build.VERSION.SDK_INT >= 33) {
                    intent.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
                } else {
                    @Suppress("DEPRECATION")
                    intent.getParcelableExtra(Intent.EXTRA_STREAM)
                }
            else -> null
        }
    }

    private fun read(uri: Uri): Map<String, Any>? = try {
        val resolver = activity.contentResolver
        var name = uri.lastPathSegment ?: "statement"
        resolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
            ?.use { c -> if (c.moveToFirst()) c.getString(0)?.let { name = it } }
        val bytes = resolver.openInputStream(uri)?.use { input ->
            val out = java.io.ByteArrayOutputStream()
            val buffer = ByteArray(64 * 1024)
            var total = 0
            while (true) {
                val n = input.read(buffer)
                if (n < 0) break
                total += n
                if (total > MAX_BYTES) return null
                out.write(buffer, 0, n)
            }
            out.toByteArray()
        } ?: return null
        mapOf("name" to name, "bytes" to bytes)
    } catch (e: Exception) {
        null
    }

    companion object {
        private const val MAX_BYTES = 25 * 1024 * 1024
    }
}
