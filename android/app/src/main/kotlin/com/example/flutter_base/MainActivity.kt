package com.example.flutter_base

import android.app.Activity
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.media.MediaMetadataRetriever
import android.os.Handler
import android.os.Looper
import android.util.Log
import com.baidu.mapapi.CoordType
import com.baidu.mapapi.SDKInitializer
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileInputStream
import java.io.FileOutputStream
import java.net.URLConnection
import java.util.concurrent.Executors

class MainActivity : FlutterFragmentActivity() {
    private var baiduSdkInitialized = false
    private var pendingFileExportResult: MethodChannel.Result? = null
    private var pendingFileExportSource: File? = null
    private val fileExportExecutor = Executors.newSingleThreadExecutor()

    private var pushClicks: MethodChannel? = null
    private var pendingChat: Map<String, String>? = null

    private fun captureChat(source: Intent?) {
        if (source?.action != "com.yxcod.bigchat.OPEN_CHAT") return
        if (source.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0) return
        // Only forward typed chat identifiers. Never accept routes, links or commands.
        val owner = source.getStringExtra("bcOwner")
        val peer = source.getStringExtra("bcPeer")
        val group = source.getStringExtra("bcGroup")?.toLongOrNull()
        pendingChat = when {
            group != null && group > 0 -> mapOf("eventType" to "groupMessage", "groupId" to group.toString())
            !owner.isNullOrEmpty() && peer != null && peer.matches(Regex("[A-Za-z0-9_.-]{1,128}")) ->
                mapOf("eventType" to "privateMessage", "senderId" to peer, "recipientId" to owner)
            else -> null
        }
        source.removeExtra("bcOwner")
        source.removeExtra("bcPeer")
        source.removeExtra("bcGroup")
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        captureChat(intent)
        if (pendingChat != null) pushClicks?.invokeMethod("available", null)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        captureChat(intent)
        pushClicks = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.yxcod.bigchat/push_click")
        pushClicks?.setMethodCallHandler { call, result ->
            if (call.method == "take") {
                val chat = pendingChat
                pendingChat = null
                result.success(chat)
            } else result.notImplemented()
        }
        AndroidUpdate.attach(this, MethodChannel(flutterEngine.dartExecutor.binaryMessenger, AndroidUpdate.CHANNEL))
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.yxcod.bigchat/sdk")
            .setMethodCallHandler { call, result ->
                if (call.method == "pushKey") result.success(getString(R.string.bigchat_push_key))
                else result.notImplemented()
            }
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        MethodChannel(messenger, "drive/privacy").setMethodCallHandler { call, result ->
            val flag = android.view.WindowManager.LayoutParams.FLAG_SECURE
            if(call.method == "protect") window.addFlags(flag) else window.clearFlags(flag)
            result.success(null)
        }
        MethodChannel(messenger, "com.yxcod.bigchat/network").setMethodCallHandler { call, result ->
            if (call.method == "wifi") {
                val cm = getSystemService(android.content.Context.CONNECTIVITY_SERVICE) as android.net.ConnectivityManager
                result.success(cm.getNetworkCapabilities(cm.activeNetwork)
                    ?.hasTransport(android.net.NetworkCapabilities.TRANSPORT_WIFI) == true)
            } else result.notImplemented()
        }
        MethodChannel(messenger, "com.yxcod.bigchat/pdf", io.flutter.plugin.common.StandardMethodCodec.INSTANCE,
            messenger.makeBackgroundTaskQueue()).setMethodCallHandler { call, result ->
            try {
                val path = requireNotNull(call.argument<String>("path"))
                val index = call.argument<Int>("index")
                android.os.ParcelFileDescriptor.open(File(path),
                    android.os.ParcelFileDescriptor.MODE_READ_ONLY).use { descriptor ->
                    android.graphics.pdf.PdfRenderer(descriptor).use { pdf ->
                        if (index == null) {
                            result.success(pdf.pageCount)
                        } else {
                            pdf.openPage(index).use { page ->
                                val scale = minOf(1600.0 / page.width, 2300.0 / page.height)
                                val bitmap = android.graphics.Bitmap.createBitmap(
                                    (page.width * scale).toInt().coerceAtLeast(1),
                                    (page.height * scale).toInt().coerceAtLeast(1),
                                    android.graphics.Bitmap.Config.ARGB_8888)
                                try {
                                    bitmap.eraseColor(android.graphics.Color.WHITE)
                                    page.render(bitmap, null, null,
                                        android.graphics.pdf.PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)
                                    val bytes = java.io.ByteArrayOutputStream()
                                    bitmap.compress(android.graphics.Bitmap.CompressFormat.PNG, 100, bytes)
                                    result.success(bytes.toByteArray())
                                } finally {
                                    bitmap.recycle()
                                }
                            }
                        }
                    }
                }
            } catch (e: Exception) {
                result.error("pdf", "无法读取 PDF 页面", null)
            }
        }
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.yxcod.bigchat/baidu_lbs_setup",
        ).setMethodCallHandler { call, result ->
            if (call.method != "initialize") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            val applicationInfo = packageManager.getApplicationInfo(
                packageName,
                PackageManager.GET_META_DATA,
            )
            val apiKey = applicationInfo.metaData
                ?.getString("com.baidu.lbsapi.API_KEY")
                ?.trim()
                .orEmpty()
            if (apiKey.isEmpty()) {
                result.success(false)
                return@setMethodCallHandler
            }
            try {
                if (!baiduSdkInitialized) {
                    SDKInitializer.setAgreePrivacy(applicationContext, true)
                    SDKInitializer.setCoordType(CoordType.BD09LL)
                    SDKInitializer.initialize(applicationContext)
                    baiduSdkInitialized = true
                    Log.i(
                        "QuanxinBaiduLbs",
                        "Baidu SDK initialized for package=$packageName",
                    )
                }
                result.success(true)
            } catch (error: Exception) {
                Log.e("QuanxinBaiduLbs", "Baidu SDK initialization failed", error)
                result.success(false)
            }
        }

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            FILE_EXPORT_CHANNEL,
        ).setMethodCallHandler { call, result ->
            if (call.method != "saveFile") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            if (pendingFileExportResult != null) {
                result.error("export_in_progress", "另一个文件正在保存", null)
                return@setMethodCallHandler
            }
            val sourcePath = call.argument<String>("sourcePath").orEmpty()
            val fileName = call.argument<String>("fileName")
                ?.trim()
                ?.takeIf { it.isNotEmpty() }
                ?: "聊天文件"
            val source = File(sourcePath)
            if (!source.isFile || source.length() <= 0L) {
                result.error("invalid_source", "待保存文件不存在", null)
                return@setMethodCallHandler
            }

            pendingFileExportResult = result
            pendingFileExportSource = source
            val mimeType = URLConnection.guessContentTypeFromName(fileName)
                ?: "application/octet-stream"
            val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                addCategory(Intent.CATEGORY_OPENABLE)
                type = mimeType
                putExtra(Intent.EXTRA_TITLE, fileName)
            }
            try {
                startActivityForResult(intent, FILE_EXPORT_REQUEST_CODE)
            } catch (error: Exception) {
                clearPendingFileExport()
                result.error("picker_unavailable", "无法打开系统文件选择器", error.message)
            }
        }

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            VIDEO_COVER_CHANNEL,
        ).setMethodCallHandler { call, result ->
            if (call.method != "generate") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            val sourcePath = call.argument<String>("sourcePath").orEmpty()
            val outputPath = call.argument<String>("outputPath").orEmpty()
            fileExportExecutor.execute {
                try {
                    generateVideoCover(sourcePath, outputPath)
                    Handler(Looper.getMainLooper()).post { result.success(outputPath) }
                } catch (error: Exception) {
                    Log.e("QuanxinVideoCover", "Video cover generation failed", error)
                    Handler(Looper.getMainLooper()).post {
                        result.error("cover_failed", "无法生成视频封面", error.message)
                    }
                }
            }
        }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != FILE_EXPORT_REQUEST_CODE) return

        val callback = pendingFileExportResult ?: return
        val source = pendingFileExportSource
        val destination = data?.data
        if (resultCode != Activity.RESULT_OK || destination == null || source == null) {
            clearPendingFileExport()
            callback.success(false)
            return
        }

        fileExportExecutor.execute {
            try {
                copyFileToDocument(source, destination)
                Handler(Looper.getMainLooper()).post {
                    if (pendingFileExportResult !== callback) return@post
                    clearPendingFileExport()
                    callback.success(true)
                }
            } catch (error: Exception) {
                Log.e("QuanxinFileExport", "File export failed", error)
                Handler(Looper.getMainLooper()).post {
                    if (pendingFileExportResult !== callback) return@post
                    clearPendingFileExport()
                    callback.error("export_failed", "文件保存失败", error.message)
                }
            }
        }
    }

    private fun copyFileToDocument(source: File, destination: Uri) {
        val output = contentResolver.openOutputStream(destination, "w")
            ?: throw IllegalStateException("无法写入所选位置")
        FileInputStream(source).use { input ->
            output.use { target -> input.copyTo(target, DEFAULT_BUFFER_SIZE) }
        }
    }

    private fun clearPendingFileExport() {
        pendingFileExportResult = null
        pendingFileExportSource = null
    }

    private fun generateVideoCover(sourcePath: String, outputPath: String) {
        val source = File(sourcePath)
        if (!source.isFile || source.length() <= 0L || outputPath.isBlank()) {
            throw IllegalArgumentException("视频文件不存在")
        }
        val retriever = MediaMetadataRetriever()
        try {
            retriever.setDataSource(source.absolutePath)
            val frame = retriever.getFrameAtTime(0, MediaMetadataRetriever.OPTION_CLOSEST_SYNC)
                ?: retriever.getFrameAtTime(250_000, MediaMetadataRetriever.OPTION_CLOSEST)
                ?: throw IllegalStateException("无法读取视频首帧")
            val scale = minOf(1.0, 720.0 / frame.width.coerceAtLeast(1))
            val output = if (scale < 1.0) {
                android.graphics.Bitmap.createScaledBitmap(
                    frame,
                    (frame.width * scale).toInt().coerceAtLeast(1),
                    (frame.height * scale).toInt().coerceAtLeast(1),
                    true,
                )
            } else {
                frame
            }
            val destination = File(outputPath)
            destination.parentFile?.mkdirs()
            FileOutputStream(destination).use { stream ->
                if (!output.compress(android.graphics.Bitmap.CompressFormat.JPEG, 82, stream)) {
                    throw IllegalStateException("视频封面写入失败")
                }
            }
            if (output !== frame) output.recycle()
            frame.recycle()
        } finally {
            retriever.release()
        }
    }

    override fun onDestroy() {
        pushClicks?.setMethodCallHandler(null)
        pushClicks = null
        pendingFileExportResult?.error("activity_destroyed", "文件保存已中断", null)
        clearPendingFileExport()
        fileExportExecutor.shutdownNow()
        super.onDestroy()
    }

    companion object {
        private const val FILE_EXPORT_CHANNEL = "com.yxcod.bigchat/file_export"
        private const val VIDEO_COVER_CHANNEL = "com.yxcod.bigchat/video_cover"
        private const val FILE_EXPORT_REQUEST_CODE = 7812
    }
}
