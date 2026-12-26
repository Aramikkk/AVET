package app.avet

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.VpnService
import android.os.Bundle
import android.util.Log
import android.view.View
import android.widget.RemoteViews
import java.io.File

/**
 * Shared base for AVET's 4 fixed-size Sand-style home screen widgets:
 * - [AvetWidgetMini] (`1×1` pure power button)
 * - [AvetWidgetCompact] (`2×1` country + power button)
 * - [AvetWidget] (`4×1` bar)
 * - [AvetWidgetCard] (`4×2` full editorial Sand card)
 */
abstract class AvetWidgetBase(private val kind: Kind) : AppWidgetProvider() {
    enum class Kind { BAR, MINI, COMPACT, CARD }

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
    ) {
        AvetWidget.updateProvider(context, javaClass, kind, appWidgetIds)
    }

    override fun onAppWidgetOptionsChanged(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetId: Int,
        newOptions: Bundle,
    ) {
        AvetWidget.updateProvider(context, javaClass, kind, intArrayOf(appWidgetId))
    }
}

/**
 * Internal (`android:exported="false"`) receiver for widget button actions so no third-party app can broadcast
 * `WIDGET_TOGGLE` or `WIDGET_NEXT` to toggle/switch the user's VPN without permission, and background stop/next
 * never crashes with `ForegroundServiceStartNotAllowedException` on Android 12+.
 */
class AvetWidgetToggleReceiver : android.content.BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        when (intent.action) {
            AvetWidget.ACTION_WIDGET_NEXT -> {
                if (AvetService.instance != null && AvetService.running && !AvetService.pausedHome) {
                    try {
                        context.startService(
                            Intent(context, AvetService::class.java).setAction(AvetService.ACTION_NEXT),
                        )
                    } catch (e: Exception) {
                        Log.w("AvetWidget", "ACTION_NEXT failed", e)
                    }
                } else {
                    AvetWidget.updateAll(context, force = true)
                }
            }
            AvetWidget.ACTION_WIDGET_TOGGLE -> {
                if (AvetService.running || AvetService.connecting || AvetService.pausedHome) {
                    val live = AvetService.instance != null
                    if (live) {
                        try {
                            context.startService(
                                Intent(context, AvetService::class.java).setAction(AvetService.ACTION_STOP),
                            )
                            return
                        } catch (e: Exception) {
                            Log.w("AvetWidget", "ACTION_STOP delivery failed, resetting flags", e)
                        }
                    }
                    AvetService.connecting = false
                    AvetService.running = false
                    AvetService.pausedHome = false
                    AvetWidget.updateAll(context, force = true)
                } else {
                    AvetService.connecting = true
                    AvetWidget.updateAll(context, force = true)
                    if (!AvetWidget.startWithLastConfig(context)) {
                        AvetService.connecting = false
                        AvetWidget.updateAll(context, force = true)
                        context.startActivity(
                            Intent(context, MainActivity::class.java)
                                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                                .putExtra("connect", true),
                        )
                    }
                }
            }
        }
    }
}

/** 4×1 «AVET · Панель» */
class AvetWidget : AvetWidgetBase(Kind.BAR) {
    companion object {
        const val ACTION_WIDGET_TOGGLE = "app.avet.WIDGET_TOGGLE"
        const val ACTION_WIDGET_NEXT = "app.avet.WIDGET_NEXT"
        private const val AMBER = 0xFFE6A23C.toInt()

        fun updateAll(context: Context, force: Boolean = false) {
            if (!force) {
                val pm = context.getSystemService(android.os.PowerManager::class.java)
                if (pm != null && !pm.isInteractive) return
            }
            val manager = AppWidgetManager.getInstance(context)
            val targets = listOf(
                Pair(AvetWidget::class.java, Kind.BAR),
                Pair(AvetWidgetMini::class.java, Kind.MINI),
                Pair(AvetWidgetCompact::class.java, Kind.COMPACT),
                Pair(AvetWidgetCard::class.java, Kind.CARD),
            )
            for ((cls, kind) in targets) {
                try {
                    val ids = manager.getAppWidgetIds(ComponentName(context, cls))
                    if (ids.isNotEmpty()) updateProvider(context, cls, kind, ids)
                } catch (e: Exception) {
                    Log.w("AvetWidget", "updateAll failed for ${cls.simpleName}", e)
                }
            }
        }

        internal fun updateProvider(
            context: Context,
            cls: Class<out AvetWidgetBase>,
            kind: Kind,
            ids: IntArray,
        ) {
            if (ids.isEmpty()) return
            val manager = AppWidgetManager.getInstance(context)
            val views = buildViews(context, kind)
            manager.updateAppWidget(ids, views)
        }

        private fun buildViews(context: Context, kind: Kind): RemoteViews {
            val spec = AvetWidgetRenderer.resolveSpec(context)
            val accent = spec.accent
            val ink = spec.ink
            val muted = spec.muted

            val running = AvetService.running
            val connecting = AvetService.connecting && !running
            val pausedHome = AvetService.pausedHome
            val ping = AvetService.currentPing
            val loss = AvetService.currentLoss
            val netText = if (AvetService.network == "mobile") "LTE" else "Wi-Fi"
            val subText = AvetService.currentSub
            val title = when {
                connecting -> "Подключение…"
                running -> AvetService.currentLabel.ifEmpty { "AVET" }
                pausedHome -> "Домашний Wi‑Fi"
                else -> "AVET"
            }
            val dotColor = when {
                running || connecting -> accent
                pausedHome -> AMBER
                else -> muted
            }

            val openIntent = PendingIntent.getActivity(
                context,
                9,
                Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
            )
            val toggleIntent = PendingIntent.getBroadcast(
                context,
                when (kind) {
                    Kind.BAR -> 10
                    Kind.MINI -> 12
                    Kind.CARD -> 14
                    Kind.COMPACT -> 16
                },
                Intent(context, AvetWidgetToggleReceiver::class.java).setAction(ACTION_WIDGET_TOGGLE),
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
            )
            val nextIntent = PendingIntent.getBroadcast(
                context,
                11,
                Intent(context, AvetWidgetToggleReceiver::class.java).setAction(ACTION_WIDGET_NEXT),
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
            )

            return when (kind) {
                Kind.BAR -> RemoteViews(context.packageName, R.layout.avet_widget).apply {
                    setImageViewBitmap(
                        R.id.widget_bg,
                        AvetWidgetRenderer.drawCardBackground(
                            420, 120, 34f, spec, running || connecting, pausedHome,
                        ),
                    )
                    val subtitle = when {
                        connecting -> "Запуск VPN…"
                        running -> listOfNotNull(
                            if (ping != null) "$ping мс" else null,
                            netText,
                        ).joinToString(" · ")
                        pausedHome -> "На паузе · дома"
                        else -> "Выключен"
                    }
                    setImageViewBitmap(
                        R.id.widget_flag,
                        AvetWidgetRenderer.drawFlagBadge(
                            72, spec, AvetService.currentFlag, running || connecting, pausedHome,
                        ),
                    )
                    setTextViewText(R.id.widget_title, title)
                    setTextColor(R.id.widget_title, ink)
                    setTextViewText(R.id.widget_subtitle, subtitle)
                    setTextColor(
                        R.id.widget_subtitle,
                        when {
                            pausedHome -> AMBER
                            connecting -> accent
                            else -> muted
                        },
                    )

                    setViewVisibility(R.id.widget_next, if (running) View.VISIBLE else View.GONE)
                    if (running) {
                        setImageViewBitmap(
                            R.id.widget_next,
                            AvetWidgetRenderer.drawBoltButton(76, spec, true),
                        )
                        setOnClickPendingIntent(R.id.widget_next, nextIntent)
                    }
                    setImageViewBitmap(
                        R.id.widget_power,
                        AvetWidgetRenderer.drawPowerRing(84, spec, running, pausedHome, connecting = connecting),
                    )
                    setOnClickPendingIntent(R.id.widget_power, toggleIntent)
                    setOnClickPendingIntent(R.id.widget_root, openIntent)
                }

                Kind.MINI -> RemoteViews(context.packageName, R.layout.avet_widget_mini).apply {
                    setImageViewBitmap(
                        R.id.widget_bg,
                        AvetWidgetRenderer.drawCardBackground(
                            140, 140, 36f, spec, running || connecting, pausedHome,
                        ),
                    )
                    setImageViewBitmap(
                        R.id.widget_power,
                        AvetWidgetRenderer.drawPowerRing(112, spec, running, pausedHome, connecting = connecting),
                    )
                    setOnClickPendingIntent(R.id.widget_power, toggleIntent)
                    setOnClickPendingIntent(R.id.widget_root, toggleIntent)
                }

                Kind.COMPACT -> RemoteViews(context.packageName, R.layout.avet_widget_compact).apply {
                    setImageViewBitmap(
                        R.id.widget_bg,
                        AvetWidgetRenderer.drawCardBackground(
                            260, 120, 34f, spec, running || connecting, pausedHome,
                        ),
                    )
                    setImageViewBitmap(R.id.widget_dot, AvetWidgetRenderer.drawStatusDot(dotColor, 9))
                    val compactTitle = when {
                        connecting -> "Подключение…"
                        pausedHome -> "Дома"
                        running -> AvetService.currentLabel.ifEmpty { "AVET" }
                        else -> "AVET"
                    }
                    setTextViewText(R.id.widget_title, compactTitle)
                    setTextColor(R.id.widget_title, ink)

                    val pingText = when {
                        connecting -> "Запуск…"
                        pausedHome -> "На паузе"
                        running && ping != null -> "$ping мс"
                        running -> "В сети"
                        else -> "Выключен"
                    }
                    setTextViewText(R.id.widget_ping, pingText)
                    setTextColor(
                        R.id.widget_ping,
                        when {
                            pausedHome -> AMBER
                            connecting -> accent
                            running -> ink
                            else -> muted
                        },
                    )
                    if (running) {
                        setViewVisibility(R.id.widget_subtitle, View.VISIBLE)
                        setTextViewText(R.id.widget_subtitle, "· $netText")
                        setTextColor(R.id.widget_subtitle, muted)
                    } else {
                        setViewVisibility(R.id.widget_subtitle, View.GONE)
                    }
                    setImageViewBitmap(
                        R.id.widget_power,
                        AvetWidgetRenderer.drawPowerRing(80, spec, running, pausedHome, connecting = connecting),
                    )
                    setOnClickPendingIntent(R.id.widget_power, toggleIntent)
                    setOnClickPendingIntent(R.id.widget_root, openIntent)
                }

                Kind.CARD -> RemoteViews(context.packageName, R.layout.avet_widget_card).apply {
                    setImageViewBitmap(
                        R.id.widget_bg,
                        AvetWidgetRenderer.drawCardBackground(
                            420, 230, 38f, spec, running || connecting, pausedHome,
                        ),
                    )
                    setImageViewBitmap(
                        R.id.widget_status_bg,
                        AvetWidgetRenderer.drawStatusPillBg(240, 46, spec),
                    )
                    val meta = when {
                        connecting -> "Поднимаю туннель…"
                        running -> listOfNotNull(
                            subText.takeIf { it.isNotEmpty() },
                            netText,
                        ).joinToString(" · ")
                        pausedHome -> "В доверенной сети"
                        else -> "Готов к подключению"
                    }
                    setImageViewBitmap(
                        R.id.widget_flag,
                        AvetWidgetRenderer.drawFlagBadge(
                            62, spec, AvetService.currentFlag, running || connecting, pausedHome,
                        ),
                    )
                    setTextViewText(R.id.widget_title, title)
                    setTextColor(R.id.widget_title, ink)
                    setTextViewText(R.id.widget_subtitle, meta)
                    setTextColor(R.id.widget_subtitle, if (connecting) accent else muted)

                    setViewVisibility(R.id.widget_next, if (running) View.VISIBLE else View.GONE)
                    if (running) {
                        setImageViewBitmap(
                            R.id.widget_next,
                            AvetWidgetRenderer.drawBoltButton(64, spec, true),
                        )
                        setOnClickPendingIntent(R.id.widget_next, nextIntent)
                    }

                    setImageViewBitmap(
                        R.id.widget_signal_bar,
                        AvetWidgetRenderer.drawSignalBar(
                            spec, running, pausedHome, AvetService.recentPings,
                        ),
                    )

                    val bigPing = if (running && ping != null) "$ping" else "—"
                    setTextViewText(R.id.widget_ping, bigPing)
                    setTextColor(R.id.widget_ping, if (running && ping != null) ink else muted)
                    setViewVisibility(
                        R.id.widget_ping_unit,
                        if (running && ping != null) View.VISIBLE else View.GONE,
                    )
                    setTextColor(R.id.widget_ping_unit, muted)

                    setImageViewBitmap(R.id.widget_dot, AvetWidgetRenderer.drawStatusDot(dotColor, 10))
                    val pillText = when {
                        connecting -> "Подключение…"
                        running -> "Защищено · $loss% потерь"
                        pausedHome -> "На паузе · дома"
                        else -> "Нажмите для защиты"
                    }
                    setTextViewText(R.id.widget_status_text, pillText)
                    setTextColor(
                        R.id.widget_status_text,
                        when {
                            pausedHome -> AMBER
                            connecting -> accent
                            else -> ink
                        },
                    )

                    setImageViewBitmap(
                        R.id.widget_power,
                        AvetWidgetRenderer.drawPowerRing(102, spec, running, pausedHome, connecting = connecting),
                    )
                    setOnClickPendingIntent(R.id.widget_power, toggleIntent)
                    setOnClickPendingIntent(R.id.widget_root, openIntent)
                }
            }
        }

        internal fun startWithLastConfig(context: Context): Boolean {
            return try {
                if (VpnService.prepare(context) != null) return false
                val name = listOf("last_start.json", "resume.json").firstOrNull {
                    File(context.filesDir, it).exists()
                } ?: return false
                context.startForegroundService(
                    Intent(context, AvetService::class.java)
                        .setAction(AvetService.ACTION_START)
                        .putExtra(AvetService.EXTRA_CONFIG_FILE, name),
                )
                true
            } catch (e: Exception) {
                Log.w("AvetWidget", "startWithLastConfig failed", e)
                false
            }
        }
    }
}

/** 1×1 «AVET · Кнопка 1×1» */
class AvetWidgetMini : AvetWidgetBase(Kind.MINI)

/** 2×1 «AVET · Компакт 2×1» */
class AvetWidgetCompact : AvetWidgetBase(Kind.COMPACT)

/** 4×2 «AVET · Карточка 4×2» */
class AvetWidgetCard : AvetWidgetBase(Kind.CARD)
