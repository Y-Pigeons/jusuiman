package com.yiyu.yiyu_app

import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream
import java.net.HttpURLConnection
import java.net.URL
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private val methodChannelName = "com.yiyu.yiyu_app/app_updater"
    private val progressChannelName = "com.yiyu.yiyu_app/app_updater_progress"
    private val mainHandler = Handler(Looper.getMainLooper())
    private val downloadExecutor = Executors.newSingleThreadExecutor()
    @Volatile
    private var progressSink: EventChannel.EventSink? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            methodChannelName,
        ).setMethodCallHandler(::handleUpdaterCall)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.yiyu.yiyu_app/widget",
        ).setMethodCallHandler { call, result ->
            if (call.method == "refresh") {
                try {
                    TodayWidgetProvider.updateAll(applicationContext)
                    result.success(true)
                } catch (error: Throwable) {
                    result.success(false)
                }
            } else {
                result.notImplemented()
            }
        }
        EventChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            progressChannelName,
        ).setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                progressSink = events
            }

            override fun onCancel(arguments: Any?) {
                progressSink = null
            }
        })
    }

    private fun handleUpdaterCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "getInfo" -> {
                try {
                    @Suppress("DEPRECATION")
                    val info = packageManager.getPackageInfo(packageName, 0)
                    val versionCode = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                        info.longVersionCode
                    } else {
                        @Suppress("DEPRECATION")
                        info.versionCode.toLong()
                    }
                    result.success(
                        mapOf(
                            "versionName" to (info.versionName ?: "0.0.0"),
                            "versionCode" to versionCode,
                        ),
                    )
                } catch (error: Exception) {
                    result.error("VERSION_READ_FAILED", error.message, null)
                }
            }

            "canInstall" -> result.success(canInstallPackages())
            "openInstallSettings" -> openInstallSettings(result)
            "downloadAndInstall" -> {
                val url = call.argument<String>("url")
                val version = call.argument<String>("version") ?: "latest"
                val expectedSize = call.argument<Number>("size")?.toLong() ?: 0L
                if (url.isNullOrBlank()) {
                    result.error("MISSING_URL", "缺少 APK 下载地址", null)
                } else {
                    downloadAndInstall(url, version, expectedSize, result)
                }
            }

            else -> result.notImplemented()
        }
    }

    private fun canInstallPackages(): Boolean {
        return Build.VERSION.SDK_INT < Build.VERSION_CODES.O ||
            packageManager.canRequestPackageInstalls()
    }

    private fun openInstallSettings(result: MethodChannel.Result) {
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                val intent = Intent(
                    Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                    Uri.parse("package:$packageName"),
                )
                startActivity(intent)
            }
            result.success(null)
        } catch (error: Exception) {
            result.error("SETTINGS_FAILED", error.message, null)
        }
    }

    private fun downloadAndInstall(
        urlText: String,
        version: String,
        expectedSize: Long,
        result: MethodChannel.Result,
    ) {
        if (!canInstallPackages()) {
            result.error(
                "INSTALL_PERMISSION",
                "请先允许一隅安装未知应用，然后回来再点更新。",
                null,
            )
            return
        }
        val parsedUrl = try {
            URL(urlText)
        } catch (error: Exception) {
            result.error("INVALID_URL", "APK 下载地址不正确", null)
            return
        }
        if (parsedUrl.protocol != "https") {
            result.error("INSECURE_URL", "更新包地址必须使用 HTTPS", null)
            return
        }

        val safeVersion = version.replace(Regex("[^0-9A-Za-z._-]"), "_")
        val updateDir = File(cacheDir, "updates").apply { mkdirs() }
        val partialFile = File(updateDir, "yiyu-$safeVersion.apk.part")
        val apkFile = File(updateDir, "yiyu-$safeVersion.apk")
        downloadExecutor.execute {
            var lastError = "网络连接中断"
            var completed = false
            for (attempt in 1..4) {
                var connection: HttpURLConnection? = null
                try {
                    val alreadyDownloaded = if (partialFile.exists()) partialFile.length() else 0L
                    connection = (parsedUrl.openConnection() as HttpURLConnection).apply {
                        connectTimeout = 20_000
                        readTimeout = 45_000
                        instanceFollowRedirects = true
                        setRequestProperty("Accept-Encoding", "identity")
                        if (alreadyDownloaded > 0) {
                            setRequestProperty("Range", "bytes=$alreadyDownloaded-")
                        }
                    }
                    connection.connect()
                    val response = connection.responseCode
                    if (response == 416 && expectedSize > 0 && alreadyDownloaded == expectedSize) {
                        completed = true
                    } else if (response == HttpURLConnection.HTTP_PARTIAL ||
                        response == HttpURLConnection.HTTP_OK
                    ) {
                        val offset = if (response == HttpURLConnection.HTTP_PARTIAL) {
                            alreadyDownloaded
                        } else {
                            0L
                        }
                        val responseLength = connection.contentLength.toLong()
                        val total = if (response == HttpURLConnection.HTTP_PARTIAL &&
                            responseLength > 0
                        ) {
                            offset + responseLength
                        } else if (responseLength > 0) {
                            responseLength
                        } else {
                            expectedSize
                        }
                        connection.inputStream.use { input ->
                            FileOutputStream(partialFile, offset > 0).use { output ->
                                val buffer = ByteArray(32 * 1024)
                                var count: Int
                                var downloaded = offset
                                var lastPercent = -1
                                while (input.read(buffer).also { count = it } >= 0) {
                                    if (count == 0) continue
                                    output.write(buffer, 0, count)
                                    downloaded += count
                                    if (total > 0) {
                                        val percent = ((downloaded * 100) / total)
                                            .toInt().coerceIn(0, 100)
                                        if (percent != lastPercent) {
                                            lastPercent = percent
                                            emitProgress(percent, downloaded, total)
                                        }
                                    }
                                }
                                output.fd.sync()
                            }
                        }
                        val downloaded = partialFile.length()
                        if ((total > 0 && downloaded == total) ||
                            (total <= 0 && downloaded > 1024L * 1024L)
                        ) {
                            completed = true
                        } else {
                            lastError = "下载的安装包不完整"
                        }
                    } else {
                        lastError = "下载源返回 HTTP $response"
                    }

                    if (completed) {
                        if (partialFile.exists() && !partialFile.renameTo(apkFile)) {
                            partialFile.copyTo(apkFile, overwrite = true)
                            partialFile.delete()
                        }
                        mainHandler.post {
                            try {
                                launchInstaller(apkFile)
                                result.success(mapOf("size" to apkFile.length()))
                            } catch (error: Exception) {
                                result.error("INSTALLER_FAILED", error.message, null)
                            }
                        }
                        return@execute
                    }
                } catch (error: Exception) {
                    lastError = error.message ?: error.toString()
                } finally {
                    connection?.disconnect()
                }
                if (attempt < 4) Thread.sleep(attempt * 1000L)
            }
            mainHandler.post {
                result.error("DOWNLOAD_FAILED", "下载失败：$lastError", null)
            }
        }
    }

    private fun emitProgress(percent: Int, bytes: Long, total: Long) {
        mainHandler.post {
            progressSink?.success(
                mapOf(
                    "percent" to percent,
                    "bytes" to bytes,
                    "total" to total,
                ),
            )
        }
    }

    private fun launchInstaller(apk: File) {
        val uri = FileProvider.getUriForFile(
            this,
            "$packageName.update-files",
            apk,
        )
        val intent = Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(uri, "application/vnd.android.package-archive")
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        startActivity(intent)
    }
}
