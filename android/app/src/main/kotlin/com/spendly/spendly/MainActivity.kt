package com.spendly.spendly

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.provider.OpenableColumns
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.security.MessageDigest

class MainActivity : FlutterActivity() {
    companion object {
        private const val CHANNEL = "com.spendly.spendly/saf_file_ops"
        private const val REQ_PICK_EXISTING = 9401
        private const val REQ_CREATE_DOCUMENT = 9402
    }

    private var pendingResult: MethodChannel.Result? = null
    private var pendingCreateBytes: ByteArray? = null
    private var pendingExpectedSha256: String? = null

    /** The engine can go on without this window, for local sync. */
    override fun provideFlutterEngine(context: Context): FlutterEngine = AppEngine.get(context)

    override fun onStart() {
        super.onStart()
        AppEngine.visible = true
    }

    override fun onStop() {
        super.onStop()
        if (AppEngine.window === this) AppEngine.visible = false
    }

    override fun onDestroy() {
        super.onDestroy()
        // A newer window may have taken over already.
        if (AppEngine.window === this) {
            AppEngine.window = null
            if (!isChangingConfigurations) AppEngine.release(applicationContext)
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        AppEngine.window = this
        AppUpdates.attach(this, flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call: MethodCall, result: MethodChannel.Result ->
                when (call.method) {
                    "pickExistingDocument" -> handlePickExisting(call, result)
                    "createDocumentAndWrite" -> handleCreateDocument(call, result)
                    "overwriteDocumentUri" -> handleOverwriteUri(call, result)
                    "readDocumentUri" -> handleReadUri(call, result)
                    else -> result.notImplemented()
                }
            }
    }

    private fun handlePickExisting(call: MethodCall, result: MethodChannel.Result) {
        if (pendingResult != null) {
            result.error("BUSY", "Another file picker operation is already active.", null)
            return
        }
        val mimeType = call.argument<String>("mimeType") ?: "*/*"
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = mimeType
            addFlags(
                Intent.FLAG_GRANT_READ_URI_PERMISSION or
                    Intent.FLAG_GRANT_WRITE_URI_PERMISSION or
                    Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION
            )
        }
        pendingResult = result
        @Suppress("DEPRECATION")
        startActivityForResult(intent, REQ_PICK_EXISTING)
    }

    private fun handleCreateDocument(call: MethodCall, result: MethodChannel.Result) {
        if (pendingResult != null) {
            result.error("BUSY", "Another file save operation is already active.", null)
            return
        }
        val fileName = call.argument<String>("fileName") ?: "Spendly_Backup.spendlybackup"
        val mimeType = call.argument<String>("mimeType") ?: "application/octet-stream"
        val bytes = call.argument<ByteArray>("bytes")
        val expectedSha = call.argument<String>("expectedSha256")
        if (bytes == null || bytes.isEmpty()) {
            result.error("INVALID_SOURCE", "Cannot save an empty file.", null)
            return
        }
        val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = mimeType
            putExtra(Intent.EXTRA_TITLE, fileName)
            addFlags(
                Intent.FLAG_GRANT_READ_URI_PERMISSION or
                    Intent.FLAG_GRANT_WRITE_URI_PERMISSION or
                    Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION
            )
        }
        pendingResult = result
        pendingCreateBytes = bytes
        pendingExpectedSha256 = expectedSha
        @Suppress("DEPRECATION")
        startActivityForResult(intent, REQ_CREATE_DOCUMENT)
    }

    private fun handleOverwriteUri(call: MethodCall, result: MethodChannel.Result) {
        val uriString = call.argument<String>("uri")
        val bytes = call.argument<ByteArray>("bytes")
        val expectedSha = call.argument<String>("expectedSha256")
        if (uriString.isNullOrBlank() || bytes == null || bytes.isEmpty()) {
            result.error("INVALID_SOURCE", "URI or replacement bytes are empty.", null)
            return
        }
        val uri = Uri.parse(uriString)
        writeAndVerifyUri(uri, bytes, expectedSha, result)
    }

    private fun handleReadUri(call: MethodCall, result: MethodChannel.Result) {
        val uriString = call.argument<String>("uri")
        if (uriString.isNullOrBlank()) {
            result.error("INVALID_SOURCE", "Missing document URI.", null)
            return
        }
        try {
            val uri = Uri.parse(uriString)
            val data = readAllBytes(uri)
            if (data.isEmpty()) {
                result.error("INVALID_SOURCE", "Selected document is empty (0 bytes).", null)
                return
            }
            result.success(
                mapOf(
                    "uri" to uri.toString(),
                    "displayName" to queryDisplayName(uri),
                    "sizeBytes" to data.size,
                    "bytes" to data
                )
            )
        } catch (e: SecurityException) {
            result.error("PERMISSION_DENIED", "Read permission denied for document: ${e.message}", null)
        } catch (e: Exception) {
            result.error("IO_ERROR", "Failed to read document: ${e.message}", null)
        }
    }

    @Deprecated("Uses Activity result for SAF picker without adding extra AndroidX dependencies")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != REQ_PICK_EXISTING && requestCode != REQ_CREATE_DOCUMENT) return

        val callback = pendingResult ?: return
        val bytesToWrite = pendingCreateBytes
        val expectedSha = pendingExpectedSha256
        pendingResult = null
        pendingCreateBytes = null
        pendingExpectedSha256 = null

        if (resultCode != Activity.RESULT_OK || data?.data == null) {
            callback.success(null) // User cancelled safely
            return
        }

        val uri = data.data!!
        tryTakePersistablePermission(uri, data.flags)

        if (requestCode == REQ_PICK_EXISTING) {
            try {
                val bytes = readAllBytes(uri)
                callback.success(
                    mapOf(
                        "uri" to uri.toString(),
                        "displayName" to queryDisplayName(uri),
                        "sizeBytes" to bytes.size,
                        "bytes" to bytes
                    )
                )
            } catch (e: SecurityException) {
                callback.error("PERMISSION_DENIED", "Permission denied reading document: ${e.message}", null)
            } catch (e: Exception) {
                callback.error("IO_ERROR", "Failed to read selected document: ${e.message}", null)
            }
        } else if (requestCode == REQ_CREATE_DOCUMENT) {
            if (bytesToWrite == null || bytesToWrite.isEmpty()) {
                callback.error("INVALID_SOURCE", "Replacement payload is empty.", null)
                return
            }
            writeAndVerifyUri(uri, bytesToWrite, expectedSha, callback)
        }
    }

    private fun tryTakePersistablePermission(uri: Uri, intentFlags: Int) {
        val takeFlags = intentFlags and
            (Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION)
        if (takeFlags != 0) {
            try {
                contentResolver.takePersistableUriPermission(uri, takeFlags)
            } catch (_: SecurityException) {
                // Some providers grant transient access only; handled cleanly on write.
            }
        }
    }

    private fun writeAndVerifyUri(
        uri: Uri,
        bytes: ByteArray,
        expectedSha256: String?,
        result: MethodChannel.Result
    ) {
        try {
            // "wt" truncates and overwrites cleanly; some providers only support "w"
            val out = try {
                contentResolver.openOutputStream(uri, "wt")
            } catch (_: Exception) {
                contentResolver.openOutputStream(uri, "w")
            }
            if (out == null) {
                result.error(
                    "PROVIDER_READ_ONLY",
                    "Storage provider does not support direct writing to this document.",
                    null
                )
                return
            }
            out.use { stream ->
                stream.write(bytes)
                stream.flush()
            }

            // Read-back verification: confirm exact size & SHA-256 on the written SAF document
            val written = readAllBytes(uri)
            val actualSha = sha256Hex(written)
            if (written.size != bytes.size ||
                (expectedSha256 != null && !actualSha.equals(expectedSha256, ignoreCase = true))
            ) {
                result.error(
                    "VERIFICATION_FAILED",
                    "Written SAF document failed size/SHA-256 verification (expected ${bytes.size} bytes, got ${written.size}).",
                    null
                )
                return
            }

            result.success(
                mapOf(
                    "uri" to uri.toString(),
                    "displayName" to queryDisplayName(uri),
                    "sizeBytes" to written.size,
                    "sha256" to actualSha
                )
            )
        } catch (e: SecurityException) {
            result.error(
                "PROVIDER_READ_ONLY",
                "This document provider does not allow direct overwrite or permission expired: ${e.message}",
                null
            )
        } catch (e: UnsupportedOperationException) {
            result.error(
                "PROVIDER_READ_ONLY",
                "This document provider does not support direct replacement: ${e.message}",
                null
            )
        } catch (e: Exception) {
            result.error("IO_ERROR", "Failed to write SAF document: ${e.message}", null)
        }
    }

    private fun readAllBytes(uri: Uri): ByteArray {
        val input = contentResolver.openInputStream(uri)
            ?: throw IllegalStateException("Could not open input stream for $uri")
        return input.use { stream ->
            val buffer = ByteArrayOutputStream()
            val chunk = ByteArray(16 * 1024)
            while (true) {
                val read = stream.read(chunk)
                if (read <= 0) break
                buffer.write(chunk, 0, read)
            }
            buffer.toByteArray()
        }
    }

    private fun queryDisplayName(uri: Uri): String {
        contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
            ?.use { cursor ->
                if (cursor.moveToFirst()) {
                    val idx = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                    if (idx >= 0) {
                        val name = cursor.getString(idx)
                        if (!name.isNullOrBlank()) return name
                    }
                }
            }
        return uri.lastPathSegment ?: "Spendly_Backup.spendlybackup"
    }

    private fun sha256Hex(bytes: ByteArray): String {
        val digest = MessageDigest.getInstance("SHA-256").digest(bytes)
        return digest.joinToString("") { "%02x".format(it) }
    }
}
