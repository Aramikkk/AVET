package app.avet

import android.app.PendingIntent
import android.content.Intent
import android.graphics.drawable.Icon
import android.net.VpnService
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.service.quicksettings.Tile
import android.service.quicksettings.TileService
import android.util.Log
import java.io.File
import org.json.JSONObject

/**
 * The quick-settings tile: a tap switches the VPN. Off, it starts with the last config the app built (no screen opens);
 * only when there is nothing to start with (no VPN permission yet, no config made) does it open the app to connect.
 */
class AvetTile : TileService() {
    private val main = Handler(Looper.getMainLooper())

    override fun onStartListening() = refresh()

    private fun refresh(
        active: Boolean = AvetService.running || AvetService.connecting || AvetService.pausedHome,
    ) {
        val tile = qsTile ?: return
        tile.state = if (active) Tile.STATE_ACTIVE else Tile.STATE_INACTIVE
        tile.label = applicationInfo.loadLabel(packageManager)
        if (Build.VERSION.SDK_INT >= 29) {
            tile.subtitle = when {
                AvetService.connecting && !AvetService.running -> "Подключение…"
                AvetService.pausedHome -> "Дома · пауза"
                AvetService.running -> AvetService.currentLabel.ifEmpty { "Защищено" }
                else -> ""
            }
        }
        tile.icon = Icon.createWithResource(this, R.drawable.ic_notification)
        tile.updateTile()
    }

    override fun onClick() {
        if (AvetService.running || AvetService.connecting || AvetService.pausedHome) {
            if (AvetService.instance != null) {
                try {
                    startService(Intent(this, AvetService::class.java).setAction(AvetService.ACTION_STOP))
                } catch (e: Exception) {
                    Log.w("AvetTile", "stop from tile failed", e)
                }
            } else {
                AvetService.running = false
                AvetService.connecting = false
                AvetService.pausedHome = false
            }
            refresh(false)
            main.postDelayed({ refresh() }, 1500)
            return
        }
        if (startWithLastConfig()) {
            // the tile lights at once; the service's real state is read again a moment later
            refresh(true)
            main.postDelayed({ refresh() }, 2500)
            return
        }
        openApp()
    }

    companion object {
        fun requestUpdate(context: android.content.Context) {
            try {
                requestListeningState(context, android.content.ComponentName(context, AvetTile::class.java))
            } catch (_: Exception) {}
        }
    }

    /** Starts the service with the config of the last start; false when there is no permission or no config to do it. */
    private fun startWithLastConfig(): Boolean {
        return try {
            if (VpnService.prepare(this) != null) return false
            // (the config goes in its file: an intent cannot carry a big one)
            val name = listOf("last_start.json", "resume.json").firstOrNull { File(filesDir, it).exists() }
                ?: return false
            startForegroundService(
                Intent(this, AvetService::class.java)
                    .setAction(AvetService.ACTION_START)
                    .putExtra(AvetService.EXTRA_CONFIG_FILE, name),
            )
            true
        } catch (e: Exception) {
            Log.w("AvetTile", "start from the tile failed", e)
            false
        }
    }

    private fun openApp() {
        val intent = Intent(this, MainActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            .putExtra("connect", true)
        if (Build.VERSION.SDK_INT >= 34) {
            startActivityAndCollapse(
                PendingIntent.getActivity(this, 0, intent, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT),
            )
        } else {
            @Suppress("DEPRECATION")
            startActivityAndCollapse(intent)
        }
    }
}
