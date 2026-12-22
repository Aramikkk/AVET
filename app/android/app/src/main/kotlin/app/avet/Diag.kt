package app.avet

import android.app.ActivityManager
import android.app.ApplicationExitInfo
import android.content.Context
import android.os.Build
import java.io.File
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/**
 * A light diagnostic log: what the service and the app do (starts, stops, restarts of the core, network changes, a sample
 * of the memory and the battery every few minutes). It is kept in the app's folder on the shared storage
 * (Android/data/app.avet/files/diag.log), at most about 1 MB and one older file, so that it can be read after a long run.
 * No addresses, keys or traffic contents are written.
 */
object Diag {
    private var file: File? = null
    private const val LIMIT = 1_000_000L
    private const val PREFS = "avet_diag"
    private const val KEY_LAST_EXIT = "last_exit_ts"
    private val format = SimpleDateFormat("yyyy-MM-dd HH:mm:ss.SSS", Locale.US)

    /** where the log is; null before the first [init] */
    fun dir(): File? = file?.parentFile

    @Synchronized
    fun init(context: Context) {
        if (file != null) return
        val dir = context.applicationContext.getExternalFilesDir(null) ?: context.applicationContext.filesDir
        file = File(dir, "diag.log")
        logRecentExits(context.applicationContext)
    }

    /** Records new Android 11+ process exit reasons (OOM, crash, ANR, user kill) once per timestamp. */
    private fun logRecentExits(context: Context) {
        if (Build.VERSION.SDK_INT < 30) return
        try {
            val am = context.getSystemService(ActivityManager::class.java) ?: return
            val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            val prev = prefs.getLong(KEY_LAST_EXIT, 0L)
            val exits = am.getHistoricalProcessExitReasons(context.packageName, 0, 5)
                .filter { it.timestamp > prev }
                .sortedBy { it.timestamp }
            if (exits.isEmpty()) return
            for (e in exits) {
                val reason = when (e.reason) {
                    ApplicationExitInfo.REASON_LOW_MEMORY -> "LOW_MEMORY"
                    ApplicationExitInfo.REASON_CRASH -> "CRASH"
                    ApplicationExitInfo.REASON_CRASH_NATIVE -> "CRASH_NATIVE"
                    ApplicationExitInfo.REASON_ANR -> "ANR"
                    ApplicationExitInfo.REASON_EXCESSIVE_RESOURCE_USAGE -> "EXCESSIVE_RESOURCE"
                    ApplicationExitInfo.REASON_USER_REQUESTED -> "USER_REQUESTED"
                    ApplicationExitInfo.REASON_USER_STOPPED -> "USER_STOPPED"
                    ApplicationExitInfo.REASON_SIGNALED -> "SIGNALED"
                    ApplicationExitInfo.REASON_EXIT_SELF -> "EXIT_SELF"
                    ApplicationExitInfo.REASON_FREEZER -> "FREEZER"
                    ApplicationExitInfo.REASON_INITIALIZATION_FAILURE -> "INIT_FAILURE"
                    ApplicationExitInfo.REASON_PERMISSION_CHANGE -> "PERMISSION_CHANGE"
                    else -> "OTHER(${e.reason})"
                }
                val pssMb = e.pss / 1024L
                val rssMb = e.rss / 1024L
                val desc = e.description?.replace('\n', ' ')?.take(120) ?: ""
                log("W exit: ts=${format.format(Date(e.timestamp))} reason=$reason status=${e.status} pss=${pssMb}MB rss=${rssMb}MB $desc")
            }
            prefs.edit().putLong(KEY_LAST_EXIT, exits.last().timestamp).apply()
        } catch (_: Exception) {
        }
    }

    @Synchronized
    fun log(message: String) {
        val f = file ?: return
        try {
            if (f.length() > LIMIT) {
                val old = File(f.parentFile, "diag.1.log")
                old.delete()
                f.renameTo(old)
            }
            f.appendText(format.format(Date()) + " " + message + "\n")
        } catch (_: Exception) {
        }
    }
}
