package app.rememberyou.remember_you

import android.app.job.JobInfo
import android.app.job.JobParameters
import android.app.job.JobScheduler
import android.app.job.JobService
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.provider.DocumentsContract
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.UUID
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicBoolean

internal const val backupChannel = "remember_you/backup"

class ScheduledBackupJob : JobService() {
    private class Run(val engine: FlutterEngine, val stopped: AtomicBoolean = AtomicBoolean(false))
    private var run: Run? = null
    private val main = Handler(Looper.getMainLooper())

    override fun onStartJob(params: JobParameters): Boolean {
        val schedule = config(this) ?: return false
        var engine: FlutterEngine? = null
        try {
            val loader = FlutterInjector.instance().flutterLoader()
            loader.startInitialization(applicationContext)
            loader.ensureInitializationComplete(applicationContext, null)
            val background = FlutterEngine(applicationContext)
            engine = background
            val active = Run(background)
            run = active
            MethodChannel(background.dartExecutor.binaryMessenger, backupChannel).setMethodCallHandler { call, result ->
                if (call.method != "scheduledPayload") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                result.success(null)
                Thread {
                    val succeeded = runCatching {
                        val payload = checkNotNull(call.arguments as? String)
                        val encrypted = BackupCrypto.encrypt(payload, BackupCrypto.unsealPassword(schedule.password))
                        check(!active.stopped.get() && config(this)?.id == schedule.id)
                        writeBackup(schedule, encrypted)
                    }.isSuccess
                    if (!active.stopped.get()) recordResult(this, schedule.id, succeeded)
                    main.post {
                        if (run === active) {
                            run = null
                            active.engine.destroy()
                            jobFinished(params, !succeeded)
                        }
                    }
                }.start()
            }
            background.dartExecutor.executeDartEntrypoint(
                DartExecutor.DartEntrypoint(loader.findAppBundlePath(), "runScheduledBackup"))
        } catch (_: Exception) {
            recordResult(this, schedule.id, false)
            run = null
            engine?.destroy()
            main.post { jobFinished(params, true) }
        }
        return true
    }

    override fun onStopJob(params: JobParameters): Boolean {
        run?.let {
            it.stopped.set(true)
            it.engine.destroy()
        }
        run = null
        return config(this) != null
    }

    private fun writeBackup(schedule: Config, encrypted: String) {
        val parent = DocumentsContract.buildDocumentUriUsingTree(
            schedule.folder, DocumentsContract.getTreeDocumentId(schedule.folder))
        val date = SimpleDateFormat("yyyy-MM-dd_HHmmss", Locale.ROOT).format(Date())
        val file = checkNotNull(DocumentsContract.createDocument(contentResolver, parent,
            "application/octet-stream", "remember-you-$date.rybackup"))
        try {
            checkNotNull(contentResolver.openOutputStream(file, "wt")).use {
                it.write(encrypted.toByteArray(Charsets.UTF_8))
            }
        } catch (failure: Exception) {
            runCatching { DocumentsContract.deleteDocument(contentResolver, file) }
            throw failure
        }
    }

    companion object {
        private const val jobId = 7252
        private const val scheduleKey = "schedule"
        private const val statusKey = "status"
        private data class Config(val id: String, val folder: Uri, val flags: Int, val days: Int, val password: String)

        private fun preferences(context: Context) = context.getSharedPreferences("scheduled-backup", Context.MODE_PRIVATE)

        private fun config(context: Context): Config? = preferences(context).getString(scheduleKey, null)?.let {
            val data = JSONObject(it)
            Config(data.getString("id"), Uri.parse(data.getString("folder")),
                data.getInt("flags"), data.getInt("days"), data.getString("password"))
        }

        private fun status(context: Context, id: String): JSONObject? =
            preferences(context).getString(statusKey, null)?.let { JSONObject(it) }
                ?.takeIf { it.optString("id") == id }

        fun scheduleStatus(context: Context): Map<String, Any?>? {
            val schedule = config(context) ?: return null
            val result = status(context, schedule.id)
            return mapOf(
                "days" to schedule.days,
                "lastSavedMs" to result?.optLong("lastSavedMs")?.takeIf { it > 0L },
                "failed" to (result?.optBoolean("failed") ?: false),
            )
        }

        @Synchronized
        private fun recordResult(context: Context, id: String, succeeded: Boolean) {
            if (config(context)?.id != id) return
            val result = status(context, id) ?: JSONObject().put("id", id)
            if (succeeded) result.put("lastSavedMs", System.currentTimeMillis())
            result.put("failed", !succeeded)
            preferences(context).edit().putString(statusKey, result.toString()).apply()
        }

        @Synchronized
        fun configure(context: Context, folder: Uri, flags: Int, days: Int, password: String) {
            require(days in setOf(1, 3, 7) && flags and Intent.FLAG_GRANT_WRITE_URI_PERMISSION != 0)
            val old = config(context)
            val prefs = preferences(context)
            val previousValue = prefs.getString(scheduleKey, null)
            val newValue = JSONObject().put("id", UUID.randomUUID().toString()).put("folder", folder.toString())
                .put("days", days).put("flags", flags).put("password", BackupCrypto.sealPassword(password)).toString()
            context.contentResolver.takePersistableUriPermission(folder, flags)
            try {
                check(prefs.edit().putString(scheduleKey, newValue).commit())
                val job = JobInfo.Builder(jobId, ComponentName(context, ScheduledBackupJob::class.java))
                    .setPeriodic(TimeUnit.DAYS.toMillis(days.toLong()))
                    .setPersisted(true)
                    .build()
                check(context.getSystemService(JobScheduler::class.java).schedule(job) == JobScheduler.RESULT_SUCCESS)
            } catch (failure: Exception) {
                prefs.edit().putString(scheduleKey, previousValue).commit()
                if (old?.folder != folder) release(context, folder, flags)
                throw failure
            }
            if (old != null && old.folder != folder) release(context, old.folder, old.flags)
        }

        @Synchronized
        fun stop(context: Context) {
            val old = config(context)
            check(preferences(context).edit().remove(scheduleKey).remove(statusKey).commit())
            context.getSystemService(JobScheduler::class.java).cancel(jobId)
            if (old != null) release(context, old.folder, old.flags)
        }

        private fun release(context: Context, folder: Uri, flags: Int) {
            runCatching { context.contentResolver.releasePersistableUriPermission(folder, flags) }
        }
    }
}
