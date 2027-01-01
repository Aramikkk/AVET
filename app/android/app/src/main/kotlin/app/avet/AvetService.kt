package app.avet

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Intent
import android.content.pm.ServiceInfo
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.net.NetworkRequest
import android.net.VpnService
import android.os.Build
import android.os.ParcelFileDescriptor
import android.util.Log
import app.avet.R
import app.avet.libbox.BridgeOptions
import app.avet.libbox.BridgeSession
import app.avet.libbox.CommandServer
import app.avet.libbox.CommandServerHandler
import app.avet.libbox.ConnectionOwner
import app.avet.libbox.ExchangeContext
import app.avet.libbox.InterfaceUpdateListener
import app.avet.libbox.Libbox
import app.avet.libbox.LocalDNSTransport
import app.avet.libbox.NeighborUpdateListener
import app.avet.libbox.NetworkInterface
import app.avet.libbox.NetworkInterfaceIterator
import app.avet.libbox.Notification as BoxNotification
import app.avet.libbox.OverrideOptions
import app.avet.libbox.PlatformInterface
import app.avet.libbox.PlatformUser
import app.avet.libbox.SetupOptions
import app.avet.libbox.ShellSession
import app.avet.libbox.StringIterator
import app.avet.libbox.SystemProxyStatus
import app.avet.libbox.TunOptions
import app.avet.libbox.WIFIState
import java.io.File
import java.net.InetAddress
import java.net.InetSocketAddress
import java.util.concurrent.CountDownLatch
import java.util.concurrent.Executors
import java.util.concurrent.LinkedBlockingQueue
import java.util.concurrent.ThreadPoolExecutor
import java.util.concurrent.TimeUnit

/**
 * AVET's VPN on the phone: the sing-box core (libbox) runs here, the device's traffic comes to it through a TUN, and
 * the core's own sockets are kept out of the VPN.
 */
class AvetService : VpnService(), PlatformInterface, CommandServerHandler {
    companion object {
        const val ACTION_START = "app.avet.START"
        const val ACTION_STOP = "app.avet.STOP"
        const val ACTION_NEXT = "app.avet.NEXT"
        const val ACTION_RESUME_HOME = "app.avet.RESUME_HOME"
        const val EXTRA_CONFIG = "config"

        /** the name of a file in the app's own folder that holds the config, the secret and the memory (see onStartCommand) */
        const val EXTRA_CONFIG_FILE = "configFile"
        const val EXTRA_SECRET = "secret"
        private const val TAG = "AvetService"
        private const val CHANNEL = "vpn_quiet"
        private const val NOTICE_ID = 1

        @Volatile var running = false
        @Volatile var connecting = false
        @Volatile var pausedHome = false
        @Volatile var currentLabel = ""
        @Volatile var currentFlag = ""
        @Volatile var currentPing: Int? = null
        @Volatile var currentLoss: Int = 0
        @Volatile var currentSub = ""
        @Volatile var recentPings: IntArray = IntArray(0)
        @Volatile var startedAt = 0L

        fun appendPingSample(delayMs: Int) {
            val prev = recentPings
            val next = if (prev.size >= 24) {
                IntArray(24) { i -> if (i == 23) delayMs else prev[prev.size - 23 + i] }
            } else {
                prev + delayMs
            }
            recentPings = next
        }

        /** Extracts a leading flag emoji (2 regional indicator codepoints) and clean label text. */
        fun splitFlagAndTitle(raw: String): Pair<String, String> {
            val s = raw.trim()
            val codes = ArrayList<Int>(2)
            var i = 0
            while (i < s.length) {
                val cp = s.codePointAt(i)
                val step = Character.charCount(cp)
                if (cp in 0x1F1E6..0x1F1FF) {
                    codes.add(cp)
                    if (codes.size == 2) {
                        val flag = String(intArrayOf(codes[0], codes[1]), 0, 2)
                        val title = s.removeRange(i + step - (Character.charCount(codes[0]) + step), i + step)
                            .replace(Regex("^\\s+|\\s+$"), "")
                            .replace(Regex("\\s+"), " ")
                        return Pair(flag, if (title.isNotEmpty()) title else s)
                    }
                } else {
                    codes.clear()
                }
                i += step
            }
            return Pair("", s)
        }

        /** whether the app's screen is in front: then it keeps the statistics itself, else the collector does */
        @Volatile var uiForeground = false

        /** how many screens of the app live (their Dart side runs): with none, [Rescue] looks after the connection */
        @Volatile var screens = 0

        /** the service while it runs: the app sends it the text of the notification */
        @Volatile var instance: AvetService? = null
        @Volatile var lastError: String? = null

        /** The network the core's servers are for now: "wifi" or "mobile". */
        @Volatile var network = ""

        /** How many times the servers were switched to the other network since the start. */
        @Volatile var switches = 0

        /** How long the new network has to hold before the servers follow it (a short drop doesn't switch). */
        private const val SETTLE_MS = 300L
        @Volatile private var setUp = false
        @Volatile private var memoryMb = 450
    }

    private var server: CommandServer? = null
    private var tun: ParcelFileDescriptor? = null
    private val connectivity by lazy { getSystemService(ConnectivityManager::class.java) }
    @Volatile private var networkCallback: ConnectivityManager.NetworkCallback? = null

    // the config (both networks' servers in it) and the key of the core's local control
    @Volatile private var config = ""
    @Volatile internal var secret = ""
        private set
    private val rescue by lazy { Rescue(this) }
    private val main = android.os.Handler(android.os.Looper.getMainLooper())
    private val reloads = Executors.newSingleThreadExecutor()
    private var pendingSwitch: Runnable? = null
    private var pendingTestGroup: Runnable? = null
    private var pendingHomeCheck: Runnable? = null
    @Volatile private var homeManualOverrideGw = ""
    @Volatile private var homeWatchCallback: ConnectivityManager.NetworkCallback? = null
    @Volatile private var lastTestGroupKind = ""
    @Volatile private var lastTestGroupAt = 0L
    @Volatile private var lastBgServer = ""
    @Volatile private var lastBgNet = ""
    @Volatile private var lastBgPing: Int? = null
    @Volatile private var screenOnRegistered = false
    private var screenWatchRegistered = false
    @Volatile private var screenOffAt = 0L
    @Volatile private var wasDeviceIdle = false
    @Volatile private var needsIdleReset = false
    private val startGen = java.util.concurrent.atomic.AtomicInteger(0)

    private fun isScreenOn(): Boolean =
        getSystemService(android.os.PowerManager::class.java)?.isInteractive ?: true

    private fun runReload(task: () -> Unit) {
        try {
            reloads.execute { task() }
        } catch (_: java.util.concurrent.RejectedExecutionException) {
        }
    }

    private val screenOnWatch = object : android.content.BroadcastReceiver() {
        override fun onReceive(context: android.content.Context, intent: Intent) {
            when (intent.action) {
                Intent.ACTION_SCREEN_OFF -> {
                    screenOffAt = android.os.SystemClock.elapsedRealtime()
                }
                android.os.PowerManager.ACTION_DEVICE_IDLE_MODE_CHANGED -> {
                    val power = getSystemService(android.os.PowerManager::class.java)
                    if (power?.isDeviceIdleMode == true) {
                        wasDeviceIdle = true
                        needsIdleReset = true
                        runReload {
                            if (!running) return@runReload
                            try {
                                server?.pause()
                                Diag.log("I service: doze pause")
                            } catch (_: Exception) {}
                        }
                    } else {
                        wasDeviceIdle = false
                        runReload {
                            if (!running) return@runReload
                            try { server?.wake() } catch (_: Exception) {}
                        }
                    }
                }
                Intent.ACTION_SCREEN_ON -> {
                    val now = android.os.SystemClock.elapsedRealtime()
                    val sleptMs = if (screenOffAt > 0L) (now - screenOffAt).coerceAtLeast(0L) else 0L
                    screenOffAt = 0L
                    if (running) {
                        AvetWidget.updateAll(this@AvetService, force = true)
                        refreshNotice()
                        val doze = wasDeviceIdle || needsIdleReset
                        if (doze || sleptMs >= 5 * 60_000L) {
                            wasDeviceIdle = false
                            val am = getSystemService(android.media.AudioManager::class.java)
                            val mediaBusy = am != null &&
                                (am.mode != android.media.AudioManager.MODE_NORMAL || am.isMusicActive)
                            runReload {
                                if (!running) return@runReload
                                try {
                                    server?.wake()
                                    if (!mediaBusy) {
                                        needsIdleReset = false
                                        server?.resetNetwork()
                                        Diag.log("I service: wake resetNetwork after ${sleptMs / 1000}s (doze=$doze)")
                                    } else {
                                        Diag.log("I service: screen on: skip resetNetwork (call/media active)")
                                    }
                                } catch (e: Exception) {
                                    note("W", "wake resetNetwork failed", e)
                                }
                            }
                        }
                    } else if (pausedHome) {
                        wasDeviceIdle = false
                        needsIdleReset = false
                        AvetWidget.updateAll(this@AvetService, force = true)
                    }
                }
            }
        }
    }

    /** The last start, kept while the VPN is wanted: the system starts the service again from it if it killed the process. */
    private val resumeFile by lazy { File(filesDir, "resume.json") }
    @Volatile private var userStop = false
    private val restarts = ArrayDeque<Long>()

    private fun saveResume(config: String, secret: String, memory: Int) {
        try {
            val tmp = File(filesDir, "resume.json.tmp")
            tmp.writeText(
                org.json.JSONObject().put("config", config).put("secret", secret).put("memoryMb", memory).toString(),
            )
            if (!tmp.renameTo(resumeFile)) {
                tmp.copyTo(resumeFile, overwrite = true)
                tmp.delete()
            }
        } catch (_: Exception) {}
    }

    private fun clearResume() {
        try { resumeFile.delete() } catch (_: Exception) {}
    }

    /** A line of the logcat and of the diagnostic log. */
    private fun note(level: String, text: String, e: Throwable? = null) {
        when (level) {
            "E" -> Log.e(TAG, text, e)
            "W" -> Log.w(TAG, text, e)
            else -> Log.i(TAG, text)
        }
        Diag.log("$level service: $text" + (e?.let { " (" + it.javaClass.simpleName + ": " + it.message + ")" } ?: ""))
    }



    /** whether the Superlight mode is on (read from the settings file the app keeps) */
    private fun superLight(): Boolean = try {
        org.json.JSONObject(File(filesDir, "rules.json").readText()).optBoolean("superLight", false)
    } catch (_: Exception) {
        false
    }

    /** Every few minutes while the VPN runs: the memory, the battery, the state of the system, the network. */
    private val sampler = object : Runnable {
        override fun run() {
            if (!running) return
            try {
                val rt = Runtime.getRuntime()
                val status = File("/proc/self/status").readLines()
                val rss = status.firstOrNull { it.startsWith("VmRSS") }?.filter { it.isDigit() }?.toLongOrNull()?.div(1024)
                val threads = status.firstOrNull { it.startsWith("Threads") }?.filter { it.isDigit() }
                val battery = registerReceiver(null, android.content.IntentFilter(Intent.ACTION_BATTERY_CHANGED))
                val level = battery?.getIntExtra(android.os.BatteryManager.EXTRA_LEVEL, -1) ?: -1
                val charging = (battery?.getIntExtra(android.os.BatteryManager.EXTRA_PLUGGED, 0) ?: 0) != 0
                val power = getSystemService(android.os.PowerManager::class.java)
                Diag.log(
                    "I sample: up=${(System.currentTimeMillis() - startedAt) / 60000}min rss=${rss}MB " +
                        "heap=${(rt.totalMemory() - rt.freeMemory()) / 1048576}MB threads=$threads battery=$level% " +
                        "charging=$charging idle=${power.isDeviceIdleMode} saver=${power.isPowerSaveMode} " +
                        "free=${power.isIgnoringBatteryOptimizations(packageName)} net=$network switches=$switches " +
                        "collector=${collector != null} ui=$uiForeground",
                )
                // the tail of the core's own log (warnings/errors/smart transitions only, so INFO/DEBUG user domains
                // are never mirrored to external storage)
                val box = File(filesDir, "box.log")
                val dir = Diag.dir()
                if (box.exists() && dir != null) {
                    val safeTail = box.readLines().takeLast(400).filter { line ->
                        line.contains(" WARN ") || line.contains(" ERROR ") || line.contains(" FATAL ") ||
                            line.contains(" sub: ") || line.contains("smart[")
                    }.takeLast(300)
                    File(dir, "box-tail.log").writeText(safeTail.joinToString("\n"))
                }
            } catch (e: Exception) {
                Diag.log("W sample failed: ${e.message}")
            }
            // (Superlight: less often)
            main.postDelayed(this, if (superLight()) 20 * 60_000L else 5 * 60_000L)
        }
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        Diag.init(this)
        Diag.log("I service: onStartCommand action=${intent?.action} restart=${intent == null}")
        if (intent?.action == ACTION_STOP) {
            userStop = true
            startGen.incrementAndGet()
            connecting = false
            pausedHome = false
            homeManualOverrideGw = ""
            unregisterHomeWatch()
            clearResume()
            stopCore()
            AvetWidget.updateAll(this, force = true)
            AvetTile.requestUpdate(this)
            stopSelf()
            return START_NOT_STICKY
        }
        if (intent?.action == ACTION_NEXT) {
            if (running && !pausedHome) {
                reloads.execute { switchNextServer() }
            }
            return START_STICKY
        }
        if (intent?.action == ACTION_RESUME_HOME) {
            homeManualOverrideGw = wifiGateway()
            val gen = startGen.incrementAndGet()
            reloads.execute { resumeFromHome(gen) }
            return START_STICKY
        }
        val explicitUserStart =
            intent?.action == ACTION_START ||
                intent?.hasExtra(EXTRA_CONFIG) == true ||
                intent?.hasExtra(EXTRA_CONFIG_FILE) == true
        val (homeOn, homes) = homeSettings()
        val currentGw = wifiGateway()
        // When Android Always-On VPN sends VpnService after pauseForHome() closed the TUN at home, stay paused at home
        // instead of treating the system callback as a manual user override.
        if (!explicitUserStart && homeOn && currentGw.isNotEmpty() && homes.contains(currentGw)) {
            if (pausedHome) {
                return START_STICKY
            }
            if (resumeFile.exists() && !userStop) {
                try {
                    val last = org.json.JSONObject(resumeFile.readText())
                    memoryMb = last.optInt("memoryMb", 450)
                    config = withMemoryLimit(last.getString("config"))
                    secret = last.optString("secret", "")
                    pausedHome = true
                    connecting = false
                    running = false
                    noticeExtra = "Домашний Wi-Fi · на паузе"
                    registerHomeWatch()
                    showNotice("wifi")
                    AvetWidget.updateAll(this, force = true)
                    AvetTile.requestUpdate(this)
                    return START_STICKY
                } catch (_: Exception) {}
            }
        }
        userStop = false
        pausedHome = false
        unregisterHomeWatch()
        if (explicitUserStart && homeOn && currentGw.isNotEmpty() && homes.contains(currentGw)) {
            homeManualOverrideGw = currentGw
        } else if (explicitUserStart) {
            homeManualOverrideGw = ""
        }
        // Call startForeground() immediately before reading/parsing multi-MB configs on the main thread
        // so Android 8-16's 5-second FGS deadline is never missed.
        val kind = kindOf(currentUnderlying())
        noticeExtra = null
        showNotice(kind)
        val rawCfg = intent?.getStringExtra(EXTRA_CONFIG)
        val rawKey = intent?.getStringExtra(EXTRA_SECRET) ?: ""
        val rawMemory = intent?.getIntExtra("memoryMb", 450) ?: 450
        val fromFile = intent?.getStringExtra(EXTRA_CONFIG_FILE)
        val hasCandidate = rawCfg != null ||
            (fromFile != null && File(filesDir, fromFile).exists()) ||
            resumeFile.exists()
        if (!hasCandidate) {
            note("E", "no config available to start VPN")
            lastError = "Нет сохранённого конфига VPN"
            running = false
            connecting = false
            stopForeground(STOP_FOREGROUND_REMOVE)
            stopSelf()
            return START_NOT_STICKY
        }
        lastError = null
        running = false
        switches = 0
        connecting = true
        AvetTile.requestUpdate(this)
        val gen = startGen.incrementAndGet()
        reloads.execute {
            var cfg = rawCfg
            var key = rawKey
            var memory = rawMemory
            if (cfg == null && fromFile != null) {
                try {
                    val last = org.json.JSONObject(File(filesDir, fromFile).readText())
                    cfg = last.getString("config")
                    key = last.optString("secret", "")
                    memory = last.optInt("memoryMb", 450)
                } catch (e: Exception) {
                    note("E", "the config file could not be read: ${e.message}")
                }
            }
            if (cfg == null) {
                try {
                    val last = org.json.JSONObject(resumeFile.readText())
                    cfg = last.getString("config")
                    key = last.optString("secret", "")
                    memory = last.optInt("memoryMb", 450)
                    note("W", "started again by the system: resuming the VPN")
                } catch (e: Exception) {
                    note("E", "resume config could not be read: ${e.message}")
                    if (gen == startGen.get()) {
                        lastError = "Не удалось прочитать конфиг VPN"
                        main.post {
                            if (gen == startGen.get()) {
                                running = false
                                connecting = false
                                stopForeground(STOP_FOREGROUND_REMOVE)
                                AvetTile.requestUpdate(this)
                                stopSelf()
                            }
                        }
                    }
                    return@execute
                }
            } else {
                saveResume(cfg, key, memory)
            }
            if (userStop || gen != startGen.get()) return@execute
            memoryMb = memory
            secret = key
            config = withMemoryLimit(cfg)
            startCore(kind, gen)
        }
        return START_STICKY
    }

    override fun onRevoke() {
        Diag.log("W service: the VPN permission was revoked")
        userStop = true
        startGen.incrementAndGet()
        pausedHome = false
        homeManualOverrideGw = ""
        unregisterHomeWatch()
        clearResume()
        stopCore()
        AvetWidget.updateAll(this, force = true)
        AvetTile.requestUpdate(this)
        stopSelf()
    }

    override fun onDestroy() {
        Diag.log("I service: onDestroy (userStop=$userStop)")
        startGen.incrementAndGet()
        instance = null
        pausedHome = false
        unregisterHomeWatch()
        stopCore()
        try { reloads.shutdownNow() } catch (_: Exception) {}
        try { dnsExecutor.shutdownNow() } catch (_: Exception) {}
        super.onDestroy()
    }

    /** "mobile" for cellular data, "wifi" for the rest (Wi-Fi, Ethernet, unknown). */
    private fun kindOf(network: Network?): String {
        val caps = network?.let { connectivity.getNetworkCapabilities(it) } ?: return "wifi"
        return if (caps.hasTransport(NetworkCapabilities.TRANSPORT_CELLULAR) &&
            !caps.hasTransport(NetworkCapabilities.TRANSPORT_WIFI)
        ) "mobile" else "wifi"
    }

    /**
     * The device moved to another network: once it holds for [SETTLE_MS], the choice is pointed at that network's own
     * automatic group. The core is not restarted: the TUN and the core stay, only the way out changes (connections
     * made through the old network are interrupted so they come back through the new one).
     */
    private fun onNetwork(kind: String) {
        pendingSwitch?.let { main.removeCallbacks(it) }
        pendingSwitch = null
        pendingTestGroup?.let { main.removeCallbacks(it) }
        pendingTestGroup = null
        scheduleHomeCheck(800L)
        if (!running || kind == network) return
        val task = Runnable {
            pendingSwitch = null
            if (!running || kind == network || kindOf(currentUnderlying()) != kind) return@Runnable
            reloads.execute {
                try {
                    if (!running || kindOf(currentUnderlying() ?: return@execute) != kind) return@execute
                    choose("auto-$kind")
                    network = kind
                    switches++
                    note("I", "servers switched to $kind")
                    // (the text of before names the other network and its server)
                    main.post { noticeExtra = null; showNotice(kind) }
                    // Debounce full group probes so rapid Wi-Fi <-> LTE flapping doesn't trigger thread bursts.
                    main.post {
                        pendingTestGroup?.let { main.removeCallbacks(it) }
                        val probe = Runnable {
                            pendingTestGroup = null
                            if (!running || network != kind || kindOf(currentUnderlying()) != kind) return@Runnable
                            val now = System.currentTimeMillis()
                            if (lastTestGroupKind == kind && now - lastTestGroupAt < 12_000L) return@Runnable
                            lastTestGroupKind = kind
                            lastTestGroupAt = now
                            reloads.execute {
                                if (!running || network != kind) return@execute
                                try {
                                    testGroup("auto-$kind")
                                } catch (e: Exception) {
                                    note("E", "testGroup $kind failed", e)
                                }
                            }
                        }
                        pendingTestGroup = probe
                        main.postDelayed(probe, 2_500L)
                    }
                    main.postDelayed({ refreshNotice() }, 6000)
                } catch (e: Exception) {
                    note("E", "switch to $kind failed", e)
                    lastError = e.message ?: e.toString()
                }
            }
        }
        pendingSwitch = task
        main.postDelayed(task, SETTLE_MS)
    }

    private var ticks = 0

    /** Every 10 s while running (or paused at home): keep servers aligned with network and manage home Wi-Fi pause. */
    private val watch = object : Runnable {
        override fun run() {
            if (!running && !pausedHome) return
            checkHomePause()
            if (running) {
                val kind = kindOf(currentUnderlying())
                if (currentUnderlying() != null && kind != network && pendingSwitch == null) {
                    note("I", "check: network is $kind, servers are for $network")
                    onNetwork(kind)
                }
                if (++ticks % 3 == 0) refreshNotice()
                if (ticks % 2 == 0) rescue.tick(currentUnderlying() != null)
            }
            main.postDelayed(this, 10_000)
        }
    }

    private fun wifiGateway(): String {
        return try {
            @Suppress("DEPRECATION")
            for (n in connectivity.allNetworks) {
                val caps = connectivity.getNetworkCapabilities(n) ?: continue
                if (!caps.hasTransport(NetworkCapabilities.TRANSPORT_WIFI)) continue
                if (caps.hasTransport(NetworkCapabilities.TRANSPORT_VPN)) continue
                val lp = connectivity.getLinkProperties(n) ?: continue
                for (r in lp.routes) {
                    if (r.isDefaultRoute && r.gateway != null) {
                        val addr = r.gateway!!.hostAddress ?: ""
                        if (addr.isNotEmpty()) return addr
                    }
                }
            }
            ""
        } catch (_: Exception) {
            ""
        }
    }

    private fun homeSettings(): Pair<Boolean, Set<String>> {
        return try {
            val file = File(filesDir, "rules.json")
            if (!file.exists()) return Pair(false, emptySet())
            val j = org.json.JSONObject(file.readText())
            val enabled = j.optBoolean("homePause", false)
            val arr = j.optJSONArray("homes") ?: return Pair(enabled, emptySet())
            val set = LinkedHashSet<String>()
            for (i in 0 until arr.length()) {
                val v = arr.optString(i, "").trim()
                if (v.isNotEmpty()) set.add(v)
            }
            Pair(enabled, set)
        } catch (_: Exception) {
            Pair(false, emptySet())
        }
    }

    private fun scheduleHomeCheck(delayMs: Long = 1000L) {
        pendingHomeCheck?.let { main.removeCallbacks(it) }
        val task = Runnable {
            pendingHomeCheck = null
            checkHomePause()
        }
        pendingHomeCheck = task
        main.postDelayed(task, delayMs)
    }

    private fun registerHomeWatch() {
        if (homeWatchCallback != null) return
        val cb = object : ConnectivityManager.NetworkCallback() {
            override fun onAvailable(network: Network) = scheduleHomeCheck(800L)
            override fun onLinkPropertiesChanged(network: Network, linkProperties: android.net.LinkProperties) = scheduleHomeCheck(800L)
            override fun onLost(network: Network) = scheduleHomeCheck(800L)
        }
        homeWatchCallback = cb
        try {
            val req = NetworkRequest.Builder()
                .addCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET)
                .addCapability(NetworkCapabilities.NET_CAPABILITY_NOT_VPN)
                .build()
            if (Build.VERSION.SDK_INT >= 31) {
                connectivity.registerBestMatchingNetworkCallback(req, cb, main)
            } else {
                connectivity.registerNetworkCallback(req, cb)
            }
        } catch (e: Exception) {
            homeWatchCallback = null
            note("W", "home watch register failed", e)
        }
    }

    private fun unregisterHomeWatch() {
        pendingHomeCheck?.let { main.removeCallbacks(it) }
        pendingHomeCheck = null
        homeWatchCallback?.let { try { connectivity.unregisterNetworkCallback(it) } catch (_: Exception) {} }
        homeWatchCallback = null
    }

    private fun checkHomePause() {
        if (userStop) return
        val (enabled, homes) = homeSettings()
        if (!enabled || homes.isEmpty()) {
            if (pausedHome) {
                val gen = startGen.incrementAndGet()
                reloads.execute { resumeFromHome(gen) }
            }
            return
        }
        val gw = wifiGateway()
        if (gw != homeManualOverrideGw) homeManualOverrideGw = ""
        val atHome = gw.isNotEmpty() && homes.contains(gw) && gw != homeManualOverrideGw
        if (atHome && running && !pausedHome) {
            reloads.execute { pauseForHome() }
        } else if (!atHome && pausedHome) {
            val gen = startGen.incrementAndGet()
            reloads.execute { resumeFromHome(gen) }
        }
    }

    private fun pauseForHome() {
        if (!running || pausedHome || userStop) return
        note("I", "home Wi-Fi detected: pausing VPN")
        startGen.incrementAndGet()
        stopCollector()
        pendingSwitch?.let { main.removeCallbacks(it) }
        pendingSwitch = null
        pendingTestGroup?.let { main.removeCallbacks(it) }
        pendingTestGroup = null
        try { server?.closeService() } catch (_: Exception) {}
        try { server?.close() } catch (_: Exception) {}
        server = null
        try { tun?.close() } catch (_: Exception) {}
        tun = null
        networkCallback?.let { try { connectivity.unregisterNetworkCallback(it) } catch (_: Exception) {} }
        networkCallback = null
        running = false
        connecting = false
        pausedHome = true
        screenOffAt = 0L
        wasDeviceIdle = false
        recentPings = IntArray(0)
        lastBgServer = ""
        lastBgNet = ""
        lastBgPing = null
        noticeExtra = "Домашний Wi-Fi · на паузе"
        main.post {
            registerHomeWatch()
            showNotice(noticeKind)
            main.removeCallbacks(watch)
            main.postDelayed(watch, 10_000)
            AvetWidget.updateAll(this, force = true)
            AvetTile.requestUpdate(this)
        }
    }

    private fun resumeFromHome(gen: Int = startGen.get()) {
        if (!pausedHome || userStop || config.isEmpty()) return
        note("I", "left home Wi-Fi: resuming VPN")
        main.post { unregisterHomeWatch() }
        pausedHome = false
        connecting = true
        noticeExtra = null
        val kind = kindOf(currentUnderlying())
        main.post {
            showNotice(kind)
            AvetTile.requestUpdate(this)
        }
        startCore(kind, gen)
    }

    private fun countryKeyOf(tag: String): String {
        val codes = ArrayList<Int>(2)
        var i = 0
        while (i < tag.length) {
            val cp = tag.codePointAt(i)
            i += Character.charCount(cp)
            if (cp in 0x1F1E6..0x1F1FF) {
                codes.add(cp)
                if (codes.size == 2) return String(intArrayOf(codes[0], codes[1]), 0, 2)
            } else if (codes.isNotEmpty()) {
                codes.clear()
            }
        }
        return tag.trim().split(Regex("\\s+")).firstOrNull()?.lowercase() ?: tag.lowercase()
    }

    private fun prettyLabel(tag: String): String {
        return try {
            val labels = File(filesDir, "labels.json")
            if (labels.exists()) org.json.JSONObject(labels.readText()).optString(tag, "").ifEmpty { tag } else tag
        } catch (_: Exception) {
            tag
        }
    }

    private fun switchNextServer() {
        if (!running || pausedHome || secret.isEmpty()) return
        try {
            val c = java.net.URL("http://127.0.0.1:9090/proxies").openConnection() as java.net.HttpURLConnection
            val body = try {
                c.connectTimeout = 3000
                c.readTimeout = 3000
                c.setRequestProperty("Authorization", "Bearer $secret")
                c.inputStream.bufferedReader().use { it.readText() }
            } finally {
                c.disconnect()
            }
            val proxies = org.json.JSONObject(body).optJSONObject("proxies") ?: return
            val groupName = "auto-" + network.ifEmpty { "wifi" }
            var allArr = proxies.optJSONObject(groupName)?.optJSONArray("all")
            var tags = ArrayList<String>(allArr?.length() ?: 0)
            if (allArr != null) {
                for (i in 0 until allArr.length()) {
                    val t = allArr.optString(i, "")
                    if (t.isNotEmpty() && !t.startsWith("auto-")) tags.add(t)
                }
            }
            // Only expand beyond auto-<net> when onlyPinned is enabled, and strictly within the active network's pool
            // so LTE БС and Wi-Fi servers never cross-contaminate.
            if (tags.size <= 1) {
                val rulesJson = try {
                    val rf = File(filesDir, "rules.json")
                    if (rf.exists()) org.json.JSONObject(rf.readText()) else null
                } catch (_: Exception) { null }
                val onlyPinned = rulesJson?.optBoolean("onlyPinned", false) == true
                if (onlyPinned) {
                    val netKey = network.ifEmpty { "wifi" }
                    val allowed: Set<String>? = try {
                        val nf = File(filesDir, "network_tags.json")
                        val arr = if (nf.exists()) org.json.JSONObject(nf.readText()).optJSONArray(netKey) else null
                        if (arr != null && arr.length() > 0) {
                            HashSet<String>(arr.length()).apply {
                                for (i in 0 until arr.length()) {
                                    val s = arr.optString(i, "")
                                    if (s.isNotEmpty()) add(s)
                                }
                            }
                        } else null
                    } catch (_: Exception) { null }
                    val byNetwork = rulesJson?.optBoolean("byNetwork", true) ?: true
                    val mobileOnlyRe = Regex("(?i)LTE[\\s\\-]*Only|(?<![А-Яа-яA-Za-z])(БС|обход|антиглушилка)(?![А-Яа-яA-Za-z])|бел(ый|ые)\\s*спис")
                    allArr = proxies.optJSONObject("select")?.optJSONArray("all")
                    if (allArr != null) {
                        val expanded = ArrayList<String>(allArr.length())
                        for (i in 0 until allArr.length()) {
                            val t = allArr.optString(i, "")
                            if (t.isEmpty() || t.startsWith("auto-")) continue
                            val ok = if (allowed != null) {
                                allowed.contains(t)
                            } else if (byNetwork) {
                                val isMob = mobileOnlyRe.containsMatchIn(t)
                                if (netKey == "mobile") isMob else !isMob
                            } else true
                            if (ok) expanded.add(t)
                        }
                        if (expanded.size > tags.size) tags = expanded
                    }
                }
            }
            if (tags.isEmpty()) return
            val now = serverNow()
            val nowKey = now?.let { countryKeyOf(it) }
            data class Cand(val tag: String, val delay: Int, val country: String)
            val answering = ArrayList<Cand>()
            for (t in tags) {
                if (t == now) continue
                val hist = proxies.optJSONObject(t)?.optJSONArray("history") ?: continue
                if (hist.length() == 0) continue
                val d = hist.optJSONObject(hist.length() - 1)?.optInt("delay", 0) ?: 0
                if (d in 1..64999) answering.add(Cand(t, d, countryKeyOf(t)))
            }
            answering.sortBy { it.delay }
            val pickCand = answering.firstOrNull { nowKey == null || it.country != nowKey }
                ?: answering.firstOrNull()
            val pick = pickCand?.tag
                ?: tags.firstOrNull { it != now }
                ?: return
            choose(pick)
            val label = prettyLabel(pick)
            val (flag, title) = splitFlagAndTitle(label)
            val tagFlag = if (flag.isNotEmpty()) flag else splitFlagAndTitle(pick).first
            currentLabel = title.ifEmpty { label }
            currentFlag = tagFlag
            currentPing = pickCand?.delay
            if (pickCand != null && pickCand.delay in 1..64999) appendPingSample(pickCand.delay)
            currentLoss = 0
            val text = "$label · " + if (network == "mobile") "LTE" else "Wi-Fi"
            setNoticeText(text)
            note("I", "switched to next server: $label")
            AvetWidget.updateAll(this, force = true)
        } catch (e: Exception) {
            note("W", "switchNextServer failed", e)
        }
    }

    /** The core's local control (127.0.0.1, with the key): one request, its HTTP code. */
    internal fun control(method: String, path: String, body: String? = null, timeoutMs: Int = 3000): Int {
        val c = java.net.URL("http://127.0.0.1:9090$path").openConnection() as java.net.HttpURLConnection
        try {
            c.requestMethod = method
            c.connectTimeout = timeoutMs
            c.readTimeout = timeoutMs
            c.setRequestProperty("Authorization", "Bearer $secret")
            if (body != null) {
                c.doOutput = true
                c.setRequestProperty("Content-Type", "application/json")
                c.outputStream.use { it.write(body.toByteArray()) }
            }
            return c.responseCode
        } finally {
            c.disconnect()
        }
    }

    /** The server the traffic leaves by: the choice by hand followed down through the groups to a server. */
    internal fun serverNow(): String? {
        var name = "select"
        repeat(4) {
            val path = "/proxies/" + java.net.URLEncoder.encode(name, "UTF-8").replace("+", "%20")
            val c = java.net.URL("http://127.0.0.1:9090$path").openConnection() as java.net.HttpURLConnection
            try {
                c.connectTimeout = 3000
                c.readTimeout = 3000
                c.setRequestProperty("Authorization", "Bearer $secret")
                val next = org.json.JSONObject(c.inputStream.bufferedReader().use { r -> r.readText() }).optString("now", "")
                if (next.isEmpty()) return if (name == "select") null else name
                name = next
            } finally {
                c.disconnect()
            }
        }
        return name
    }

    /**
     * The notification while the app's screen is out of sight (closed, in the background, after a boot): the server and
     * the network as they are now. The screen's own text, with the ping and the losses, stayed as it was when the app
     * was last seen, and named a server of the network before.
     */
    internal fun refreshNotice() {
        if (!running || uiForeground || !isScreenOn()) return
        Thread {
            try {
                if (!running || uiForeground || !isScreenOn()) return@Thread
                val tag = serverNow() ?: return@Thread
                val label = prettyLabel(tag)
                val (flag, title) = splitFlagAndTitle(label)
                val tagFlag = if (flag.isNotEmpty()) flag else splitFlagAndTitle(tag).first
                val nextTitle = title.ifEmpty { label }
                var nextPing: Int? = null
                try {
                    val path = "/proxies/" + java.net.URLEncoder.encode(tag, "UTF-8").replace("+", "%20")
                    val c = java.net.URL("http://127.0.0.1:9090$path").openConnection() as java.net.HttpURLConnection
                    try {
                        c.connectTimeout = 2000
                        c.readTimeout = 2000
                        c.setRequestProperty("Authorization", "Bearer $secret")
                        val hist = org.json.JSONObject(c.inputStream.bufferedReader().use { r -> r.readText() })
                            .optJSONArray("history")
                        if (hist != null && hist.length() > 0) {
                            val d = hist.optJSONObject(hist.length() - 1)?.optInt("delay", 0) ?: 0
                            if (d in 1..64999) nextPing = d
                        }
                    } finally {
                        c.disconnect()
                    }
                } catch (_: Exception) {}

                if (nextPing != null) appendPingSample(nextPing)
                val prevPing = lastBgPing
                val displayPing = if (nextPing != null && prevPing != null &&
                    kotlin.math.abs(nextPing - prevPing) < 15
                ) prevPing else nextPing

                val netNow = network
                val flagChanged = tagFlag.isNotEmpty() && tagFlag != currentFlag
                val changed = nextTitle != lastBgServer || netNow != lastBgNet ||
                    displayPing != prevPing || flagChanged

                currentLabel = nextTitle
                if (tagFlag.isNotEmpty()) currentFlag = tagFlag
                if (displayPing != null) currentPing = displayPing

                if (!changed) return@Thread

                lastBgServer = nextTitle
                lastBgNet = netNow
                lastBgPing = displayPing

                val rules = File(filesDir, "rules.json")
                val notifyOn = !rules.exists() || org.json.JSONObject(rules.readText()).optBoolean("notifyInfo", true)
                val netName = if (netNow == "mobile") "LTE" else "Wi-Fi"
                val text = listOfNotNull(
                    nextTitle,
                    if (displayPing != null) "$displayPing мс" else null,
                    netName,
                ).joinToString(" · ")
                if (notifyOn && !uiForeground && text != noticeExtra) {
                    Diag.log("I service: notification: $text")
                    setNoticeText(text)
                } else {
                    main.post { AvetWidget.updateAll(this) }
                }
            } catch (_: Exception) {}
        }.start()
    }

    /** Points the choice by hand at [tag]; tried a few times, the control comes up with the core. */
    internal fun choose(tag: String) {
        var last: Exception? = null
        repeat(10) {
            try {
                val code = control("PUT", "/proxies/select", org.json.JSONObject().put("name", tag).toString())
                if (code in 200..299) {
                    // the core's own connections (its DNS client keeps one open) made through the old way are dropped
                    // so they come back through the new one
                    try { server?.resetNetwork() } catch (_: Exception) {}
                    return
                }
                last = Exception("HTTP $code")
            } catch (e: Exception) {
                last = e
            }
            Thread.sleep(200)
        }
        throw last ?: Exception("no answer")
    }

    /** Measures a group's servers now (in the background). */
    private fun testGroup(tag: String) {
        Thread {
            try {
                control(
                    "GET", "/group/$tag/delay?url=https%3A%2F%2Fwww.gstatic.com%2Fgenerate_204&timeout=5000",
                    timeoutMs = 15000,
                )
            } catch (_: Exception) {}
        }.start()
    }

    /**
     * The memory the core may use: the setting chosen by the user (in MB, at least 250 MB and capped at half the
     * device's RAM on tiny boxes), as a soft limit for Go's collector (sing-box applies debug.SetMemoryLimit at 2/3
     * of this value and never kills the core). The setting "memory limit" off (0) leaves the core free.
     */
    private fun withMemoryLimit(cfg: String): String {
        if (memoryMb <= 0) return cfg
        return try {
            val info = android.app.ActivityManager.MemoryInfo()
            (getSystemService(ACTIVITY_SERVICE) as android.app.ActivityManager).getMemoryInfo(info)
            val chosenMb = memoryMb.coerceAtLeast(250).toLong()
            val capMb = maxOf(info.totalMem / (2L * 1024L * 1024L), 250L)
            val limit = minOf(chosenMb, capMb) * 1024L * 1024L
            val json = org.json.JSONObject(cfg)
            // (the debug options of the core are in "experimental")
            val experimental = json.optJSONObject("experimental") ?: org.json.JSONObject()
            val debug = experimental.optJSONObject("debug") ?: org.json.JSONObject()
            if (!debug.has("memory_limit")) debug.put("memory_limit", limit)
            experimental.put("debug", debug)
            json.put("experimental", experimental)
            Diag.log("I service: core memory limit ${limit / 1048576} MB (asked ${memoryMb} MB, device ${info.totalMem / 1048576} MB)")
            json.toString()
        } catch (e: Exception) {
            note("W", "memory limit not set", e)
            cfg
        }
    }

    private fun startCore(kind: String, gen: Int = startGen.get()) {
        try {
            if (userStop || gen != startGen.get()) return
            if (!setUp) {
                val options = SetupOptions()
                options.basePath = filesDir.path
                options.workingPath = File(filesDir, "core").apply { mkdirs() }.path
                options.tempPath = cacheDir.path
                options.fixAndroidStack = true
                Libbox.setup(options)
                setUp = true
            }
            if (userStop || gen != startGen.get()) return
            val s = server ?: Libbox.newCommandServer(this, this).also {
                it.start()
                server = it
            }
            s.startOrReloadService(config, OverrideOptions())
            if (userStop || gen != startGen.get()) {
                stopCore()
                return
            }
            // the network's own automatic group from the start
            try {
                choose("auto-$kind")
            } catch (e: Exception) {
                note("E", "first choice failed", e)
            }
            if (userStop || gen != startGen.get()) {
                stopCore()
                return
            }
            testGroup("auto-$kind")
            network = kind
            startedAt = System.currentTimeMillis()
            connecting = false
            running = true
            Diag.log("I service: core is up ($kind)")
            main.post {
                if (userStop || gen != startGen.get() || !running) return@post
                if (!screenOnRegistered) {
                    try {
                        val filter = android.content.IntentFilter(Intent.ACTION_SCREEN_ON).apply {
                            addAction(Intent.ACTION_SCREEN_OFF)
                            addAction(android.os.PowerManager.ACTION_DEVICE_IDLE_MODE_CHANGED)
                        }
                        if (Build.VERSION.SDK_INT >= 33) {
                            registerReceiver(screenOnWatch, filter, RECEIVER_NOT_EXPORTED)
                        } else {
                            registerReceiver(screenOnWatch, filter)
                        }
                        screenOffAt = if (!isScreenOn()) android.os.SystemClock.elapsedRealtime() else 0L
                        screenOnRegistered = true
                    } catch (_: Exception) {}
                }
                showNotice(kind)
                AvetWidget.updateAll(this, force = true)
                AvetTile.requestUpdate(this)
            }
            main.postDelayed({ refreshNotice() }, 400)
            main.postDelayed({ refreshNotice() }, 3500)
            main.removeCallbacks(sampler)
            main.postDelayed(sampler, 60_000L)
            // started with no screen (the phone's boot, the tile, a restart by the system): the statistics run all the same
            if (!uiForeground) startCollector()
            main.removeCallbacks(watch)
            main.postDelayed(watch, 10_000)
            lastError = null
        } catch (e: Exception) {
            if (userStop || gen != startGen.get()) return
            note("E", "start failed", e)
            lastError = e.message ?: e.toString()
            connecting = false
            stopCore()
            stopSelf()
        }
    }

    private var collector: io.flutter.embedding.engine.FlutterEngine? = null
    private var collectorChannel: io.flutter.plugin.common.MethodChannel? = null
    private var pendingCollector: Runnable? = null
    internal val collecting get() = collector != null

    private val screenWatch = object : android.content.BroadcastReceiver() {
        override fun onReceive(context: android.content.Context, intent: Intent) {
            collectorChannel?.invokeMethod("screen", intent.action == Intent.ACTION_SCREEN_ON)
        }
    }

    /**
     * The statistics while the app is closed or out of sight: a Flutter engine of its own runs the collector
     * (lib/collector.dart), which keeps the session's files as the screen does. Stopped (after saving) when the
     * screen comes back, and with the VPN.
     */
    fun startCollector() {
        main.post {
            if (collector != null || !running) return@post
            // Superlight: switch on and forget, the least memory and CPU: no statistics are kept, no second engine runs
            if (superLight()) return@post
            Diag.log("I collector: starts")
            try {
                val loader = io.flutter.FlutterInjector.instance().flutterLoader()
                loader.startInitialization(applicationContext)
                loader.ensureInitializationComplete(applicationContext, null)
                val engine = io.flutter.embedding.engine.FlutterEngine(applicationContext, null, false)
                collectorChannel = io.flutter.plugin.common.MethodChannel(engine.dartExecutor.binaryMessenger, "avet/collector")
                collectorChannel?.setMethodCallHandler { call, result ->
                    if (call.method == "diag") Diag.log("I collector: " + (call.argument<String>("text") ?: ""))
                    result.success(if (call.method == "screenOn") getSystemService(android.os.PowerManager::class.java).isInteractive else null)
                }
                engine.dartExecutor.executeDartEntrypoint(
                    io.flutter.embedding.engine.dart.DartExecutor.DartEntrypoint(
                        loader.findAppBundlePath(),
                        "package:avet/collector.dart",
                        "collectorMain",
                    ),
                    listOf(filesDir.path),
                )
                collector = engine
                // the collector makes its rounds rarely while the screen is off
                if (!screenWatchRegistered) {
                    val filter = android.content.IntentFilter(Intent.ACTION_SCREEN_ON).apply {
                        addAction(Intent.ACTION_SCREEN_OFF)
                    }
                    if (Build.VERSION.SDK_INT >= 33) {
                        registerReceiver(screenWatch, filter, RECEIVER_NOT_EXPORTED)
                    } else {
                        registerReceiver(screenWatch, filter)
                    }
                    screenWatchRegistered = true
                }
            } catch (e: Exception) {
                note("E", "collector start failed", e)
            }
        }
    }

    /** Asks the collector to save what it has, then stops it; [done] is called when it is gone (at most after 3 s). */
    fun stopCollector(done: (() -> Unit)? = null) {
        pendingCollector?.let { main.removeCallbacks(it) }
        pendingCollector = null
        main.post {
            val engine = collector
            if (engine == null) {
                done?.invoke()
                return@post
            }
            collector = null
            if (screenWatchRegistered) {
                try { unregisterReceiver(screenWatch) } catch (_: Exception) {}
                screenWatchRegistered = false
            }
            Diag.log("I collector: stops")
            val channel = collectorChannel
            collectorChannel = null
            var finished = false
            fun end() {
                if (finished) return
                finished = true
                try { engine.destroy() } catch (_: Exception) {}
                done?.invoke()
            }
            main.postDelayed({ end() }, 3000)
            try {
                channel?.invokeMethod("flush", null, object : io.flutter.plugin.common.MethodChannel.Result {
                    override fun success(result: Any?) = end()
                    override fun error(code: String, message: String?, details: Any?) = end()
                    override fun notImplemented() = end()
                }) ?: end()
            } catch (_: Exception) {
                end()
            }
        }
    }

    /** The screen came in front (the collector hands over) or went out of sight (the collector takes over). */
    fun setUi(foreground: Boolean, done: (() -> Unit)? = null) {
        uiForeground = foreground
        pendingCollector?.let { main.removeCallbacks(it) }
        pendingCollector = null
        if (foreground) {
            stopCollector(done)
        } else {
            val task = Runnable {
                pendingCollector = null
                if (!uiForeground && running) startCollector()
            }
            pendingCollector = task
            main.postDelayed(task, 2500L)
            done?.invoke()
        }
    }

    private fun stopCore() {
        val wasActive = running || connecting || server != null || tun != null || networkCallback != null
        if (wasActive) {
            Diag.log("I service: core goes down (userStop=$userStop)")
        }
        main.removeCallbacks(sampler)
        stopCollector()
        main.removeCallbacks(watch)
        pendingSwitch?.let { main.removeCallbacks(it) }
        pendingSwitch = null
        pendingTestGroup?.let { main.removeCallbacks(it) }
        pendingTestGroup = null
        try { server?.closeService() } catch (_: Exception) {}
        try { server?.close() } catch (_: Exception) {}
        server = null
        try { tun?.close() } catch (_: Exception) {}
        tun = null
        networkCallback?.let { try { connectivity.unregisterNetworkCallback(it) } catch (_: Exception) {} }
        networkCallback = null
        running = false
        connecting = false
        network = ""
        screenOffAt = 0L
        wasDeviceIdle = false
        needsIdleReset = false
        currentPing = null
        currentLoss = 0
        recentPings = IntArray(0)
        lastBgServer = ""
        lastBgNet = ""
        lastBgPing = null
        main.post {
            if (screenOnRegistered) {
                try { unregisterReceiver(screenOnWatch) } catch (_: Exception) {}
                screenOnRegistered = false
            }
        }
        stopForeground(STOP_FOREGROUND_REMOVE)
        AvetWidget.updateAll(this, force = true)
        AvetTile.requestUpdate(this)
    }

    @Volatile private var noticeKind = "wifi"
    @Volatile private var noticeExtra: String? = null

    fun setWidgetMeta(country: String, flag: String, ping: Int?, loss: Int, sub: String) {
        if (country.isNotEmpty()) currentLabel = country
        if (flag.isNotEmpty()) currentFlag = flag
        currentPing = ping
        currentLoss = loss.coerceIn(0, 100)
        currentSub = sub
    }

    /** What the notification says besides the network: the server, the ping, the losses (sent by the app while its
     * screen is in front, by [refreshNotice] out of it). */
    fun setNoticeText(text: String) {
        if (noticeExtra == text) {
            main.post { AvetWidget.updateAll(this) }
            return
        }
        noticeExtra = text
        if (!pausedHome) {
            val head = text.substringBefore(" · ").trim()
            if (head.isNotEmpty() && currentLabel.isEmpty()) {
                val (flag, title) = splitFlagAndTitle(head)
                if (flag.isNotEmpty() && currentFlag.isEmpty()) currentFlag = flag
                currentLabel = title.ifEmpty { head }
            }
        }
        main.post {
            if (running || pausedHome) showNotice(noticeKind)
            AvetWidget.updateAll(this)
        }
    }

    private fun showNotice(kind: String) {
        noticeKind = kind
        instance = this
        val nm = getSystemService(NotificationManager::class.java)
        // the old channel showed a number on the app's icon all the time; a channel keeps its settings, so a new one
        nm.deleteNotificationChannel("vpn")
        nm.createNotificationChannel(
            NotificationChannel(CHANNEL, "VPN", NotificationManager.IMPORTANCE_LOW).apply { setShowBadge(false) },
        )
        val open = PendingIntent.getActivity(
            this, 0, Intent(this, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE,
        )
        val builder = Notification.Builder(this, CHANNEL)
            .setContentTitle(applicationInfo.loadLabel(packageManager))
            .setSmallIcon(R.drawable.ic_notification)
            .setContentIntent(open)
            .setOngoing(true)
        if (pausedHome) {
            builder
                .setContentText("Домашний Wi-Fi · на паузе")
                .addAction(
                    Notification.Action.Builder(
                        null,
                        "Включить",
                        PendingIntent.getService(
                            this, 3, Intent(this, AvetService::class.java).setAction(ACTION_RESUME_HOME),
                            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
                        ),
                    ).build(),
                )
                .addAction(
                    Notification.Action.Builder(
                        null,
                        "Отключить",
                        PendingIntent.getService(
                            this, 1, Intent(this, AvetService::class.java).setAction(ACTION_STOP),
                            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
                        ),
                    ).build(),
                )
        } else {
            builder
                .setContentText(noticeExtra ?: (if (kind == "mobile") "VPN включён · LTE" else "VPN включён · Wi-Fi"))
                .addAction(
                    Notification.Action.Builder(
                        null,
                        "Другой сервер",
                        PendingIntent.getService(
                            this, 2, Intent(this, AvetService::class.java).setAction(ACTION_NEXT),
                            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
                        ),
                    ).build(),
                )
                .addAction(
                    Notification.Action.Builder(
                        null,
                        "Выключить",
                        PendingIntent.getService(
                            this, 1, Intent(this, AvetService::class.java).setAction(ACTION_STOP),
                            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
                        ),
                    ).build(),
                )
        }
        val notice = builder.build()
        if (Build.VERSION.SDK_INT >= 34) {
            startForeground(NOTICE_ID, notice, ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE)
        } else {
            startForeground(NOTICE_ID, notice)
        }
        AvetWidget.updateAll(this)
    }

    // ------------------------------------------------------------------------------------------- the TUN and sockets

    override fun openTun(options: TunOptions): Int {
        val builder = Builder().setSession(applicationInfo.loadLabel(packageManager).toString()).setMtu(options.mtu)
        val v4 = options.inet4Address
        while (v4.hasNext()) v4.next().let { builder.addAddress(it.address(), it.prefix()) }
        val v6 = options.inet6Address
        var hasV6 = false
        while (v6.hasNext()) v6.next().let { builder.addAddress(it.address(), it.prefix()); hasV6 = true }
        if (options.autoRoute) {
            val dns = options.dnsServerAddress
            while (dns.hasNext()) builder.addDnsServer(dns.next())
            val r4 = options.inet4RouteAddress
            if (r4.hasNext()) {
                while (r4.hasNext()) r4.next().let { builder.addRoute(it.address(), it.prefix()) }
            } else {
                builder.addRoute("0.0.0.0", 0)
            }
            val r6 = options.inet6RouteAddress
            if (r6.hasNext()) {
                while (r6.hasNext()) r6.next().let { builder.addRoute(it.address(), it.prefix()) }
            } else if (hasV6) {
                builder.addRoute("::", 0)
            }
        }
        // the app is not left out of its own VPN: the core's TCP stack answers the device's connections through the
        // TUN; the core's own sockets are kept out by protect() (autoDetectInterfaceControl)
        val fd = builder.establish() ?: throw Exception("no VPN permission")
        // a reload for the other network opens a new TUN: the old one is let go once the new one is up
        val old = tun
        tun = fd
        try { old?.close() } catch (_: Exception) {}
        return fd.fd
    }

    override fun usePlatformAutoDetectInterfaceControl() = true

    override fun autoDetectInterfaceControl(fd: Int) {
        protect(fd)
    }

    // ------------------------------------------------------------------------------------------- the device's network

    override fun startDefaultInterfaceMonitor(listener: InterfaceUpdateListener) {
        val callback = object : ConnectivityManager.NetworkCallback() {
            private fun update(network: Network, available: Boolean = false) {
                if (networkCallback !== this) return
                if (!available && reported != null && reported != network) return
                if (available) reported = network
                report(network, listener)
            }
            override fun onAvailable(network: Network) = update(network, true)
            override fun onCapabilitiesChanged(network: Network, caps: NetworkCapabilities) = update(network)
            override fun onLinkPropertiesChanged(network: Network, link: android.net.LinkProperties) = update(network)
            override fun onLost(network: Network) {
                if (networkCallback !== this || reported != network) return
                reported = null
                lastInterface = null
                listener.updateDefaultInterface("", -1, false, false)
            }
        }
        networkCallback?.let { old -> try { connectivity.unregisterNetworkCallback(old) } catch (_: Exception) {} }
        networkCallback = callback
        lastInterface = null
        note("I", "network monitor started")
        // the core needs the network at once, not on the first callback: the one the device uses now (not a VPN)
        currentUnderlying()?.let { report(it, listener) }
        val request = NetworkRequest.Builder()
            .addCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET)
            .addCapability(NetworkCapabilities.NET_CAPABILITY_NOT_VPN)
            .build()
        if (Build.VERSION.SDK_INT >= 31) {
            connectivity.registerBestMatchingNetworkCallback(request, callback, android.os.Handler(mainLooper))
        } else {
            connectivity.registerNetworkCallback(request, callback)
        }
    }

    /** The network the device's traffic goes out by: the active one when it is not a VPN, else Wi-Fi, else any. */
    /**
     * The network the system's own choice of the default (the best-matching callback) last named. It is the truth about
     * the way out: a dying Wi-Fi stays among the networks for minutes after the system moved to mobile data, and asking
     * the list then (Wi-Fi first) kept the servers on Wi-Fi with no connection at all (13 minutes on 25.11).
     */
    @Volatile private var reported: Network? = null

    /** the interface last told to the core ("name/index/metered") */
    @Volatile private var lastInterface: String? = null

    private fun currentUnderlying(): Network? {
        fun ok(n: Network): Boolean {
            val caps = connectivity.getNetworkCapabilities(n) ?: return false
            return !caps.hasTransport(NetworkCapabilities.TRANSPORT_VPN) &&
                caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET)
        }
        reported?.let { if (ok(it)) return it }
        connectivity.activeNetwork?.let { if (ok(it)) return it }
        @Suppress("DEPRECATION")
        val all = connectivity.allNetworks.filter(::ok)
        return all.firstOrNull {
            connectivity.getNetworkCapabilities(it)?.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) == true
        } ?: all.firstOrNull()
    }

    private fun report(network: Network, listener: InterfaceUpdateListener) {
        val name = connectivity.getLinkProperties(network)?.interfaceName ?: return
        val index = try { java.net.NetworkInterface.getByName(name)?.index ?: -1 } catch (_: Exception) { -1 }
        if (index <= 0) return
        val caps = connectivity.getNetworkCapabilities(network)
        val metered = caps?.hasCapability(NetworkCapabilities.NET_CAPABILITY_NOT_METERED) != true
        reported = network
        // the same interface reported again (on mobile data the system does it every few seconds as the signal
        // changes): the core is not told again and the log is spared (1400 such lines a day)
        val key = "$network/$name/$index/$metered"
        if (key == lastInterface) return
        lastInterface = key
        listener.updateDefaultInterface(name, index, metered, false)
        note("I", "network now: $name (${kindOf(network)})")
        onNetwork(kindOf(network))
    }

    override fun closeDefaultInterfaceMonitor(listener: InterfaceUpdateListener) {
        note("I", "network monitor closed")
        networkCallback?.let { try { connectivity.unregisterNetworkCallback(it) } catch (_: Exception) {} }
        networkCallback = null
        reported = null
    }

    override fun getInterfaces(): NetworkInterfaceIterator {
        val list = mutableListOf<NetworkInterface>()
        @Suppress("DEPRECATION")
        for (network in connectivity.allNetworks) {
            val caps = connectivity.getNetworkCapabilities(network) ?: continue
            if (caps.hasTransport(NetworkCapabilities.TRANSPORT_VPN)) continue
            val link = connectivity.getLinkProperties(network) ?: continue
            val name = link.interfaceName ?: continue
            val sys = try { java.net.NetworkInterface.getByName(name) } catch (_: Exception) { null } ?: continue
            list += NetworkInterface().apply {
                this.name = name
                index = sys.index
                mtu = sys.mtu
                addresses = Strings(link.linkAddresses.map { "${it.address.hostAddress}/${it.prefixLength}" })
                // IFF_UP | IFF_BROADCAST | IFF_RUNNING | IFF_MULTICAST
                flags = 0x1 or 0x2 or 0x40 or 0x1000
                type = when {
                    caps.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) -> Libbox.InterfaceTypeWIFI
                    caps.hasTransport(NetworkCapabilities.TRANSPORT_CELLULAR) -> Libbox.InterfaceTypeCellular
                    caps.hasTransport(NetworkCapabilities.TRANSPORT_ETHERNET) -> Libbox.InterfaceTypeEthernet
                    else -> Libbox.InterfaceTypeOther
                }
                dnsServer = Strings(link.dnsServers.mapNotNull { it.hostAddress })
                metered = !caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_NOT_METERED)
            }
        }
        return object : NetworkInterfaceIterator {
            private val it = list.iterator()
            override fun hasNext() = it.hasNext()
            override fun next() = it.next()
        }
    }

    override fun findConnectionOwner(
        ipProtocol: Int, sourceAddress: String, sourcePort: Int, destinationAddress: String, destinationPort: Int,
    ): ConnectionOwner {
        if (Build.VERSION.SDK_INT < 29) throw Exception("not supported")
        val uid = connectivity.getConnectionOwnerUid(
            ipProtocol, InetSocketAddress(sourceAddress, sourcePort), InetSocketAddress(destinationAddress, destinationPort),
        )
        if (uid < 0) throw Exception("not found")
        return ConnectionOwner().apply {
            userId = uid
            setAndroidPackageNames(Strings(packageManager.getPackagesForUid(uid)?.toList() ?: emptyList()))
        }
    }

    /**
     * The device's own DNS, asked on the network the traffic goes out by (not through the VPN): the core finds the
     * servers' addresses with it.
     */
    private val dnsExecutor = ThreadPoolExecutor(
        2,
        8,
        30L,
        TimeUnit.SECONDS,
        LinkedBlockingQueue<Runnable>(),
    ).apply { allowCoreThreadTimeOut(true) }
    private val dnsCache = java.util.concurrent.ConcurrentHashMap<String, ByteArray>()
    private val dnsLookupCache = java.util.concurrent.ConcurrentHashMap<String, String>()
    @Volatile private var dnsCacheLoaded = false
    private val dnsCacheSaveScheduled = java.util.concurrent.atomic.AtomicBoolean(false)
    private val dnsCacheFile by lazy { File(filesDir, "dns_cache.json") }

    private fun ensureDnsCacheLoaded() {
        if (dnsCacheLoaded) return
        synchronized(dnsCache) {
            if (dnsCacheLoaded) return
            dnsCacheLoaded = true
            try {
                if (dnsCacheFile.exists()) {
                    val obj = org.json.JSONObject(dnsCacheFile.readText())
                    val keys = obj.keys()
                    while (keys.hasNext()) {
                        val k = keys.next()
                        val raw = obj.optString(k, "")
                        if (raw.isNotEmpty() && dnsCache.size < 512) {
                            val bytes = android.util.Base64.decode(raw, android.util.Base64.NO_WRAP)
                            if (bytes.size >= 12) dnsCache[k] = bytes
                        }
                    }
                }
            } catch (_: Exception) {}
        }
    }

    private fun scheduleDnsCacheSave() {
        if (!dnsCacheSaveScheduled.compareAndSet(false, true)) return
        main.postDelayed({
            try {
                dnsExecutor.execute {
                    dnsCacheSaveScheduled.set(false)
                    try {
                        val obj = org.json.JSONObject()
                        for ((k, v) in dnsCache.entries) {
                            obj.put(k, android.util.Base64.encodeToString(v, android.util.Base64.NO_WRAP))
                        }
                        dnsCacheFile.writeText(obj.toString())
                    } catch (_: Exception) {}
                }
            } catch (_: Exception) {
                dnsCacheSaveScheduled.set(false)
            }
        }, 30_000L)
    }

    private fun parseDnsQuestionKey(msg: ByteArray): String? {
        if (msg.size < 17) return null
        val sb = StringBuilder()
        var i = 12
        var total = 0
        while (i < msg.size) {
            val len = msg[i].toInt() and 0xFF
            i++
            if (len == 0) break
            if ((len and 0xC0) != 0 || i + len > msg.size) return null
            total += len + 1
            if (total > 255) return null
            if (sb.isNotEmpty()) sb.append('.')
            for (j in 0 until len) sb.append((msg[i + j].toInt() and 0xFF).toChar())
            i += len
        }
        if (sb.isEmpty() || i + 2 > msg.size) return null
        val qtype = ((msg[i].toInt() and 0xFF) shl 8) or (msg[i + 1].toInt() and 0xFF)
        return "${sb.toString().lowercase()}|$qtype"
    }

    private fun tryDnsFallback(
        ctx: ExchangeContext,
        message: ByteArray,
        key: String?,
        responded: java.util.concurrent.atomic.AtomicBoolean,
    ): Boolean {
        if (key == null || message.size < 2) return false
        val cached = dnsCache[key] ?: return false
        if (cached.size < 12) return false
        val patched = cached.copyOf()
        patched[0] = message[0]
        patched[1] = message[1]
        if (responded.compareAndSet(false, true)) {
            ctx.rawSuccess(patched)
            Diag.log("I dns-cache: fallback hit")
            return true
        }
        return false
    }

    private val systemDns = object : LocalDNSTransport {
        override fun raw() = Build.VERSION.SDK_INT >= 29

        override fun exchange(ctx: ExchangeContext, message: ByteArray) {
            ensureDnsCacheLoaded()
            val key = parseDnsQuestionKey(message)
            val responded = java.util.concurrent.atomic.AtomicBoolean(false)
            val done = CountDownLatch(1)
            val cancel = android.os.CancellationSignal()
            android.net.DnsResolver.getInstance().rawQuery(
                currentUnderlying(), message, android.net.DnsResolver.FLAG_NO_RETRY, dnsExecutor, cancel,
                object : android.net.DnsResolver.Callback<ByteArray> {
                    override fun onAnswer(answer: ByteArray, rcode: Int) {
                        if (key != null && rcode == 0 && answer.size >= 12 &&
                            (answer[3].toInt() and 0x0F) == 0 &&
                            (((answer[6].toInt() and 0xFF) shl 8) or (answer[7].toInt() and 0xFF)) > 0
                        ) {
                            if (dnsCache.size >= 512 && !dnsCache.containsKey(key)) {
                                dnsCache.keys().let { if (it.hasMoreElements()) dnsCache.remove(it.nextElement()) }
                            }
                            dnsCache[key] = answer.copyOf()
                            scheduleDnsCacheSave()
                        }
                        if (responded.compareAndSet(false, true)) ctx.rawSuccess(answer)
                        done.countDown()
                    }

                    override fun onError(error: android.net.DnsResolver.DnsException) {
                        if (!tryDnsFallback(ctx, message, key, responded) && responded.compareAndSet(false, true)) {
                            ctx.errorCode(error.code)
                        }
                        done.countDown()
                    }
                },
            )
            if (!done.await(4, TimeUnit.SECONDS)) {
                cancel.cancel()
                if (!tryDnsFallback(ctx, message, key, responded)) {
                    throw Exception("DNS timeout")
                }
            }
        }

        override fun lookup(ctx: ExchangeContext, network: String, domain: String) {
            val cacheKey = "$network|${domain.lowercase()}"
            try {
                val found = (currentUnderlying()?.getAllByName(domain) ?: InetAddress.getAllByName(domain)).filter {
                    when (network) {
                        "ip4" -> it is java.net.Inet4Address
                        "ip6" -> it is java.net.Inet6Address
                        else -> true
                    }
                }
                if (found.isEmpty()) throw Exception("no address for $domain")
                val joined = found.joinToString("\n") { it.hostAddress ?: "" }
                if (dnsLookupCache.size >= 256 && !dnsLookupCache.containsKey(cacheKey)) {
                    dnsLookupCache.keys().let { if (it.hasMoreElements()) dnsLookupCache.remove(it.nextElement()) }
                }
                dnsLookupCache[cacheKey] = joined
                ctx.success(joined)
            } catch (e: Exception) {
                val cached = dnsLookupCache[cacheKey]
                if (cached != null && cached.isNotEmpty()) {
                    Diag.log("I dns-cache: lookup fallback hit")
                    ctx.success(cached)
                } else {
                    throw e
                }
            }
        }
    }

    override fun underNetworkExtension() = false
    override fun underAppStore() = false
    override fun includeAllNetworks() = false
    override fun readWIFIState(): WIFIState? = null
    override fun clearDNSCache() {}
    override fun localDNSTransport(): LocalDNSTransport = systemDns
    override fun registerMyInterface(name: String) {}

    // ------------------------------------------------------------------------------------------- not used by AVET

    override fun sendNotification(notification: BoxNotification) {}
    override fun cancelNotification(identifier: String, typeID: Int) {}
    override fun startNeighborMonitor(listener: NeighborUpdateListener) {}
    override fun closeNeighborMonitor(listener: NeighborUpdateListener) {}
    override fun usePlatformShell() = false
    override fun checkPlatformShell(): Unit = throw Exception("not supported")
    override fun openShellSession(
        user: PlatformUser, command: String, environ: StringIterator, term: String, rows: Int, cols: Int,
    ): ShellSession = throw Exception("not supported")
    override fun lookupUser(username: String): PlatformUser = throw Exception("not supported")
    override fun lookupSFTPServer(): String = throw Exception("not supported")
    override fun readSystemSSHHostKey(): String = throw Exception("not supported")
    override fun tailscaleHostname() = ""
    override fun usePlatformBridge() = false
    override fun createBridge(options: BridgeOptions): BridgeSession = throw Exception("not supported")

    // CommandServerHandler
    override fun serviceStop() {
        // the core stopped by itself (it reached its memory limit, or failed): started again, unless the user switched
        // it off, and not more than three times in ten minutes (a core that keeps failing is left stopped)
        val now = System.currentTimeMillis()
        synchronized(restarts) {
            while (restarts.isNotEmpty() && now - restarts.first() > 10 * 60_000L) restarts.removeFirst()
            if (!userStop && running && restarts.size < 3) {
                restarts.addLast(now)
                note("W", "the core stopped by itself: starting it again")
                main.post {
                    stopCore()
                    val kind = kindOf(currentUnderlying())
                    showNotice(kind)
                    reloads.execute {
                        try { Thread.sleep(1500) } catch (_: Exception) {}
                        startCore(kind)
                    }
                }
                return
            }
        }
        pausedHome = false
        clearResume()
        stopCore()
        stopSelf()
    }
    override fun serviceReload() {}
    override fun getSystemProxyStatus() = SystemProxyStatus()
    override fun setSystemProxyEnabled(enabled: Boolean) {}
    override fun triggerNativeCrash() {}
    override fun writeDebugMessage(message: String) { Log.d(TAG, message) }
    override fun connectSSHAgent(): Int = throw Exception("not supported")
}

/** A list of strings as the core reads them. */
class Strings(private val items: List<String>) : StringIterator {
    private var i = 0
    override fun hasNext() = i < items.size
    override fun len() = items.size
    override fun next() = items[i++]
}
