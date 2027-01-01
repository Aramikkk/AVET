package app.avet

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.net.VpnService
import android.os.SystemClock
import java.io.File
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import org.json.JSONObject

/**
 * Handles external automation broadcasts (Samsung Modes & Routines, Tasker, MacroDroid).
 * Component is disabled in AndroidManifest by default and enabled via PackageManager only when
 * "automation": true is set in rules.json. Requires a non-empty matching "automationKey" (`extra "key"`).
 *
 * Actions (explicit package required on Android 8+):
 *   - <package>.action.CONNECT
 *   - <package>.action.DISCONNECT
 *   - <package>.action.TOGGLE
 */
class VpnAutomationReceiver : BroadcastReceiver() {
    companion object {
        private const val DEBOUNCE_MS = 500L
        @Volatile private var lastHandledAt = -DEBOUNCE_MS
        @Volatile private var lastOp = ""
        @Volatile private var lastWarnAt = -5000L
    }

    override fun onReceive(context: Context, intent: Intent) {
        val action = intent.action ?: return
        val prefix = "${context.packageName}.action."
        val op = when (action) {
            "${prefix}CONNECT" -> "connect"
            "${prefix}DISCONNECT" -> "disconnect"
            "${prefix}TOGGLE" -> "toggle"
            else -> return
        }

        val cfg = readConfig(context) ?: return
        if (!cfg.enabled) return

        val now = SystemClock.elapsedRealtime()
        Diag.init(context)
        // Fail closed when automationKey is missing so unauthenticated callers can never control the VPN.
        if (cfg.key.isEmpty()) {
            if (now - lastWarnAt > 5000L) {
                lastWarnAt = now
                logBoth(context, "W", "automation: rejected $op (missing key)")
            }
            return
        }
        val given = (intent.getStringExtra("key") ?: "").trim().removePrefix("key:")
        if (!constantTimeEquals(cfg.key, given)) {
            if (now - lastWarnAt > 5000L) {
                lastWarnAt = now
                logBoth(context, "W", "automation: rejected $op (invalid key)")
            }
            return
        }

        // Per-operation debounce runs strictly AFTER authentication so invalid callers cannot DoS legitimate rules.
        if (op == lastOp && now - lastHandledAt < DEBOUNCE_MS) return
        lastOp = op
        lastHandledAt = now

        when (op) {
            "disconnect" -> stopVpn(context)
            "connect" -> startVpn(context)
            "toggle" -> {
                if (AvetService.instance != null && (AvetService.running || AvetService.connecting || AvetService.pausedHome)) {
                    stopVpn(context)
                } else {
                    startVpn(context)
                }
            }
        }
    }

    private data class AutomationCfg(val enabled: Boolean, val key: String)

    private fun readConfig(context: Context): AutomationCfg? = try {
        val file = File(context.filesDir, "rules.json")
        if (!file.exists()) {
            null
        } else {
            val j = JSONObject(file.readText())
            AutomationCfg(
                enabled = j.optBoolean("automation", false),
                key = j.optString("automationKey", "").trim(),
            )
        }
    } catch (_: Exception) {
        null
    }

    private fun constantTimeEquals(a: String, b: String): Boolean {
        val ab = a.toByteArray(Charsets.UTF_8)
        val bb = b.toByteArray(Charsets.UTF_8)
        if (ab.size != bb.size) return false
        var diff = 0
        for (i in ab.indices) diff = diff or (ab[i].toInt() xor bb[i].toInt())
        return diff == 0
    }

    private fun stopVpn(context: Context) {
        if (AvetService.instance != null) {
            try {
                context.startService(Intent(context, AvetService::class.java).setAction(AvetService.ACTION_STOP))
                Diag.log("I automation: disconnect requested")
                return
            } catch (e: Exception) {
                logBoth(context, "W", "automation: disconnect failed (${e.javaClass.simpleName})")
            }
        }
        // Mirror AvetWidgetToggleReceiver: clear stale flags when service is not alive or startService failed.
        AvetService.running = false
        AvetService.connecting = false
        AvetService.pausedHome = false
        try { File(context.filesDir, "resume.json").delete() } catch (_: Exception) {}
        AvetWidget.updateAll(context, force = true)
        AvetTile.requestUpdate(context)
    }

    private fun startVpn(context: Context) {
        if ((AvetService.running || AvetService.connecting) && !AvetService.pausedHome) {
            Diag.log("I automation: connect ignored (already active)")
            return
        }
        try {
            if (VpnService.prepare(context) != null) {
                logBoth(context, "W", "automation: connect skipped (no VPN permission)")
                return
            }
            val configName = listOf("last_start.json", "resume.json")
                .firstOrNull { File(context.filesDir, it).exists() }
            if (configName == null) {
                logBoth(context, "W", "automation: connect skipped (no saved config)")
                return
            }
            AvetService.connecting = true
            context.startForegroundService(
                Intent(context, AvetService::class.java)
                    .setAction(AvetService.ACTION_START)
                    .putExtra(AvetService.EXTRA_CONFIG_FILE, configName),
            )
            Diag.log("I automation: connect requested ($configName)")
        } catch (e: Exception) {
            AvetService.connecting = false
            logBoth(context, "W", "automation: connect failed (${e.javaClass.simpleName})")
        }
    }

    private fun logBoth(context: Context, level: String, text: String) {
        Diag.log("$level $text")
        try {
            val f = File(context.filesDir, "box.log")
            val time = SimpleDateFormat("HH:mm:ss", Locale.US).format(Date())
            val tag = if (level == "W") "WARN" else "INFO"
            f.appendText("$tag $time $text\n")
        } catch (_: Exception) {}
    }
}
