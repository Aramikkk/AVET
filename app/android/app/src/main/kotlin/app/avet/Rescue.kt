package app.avet

import android.os.PowerManager
import org.json.JSONObject
import java.io.File
import java.net.HttpURLConnection
import java.net.URL

/**
 * "The server answers the pings and nothing loads", looked after while no screen of the app lives and no collector runs
 * (AVET Mini swiped away, or started by the tile or the boot): the screen does this itself while it lives. A stall seen
 * ([Stall]) is checked by 100 KB through the server; when they fail twice and Auto chose it, the fastest other server of
 * its group is taken for ten minutes. A server chosen by hand is left. With the phone's screen off nothing is done.
 */
class Rescue(private val service: AvetService) {
    private val stall = Stall()
    @Volatile private var busy = false
    private var checkedAt = 0L
    /** said in the log when it takes over, and when the screen does again */
    private var watching = false
    private var carriedTag = ""
    private var carriedAt = 0L
    private val bad = HashMap<String, Long>()

    private val temp get() = File(service.filesDir, "temp_pick")

    /** Called every 20 s while the VPN runs. [online]: the phone has a network under the VPN. */
    fun tick(online: Boolean) {
        if (busy) return
        val mine = AvetService.screens <= 0 && !service.collecting
        if (mine != watching) {
            watching = mine
            Diag.log("I service: carry: ${if (mine) "no screen of the app, the service looks after the connection" else "the app looks after the connection again"}")
        }
        if (!mine) {
            stall.forget()
            return
        }
        busy = true
        Thread {
            try {
                giveBack()
                val power = service.getSystemService(PowerManager::class.java)
                if (online && power.isInteractive) look() else stall.forget()
            } catch (_: Exception) {
            } finally {
                busy = false
            }
        }.start()
    }

    private fun read(path: String): JSONObject {
        val c = URL("http://127.0.0.1:9090$path").openConnection() as HttpURLConnection
        try {
            c.connectTimeout = 3000
            c.readTimeout = 3000
            c.setRequestProperty("Authorization", "Bearer ${service.secret}")
            return JSONObject(c.inputStream.bufferedReader().use { it.readText() })
        } finally {
            c.disconnect()
        }
    }

    private fun chosen() = read("/proxies/select").optString("now", "")

    /** The temporary pick: the server, until when, and the Auto it stands in for. */
    private fun readTemp(): Triple<String, Long, String>? = try {
        val l = temp.readLines()
        Triple(l[0], l[1].toLong(), l.getOrNull(2)?.ifEmpty { null } ?: "auto-${AvetService.network}")
    } catch (_: Exception) {
        null
    }

    /** The while on a server taken is over: the choice goes back to Auto. */
    private fun giveBack() {
        val t = readTemp() ?: return
        val live = chosen()
        if (live.isEmpty()) return
        if (live != t.first) {
            temp.delete()
            return
        }
        if (System.currentTimeMillis() < t.second) return
        val target = t.third.takeIf { it.startsWith("auto") && it != "auto-" } ?: "auto-wifi"
        service.choose(target)
        temp.delete()
        Diag.log("I service: the while on ${t.first} is over, back to $target")
    }

    /** The connections through the VPN, without the app's own. */
    private fun lines(): List<Line> {
        val list = read("/connections").optJSONArray("connections") ?: return emptyList()
        val own = "(${android.os.Process.myUid()})"
        val out = ArrayList<Line>()
        for (i in 0 until list.length()) {
            val c = list.getJSONObject(i)
            val process = c.optJSONObject("metadata")?.optString("processPath", "") ?: ""
            if (process.startsWith("app.avet") || process.endsWith(own)) continue
            val chains = c.optJSONArray("chains")
            if (chains == null || chains.length() == 0 || chains.getString(0) == "direct") continue
            out.add(Line(c.optString("id"), c.optLong("upload"), c.optLong("download")))
        }
        return out
    }

    private fun look() {
        val stuck = stall.look(lines(), System.currentTimeMillis())
        if (stuck == 0) return
        val now = System.currentTimeMillis()
        if (now - checkedAt < 5 * 60_000L) return
        val server = service.serverNow() ?: return
        if (server == carriedTag && now - carriedAt < 10 * 60_000L) return
        checkedAt = now
        Diag.log("I service: carry: $stuck new connections through $server stand still: checking 100 KB")
        var came = downloads()
        if (came == false) {
            Thread.sleep(4000)
            if (!AvetService.running || AvetService.screens > 0 || service.serverNow() != server) return
            came = downloads()
        }
        if (came != false) {
            if (came == true) {
                carriedTag = server
                carriedAt = System.currentTimeMillis()
            }
            Diag.log("I service: carry: ${if (came == true) "100 KB came through" else "no verdict"} on $server")
            return
        }
        leave(server)
    }

    /** true: the 100 KB came; false: they did not; null: the host refused or limited the request. */
    private fun downloads(): Boolean? {
        var c: HttpURLConnection? = null
        return try {
            c = URL("https://speed.cloudflare.com/__down?bytes=100000").openConnection() as HttpURLConnection
            c.connectTimeout = 8000
            c.readTimeout = 6000
            val code = c.responseCode
            if (code != 200) {
                if (code == 429 || code == 403 || code >= 500) null else false
            } else {
                val deadline = System.currentTimeMillis() + 6000
                val buffer = ByteArray(8192)
                var got = 0
                c.inputStream.use { input ->
                    while (got < 100_000 && System.currentTimeMillis() < deadline) {
                        val n = input.read(buffer)
                        if (n < 0) break
                        got += n
                    }
                }
                got >= 100_000
            }
        } catch (_: Exception) {
            false
        } finally {
            c?.disconnect()
        }
    }

    private fun leave(silent: String) {
        val selected = chosen()
        val auto = if (selected.startsWith("auto")) {
            selected
        } else {
            readTemp()?.takeIf { it.first == selected }?.third
        }
        if (auto == null) {
            Diag.log("I service: carry: $silent carries nothing, but it was chosen by hand: left as it is")
            return
        }
        val now = System.currentTimeMillis()
        bad[silent] = now + 10 * 60_000L
        markBroken(silent, now / 1000 + 30 * 60)
        service.control(
            "GET", "/group/$auto/delay?url=https%3A%2F%2Fwww.gstatic.com%2Fgenerate_204&timeout=5000",
            timeoutMs = 15000,
        )
        val proxies = read("/proxies").getJSONObject("proxies")
        val all = proxies.optJSONObject(auto)?.optJSONArray("all") ?: return
        var pick: String? = null
        var best = Int.MAX_VALUE
        for (i in 0 until all.length()) {
            val tag = all.getString(i)
            if (tag == silent || tag.startsWith("auto") || (bad[tag] ?: 0) > now) continue
            val history = proxies.optJSONObject(tag)?.optJSONArray("history") ?: continue
            if (history.length() == 0) continue
            val delay = history.getJSONObject(history.length() - 1).optInt("delay", 0)
            if (delay in 1 until 65000 && delay < best) {
                best = delay
                pick = tag
            }
        }
        if (pick == null) {
            Diag.log("I service: carry: $silent carries nothing, no other server answers")
            return
        }
        service.choose(pick)
        temp.writeText("$pick\n${now + 10 * 60_000L}\n$auto")
        Diag.log("I service: carry: $silent carries nothing: $pick chosen for ten minutes")
        service.refreshNotice()
    }

    /** The core keeps a server marked here behind every other that works (see state/broken.dart). */
    private fun markBroken(tag: String, until: Long) {
        try {
            val file = File(service.filesDir, "broken.json")
            val marks = if (file.exists()) JSONObject(file.readText()) else JSONObject()
            marks.put(tag, until)
            file.writeText(marks.toString())
        } catch (_: Exception) {}
    }
}
