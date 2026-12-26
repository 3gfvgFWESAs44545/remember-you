package app.rememberyou.remember_you

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.IOException
import java.net.HttpURLConnection
import java.net.URL
import java.security.MessageDigest
import java.util.concurrent.atomic.AtomicBoolean

/**
 * Downloads an update and hands it to Android's installer, which asks the person to confirm.
 * Android only installs it over this app when it's signed with the same key.
 */
class AppUpdater(private val activity: Activity, messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "remember_you/updates")
    private val downloading = AtomicBoolean(false)
    private val folder get() = File(activity.cacheDir, "updates")

    init {
        channel.setMethodCallHandler(::handle)
        // Clears out an update that has been installed by now.
        Thread {
            if (folder.lastModified() < System.currentTimeMillis() - 60 * 60 * 1000) {
                folder.deleteRecursively()
            }
        }.start()
    }

    private fun handle(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "abis" -> result.success(Build.SUPPORTED_ABIS.toList())
            "canInstall" -> result.success(
                Build.VERSION.SDK_INT < Build.VERSION_CODES.O ||
                    activity.packageManager.canRequestPackageInstalls(),
            )
            "openInstallSettings" -> try {
                activity.startActivity(
                    Intent(
                        Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                        Uri.parse("package:${activity.packageName}"),
                    ),
                )
                result.success(null)
            } catch (_: Exception) {
                result.error("settings_unavailable", "Could not open Android settings.", null)
            }
            "install" -> install(call, result)
            else -> result.notImplemented()
        }
    }

    private fun install(call: MethodCall, result: MethodChannel.Result) {
        val url = call.argument<String>("url")
        val sha256 = call.argument<String>("sha256")
        val size = call.argument<Number>("size")?.toLong() ?: 0L
        if (url == null || sha256 == null || !url.startsWith("https://")) {
            result.error("bad_update", "The update is missing its details.", null)
            return
        }
        if (!downloading.compareAndSet(false, true)) {
            result.error("busy", "An update is already downloading.", null)
            return
        }
        Thread {
            try {
                val apk = download(url, sha256, size)
                activity.runOnUiThread {
                    try {
                        openInstaller(apk)
                        result.success(null)
                    } catch (_: Exception) {
                        result.error("install_failed", "Could not open the Android installer.", null)
                    }
                }
            } catch (_: ChecksumException) {
                activity.runOnUiThread {
                    result.error("bad_checksum", "The download did not match the release.", null)
                }
            } catch (_: Exception) {
                activity.runOnUiThread {
                    result.error("download_failed", "The download did not finish.", null)
                }
            } finally {
                downloading.set(false)
            }
        }.start()
    }

    private class ChecksumException : IOException()

    private fun download(url: String, sha256: String, size: Long): File {
        folder.deleteRecursively()
        folder.mkdirs()
        val apk = File(folder, "remember-you.apk")
        val digest = MessageDigest.getInstance("SHA-256")
        val connection = URL(url).openConnection() as HttpURLConnection
        connection.connectTimeout = 20_000
        connection.readTimeout = 60_000
        try {
            if (connection.responseCode != HttpURLConnection.HTTP_OK) throw IOException()
            var done = 0L
            var reported = -1
            connection.inputStream.use { input ->
                apk.outputStream().use { output ->
                    val buffer = ByteArray(64 * 1024)
                    while (true) {
                        val count = input.read(buffer)
                        if (count < 0) break
                        output.write(buffer, 0, count)
                        digest.update(buffer, 0, count)
                        done += count
                        val percent = if (size > 0) (done * 100 / size).toInt().coerceAtMost(100) else 0
                        if (percent != reported) {
                            reported = percent
                            activity.runOnUiThread { channel.invokeMethod("progress", percent) }
                        }
                    }
                }
            }
        } finally {
            connection.disconnect()
        }
        val actual = digest.digest().joinToString("") { "%02x".format(it) }
        if (!actual.equals(sha256, ignoreCase = true)) {
            folder.deleteRecursively()
            throw ChecksumException()
        }
        return apk
    }

    private fun openInstaller(apk: File) {
        val uri = FileProvider.getUriForFile(activity, "${activity.packageName}.updates", apk)
        activity.startActivity(
            Intent(Intent.ACTION_VIEW)
                .setDataAndType(uri, "application/vnd.android.package-archive")
                .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK),
        )
    }
}
