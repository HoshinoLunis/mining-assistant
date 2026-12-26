package dev.mineraltools.mining_assistant

import android.app.Activity
import android.content.ClipData
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Environment
import android.provider.OpenableColumns
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.IOException
import java.util.ArrayDeque
import java.util.UUID
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private data class DocumentRequest(
        val code: Int,
        val result: MethodChannel.Result,
        val bytes: ByteArray? = null,
        val suggestedName: String? = null,
    )

    private class FormulaIoException(val code: String, message: String) : IOException(message)

    private val io = Executors.newSingleThreadExecutor()
    private var updateChannel: MethodChannel? = null
    private var channel: MethodChannel? = null
    private var documentRequest: DocumentRequest? = null
    private var dartReady = false
    private var externalReads = 0
    private val initialImports = ArrayDeque<Map<String, Any>>()

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "dev.mineraltools.mining_assistant/formula_io",
        ).also { it.setMethodCallHandler(::onFormulaMethod) }
        updateChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "dev.mineraltools.mining_assistant/app_update",
        ).also { it.setMethodCallHandler(::onUpdateMethod) }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        updateChannel?.setMethodCallHandler(null)
        updateChannel = null
        channel?.setMethodCallHandler(null)
        channel = null
        dartReady = false
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (savedInstanceState == null) receiveExternalIntent(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        receiveExternalIntent(intent)
    }

    override fun onDestroy() {
        documentRequest?.result?.error("activity_closed", "文件操作已中断，请重试。", null)
        documentRequest = null
        initialImports.clear()
        io.shutdownNow()
        super.onDestroy()
    }

    @Suppress("DEPRECATION")
    private fun onUpdateMethod(call: MethodCall, result: MethodChannel.Result) {
        try {
            when (call.method) {
                "getEnvironment" -> {
                    val info = packageManager.getPackageInfo(packageName, 0)
                    val root = File(cacheDir, "app_updates")
                    if (!root.isDirectory && !root.mkdirs()) {
                        throw IOException("Cannot create update cache")
                    }
                    result.success(mapOf(
                        "versionName" to info.versionName,
                        "versionCode" to if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                            info.longVersionCode
                        } else {
                            info.versionCode.toLong()
                        },
                        "supportedAbis" to Build.SUPPORTED_ABIS.toList(),
                        "updateCacheDir" to root.absolutePath,
                    ))
                }
                "canRequestPackageInstalls" -> result.success(canInstallUpdates())
                "openInstallPermissionSettings" -> {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                        startActivity(Intent(
                            Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                            Uri.fromParts("package", packageName, null),
                        ))
                    }
                    result.success(null)
                }
                "installApk" -> {
                    if (!canInstallUpdates()) {
                        result.error("install_permission", "请先允许此应用安装未知来源应用。", null)
                        return
                    }
                    val path = call.argument<String>("filePath")
                        ?: throw IllegalArgumentException("Missing APK path")
                    val root = File(cacheDir.canonicalFile, "app_updates")
                    val apk = File(path).canonicalFile
                    if (root.canonicalFile != root ||
                        !apk.path.startsWith(root.path + File.separator) ||
                        !apk.name.endsWith(".apk", ignoreCase = true) || !apk.isFile) {
                        result.error("invalid_apk_path", "安装包必须是更新缓存目录内的 APK 文件。", null)
                        return
                    }
                    val uri = FileProvider.getUriForFile(this, "$packageName.fileprovider", apk)
                    startActivity(Intent(Intent.ACTION_VIEW).apply {
                        setDataAndType(uri, "application/vnd.android.package-archive")
                        addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
                    })
                    result.success(null)
                }
                "openExternalUrl" -> {
                    val raw = call.argument<String>("url").orEmpty()
                    val url = Uri.parse(raw)
                    if ((url.scheme != "https" && url.scheme != "http") || url.host.isNullOrBlank()) {
                        result.error("invalid_url", "仅支持 HTTP 或 HTTPS 下载页面。", null)
                        return
                    }
                    startActivity(Intent(Intent.ACTION_VIEW, url).addCategory(Intent.CATEGORY_BROWSABLE))
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        } catch (_: Exception) {
            result.error("update_action_failed", "无法完成系统更新操作，请重试。", null)
        }
    }

    private fun canInstallUpdates(): Boolean =
        Build.VERSION.SDK_INT < Build.VERSION_CODES.O || packageManager.canRequestPackageInstalls()

    private fun onFormulaMethod(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "shareFormulaFile" -> {
                val bytes = checkedBytes(call, result) ?: return
                shareFormula(safeFileName(call.argument<String>("fileName")), bytes, result)
            }
            "saveFormulaFile" -> {
                if (documentRequest != null) return busy(result)
                val bytes = checkedBytes(call, result) ?: return
                val name = safeFileName(call.argument<String>("suggestedFileName"))
                val picker = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                    addCategory(Intent.CATEGORY_OPENABLE)
                    type = BINARY_MIME
                    putExtra(Intent.EXTRA_TITLE, name)
                }
                launchDocument(picker, DocumentRequest(SAVE_DOCUMENT, result, bytes, name))
            }
            "shareExportFile" -> {
                val bytes = checkedBytes(call, result) ?: return
                val ext = allowedExportExtension(call.argument<String>("fileName"))
                val mime = safeExportMime(call.argument<String>("mimeType"), ext)
                val name = safeExportFileName(call.argument<String>("fileName"), ext)
                val title = call.argument<String>("chooserTitle")?.takeIf { it.isNotBlank() } ?: "分享文件"
                shareFile(name, bytes, mime, title, result)
            }
            "saveExportFile" -> {
                if (documentRequest != null) return busy(result)
                val bytes = checkedBytes(call, result) ?: return
                val rawExt = call.argument<String>("extension")?.lowercase()
                val ext = if (rawExt == XLSX_EXTENSION || rawExt == EXTENSION) rawExt else EXTENSION
                val mime = safeExportMime(call.argument<String>("mimeType"), ext)
                val name = safeExportFileName(call.argument<String>("suggestedFileName"), ext)
                val picker = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                    addCategory(Intent.CATEGORY_OPENABLE)
                    type = mime
                    putExtra(Intent.EXTRA_TITLE, name)
                }
                launchDocument(picker, DocumentRequest(SAVE_DOCUMENT, result, bytes, name))
            }
            "pickFormulaFile" -> {
                if (documentRequest != null) return busy(result)
                val picker = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                    addCategory(Intent.CATEGORY_OPENABLE)
                    type = "*/*"
                }
                launchDocument(picker, DocumentRequest(OPEN_DOCUMENT, result))
            }
            "consumeInitialImportFile" -> {
                dartReady = true
                result.success(initialImports.pollFirst())
                while (initialImports.isNotEmpty()) deliverExternal(initialImports.removeFirst())
            }
            else -> result.notImplemented()
        }
    }

    private fun busy(result: MethodChannel.Result) {
        result.error("document_busy", "已有文件选择操作正在进行。", null)
    }

    private fun checkedBytes(call: MethodCall, result: MethodChannel.Result): ByteArray? {
        val bytes = call.argument<ByteArray>("bytes")
        return when {
            bytes == null || bytes.isEmpty() -> {
                result.error("invalid_bytes", "没有可导出的公式文件内容。", null)
                null
            }
            bytes.size > MAX_FILE_BYTES -> {
                result.error("file_too_large", TOO_LARGE_MESSAGE, null)
                null
            }
            else -> bytes
        }
    }

    private fun shareFormula(name: String, bytes: ByteArray, result: MethodChannel.Result) =
        shareFile(name, bytes, BINARY_MIME, "分享公式文件", result)

    private fun shareFile(
        name: String,
        bytes: ByteArray,
        mimeType: String,
        chooserTitle: String,
        result: MethodChannel.Result,
    ) {
        runIo(result, "无法生成分享文件，请重试。") {
            val shareRoot = File(cacheDir, "formula_share")
            val staleBefore = System.currentTimeMillis() - SHARE_LIFETIME_MS
            shareRoot.listFiles()?.forEach { old ->
                if (old.name.startsWith("share-") && old.lastModified() < staleBefore) {
                    old.deleteRecursively()
                }
            }
            val folder = File(shareRoot, "share-${UUID.randomUUID()}")
            if (!folder.mkdirs()) throw IOException("Cannot create share directory")
            val file = File(folder, name).apply { writeBytes(bytes) }
            val uri = FileProvider.getUriForFile(this, "$packageName.fileprovider", file)
            runOnUiThread {
                if (!isDestroyed) {
                    try {
                        val send = Intent(Intent.ACTION_SEND).apply {
                            type = mimeType
                            putExtra(Intent.EXTRA_STREAM, uri)
                            putExtra(Intent.EXTRA_TITLE, name)
                            clipData = ClipData.newUri(contentResolver, name, uri)
                            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                        }
                        startActivity(Intent.createChooser(send, chooserTitle))
                        result.success(null)
                    } catch (_: Exception) {
                        result.error("share_failed", "无法打开系统分享面板，请重试。", null)
                    }
                }
            }
        }
    }

    private fun launchDocument(intent: Intent, request: DocumentRequest) {
        documentRequest = request
        try {
            startActivityForResult(intent, request.code)
        } catch (_: Exception) {
            documentRequest = null
            request.result.error("picker_unavailable", "无法打开系统文件选择器。", null)
        }
    }

    @Deprecated("FlutterActivity dispatches SAF results through this callback.")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        val pending = documentRequest?.takeIf { it.code == requestCode } ?: return
        if (resultCode != Activity.RESULT_OK) {
            documentRequest = null
            pending.result.success(mapOf("status" to "cancelled"))
            return
        }
        val uri = data?.data
        if (uri == null || uri.scheme != "content") {
            documentRequest = null
            pending.result.error("missing_uri", "系统未返回可用的文件地址。", null)
            return
        }
        io.execute {
            val response = runCatching {
                if (pending.code == SAVE_DOCUMENT) {
                    contentResolver.openOutputStream(uri, "wt")?.use { it.write(pending.bytes!!) }
                        ?: throw IOException("Missing output stream")
                    mapOf("status" to "saved", "fileName" to displayName(uri, pending.suggestedName!!))
                } else {
                    val name = displayName(uri, "公式文件")
                    requireExtension(name, allowJson = true)
                    picked(uri, name)
                }
            }
            runOnUiThread {
                if (!isDestroyed && documentRequest === pending) {
                    documentRequest = null
                    response.fold(
                        pending.result::success,
                        { error ->
                            val fallback = if (pending.code == SAVE_DOCUMENT) {
                                "无法写入选定位置，请重试。"
                            } else {
                                "无法读取选定文件，请重新选择。"
                            }
                            sendError(pending.result, error, fallback)
                        },
                    )
                }
            }
        }
    }

    private fun receiveExternalIntent(intent: Intent?) {
        val uri = intent?.data ?: return
        if (intent.action != Intent.ACTION_VIEW || externalReads >= MAX_PENDING_IMPORTS) return
        if (uri.scheme != "content" && uri.scheme != "file") return
        externalReads++
        io.execute {
            val payload = try {
                val name = displayName(uri, "公式文件")
                requireExtension(name, allowJson = false)
                picked(uri, name)
            } catch (error: Exception) {
                mapOf(
                    "status" to "error",
                    "message" to (if (error is FormulaIoException) error.message!! else
                        "无法读取外部公式文件。请在应用内通过「导入公式」选择文件。"),
                )
            }
            runOnUiThread {
                externalReads--
                if (!isDestroyed) {
                    if (dartReady) {
                        deliverExternal(payload)
                    } else if (initialImports.size < MAX_PENDING_IMPORTS) {
                        initialImports.addLast(payload)
                    }
                }
            }
        }
    }

    private fun deliverExternal(payload: Map<String, Any>) {
        channel?.invokeMethod("onExternalImportFile", payload)
    }

    private fun picked(uri: Uri, name: String): Map<String, Any> = mapOf(
        "status" to "picked", "fileName" to name, "bytes" to readBounded(uri),
    )

    private fun displayName(uri: Uri, fallback: String): String {
        if (uri.scheme == "content") {
            val queried = runCatching {
                contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
                    ?.use { cursor ->
                        val index = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                        if (index >= 0 && cursor.moveToFirst()) cursor.getString(index) else null
                    }
            }.getOrNull()
            if (!queried.isNullOrBlank()) return queried
        }
        return uri.lastPathSegment?.substringAfterLast('/')?.takeIf { it.isNotBlank() } ?: fallback
    }

    private fun requireExtension(name: String, allowJson: Boolean) {
        if (name.endsWith(EXTENSION, ignoreCase = true) ||
            (allowJson && name.endsWith(".json", ignoreCase = true))) return
        val message = if (allowJson) "请选择 .miningformula 或 .json 公式文件。" else
            "外部打开仅支持 .miningformula 公式文件。"
        throw FormulaIoException("invalid_extension", message)
    }

    private fun readBounded(uri: Uri): ByteArray {
        if (uri.scheme == "file") {
            val path = uri.path ?: throw IOException("Missing file path")
            val publicRoot = Environment.getExternalStorageDirectory().canonicalFile
            val file = File(path).canonicalFile
            if (!file.path.startsWith(publicRoot.path + File.separator) ||
                !file.name.endsWith(EXTENSION, ignoreCase = true) || !file.isFile) {
                throw FormulaIoException("invalid_path", "无法打开该文件路径。请通过应用内导入选择文件。")
            }
        }
        val stream = contentResolver.openInputStream(uri) ?: throw IOException("Missing input stream")
        return stream.use { input ->
            val output = ByteArrayOutputStream()
            val buffer = ByteArray(8192)
            while (true) {
                val count = input.read(buffer, 0, minOf(buffer.size, MAX_FILE_BYTES - output.size() + 1))
                if (count < 0) break
                if (output.size() + count > MAX_FILE_BYTES) {
                    throw FormulaIoException("file_too_large", TOO_LARGE_MESSAGE)
                }
                output.write(buffer, 0, count)
            }
            output.toByteArray()
        }
    }

    private fun runIo(result: MethodChannel.Result, fallback: String, action: () -> Unit) {
        io.execute {
            try {
                action()
            } catch (error: Exception) {
                runOnUiThread { if (!isDestroyed) sendError(result, error, fallback) }
            }
        }
    }

    private fun sendError(result: MethodChannel.Result, error: Throwable, fallback: String) {
        if (error is FormulaIoException) {
            result.error(error.code, error.message, null)
        } else {
            result.error("file_io", fallback, null)
        }
    }

    private fun safeFileName(raw: String?): String = safeExportFileName(raw, EXTENSION)

    private fun allowedExportExtension(raw: String?): String =
        if (raw.orEmpty().trim().endsWith(XLSX_EXTENSION, ignoreCase = true)) XLSX_EXTENSION else EXTENSION

    private fun safeExportMime(raw: String?, extension: String): String =
        if (extension == XLSX_EXTENSION && raw == XLSX_MIME) XLSX_MIME else BINARY_MIME

    private fun safeExportFileName(raw: String?, extension: String): String {
        var base = raw.orEmpty().trim()
        if (base.endsWith(extension, ignoreCase = true)) base = base.dropLast(extension.length)
        base = base.replace(UNSAFE_FILENAME, "_").trim(' ', '.')
        val length = minOf(base.codePointCount(0, base.length), 56)
        base = base.substring(0, base.offsetByCodePoints(0, length)).trimEnd(' ', '.')
        val fallback = if (extension == XLSX_EXTENSION) "批次试验汇总" else "选矿自定义公式"
        return base.ifBlank { fallback } + extension
    }

    companion object {
        private const val MAX_FILE_BYTES = 16 * 1024 * 1024
        private const val MAX_PENDING_IMPORTS = 4
        private const val BINARY_MIME = "application/octet-stream"
        private const val XLSX_MIME = "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet"
        private const val EXTENSION = ".miningformula"
        private const val XLSX_EXTENSION = ".xlsx"
        private const val TOO_LARGE_MESSAGE = "公式文件不能超过 16 MiB。"
        private const val SAVE_DOCUMENT = 4310
        private const val OPEN_DOCUMENT = 4311
        private const val SHARE_LIFETIME_MS = 24L * 60 * 60 * 1000
        private val UNSAFE_FILENAME = Regex("""[\p{Cc}\p{Cf}/\\:*?"<>|]""")
    }
}
