package app.avet

import android.content.Intent
import java.io.File
import org.json.JSONObject
import android.net.VpnService
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/** The app's screen; the Dart side asks the VPN service to start and stop through the "avet/vpn" channel. */
class MainActivity : FlutterActivity() {
    private var pendingPermission: MethodChannel.Result? = null
    private var prepareAskedAt = 0L
    private var lastPrepareAutoRejected = false
    private var pendingBackupPick: MethodChannel.Result? = null
    private val iconPool = java.util.concurrent.Executors.newFixedThreadPool(2)

    /** the tile (or a shortcut) asked to connect: the Dart side takes it once */
    private var wantConnect = false

    override fun onCreate(savedInstanceState: android.os.Bundle?) {
        super.onCreate(savedInstanceState)
        Diag.init(this)
        Diag.log("I app: screen created")
        AvetService.screens++
        if (intent?.getBooleanExtra("connect", false) == true) wantConnect = true
        // the notification of the running VPN needs the user's leave on Android 13 and later
        if (android.os.Build.VERSION.SDK_INT >= 33 &&
            checkSelfPermission(android.Manifest.permission.POST_NOTIFICATIONS) != android.content.pm.PackageManager.PERMISSION_GRANTED
        ) {
            requestPermissions(arrayOf(android.Manifest.permission.POST_NOTIFICATIONS), 2)
        }
        syncAutomationReceiverFromRules()
    }

    private fun syncAutomationReceiverFromRules() {
        val enabled = try {
            val f = java.io.File(filesDir, "rules.json")
            f.exists() && org.json.JSONObject(f.readText()).optBoolean("automation", false)
        } catch (_: Exception) {
            false
        }
        setAutomationReceiverEnabled(enabled)
    }

    private fun setAutomationReceiverEnabled(enabled: Boolean) {
        try {
            val comp = android.content.ComponentName(this, VpnAutomationReceiver::class.java)
            // AVET Mini omits VpnAutomationReceiver from its manifest: skip silently when absent.
            try {
                packageManager.getReceiverInfo(comp, android.content.pm.PackageManager.MATCH_DISABLED_COMPONENTS)
            } catch (_: android.content.pm.PackageManager.NameNotFoundException) {
                return
            }
            val cur = packageManager.getComponentEnabledSetting(comp)
            val isEnabled = cur == android.content.pm.PackageManager.COMPONENT_ENABLED_STATE_ENABLED
            if (isEnabled == enabled) return
            val desired = if (enabled) {
                android.content.pm.PackageManager.COMPONENT_ENABLED_STATE_ENABLED
            } else {
                android.content.pm.PackageManager.COMPONENT_ENABLED_STATE_DISABLED
            }
            packageManager.setComponentEnabledSetting(
                comp,
                desired,
                android.content.pm.PackageManager.DONT_KILL_APP,
            )
        } catch (e: Exception) {
            Diag.log("W automation: setComponentEnabledSetting failed: ${e.javaClass.simpleName}")
        }
    }

    override fun onDestroy() {
        iconPool.shutdownNow()
        AvetService.screens--
        super.onDestroy()
    }

    /**
     * The screen left the sight (swiped away from the recent apps, or hidden): the service's collector takes the statistics
     * over whatever the Dart side managed to tell (a destroyed screen sends nothing, and the flag stayed "in front").
     */
    override fun onStop() {
        super.onStop()
        val service = AvetService.instance
        if (service == null) AvetService.uiForeground = false else service.setUi(false)
        // the launcher icon asked for while the app was open is changed now that it is out of sight: switching the entry
        // the app was started from while it is in front closes it (the system ends the task of a disabled entry)
        pendingIcon?.let {
            pendingIcon = null
            setLauncherIcon(it)
        }
    }

    /** the launcher icon to show once the app leaves the screen (null: nothing to change) */
    private var pendingIcon: Int? = null

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        if (intent.getBooleanExtra("connect", false)) wantConnect = true
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "avet/vpn").setMethodCallHandler { call, result ->
            when (call.method) {
                "dir" -> result.success(filesDir.path)
                // the self-update: where the APK is downloaded to, the installed build, its SHA-256, the system installer
                // the launcher icon: -1 the usual one, else the one tinted in the accent of that palette place
                "setIcon" -> {
                    val index = call.argument<Int>("index") ?: -1
                    // (not at once: when the app leaves the screen, see onStop)
                    pendingIcon = index
                    AvetWidget.updateAll(this, force = true)
                    result.success(true)
                }
                "refreshWidget" -> {
                    AvetWidget.updateAll(this, force = true)
                    result.success(true)
                }
                "updateDir" -> {
                    val d = java.io.File(cacheDir, "avet_update")
                    d.mkdirs()
                    result.success(d.path)
                }
                // whether the phone has any network but the VPN with the internet on it
                // a country's name in English by its two letters ("SE" -> "Sweden")
                "countryName" -> {
                    val code = call.argument<String>("code") ?: ""
                    result.success(java.util.Locale("", code).getDisplayCountry(java.util.Locale.ENGLISH))
                }
                "online" -> {
                    val cm = getSystemService(android.net.ConnectivityManager::class.java)
                    @Suppress("DEPRECATION")
                    val any = cm.allNetworks.any { n ->
                        val c = cm.getNetworkCapabilities(n)
                        c != null && !c.hasTransport(android.net.NetworkCapabilities.TRANSPORT_VPN) &&
                            c.hasCapability(android.net.NetworkCapabilities.NET_CAPABILITY_INTERNET)
                    }
                    result.success(any)
                }
                "version" -> {
                    val info = packageManager.getPackageInfo(packageName, 0)
                    val code = if (android.os.Build.VERSION.SDK_INT >= 28) info.longVersionCode else info.versionCode.toLong()
                    result.success(mapOf("name" to (info.versionName ?: ""), "code" to code, "packageName" to packageName))
                }
                "setAutomation" -> {
                    setAutomationReceiverEnabled(call.argument<Boolean>("enabled") == true)
                    result.success(true)
                }
                "sha256" -> {
                    val path = call.argument<String>("path")
                    Thread {
                        val hex = try {
                            val md = java.security.MessageDigest.getInstance("SHA-256")
                            java.io.File(path!!).inputStream().use { input ->
                                val buf = ByteArray(1 shl 16)
                                while (true) {
                                    val n = input.read(buf)
                                    if (n < 0) break
                                    md.update(buf, 0, n)
                                }
                            }
                            md.digest().joinToString("") { "%02x".format(it) }
                        } catch (e: Exception) {
                            ""
                        }
                        runOnUiThread { result.success(hex) }
                    }.start()
                }
                "install" -> {
                    val path = call.argument<String>("path")
                    val allowSettings = call.argument<Boolean>("allowSettings") ?: true
                    result.success(if (path == null) "error" else try { installApk(path, allowSettings) } catch (e: Exception) { "error:" + e.javaClass.simpleName })
                }
                // the downloaded update put into the phone's Downloads, to be opened by hand: a car's system has no page that
                // lets an app install, while its file manager may
                "saveToDownloads" -> {
                    val path = call.argument<String>("path")
                    Thread {
                        val out = if (path == null) "error" else try { saveToDownloads(java.io.File(path)) } catch (e: Exception) { "error:" + e.javaClass.simpleName }
                        runOnUiThread { result.success(out) }
                    }.start()
                }
                "pickBackupFile" -> {
                    pendingBackupPick?.success(null)
                    pendingBackupPick = result
                    try {
                        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                            addCategory(Intent.CATEGORY_OPENABLE)
                            type = "*/*"
                        }
                        @Suppress("DEPRECATION")
                        startActivityForResult(intent, 3)
                    } catch (e: Exception) {
                        pendingBackupPick = null
                        result.success(null)
                    }
                }
                // the names of the apps by their uids (the core names a connection's app by its uid)
                "appLabels" -> {
                    val uids = call.argument<List<Int>>("uids").orEmpty()
                    val pm = applicationContext.packageManager
                    try {
                        iconPool.execute {
                            val out = HashMap<String, String>()
                            try {
                                for (uid in uids) {
                                    val pkg = try {
                                        pm.getPackagesForUid(uid)?.firstOrNull()
                                    } catch (_: Exception) {
                                        null
                                    }
                                    if (pkg == null) {
                                        // the system's own uids (below 10000) have no package
                                        if (uid < 10000) out[uid.toString()] = "Система"
                                        continue
                                    }
                                    out[uid.toString()] = try {
                                        pm.getApplicationLabel(pm.getApplicationInfo(pkg, 0)).toString()
                                    } catch (_: Exception) {
                                        pkg
                                    }
                                }
                            } catch (_: Exception) {
                            } finally {
                                runOnUiThread { result.success(out) }
                            }
                        }
                    } catch (_: java.util.concurrent.RejectedExecutionException) {
                        result.success(HashMap<String, String>())
                    }
                }
                // the apps' icons by their uids, as small PNGs
                "appIcons" -> {
                    val uids = call.argument<List<Int>>("uids").orEmpty()
                    val pm = applicationContext.packageManager
                    try {
                        iconPool.execute {
                            val out = HashMap<String, ByteArray>()
                            try {
                                for (uid in uids) {
                                    val pkg = try {
                                        pm.getPackagesForUid(uid)?.firstOrNull()
                                    } catch (_: Exception) {
                                        null
                                    } ?: continue
                                    val png = renderAppIconPng(pm, pkg, 96)
                                    if (png != null) out[uid.toString()] = png
                                }
                            } catch (_: Exception) {
                            } finally {
                                runOnUiThread { result.success(out) }
                            }
                        }
                    } catch (_: java.util.concurrent.RejectedExecutionException) {
                        result.success(HashMap<String, ByteArray>())
                    }
                }
                // both labels and icons for a set of uids in one background call
                "appMeta" -> {
                    val uids = call.argument<List<Int>>("uids").orEmpty()
                    val pm = applicationContext.packageManager
                    try {
                        iconPool.execute {
                            val labels = HashMap<String, String>()
                            val icons = HashMap<String, ByteArray>()
                            try {
                                for (uid in uids) {
                                    val pkg = try {
                                        pm.getPackagesForUid(uid)?.firstOrNull()
                                    } catch (_: Exception) {
                                        null
                                    }
                                    if (pkg == null) {
                                        if (uid < 10000) labels[uid.toString()] = "Система"
                                        continue
                                    }
                                    val key = uid.toString()
                                    labels[key] = try {
                                        pm.getApplicationLabel(pm.getApplicationInfo(pkg, 0)).toString()
                                    } catch (_: Exception) {
                                        pkg
                                    }
                                    val png = renderAppIconPng(pm, pkg, 96)
                                    if (png != null) icons[key] = png
                                }
                            } catch (_: Exception) {
                            } finally {
                                runOnUiThread {
                                    result.success(hashMapOf("labels" to labels, "icons" to icons))
                                }
                            }
                        }
                    } catch (_: java.util.concurrent.RejectedExecutionException) {
                        result.success(hashMapOf("labels" to HashMap<String, String>(), "icons" to HashMap<String, ByteArray>()))
                    }
                }
                // lightweight launcher labels without rendering bitmaps
                "installedLabels" -> {
                    val pm = applicationContext.packageManager
                    val selfPkg = applicationContext.packageName
                    try {
                        iconPool.execute {
                            val out = HashMap<String, String>()
                            try {
                                val intent = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
                                for (info in pm.queryIntentActivities(intent, 0)) {
                                    val pkg = info.activityInfo.packageName
                                    if (pkg == selfPkg || out.containsKey(pkg)) continue
                                    try {
                                        val label = info.loadLabel(pm).toString()
                                        if (label.isNotEmpty()) out[pkg] = label
                                    } catch (_: Exception) {
                                    }
                                }
                            } catch (_: Exception) {
                            } finally {
                                runOnUiThread { result.success(out) }
                            }
                        }
                    } catch (_: java.util.concurrent.RejectedExecutionException) {
                        result.success(HashMap<String, String>())
                    }
                }
                // the launchable apps: package, name and a small cached icon
                "installedApps" -> {
                    val pm = applicationContext.packageManager
                    val selfPkg = applicationContext.packageName
                    val appCacheDir = applicationContext.cacheDir
                    try {
                        iconPool.execute {
                            val list = ArrayList<HashMap<String, Any>>()
                            val seen = HashSet<String>()
                            try {
                                val intent = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
                                val iconCacheDir = File(appCacheDir, "picker_icons")
                                if (!iconCacheDir.exists()) iconCacheDir.mkdirs()
                                for (info in pm.queryIntentActivities(intent, 0)) {
                                    val pkg = info.activityInfo.packageName
                                    if (pkg == selfPkg || !seen.add(pkg)) continue
                                    try {
                                        val lastUpdated = try {
                                            if (android.os.Build.VERSION.SDK_INT >= 33) {
                                                pm.getPackageInfo(
                                                    pkg,
                                                    android.content.pm.PackageManager.PackageInfoFlags.of(0),
                                                ).lastUpdateTime
                                            } else {
                                                @Suppress("DEPRECATION")
                                                pm.getPackageInfo(pkg, 0).lastUpdateTime
                                            }
                                        } catch (_: Exception) {
                                            0L
                                        }
                                        val safePkg = pkg.replace(Regex("[^A-Za-z0-9._-]"), "_")
                                        val cacheFile = File(iconCacheDir, "$safePkg.png")
                                        val cachedBytes = if (cacheFile.exists() && cacheFile.length() >= 8 && cacheFile.lastModified() >= lastUpdated) {
                                            try {
                                                val b = cacheFile.readBytes()
                                                if (isPngBytes(b)) b else null
                                            } catch (_: Exception) {
                                                null
                                            }
                                        } else {
                                            null
                                        }
                                        val iconBytes = cachedBytes ?: run {
                                            val rendered = renderDrawablePng(info.loadIcon(pm), 96)
                                            if (rendered != null && isPngBytes(rendered)) {
                                                try {
                                                    val tmp = File.createTempFile("ico_", ".tmp", iconCacheDir)
                                                    tmp.writeBytes(rendered)
                                                    if (!tmp.renameTo(cacheFile)) {
                                                        cacheFile.delete()
                                                        if (!tmp.renameTo(cacheFile)) tmp.delete()
                                                    }
                                                } catch (_: Exception) {
                                                }
                                            }
                                            rendered
                                        }
                                        if (iconBytes != null) {
                                            list.add(hashMapOf("pkg" to pkg, "label" to info.loadLabel(pm).toString(), "icon" to iconBytes))
                                        }
                                    } catch (_: Exception) {
                                    }
                                }
                            } catch (_: Exception) {
                            } finally {
                                runOnUiThread { result.success(list) }
                            }
                        }
                    } catch (_: java.util.concurrent.RejectedExecutionException) {
                        result.success(ArrayList<HashMap<String, Any>>())
                    }
                }
                "notice" -> {
                    val text = call.argument<String>("text") ?: ""
                    val country = call.argument<String>("country") ?: ""
                    val flag = call.argument<String>("flag") ?: ""
                    val ping = call.argument<Int>("ping")
                    val loss = call.argument<Int>("loss") ?: 0
                    val sub = call.argument<String>("sub") ?: ""
                    val pings = call.argument<List<Int>>("pings")?.toIntArray()
                    if (pings != null) AvetService.recentPings = pings
                    val svc = AvetService.instance
                    if (svc != null) {
                        if (country.isNotEmpty() || flag.isNotEmpty() || ping != null || sub.isNotEmpty()) {
                            svc.setWidgetMeta(country, flag, ping, loss, sub)
                        }
                        svc.setNoticeText(text)
                    } else {
                        if (country.isNotEmpty()) AvetService.currentLabel = country
                        if (flag.isNotEmpty()) AvetService.currentFlag = flag
                        AvetService.currentPing = ping
                        AvetService.currentLoss = loss.coerceIn(0, 100)
                        AvetService.currentSub = sub
                        AvetWidget.updateAll(this)
                    }
                    result.success(null)
                }
                // the screen in front or out of sight: out of sight, the service's collector keeps the statistics going
                "uiForeground" -> {
                    val on = call.argument<Boolean>("on") ?: true
                    val service = AvetService.instance
                    if (service == null) {
                        AvetService.uiForeground = on
                        result.success(true)
                    } else {
                        service.setUi(on) { runOnUiThread { result.success(true) } }
                    }
                }
                // whether the app works with no battery limits, and the system's window asking for that
                "batteryFree" -> {
                    val power = getSystemService(android.os.PowerManager::class.java)
                    val am = getSystemService(android.app.ActivityManager::class.java)
                    val restricted = android.os.Build.VERSION.SDK_INT >= 28 && am?.isBackgroundRestricted == true
                    result.success((power?.isIgnoringBatteryOptimizations(packageName) ?: true) && !restricted)
                }
                "askBattery" -> {
                    val am = getSystemService(android.app.ActivityManager::class.java)
                    val restricted = android.os.Build.VERSION.SDK_INT >= 28 && am?.isBackgroundRestricted == true
                    val pkgUri = android.net.Uri.parse("package:$packageName")
                    val opened = if (restricted) {
                        try {
                            startActivity(Intent(android.provider.Settings.ACTION_APPLICATION_DETAILS_SETTINGS).setData(pkgUri))
                            true
                        } catch (_: Exception) {
                            false
                        }
                    } else {
                        try {
                            startActivity(Intent(android.provider.Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS).setData(pkgUri))
                            true
                        } catch (_: Exception) {
                            try {
                                startActivity(Intent(android.provider.Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS))
                                true
                            } catch (_: Exception) {
                                try {
                                    startActivity(Intent(android.provider.Settings.ACTION_APPLICATION_DETAILS_SETTINGS).setData(pkgUri))
                                    true
                                } catch (_: Exception) {
                                    false
                                }
                            }
                        }
                    }
                    result.success(opened)
                }
                "openVpnSettings" -> {
                    try {
                        startActivity(Intent(android.provider.Settings.ACTION_VPN_SETTINGS))
                        result.success(true)
                    } catch (e: Exception) {
                        result.success(false)
                    }
                }
                // a line from the Dart side for the diagnostic log
                "diag" -> {
                    Diag.log("I app: " + (call.argument<String>("text") ?: ""))
                    result.success(null)
                }
                // the country the phone is in (the network's, else the SIM's, else the language's): where what goes direct leaves from
                // the country of the mobile network the phone is on, nothing else: for "you seem to be abroad"
                "netCountry" -> {
                    val tm = getSystemService(android.telephony.TelephonyManager::class.java)
                    result.success((tm?.networkCountryIso ?: "").uppercase())
                }
                // any city by its name, from the phone's own lookup; null when it cannot be asked
                "searchCity" -> {
                    val query = call.argument<String>("q") ?: ""
                    Thread {
                        val found = try {
                            @Suppress("DEPRECATION")
                            android.location.Geocoder(this, java.util.Locale("ru"))
                                .getFromLocationName(query, 8)
                                ?.filter { it.hasLatitude() && it.hasLongitude() }
                                ?.mapNotNull { a ->
                                    val name = a.locality ?: a.subAdminArea ?: a.adminArea ?: a.featureName
                                    if (name == null) null else mapOf(
                                        "name" to name,
                                        "area" to (a.adminArea ?: ""),
                                        "c" to (a.countryCode ?: ""),
                                        "country" to (a.countryName ?: ""),
                                        "lat" to a.latitude,
                                        "lon" to a.longitude,
                                    )
                                }
                        } catch (_: Exception) {
                            null
                        }
                        runOnUiThread { result.success(found) }
                    }.start()
                }
                "homeCountry" -> {
                    val tm = getSystemService(android.telephony.TelephonyManager::class.java)
                    var c = tm?.networkCountryIso ?: ""
                    if (c.isEmpty()) c = tm?.simCountryIso ?: ""
                    if (c.isEmpty()) c = java.util.Locale.getDefault().country
                    result.success(c.uppercase())
                }
                // the phone's coarse place and its city (in Russian) for Atlas's map; null without the permission or a fix
                "place" -> {
                    val granted = checkSelfPermission(android.Manifest.permission.ACCESS_COARSE_LOCATION) ==
                        android.content.pm.PackageManager.PERMISSION_GRANTED
                    if (!granted) {
                        result.success(null)
                    } else {
                        Thread {
                            try {
                                val lm = getSystemService(android.location.LocationManager::class.java)
                                var best: android.location.Location? = null
                                // by the phone's own clock since it started (a fix's date is the satellite's: a spoofed one,
                                // dated ahead, was "the latest" for ever and kept the map in a village), and the satellites
                                // only when the network's providers know nothing: their signal is spoofed here and there
                                val providers = lm.getProviders(true)
                                val network = providers.filter { it != android.location.LocationManager.GPS_PROVIDER }
                                for (group in listOf(network, providers)) {
                                    for (p in group) {
                                        val l = try { lm.getLastKnownLocation(p) } catch (_: SecurityException) { null } ?: continue
                                        if (best == null || l.elapsedRealtimeNanos > best.elapsedRealtimeNanos) best = l
                                    }
                                    if (best != null) break
                                }
                                // an old fix (the village passed an hour ago) is not the phone's place now: a fresh one is
                                // asked of the network's provider, eight seconds at most
                                val stale = best == null ||
                                    android.os.SystemClock.elapsedRealtimeNanos() - best.elapsedRealtimeNanos > 5 * 60_000_000_000L
                                if (stale && android.os.Build.VERSION.SDK_INT >= 30) {
                                    val provider = lm.getProviders(true).let { all ->
                                        listOf("fused", android.location.LocationManager.NETWORK_PROVIDER).firstOrNull { it in all }
                                    }
                                    if (provider != null) {
                                        val done = java.util.concurrent.CountDownLatch(1)
                                        var now: android.location.Location? = null
                                        val cancel = android.os.CancellationSignal()
                                        try {
                                            lm.getCurrentLocation(provider, cancel, mainExecutor) { got ->
                                                now = got
                                                done.countDown()
                                            }
                                            if (!done.await(8, java.util.concurrent.TimeUnit.SECONDS)) cancel.cancel()
                                        } catch (_: SecurityException) {}
                                        if (now != null) best = now
                                    }
                                }
                                val l = best
                                if (l == null) {
                                    runOnUiThread { result.success(null) }
                                } else {
                                    var city = ""
                                    var country = ""
                                    try {
                                        @Suppress("DEPRECATION")
                                        val a = android.location.Geocoder(this, java.util.Locale("ru"))
                                            .getFromLocation(l.latitude, l.longitude, 1)?.firstOrNull()
                                        city = a?.locality ?: a?.subAdminArea ?: a?.adminArea ?: ""
                                        country = a?.countryCode ?: ""
                                    } catch (_: Exception) {}
                                    val out = mapOf("lat" to l.latitude, "lon" to l.longitude, "city" to city, "c" to country)
                                    runOnUiThread { result.success(out) }
                                }
                            } catch (_: Exception) {
                                runOnUiThread { result.success(null) }
                            }
                        }.start()
                    }
                }
                "askPlace" -> {
                    requestPermissions(arrayOf(android.Manifest.permission.ACCESS_COARSE_LOCATION), 3)
                    result.success(true)
                }
                // the download speed past the VPN: a test file by the phone's own network (bound to it, not the
                // tunnel), four seconds over four connections; Mbit/s or null
                "speedDirect" -> {
                    // (asked by hand: the four seconds whole, not cut by volume)
                    val full = call.argument<Boolean>("full") == true
                    val minMbit = call.argument<Number>("minMbit")?.toDouble() ?: 0.0
                    Thread {
                        var mbit: Double? = null
                        try {
                            val cm = getSystemService(android.net.ConnectivityManager::class.java)
                            // the network the phone goes out by: Wi-Fi first when it is there (the first of the list was
                            // mobile data now and then, and the line measured was LTE's while on Wi-Fi)
                            @Suppress("DEPRECATION")
                            val all = cm.allNetworks.filter { n ->
                                val c = cm.getNetworkCapabilities(n) ?: return@filter false
                                !c.hasTransport(android.net.NetworkCapabilities.TRANSPORT_VPN) &&
                                    c.hasCapability(android.net.NetworkCapabilities.NET_CAPABILITY_INTERNET) &&
                                    c.hasCapability(android.net.NetworkCapabilities.NET_CAPABILITY_VALIDATED)
                            }
                            val net = all.firstOrNull {
                                cm.getNetworkCapabilities(it)
                                    ?.hasTransport(android.net.NetworkCapabilities.TRANSPORT_WIFI) == true
                            } ?: all.firstOrNull()
                            if (net != null) {
                                // the line's own speed: dedicated Russian speedtest CDN (Selectel 100MB, unthrottled & direct 200 OK)
                                // with Yandex mirror fallbacks; Cloudflare is slowed down in Russia and measured that, not the line
                                fun resolveUrl(u: String): java.net.URL? {
                                    var target = java.net.URL(u)
                                    var hops = 0
                                    while (hops < 4) {
                                        val c = (net.openConnection(target) as java.net.HttpURLConnection).apply {
                                            requestMethod = "HEAD"
                                            instanceFollowRedirects = false
                                            connectTimeout = 6000
                                            readTimeout = 4000
                                        }
                                        val code = try { c.responseCode } finally { c.disconnect() }
                                        if (code == 200) return target
                                        if (code in 300..399) {
                                            val next = c.getHeaderField("Location") ?: return null
                                            target = java.net.URL(target, next)
                                            hops++
                                        } else {
                                            return null
                                        }
                                    }
                                    return target
                                }
                                fun openDirect(target: java.net.URL): java.net.HttpURLConnection? {
                                    val c = net.openConnection(target) as java.net.HttpURLConnection
                                    c.instanceFollowRedirects = true
                                    c.connectTimeout = 8000
                                    c.readTimeout = 4000
                                    if (c.responseCode == 200) return c
                                    c.disconnect()
                                    return null
                                }
                                val urls = listOf(
                                    "https://mirror.yandex.ru/ubuntu-releases/24.04/ubuntu-24.04.4-live-server-amd64.iso",
                                    "https://speedtest.selectel.ru/100MB",
                                    "https://mirror.yandex.ru/ubuntu-releases/24.04/ubuntu-24.04.4-desktop-amd64.iso",
                                )
                                // Four connections at once measured over ONE shared synchronized wall-clock window
                                // (500ms warmup skipped, 4.0s total duration) so all 4 TCP streams saturate the physical radio together!
                                for (u in urls) {
                                    val resolved = try { resolveUrl(u) } catch (_: Exception) { null } ?: try { java.net.URL(u) } catch (_: Exception) { continue }
                                    val startNano = java.util.concurrent.atomic.AtomicLong(0L)
                                    val windowStartNano = java.util.concurrent.atomic.AtomicLong(0L)
                                    val windowBaseBytes = java.util.concurrent.atomic.AtomicLong(0L)
                                    val windowEndNano = java.util.concurrent.atomic.AtomicLong(0L)
                                    val totalBytes = java.util.concurrent.atomic.AtomicLong(0L)
                                    val stopped = java.util.concurrent.atomic.AtomicBoolean(false)
                                    val limitBytes = 15_000_000L

                                    val workers = (0 until 4).map {
                                        Thread {
                                            var conn: java.net.HttpURLConnection? = null
                                            try {
                                                conn = openDirect(resolved) ?: return@Thread
                                                startNano.compareAndSet(0L, System.nanoTime())
                                                conn.inputStream.use { input ->
                                                    val buf = ByteArray(64 * 1024)
                                                    while (!stopped.get()) {
                                                        val n = input.read(buf)
                                                        if (n < 0) break
                                                        val now = System.nanoTime()
                                                        val s0 = startNano.get()
                                                        val elapsed = if (s0 > 0L) now - s0 else 0L
                                                        val tot = totalBytes.addAndGet(n.toLong())
                                                        if (windowStartNano.get() == 0L && (elapsed > 500_000_000L || (!full && tot > 2_000_000L))) {
                                                            if (windowStartNano.compareAndSet(0L, now)) {
                                                                windowBaseBytes.set(tot)
                                                            }
                                                        }
                                                        if (elapsed >= 4_000_000_000L || (!full && tot >= limitBytes)) {
                                                            if (stopped.compareAndSet(false, true)) {
                                                                windowEndNano.set(now)
                                                            }
                                                            break
                                                        }
                                                    }
                                                }
                                            } catch (_: Exception) {
                                            } finally {
                                                try { conn?.disconnect() } catch (_: Exception) {}
                                            }
                                        }.also { w -> w.start() }
                                    }
                                    workers.forEach { w -> w.join(10000) }
                                    val s0 = startNano.get()
                                    if (s0 == 0L) continue
                                    val endN = windowEndNano.get().let { if (it > 0L) it else System.nanoTime() }
                                    val wStart = windowStartNano.get()
                                    val got = if (wStart > 0L) totalBytes.get() - windowBaseBytes.get() else totalBytes.get()
                                    val durSec = (endN - (if (wStart > 0L) wStart else s0)) / 1e9
                                    if (got > 100_000L && durSec > 0.05) {
                                        val candidate = got * 8.0 / durSec / 1e6
                                        mbit = if (mbit == null) candidate else maxOf(mbit!!, candidate)
                                        if (minMbit <= 0.0 || candidate >= minMbit) break
                                    }
                                }
                            }
                        } catch (_: Exception) {}
                        val out = mbit
                        runOnUiThread { result.success(out) }
                    }.start()
                }
                // whether the screen is on (the stall watch is not run for a phone lying with its screen off)
                "screenOn" -> {
                    val pm = getSystemService(android.os.PowerManager::class.java)
                    result.success(pm?.isInteractive ?: true)
                }
                "takeConnect" -> {
                    val want = wantConnect
                    wantConnect = false
                    result.success(want)
                }
                // the gateway of the Wi-Fi the phone is on (a home network is known by its router: no location permission needed)
                "gateway" -> {
                    val cm = getSystemService(android.net.ConnectivityManager::class.java)
                    var gw = ""
                    for (n in cm.allNetworks) {
                        val caps = cm.getNetworkCapabilities(n) ?: continue
                        if (!caps.hasTransport(android.net.NetworkCapabilities.TRANSPORT_WIFI)) continue
                        if (caps.hasTransport(android.net.NetworkCapabilities.TRANSPORT_VPN)) continue
                        val lp = cm.getLinkProperties(n) ?: continue
                        for (r in lp.routes) {
                            if (r.isDefaultRoute && r.gateway != null) gw = r.gateway!!.hostAddress ?: ""
                        }
                    }
                    result.success(gw)
                }
                "prepare" -> {
                    lastPrepareAutoRejected = false
                    val ask = VpnService.prepare(this)
                    if (ask == null) {
                        result.success(true)
                    } else {
                        pendingPermission = result
                        prepareAskedAt = android.os.SystemClock.elapsedRealtime()
                        @Suppress("DEPRECATION")
                        startActivityForResult(ask, 1)
                    }
                }
                "prepareBlockedByAlwaysOn" -> result.success(lastPrepareAutoRejected)
                "start" -> {
                    // The config goes to the service in a file, not in the intent: a subscription of thousands of servers makes
                    // a config of megabytes, and an intent over about a megabyte fails with TransactionTooLargeException
                    // (the connection never began, a short message and nothing else).
                    val config = call.argument<String>("config") ?: ""
                    val secret = call.argument<String>("secret") ?: ""
                    val memory = call.argument<Int>("memoryMb") ?: 450
                    try {
                        val file = File(filesDir, "last_start.json")
                        val tmp = File(filesDir, "last_start.json.tmp")
                        tmp.writeText(
                            JSONObject().put("config", config).put("secret", secret).put("memoryMb", memory).toString(),
                        )
                        if (!tmp.renameTo(file)) {
                            tmp.copyTo(file, overwrite = true)
                            tmp.delete()
                        }
                        AvetService.lastError = null
                        val intent = Intent(this, AvetService::class.java)
                            .setAction(AvetService.ACTION_START)
                            .putExtra(AvetService.EXTRA_CONFIG_FILE, "last_start.json")
                        startForegroundService(intent)
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("start", e.message, null)
                    }
                }
                "stop" -> {
                    startService(Intent(this, AvetService::class.java).setAction(AvetService.ACTION_STOP))
                    result.success(true)
                }
                "status" -> result.success(
                    mapOf(
                        "running" to AvetService.running,
                        "pausedHome" to AvetService.pausedHome,
                        "startedAt" to AvetService.startedAt,
                        "error" to AvetService.lastError,
                        "network" to AvetService.network,
                        "switches" to AvetService.switches,
                    ),
                )
                else -> result.notImplemented()
            }
        }
    }

    @Deprecated("the VPN permission's answer")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        @Suppress("DEPRECATION")
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == 1) {
            if (resultCode != RESULT_OK) {
                val elapsed = android.os.SystemClock.elapsedRealtime() - prepareAskedAt
                val alwaysOn = try {
                    android.provider.Settings.Secure.getString(contentResolver, "always_on_vpn_app")
                } catch (_: Exception) {
                    null
                }
                lastPrepareAutoRejected = (!alwaysOn.isNullOrEmpty() && alwaysOn != packageName) || elapsed < 450L
            }
            pendingPermission?.success(resultCode == RESULT_OK)
            pendingPermission = null
        } else if (requestCode == 3) {
            val cb = pendingBackupPick
            pendingBackupPick = null
            val uri = if (resultCode == RESULT_OK) data?.data else null
            if (uri == null || cb == null) {
                cb?.success(null)
                return
            }
            Thread {
                val text = try {
                    val maxBytes = 5 * 1024 * 1024
                    contentResolver.openInputStream(uri)?.use { input ->
                        val out = java.io.ByteArrayOutputStream()
                        val buf = ByteArray(16384)
                        var total = 0
                        while (true) {
                            val n = input.read(buf)
                            if (n < 0) break
                            total += n
                            if (total > maxBytes) throw Exception("Backup file too large")
                            out.write(buf, 0, n)
                        }
                        out.toString(Charsets.UTF_8.name())
                    }
                } catch (_: Exception) {
                    null
                }
                runOnUiThread { cb.success(text) }
            }.start()
        }
    }
    /** Copies [file] into the shared Downloads folder (through the system's media store, no permission needed): "ok" or "error". */
    private fun saveToDownloads(file: java.io.File): String {
        if (android.os.Build.VERSION.SDK_INT < 29) return "error:OldAndroid"
        val mime = when (file.extension.lowercase()) {
            "apk" -> "application/vnd.android.package-archive"
            "json" -> "application/json"
            else -> "application/octet-stream"
        }
        val values = android.content.ContentValues().apply {
            put(android.provider.MediaStore.Downloads.DISPLAY_NAME, file.name)
            put(android.provider.MediaStore.Downloads.MIME_TYPE, mime)
            put(android.provider.MediaStore.Downloads.RELATIVE_PATH, android.os.Environment.DIRECTORY_DOWNLOADS)
        }
        val uri = contentResolver.insert(android.provider.MediaStore.Downloads.EXTERNAL_CONTENT_URI, values) ?: return "error:NoDownloads"
        contentResolver.openOutputStream(uri)?.use { out -> file.inputStream().use { it.copyTo(out) } } ?: return "error:NoDownloads"
        return "ok"
    }
    /** Hands the downloaded APK to the system installer: "ok", "permission" (the page that allows it was opened) or "error". */
    private fun installApk(path: String, allowSettings: Boolean): String {
        if (android.os.Build.VERSION.SDK_INT >= 26 && !packageManager.canRequestPackageInstalls()) {
            if (allowSettings) {
                // (a car's system may have no such page: then the app's own settings page, and when that is missing too,
                // the answer says so)
                try {
                    startActivity(
                        Intent(
                            android.provider.Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                            android.net.Uri.parse("package:$packageName"),
                        ),
                    )
                } catch (e: Exception) {
                    try {
                        startActivity(
                            Intent(
                                android.provider.Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                                android.net.Uri.parse("package:$packageName"),
                            ),
                        )
                    } catch (e2: Exception) {
                        return "error:NoSettingsPage"
                    }
                }
            }
            return "permission"
        }
        val uri = androidx.core.content.FileProvider.getUriForFile(this, "$packageName.updates", java.io.File(path))
        // the usual way, then the installer's own action (a car's system may answer only one of them)
        try {
            startActivity(
                Intent(Intent.ACTION_VIEW)
                    .setDataAndType(uri, "application/vnd.android.package-archive")
                    .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION),
            )
        } catch (e: Exception) {
            @Suppress("DEPRECATION")
            startActivity(
                Intent(Intent.ACTION_INSTALL_PACKAGE)
                    .setDataAndType(uri, "application/vnd.android.package-archive")
                    .putExtra(Intent.EXTRA_NOT_UNKNOWN_SOURCE, true)
                    .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION),
            )
        }
        return "ok"
    }
    /** The launcher entry is an alias of this activity; exactly one of them is enabled. Returns whether the icon was changed. */
    private fun setLauncherIcon(index: Int): Boolean {
        val want = if (index < 0 || (android.os.Build.VERSION.SDK_INT < android.os.Build.VERSION_CODES.O && index >= 36)) {
            "IconDefault"
        } else {
            "IconA$index"
        }
        val names = listOf("IconDefault") + (0 until 49).map { "IconA$it" }
        if (want !in names) return false
        val pm = packageManager
        fun cn(name: String) = android.content.ComponentName(packageName, "$packageName.$name")
        fun enabled(name: String): Boolean {
            val st = pm.getComponentEnabledSetting(cn(name))
            // "default" is what the manifest says: only IconDefault is enabled there
            return st == android.content.pm.PackageManager.COMPONENT_ENABLED_STATE_ENABLED ||
                (st == android.content.pm.PackageManager.COMPONENT_ENABLED_STATE_DEFAULT && name == "IconDefault")
        }
        if (enabled(want) && names.none { it != want && enabled(it) }) return false
        // the new one first, then the others off, so that the app is never without an entry
        pm.setComponentEnabledSetting(cn(want), android.content.pm.PackageManager.COMPONENT_ENABLED_STATE_ENABLED, android.content.pm.PackageManager.DONT_KILL_APP)
        for (n in names) {
            if (n != want && enabled(n)) {
                pm.setComponentEnabledSetting(cn(n), android.content.pm.PackageManager.COMPONENT_ENABLED_STATE_DISABLED, android.content.pm.PackageManager.DONT_KILL_APP)
            }
        }
        return true
    }

    private fun isPngBytes(b: ByteArray): Boolean =
        b.size >= 8 &&
            b[0] == 0x89.toByte() &&
            b[1] == 0x50.toByte() &&
            b[2] == 0x4E.toByte() &&
            b[3] == 0x47.toByte()

    private fun renderAppIconPng(
        pm: android.content.pm.PackageManager,
        pkg: String,
        size: Int = 96,
    ): ByteArray? = try {
        renderDrawablePng(pm.getApplicationIcon(pkg), size)
    } catch (_: Exception) {
        null
    }

    private fun renderDrawablePng(d: android.graphics.drawable.Drawable, size: Int = 96): ByteArray? = try {
        val bmp = android.graphics.Bitmap.createBitmap(size, size, android.graphics.Bitmap.Config.ARGB_8888)
        try {
            d.setBounds(0, 0, size, size)
            d.draw(android.graphics.Canvas(bmp))
            val bytes = java.io.ByteArrayOutputStream()
            bmp.compress(android.graphics.Bitmap.CompressFormat.PNG, 100, bytes)
            bytes.toByteArray()
        } finally {
            bmp.recycle()
        }
    } catch (e: Exception) {
        null
    }
}
