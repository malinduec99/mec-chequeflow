package com.mecglobal.mec_chequeflow_android

import android.content.Intent
import android.net.Uri
import android.os.Handler
import android.os.Looper
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.BufferedInputStream
import java.io.File
import java.io.FileOutputStream
import java.net.HttpURLConnection
import java.net.URL
import java.util.concurrent.Executors

class MainActivity : FlutterFragmentActivity() {
    private val channelName = "com.mecglobal.chequeflow/updater"
    private var channel: MethodChannel? = null
    private val mainHandler = Handler(Looper.getMainLooper())
    private val executor = Executors.newSingleThreadExecutor()

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
        channel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "openUrl" -> {
                    val url = call.argument<String>("url")
                    if (url != null) {
                        val intent = Intent(Intent.ACTION_VIEW, Uri.parse(url))
                        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        startActivity(intent)
                        result.success(true)
                    } else {
                        result.error("INVALID_URL", "URL is null", null)
                    }
                }
                "downloadAndInstallApk" -> {
                    val url = call.argument<String>("url")
                    if (url == null) {
                        result.error("INVALID_URL", "URL is null", null)
                    } else {
                        result.success(true)
                        startFastDownload(url)
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun startFastDownload(initialUrl: String) {
        executor.execute {
            try {
                var currentUrl = initialUrl
                var conn: HttpURLConnection
                var redirects = 0
                while (true) {
                    conn = (URL(currentUrl).openConnection() as HttpURLConnection).apply {
                        instanceFollowRedirects = false
                        connectTimeout = 15000
                        readTimeout = 30000
                        setRequestProperty("User-Agent", "MEC-ChequeFlow-Updater/1.0")
                    }
                    val code = conn.responseCode
                    if (code in listOf(301, 302, 303, 307, 308) && redirects < 8) {
                        val loc = conn.getHeaderField("Location") ?: break
                        currentUrl = URL(URL(currentUrl), loc).toString()
                        conn.disconnect()
                        redirects++
                    } else {
                        break
                    }
                }

                val totalBytes = conn.contentLengthLong
                val outFile = File(cacheDir, "chequeflow_update.apk")
                if (outFile.exists()) outFile.delete()

                val input = BufferedInputStream(conn.inputStream, 65536)
                val output = FileOutputStream(outFile)
                val buffer = ByteArray(65536)
                var downloaded = 0L
                var lastReport = 0L

                while (true) {
                    val read = input.read(buffer)
                    if (read == -1) break
                    output.write(buffer, 0, read)
                    downloaded += read
                    val now = System.currentTimeMillis()
                    if (now - lastReport > 120) {
                        lastReport = now
                        val pct = if (totalBytes > 0) ((downloaded * 100.0) / totalBytes).toInt().coerceIn(0, 100) else -1
                        mainHandler.post {
                            channel?.invokeMethod("onProgress", mapOf(
                                "progress" to pct,
                                "downloaded" to downloaded,
                                "total" to totalBytes
                            ))
                        }
                    }
                }
                output.flush()
                output.close()
                input.close()
                conn.disconnect()

                mainHandler.post {
                    channel?.invokeMethod("onProgress", mapOf(
                        "progress" to 100,
                        "downloaded" to downloaded,
                        "total" to (if (totalBytes > 0) totalBytes else downloaded)
                    ))
                    installApk(outFile)
                }
            } catch (e: Exception) {
                mainHandler.post {
                    channel?.invokeMethod("onError", e.message ?: "Download failed")
                }
            }
        }
    }

    private fun installApk(apkFile: File) {
        val uri = FileProvider.getUriForFile(
            this,
            "${applicationContext.packageName}.fileprovider",
            apkFile
        )
        val intent = Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(uri, "application/vnd.android.package-archive")
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        startActivity(intent)
    }
}
