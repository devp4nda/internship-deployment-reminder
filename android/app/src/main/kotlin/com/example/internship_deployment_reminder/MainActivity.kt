package com.example.internship_deployment_reminder

import android.content.Intent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val backupDocuments by lazy { BackupDocuments(this) }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (!backupDocuments.onActivityResult(requestCode, resultCode, data)) {
            super.onActivityResult(requestCode, resultCode, data)
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "internship/backup_crypto")
            .setMethodCallHandler { call, result ->
                if (call.method == "save") {
                    val bytes = call.argument<ByteArray>("bytes")
                    val filename = call.argument<String>("filename")
                    if (bytes == null || filename == null) {
                        result.error("backup_file", "Invalid document request.", null)
                    } else {
                        backupDocuments.save(bytes, filename, result)
                    }
                    return@setMethodCallHandler
                }
                if (call.method == "choose") {
                    backupDocuments.choose(result)
                    return@setMethodCallHandler
                }
                if (call.method != "encrypt" && call.method != "decrypt") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                Thread {
                    try {
                        val bytes = requireNotNull(call.argument<ByteArray>("bytes"))
                        val password = requireNotNull(call.argument<String>("password"))
                        val output = if (call.method == "encrypt") {
                            BackupCrypto.encrypt(bytes, password)
                        } else {
                            BackupCrypto.decrypt(bytes, password)
                        }
                        runOnUiThread { result.success(output) }
                    } catch (_: Exception) {
                        // Never send plaintext, passwords, or provider diagnostics to logs/UI.
                        runOnUiThread { result.error("backup_crypto", "Could not process backup.", null) }
                    }
                }.start()
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "internship/deployment_reminders")
            .setMethodCallHandler { call, result ->
                if (call.method != "configure" && call.method != "snooze") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                Thread {
                    try {
                        val count = if (call.method == "configure") {
                            DeploymentReminderReceiver.configure(applicationContext)
                        } else {
                            DeploymentReminderReceiver.snooze(applicationContext,
                                call.argument<String>("kind") ?: "morning",
                                call.argument<String>("plan") ?: "",
                                call.argument<Int>("minutes") ?: 60)
                            0
                        }
                        runOnUiThread { result.success(count) }
                    } catch (error: Exception) {
                        runOnUiThread { result.error("reminder_setup", error.message, null) }
                    }
                }.start()
            }
    }
}
