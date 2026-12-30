package app.rememberyou.remember_you

import android.content.ComponentName
import android.content.Intent
import android.content.pm.PackageManager
import android.media.AudioAttributes
import android.media.MediaPlayer
import android.net.Uri
import io.flutter.FlutterInjector
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream

class MainActivity : FlutterActivity() {
    private data class Picker(val call: MethodCall, val result: MethodChannel.Result)
    private var picker: Picker? = null
    private var lists: ListActions? = null
    private val shoppingPlayers = mutableSetOf<MediaPlayer>()

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        AppUpdater(this, flutterEngine.dartExecutor.binaryMessenger)
        lists = ListActions(this, flutterEngine.dartExecutor.binaryMessenger)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "remember_you/shopping_sounds")
            .setMethodCallHandler { call, result ->
                val effect = call.arguments as? String
                if (call.method != "play" || effect !in setOf("add", "collect")) {
                    result.notImplemented()
                } else {
                    val player = MediaPlayer()
                    shoppingPlayers.add(player)
                    try {
                        val path = FlutterInjector.instance().flutterLoader()
                            .getLookupKeyForAsset("assets/sounds/$effect.wav")
                        assets.openFd(path).use { asset ->
                            player.setDataSource(asset.fileDescriptor, asset.startOffset, asset.length)
                        }
                        player.setAudioAttributes(AudioAttributes.Builder()
                            .setUsage(AudioAttributes.USAGE_MEDIA)
                            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                            .build())
                        player.setOnCompletionListener(::releaseShoppingPlayer)
                        player.setOnErrorListener { media, _, _ ->
                            releaseShoppingPlayer(media)
                            true
                        }
                        player.setOnPreparedListener { it.start() }
                        player.prepareAsync()
                        result.success(null)
                    } catch (_: Exception) {
                        releaseShoppingPlayer(player)
                        result.error("audio_unavailable", "Could not play the shopping sound.", null)
                    }
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "remember_you/app_icon")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "current" -> result.success(currentIcon())
                    "set" -> {
                        val key = call.arguments as? String
                        if (key !in appIcons) {
                            result.error("unknown_icon", "That app icon does not exist.", null)
                        } else {
                            try {
                                setIcon(key!!)
                                result.success(null)
                            } catch (_: Exception) {
                                result.error("icon_failed", "Could not change the app icon.", null)
                            }
                        }
                    }
                    else -> result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, backupChannel).setMethodCallHandler { call, result ->
            when (call.method) {
                "scheduleStatus" -> result.success(ScheduledBackupJob.scheduleStatus(this))
                "stopSchedule" -> perform(result) { ScheduledBackupJob.stop(this); null }
                "encrypt", "decrypt" -> perform(result) {
                    val data = requireNotNull(call.argument<String>("data"))
                    val password = requireNotNull(call.argument<String>("password"))
                    if (call.method == "encrypt") BackupCrypto.encrypt(data, password)
                    else BackupCrypto.decrypt(data, password)
                }
                "openFile", "saveFile", "schedule" -> openPicker(call, result)
                else -> result.notImplemented()
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        lists?.opened(intent)
    }

    private val appIcons = listOf(
        "highlighter", "ink", "night", "blush", "coral", "washi", "paper", "lavender",
    )

    private fun iconAlias(key: String) = ComponentName(
        this,
        "app.rememberyou.remember_you.Icon" + key.replaceFirstChar { it.uppercase() },
    )

    private fun currentIcon(): String = appIcons.firstOrNull { key ->
        when (packageManager.getComponentEnabledSetting(iconAlias(key))) {
            PackageManager.COMPONENT_ENABLED_STATE_ENABLED -> true
            PackageManager.COMPONENT_ENABLED_STATE_DEFAULT -> key == appIcons.first()
            else -> false
        }
    } ?: appIcons.first()

    /** Turns on the launcher entry for one colour first, then turns off the rest. */
    private fun setIcon(key: String) {
        packageManager.setComponentEnabledSetting(
            iconAlias(key),
            PackageManager.COMPONENT_ENABLED_STATE_ENABLED,
            PackageManager.DONT_KILL_APP,
        )
        for (other in appIcons) {
            if (other == key) continue
            packageManager.setComponentEnabledSetting(
                iconAlias(other),
                PackageManager.COMPONENT_ENABLED_STATE_DISABLED,
                PackageManager.DONT_KILL_APP,
            )
        }
    }

    private fun releaseShoppingPlayer(player: MediaPlayer) {
        if (shoppingPlayers.remove(player)) player.release()
    }

    override fun onDestroy() {
        shoppingPlayers.toList().forEach(::releaseShoppingPlayer)
        super.onDestroy()
    }

    private fun perform(result: MethodChannel.Result, action: () -> Any?) {
        Thread {
            try { result.success(action()) }
            catch (_: Exception) { result.error("backup_failed", "The backup operation failed.", null) }
        }.start()
    }

    private fun openPicker(call: MethodCall, result: MethodChannel.Result) {
        if (picker != null) {
            result.error("picker_busy", "A picker is already open.", null)
            return
        }
        val intent = when (call.method) {
            "schedule" -> Intent(Intent.ACTION_OPEN_DOCUMENT_TREE).addFlags(
                Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION or
                    Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION or Intent.FLAG_GRANT_PREFIX_URI_PERMISSION)
            "saveFile" -> Intent(Intent.ACTION_CREATE_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE)
                .setType("application/octet-stream").putExtra(Intent.EXTRA_TITLE, "remember-you.rybackup")
            else -> Intent(Intent.ACTION_OPEN_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE).setType("*/*")
        }
        picker = Picker(call, result)
        try { startActivityForResult(intent, 7251) }
        catch (_: Exception) {
            picker = null
            result.error("picker_unavailable", "The Android file picker is unavailable.", null)
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != 7251) return
        val request = picker ?: return
        picker = null
        val uri = data?.data
        if (resultCode != RESULT_OK || uri == null) {
            request.result.success(if (request.call.method == "openFile") null else false)
            return
        }
        perform(request.result) {
            when (request.call.method) {
                "schedule" -> {
                    val days = requireNotNull(request.call.argument<Int>("days"))
                    val password = requireNotNull(request.call.argument<String>("password"))
                    val flags = (data?.flags ?: 0) and (Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION)
                    ScheduledBackupJob.configure(this, uri, flags, days, password)
                    true
                }
                "saveFile" -> {
                    val contents = request.call.arguments as String
                    checkNotNull(contentResolver.openOutputStream(uri, "wt")).use {
                        it.write(contents.toByteArray(Charsets.UTF_8))
                    }
                    true
                }
                else -> readFile(uri)
            }
        }
    }

    private fun readFile(uri: Uri): String = checkNotNull(contentResolver.openInputStream(uri)).use { input ->
        val output = ByteArrayOutputStream()
        val buffer = ByteArray(8192)
        while (true) {
            val count = input.read(buffer)
            if (count == -1) break
            require(output.size() + count <= BackupCrypto.maxBytes)
            output.write(buffer, 0, count)
        }
        output.toString(Charsets.UTF_8.name())
    }
}
