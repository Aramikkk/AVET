package app.avet

/** One connection through the VPN as the core lists it: what it sent and got so far. */
data class Line(val id: String, val up: Long, val down: Long)

/**
 * The sign of a stall, as the app's screen looks for it (Engine._watchStall): apps opened connections through the server
 * in the last minute, and nothing at all comes through it now. Five or more of the new ones stand below 32 KB and no
 * connection got a byte since the last look. Two or three standing still are the apps' ordinary waiting.
 */
class Stall {
    private val seen = HashMap<String, Long>()
    private val got = HashMap<String, Long>()

    /** How many stand still, when that is a stall; otherwise 0. [now] in milliseconds. */
    fun look(lines: List<Line>, now: Long): Int {
        var stuck = 0
        var flowing = 0
        val ids = HashSet<String>()
        for (l in lines) {
            ids.add(l.id)
            val first = seen.getOrPut(l.id) { now }
            val before = got.put(l.id, l.down)
            if (before != null && l.down > before) flowing++
            val age = now - first
            if (age in 8_000 until 70_000 && l.up > 0 && l.down < 32_768 && before == l.down) stuck++
        }
        seen.keys.retainAll(ids)
        got.keys.retainAll(ids)
        return if (stuck >= 5 && flowing == 0) stuck else 0
    }

    /** What was seen before a time with no looks says nothing now. */
    fun forget() {
        seen.clear()
        got.clear()
    }
}
