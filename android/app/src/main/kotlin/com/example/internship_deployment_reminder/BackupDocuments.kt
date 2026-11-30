package com.example.internship_deployment_reminder

import android.app.Activity
import android.content.Intent
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.InputStream

/** User-selected documents only: no broad storage permission or app-cache copies. */
internal class BackupDocuments(private val activity: Activity) {
    private var pending: MethodChannel.Result? = null
    private var bytesToSave: ByteArray? = null
    private val maxBytes = 24 * 1024 * 1024 + 54
    private val saveCode = 44041
    private val openCode = 44042

    fun save(bytes: ByteArray, filename: String, result: MethodChannel.Result) {
        if (bytes.size !in 55..maxBytes) {
            result.error("backup_file", "Invalid backup size.", null)
            return
        }
        launch(Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = "application/octet-stream"
            putExtra(Intent.EXTRA_TITLE, filename)
        }, saveCode, result, bytes)
    }

    fun choose(result: MethodChannel.Result) {
        launch(Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = "*/*"
        }, openCode, result)
    }

    private fun launch(intent: Intent, code: Int, result: MethodChannel.Result, bytes: ByteArray? = null) {
        if (pending != null) {
            result.error("backup_file", "A file chooser is already open.", null)
            return
        }
        pending = result
        bytesToSave = bytes
        try {
            activity.startActivityForResult(intent, code)
        } catch (_: Exception) {
            pending = null
            bytesToSave = null
            result.error("backup_file", "Could not open the file chooser.", null)
        }
    }

    fun onActivityResult(code: Int, resultCode: Int, data: Intent?): Boolean {
        if (code != saveCode && code != openCode) return false
        val result = pending ?: return true
        val output = bytesToSave
        pending = null
        bytesToSave = null
        if (resultCode != Activity.RESULT_OK) {
            result.success(null)
            return true
        }
        val uri = data?.data
        if (uri == null) {
            result.error("backup_file", "No document was selected.", null)
            return true
        }
        Thread {
            try {
                val resolver = activity.contentResolver
                val value: Any = if (code == saveCode) {
                    val bytes = requireNotNull(output)
                    requireNotNull(resolver.openOutputStream(uri, "wt")).use {
                        it.write(bytes)
                        it.flush()
                    }
                    // Never report success until the selected document reads back correctly.
                    val saved = requireNotNull(resolver.openInputStream(uri)).use { readBounded(it) }
                    check(saved.contentEquals(bytes))
                    true
                } else {
                    requireNotNull(resolver.openInputStream(uri)).use { readBounded(it) }
                }
                activity.runOnUiThread { result.success(value) }
            } catch (_: Exception) {
                activity.runOnUiThread {
                    result.error("backup_file", "Could not read or verify the backup document.", null)
                }
            }
        }.start()
        return true
    }

    private fun readBounded(input: InputStream): ByteArray {
        val output = ByteArrayOutputStream()
        val buffer = ByteArray(8192)
        while (true) {
            val count = input.read(buffer)
            if (count == -1) break
            require(output.size() + count <= maxBytes) { "Backup exceeds size limit." }
            output.write(buffer, 0, count)
        }
        return output.toByteArray()
    }
}
