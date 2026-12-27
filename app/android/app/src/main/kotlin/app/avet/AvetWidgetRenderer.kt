package app.avet

import android.content.Context
import android.content.res.Configuration
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RectF
import android.graphics.Shader
import android.graphics.Typeface
import org.json.JSONObject
import java.io.File
import kotlin.math.cos
import kotlin.math.sin

/**
 * High-DPI Canvas renderer for the AVET home screen widgets across all 5 app themes:
 * 0 Classic (with warm/cool tone), 1 Mosaic, 2 Studio, 3 Atlas, and 4 Sand.
 * Renders continuous Apple-style squircle card backgrounds, theme-matched power dials,
 * lightning server-switch buttons, flat vector flag badges, and signal meters.
 */
object AvetWidgetRenderer {
    data class WidgetSpec(
        val style: Int,
        val dark: Boolean,
        val tone: Int,
        val accent: Int,
        val onAccent: Int,
        val slabTop: Int,
        val slab: Int,
        val slabBottom: Int,
        val well: Int,
        val ink: Int,
        val muted: Int,
        val border: Int,
        val rim: Int,
        val shadow: Int,
    )

    // Exact SoftTokens from lib/ui/soft_ui.dart
    private const val DAY_SLAB_TOP = 0xFFEFEDE8.toInt()
    private const val DAY_SLAB = 0xFFEAE7E2.toInt()
    private const val DAY_SLAB_BOTTOM = 0xFFE4E1DC.toInt()
    private const val DAY_WELL = 0xFFC8C4BE.toInt()
    private const val DAY_INK = 0xFF191816.toInt()
    private const val DAY_MUTED = 0xFF5E5B56.toInt()
    private const val DAY_SHADOW = 0xFF706B63.toInt()

    private const val NIGHT_SLAB_TOP = 0xFF282725.toInt()
    private const val NIGHT_SLAB = 0xFF242322.toInt()
    private const val NIGHT_SLAB_BOTTOM = 0xFF201F1E.toInt()
    private const val NIGHT_WELL = 0xFF151413.toInt()
    private const val NIGHT_INK = 0xFFF4F3F0.toInt()
    private const val NIGHT_MUTED = 0xFFA29F9A.toInt()

    private const val AMBER = 0xFFE6A23C.toInt()
    private const val MONO_ACCENT = 36
    private const val INK_ACCENT = 23
    private const val TERRACOTTA_ACCENT = 48

    // Exact 49-color Palette.accents table from lib/ui/widgets.dart
    private val ACCENTS = intArrayOf(
        0xFFE8231C.toInt(), 0xFFFF3B3B.toInt(), 0xFFC4153A.toInt(), 0xFFA61B2B.toInt(),
        0xFF8E1B34.toInt(), 0xFF7A2236.toInt(), 0xFF964F4C.toInt(), 0xFFFF8A3D.toInt(),
        0xFFFFAA8A.toInt(), 0xFFE0B83C.toInt(), 0xFFFFD93D.toInt(), 0xFFB8E04A.toInt(),
        0xFF34C77B.toInt(), 0xFF5FE3C0.toInt(), 0xFF17BEBB.toInt(), 0xFF8FD0FF.toInt(),
        0xFF3BB5FF.toInt(), 0xFF6B93F0.toInt(), 0xFF2F7BFF.toInt(), 0xFF2253E8.toInt(),
        0xFF7B6CF6.toInt(), 0xFFA66BFF.toInt(), 0xFFB9A8FF.toInt(), 0xFFF2F2EE.toInt(),
        0xFFCCFF00.toInt(), 0xFF39FF14.toInt(), 0xFFFFEA00.toInt(), 0xFFFF6A00.toInt(),
        0xFFFF1F4B.toInt(), 0xFFFF2BD6.toInt(), 0xFF00E5FF.toInt(), 0xFF2E5BFF.toInt(),
        0xFFB026FF.toInt(), 0xFFFFB000.toInt(), 0xFF00FFA3.toInt(), 0xFFFF0A78.toInt(),
        0xFFFFFFFF.toInt(), 0xFF18E05A.toInt(), 0xFFFFB7C5.toInt(), 0xFFFF6F61.toInt(),
        0xFFC8702A.toInt(), 0xFFD9B310.toInt(), 0xFF8FA31E.toInt(), 0xFF0FA968.toInt(),
        0xFF1F7A5A.toInt(), 0xFF6C8EAD.toInt(), 0xFF9B59B6.toInt(), 0xFFE75480.toInt(),
        0xFFE25B3C.toInt(),
    )

    fun isDark(context: Context): Boolean =
        (context.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK) ==
            Configuration.UI_MODE_NIGHT_YES

    private fun blend(base: Int, tint: Int, amount: Float): Int {
        val t = amount.coerceIn(0f, 1f)
        return Color.rgb(
            (Color.red(base) + (Color.red(tint) - Color.red(base)) * t).toInt().coerceIn(0, 255),
            (Color.green(base) + (Color.green(tint) - Color.green(base)) * t).toInt().coerceIn(0, 255),
            (Color.blue(base) + (Color.blue(tint) - Color.blue(base)) * t).toInt().coerceIn(0, 255),
        )
    }

    private fun onColorFor(color: Int): Int {
        val lum = (0.299f * Color.red(color) + 0.587f * Color.green(color) + 0.114f * Color.blue(color)) / 255f
        return if (lum > 0.62f) 0xFF111111.toInt() else Color.WHITE
    }

    fun resolveSpec(context: Context): WidgetSpec {
        val systemDark = isDark(context)
        var style = 4
        var theme = 0
        var tone = 0
        var rawAccent = -1
        var sandM3 = true
        try {
            val f = File(context.filesDir, "rules.json")
            if (f.exists()) {
                val j = JSONObject(f.readText())
                style = j.optInt("style", 4).coerceIn(0, 4)
                theme = j.optInt("theme", 0).coerceIn(0, 2)
                tone = j.optInt("paperTone", 0).coerceIn(0, 2)
                rawAccent = j.optInt("accent", -1)
                sandM3 = j.optBoolean("sandM3", false)
            }
        } catch (_: Exception) {}

        val dark = when (theme) {
            2 -> true
            1 -> false
            else -> systemDark
        }

        val idx = if (rawAccent in ACCENTS.indices) {
            rawAccent
        } else {
            when {
                style == 4 -> MONO_ACCENT
                style >= 1 -> 18
                else -> 0
            }
        }

        val accent = when (idx) {
            MONO_ACCENT -> if (dark) Color.WHITE else Color.BLACK
            INK_ACCENT -> if (dark) 0xFFF2F2EE.toInt() else 0xFF111111.toInt()
            else -> {
                val base = ACCENTS[idx.coerceIn(0, ACCENTS.lastIndex)]
                if (dark) base else faithfulDayColor(base)
            }
        }
        val onAccent = onColorFor(accent)

        return when (style) {
            4 -> if (sandM3) {
                WidgetSpec(
                    style = 4, dark = dark, tone = tone, accent = accent, onAccent = onAccent,
                    slabTop = if (dark) 0xFF1F1F1F.toInt() else 0xFFFFFFFF.toInt(),
                    slab = if (dark) 0xFF1F1F1F.toInt() else 0xFFFFFFFF.toInt(),
                    slabBottom = if (dark) 0xFF1F1F1F.toInt() else 0xFFFFFFFF.toInt(),
                    well = if (dark) 0xFF2A2A2A.toInt() else 0xFFE7E7E7.toInt(),
                    ink = if (dark) 0xFFE2E2E2.toInt() else 0xFF1B1B1B.toInt(),
                    muted = if (dark) 0xFFC6C6C6.toInt() else 0xFF474747.toInt(),
                    border = if (dark) withAlpha(0xFFFFFFFF.toInt(), 18) else withAlpha(0xFF000000.toInt(), 18),
                    rim = Color.TRANSPARENT,
                    shadow = if (dark) Color.TRANSPARENT else withAlpha(0xFF000000.toInt(), 20),
                )
            } else {
                WidgetSpec(
                    style = 4, dark = dark, tone = tone, accent = accent, onAccent = onAccent,
                    slabTop = if (dark) NIGHT_SLAB_TOP else DAY_SLAB_TOP,
                    slab = if (dark) NIGHT_SLAB else DAY_SLAB,
                    slabBottom = if (dark) NIGHT_SLAB_BOTTOM else DAY_SLAB_BOTTOM,
                    well = if (dark) NIGHT_WELL else DAY_WELL,
                    ink = if (dark) NIGHT_INK else DAY_INK,
                    muted = if (dark) NIGHT_MUTED else DAY_MUTED,
                    border = if (dark) withAlpha(0xFFF5F2EC.toInt(), 26) else withAlpha(DAY_SHADOW, 48),
                    rim = if (dark) withAlpha(0xFFF5F2EC.toInt(), 28) else withAlpha(Color.WHITE, 210),
                    shadow = if (dark) withAlpha(0xFF030303.toInt(), 155) else withAlpha(DAY_SHADOW, 88),
                )
            }
            3 -> WidgetSpec(
                style = 3, dark = dark, tone = tone, accent = accent, onAccent = onAccent,
                slabTop = if (dark) 0xFF1A1E28.toInt() else 0xFFF8FAFF.toInt(),
                slab = if (dark) 0xFF141820.toInt() else 0xFFF3F5FA.toInt(),
                slabBottom = if (dark) 0xFF0F1218.toInt() else 0xFFEAEEF6.toInt(),
                well = if (dark) 0xFF0B0D12.toInt() else 0xFFDFE4EE.toInt(),
                ink = if (dark) 0xFFF2F4F8.toInt() else 0xFF12151C.toInt(),
                muted = if (dark) 0xFF98A0B0.toInt() else 0xFF5D6575.toInt(),
                border = if (dark) withAlpha(0xFFE6ECF8.toInt(), 28) else withAlpha(0xFF1C2438.toInt(), 26),
                rim = if (dark) withAlpha(0xFFFFFFFF.toInt(), 36) else withAlpha(0xFFFFFFFF.toInt(), 220),
                shadow = if (dark) withAlpha(0xFF000000.toInt(), 160) else withAlpha(0xFF283448.toInt(), 64),
            )
            2 -> {
                val ink = if (dark) 0xFFF2F2EE.toInt() else 0xFF151517.toInt()
                WidgetSpec(
                    style = 2, dark = dark, tone = tone, accent = accent, onAccent = onAccent,
                    slabTop = if (dark) 0xFF222227.toInt() else 0xFFFFFFFF.toInt(),
                    slab = if (dark) 0xFF1E1E22.toInt() else 0xFFFFFFFF.toInt(),
                    slabBottom = if (dark) 0xFF1A1A1E.toInt() else 0xFFF7F6F3.toInt(),
                    well = if (dark) 0xFF131316.toInt() else 0xFFEEEDE8.toInt(),
                    ink = ink,
                    muted = if (dark) 0xFF9A9A95.toInt() else 0xFF666660.toInt(),
                    border = withAlpha(ink, if (dark) 46 else 41),
                    rim = if (dark) withAlpha(0xFFFFFFFF.toInt(), 18) else withAlpha(0xFFFFFFFF.toInt(), 200),
                    shadow = if (dark) withAlpha(0xFF000000.toInt(), 130) else withAlpha(0xFF151517.toInt(), 42),
                )
            }
            1 -> {
                val base = if (dark) 0xFF1C1C1F.toInt() else 0xFFFFFFFF.toInt()
                val tinted = blend(base, accent, if (dark) 0.05f else 0.04f)
                WidgetSpec(
                    style = 1, dark = dark, tone = tone, accent = accent, onAccent = onAccent,
                    slabTop = blend(tinted, Color.WHITE, if (dark) 0.03f else 0.0f),
                    slab = tinted,
                    slabBottom = blend(tinted, Color.BLACK, if (dark) 0.06f else 0.02f),
                    well = if (dark) 0xFF131316.toInt() else 0xFFECEEF2.toInt(),
                    ink = if (dark) 0xFFF2F2EE.toInt() else 0xFF111111.toInt(),
                    muted = if (dark) 0xFF9A9A95.toInt() else 0xFF64666C.toInt(),
                    border = if (dark) withAlpha(Color.WHITE, 22) else withAlpha(0xFF111111.toInt(), 20),
                    rim = if (dark) withAlpha(Color.WHITE, 20) else withAlpha(Color.WHITE, 200),
                    shadow = if (dark) withAlpha(Color.BLACK, 140) else withAlpha(0xFF111111.toInt(), 45),
                )
            }
            else -> {
                val plate = when (tone) {
                    1 -> if (dark) 0xFF1D1A17.toInt() else 0xFFFAF7F1.toInt()
                    2 -> if (dark) 0xFF181B20.toInt() else 0xFFF3F7FB.toInt()
                    else -> if (dark) 0xFF171717.toInt() else 0xFFF7F9FA.toInt()
                }
                val ink = if (dark) 0xFFF2F2EE.toInt() else 0xFF111111.toInt()
                WidgetSpec(
                    style = 0, dark = dark, tone = tone, accent = accent, onAccent = onAccent,
                    slabTop = plate,
                    slab = plate,
                    slabBottom = blend(plate, Color.BLACK, if (dark) 0.08f else 0.03f),
                    well = if (dark) 0xFF0F0F11.toInt() else 0xFFE4E6E8.toInt(),
                    ink = ink,
                    muted = if (dark) 0xFF9A9A95.toInt() else 0xFF6B6B66.toInt(),
                    border = withAlpha(ink, 61),
                    rim = if (dark) withAlpha(Color.WHITE, 14) else withAlpha(Color.WHITE, 180),
                    shadow = if (dark) withAlpha(Color.BLACK, 125) else withAlpha(0xFF111111.toInt(), 40),
                )
            }
        }
    }

    /** Continuous Apple/MacBook-style squircle path using cubic Bezier corners. */
    private fun squirclePath(rect: RectF, radius: Float): Path {
        val maxR = minOf(rect.width(), rect.height()) * 0.5f
        val r = radius.coerceIn(0f, maxR)
        val inset = (r * 1.28f).coerceAtMost(maxR)
        val c = r * 0.45f
        val l = rect.left
        val t = rect.top
        val ri = rect.right
        val b = rect.bottom
        return Path().apply {
            moveTo(l + inset, t)
            lineTo(ri - inset, t)
            cubicTo(ri - c, t, ri, t + c, ri, t + inset)
            lineTo(ri, b - inset)
            cubicTo(ri, b - c, ri - c, b, ri - inset, b)
            lineTo(l + inset, b)
            cubicTo(l + c, b, l, b - c, l, b - inset)
            lineTo(l, t + inset)
            cubicTo(l, t + c, l + c, t, l + inset, t)
            close()
        }
    }

    /** Continuous squircle card background tailored to the active AVET theme. */
    fun drawCardBackground(
        widthPx: Int,
        heightPx: Int,
        radiusPx: Float,
        spec: WidgetSpec,
        active: Boolean,
        pausedHome: Boolean,
    ): Bitmap {
        val w = widthPx.coerceAtLeast(64)
        val h = heightPx.coerceAtLeast(64)
        val bmp = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
        val c = Canvas(bmp)
        val p = Paint(Paint.ANTI_ALIAS_FLAG)
        val rect = RectF(1f, 1f, w - 1f, h - 1f)
        val path = squirclePath(rect, radiusPx)

        // Base fill / gradient
        p.style = Paint.Style.FILL
        p.shader = LinearGradient(
            0f, 0f, 0f, h.toFloat(),
            intArrayOf(spec.slabTop, spec.slab, spec.slabBottom),
            null,
            Shader.TileMode.CLAMP,
        )
        c.drawPath(path, p)
        p.shader = null

        // Subtle active accent wash for Atlas & Mosaic
        if ((active || pausedHome) && (spec.style == 3 || spec.style == 1)) {
            val washCol = if (pausedHome) AMBER else spec.accent
            c.save()
            c.clipPath(path)
            p.shader = LinearGradient(
                0f, 0f, w.toFloat(), h * 0.72f,
                intArrayOf(
                    withAlpha(washCol, if (spec.dark) 38 else 26),
                    withAlpha(washCol, 0),
                ),
                null,
                Shader.TileMode.CLAMP,
            )
            c.drawPath(path, p)
            p.shader = null
            c.restore()
        }

        // Top specular rim for Sand & Atlas
        if (spec.style == 4 || spec.style == 3) {
            c.save()
            c.clipPath(path)
            p.style = Paint.Style.STROKE
            p.strokeWidth = 2f
            p.color = spec.rim
            c.drawPath(squirclePath(RectF(2.5f, 2.5f, w - 2.5f, h - 2.5f), (radiusPx - 1.5f).coerceAtLeast(0f)), p)
            c.restore()
        }

        // Outer crisp theme border
        p.style = Paint.Style.STROKE
        p.strokeWidth = if (spec.style == 0 || spec.style == 2) 2.2f else 1.8f
        p.color = if (pausedHome && (spec.style == 0 || spec.style == 2)) {
            withAlpha(AMBER, 150)
        } else {
            spec.border
        }
        c.drawPath(path, p)
        return bmp
    }

    /** Continuous squircle pill background for the 4×2 status chip. */
    fun drawStatusPillBg(
        widthPx: Int,
        heightPx: Int,
        spec: WidgetSpec,
    ): Bitmap {
        val w = widthPx.coerceAtLeast(48)
        val h = heightPx.coerceAtLeast(24)
        val bmp = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
        val c = Canvas(bmp)
        val p = Paint(Paint.ANTI_ALIAS_FLAG)
        val rect = RectF(1f, 1f, w - 1f, h - 1f)
        val path = squirclePath(rect, h * 0.44f)
        p.style = Paint.Style.FILL
        p.color = spec.well
        c.drawPath(path, p)
        p.style = Paint.Style.STROKE
        p.strokeWidth = 1.5f
        p.color = spec.border
        c.drawPath(path, p)
        return bmp
    }

    private fun faithfulDayColor(color: Int): Int {
        val r = Color.red(color) / 255f
        val g = Color.green(color) / 255f
        val b = Color.blue(color) / 255f
        val max = maxOf(r, g, b)
        val min = minOf(r, g, b)
        val d = max - min
        var l = (max + min) / 2f
        if (d < 0.001f) return color
        var s = if (l > 0.5f) d / (2f - max - min) else d / (max + min)
        if (s < 0.04f) return color
        var h = when (max) {
            r -> ((g - b) / d + (if (g < b) 6f else 0f)) * 60f
            g -> ((b - r) / d + 2f) * 60f
            else -> ((r - g) / d + 4f) * 60f
        }
        s = (s * 1.18f).coerceIn(0f, 1f)
        val maxL = when {
            h in 24f..78f -> 0.45f
            h in 78f..188f -> 0.38f
            else -> 0.40f
        }
        if (l > maxL) l = maxL
        return hslToColor(h, s, l)
    }

    private fun hslToColor(h: Float, s: Float, l: Float): Int {
        val c = (1f - kotlin.math.abs(2f * l - 1f)) * s
        val x = c * (1f - kotlin.math.abs((h / 60f) % 2f - 1f))
        val m = l - c / 2f
        val (rf, gf, bf) = when {
            h < 60f -> Triple(c, x, 0f)
            h < 120f -> Triple(x, c, 0f)
            h < 180f -> Triple(0f, c, x)
            h < 240f -> Triple(0f, x, c)
            h < 300f -> Triple(x, 0f, c)
            else -> Triple(c, 0f, x)
        }
        return Color.rgb(
            ((rf + m) * 255f).toInt().coerceIn(0, 255),
            ((gf + m) * 255f).toInt().coerceIn(0, 255),
            ((bf + m) * 255f).toInt().coerceIn(0, 255),
        )
    }

    private fun withAlpha(color: Int, alpha: Int): Int =
        Color.argb(alpha.coerceIn(0, 255), Color.red(color), Color.green(color), Color.blue(color))

    private fun scaleFor(sizeDp: Int): Float = 2.5f.coerceAtMost(260f / sizeDp.coerceAtLeast(1))

    /**
     * Theme-aware power button:
     * - Sand (4): sculpted raised collar, recessed groove, glowing dual arcs, raised cap.
     * - Atlas (3): sleek glass-rimmed disc, solid accent fill when ON.
     * - Studio (2): architectural crisp outlined dial + accent arc.
     * - Mosaic (1): bold solid bento accent disc when ON, tinted disc when OFF.
     * - Classic (0): technical precision ring button.
     */
    fun drawPowerRing(
        sizeDp: Int,
        spec: WidgetSpec,
        active: Boolean,
        pausedHome: Boolean,
        connecting: Boolean = false,
    ): Bitmap {
        val dark = spec.dark
        val accentColor = spec.accent
        val scale = scaleFor(sizeDp)
        val px = (sizeDp * scale).toInt().coerceAtLeast(72)
        val bmp = Bitmap.createBitmap(px, px, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bmp)
        val cx = px / 2f
        val cy = px / 2f
        val outerR = px * 0.472f
        val p = Paint(Paint.ANTI_ALIAS_FLAG)
        val lit = active || connecting
        val ringCol = if (pausedHome) AMBER else accentColor
        val onIconCol = if (pausedHome) 0xFF111111.toInt() else spec.onAccent

        if (spec.style == 4) {
            val grooveR = px * 0.410f
            val capR = px * 0.305f

            // 1. Soft drop shadow beneath outer collar
            p.style = Paint.Style.FILL
            p.color = spec.shadow
            canvas.drawCircle(cx, cy + px * 0.025f, outerR + px * 0.02f, p)

            // 2. Outer Sand bezel
            p.shader = LinearGradient(
                cx, cy - outerR, cx, cy + outerR,
                intArrayOf(spec.slabTop, spec.slab, spec.slabBottom),
                null,
                Shader.TileMode.CLAMP,
            )
            canvas.drawCircle(cx, cy, outerR, p)
            p.shader = null

            // Outer specular rim
            p.style = Paint.Style.STROKE
            p.strokeWidth = px * 0.012f
            p.color = spec.rim
            canvas.drawCircle(cx, cy, outerR - p.strokeWidth * 0.5f, p)

            // 3. Recessed circular groove (well)
            p.style = Paint.Style.FILL
            p.color = spec.well
            canvas.drawCircle(cx, cy, grooveR, p)

            // Subtle inner groove top shadow
            p.style = Paint.Style.STROKE
            p.strokeWidth = px * 0.025f
            p.color = if (dark) withAlpha(Color.BLACK, 120) else withAlpha(DAY_SHADOW, 90)
            canvas.drawArc(
                RectF(cx - grooveR + p.strokeWidth * 0.4f, cy - grooveR + p.strokeWidth * 0.4f,
                    cx + grooveR - p.strokeWidth * 0.4f, cy + grooveR - p.strokeWidth * 0.4f),
                195f, 150f, false, p,
            )

            // 4. Dual accent ring arcs inside the groove
            val arcR = (grooveR + capR) * 0.5f
            val arcRect = RectF(cx - arcR, cy - arcR, cx + arcR, cy + arcR)
            val arcStroke = (grooveR - capR) * 0.56f
            if (active || pausedHome || connecting) {
                if (connecting && !active) {
                    p.style = Paint.Style.STROKE
                    p.strokeCap = Paint.Cap.ROUND
                    p.strokeWidth = arcStroke * 1.6f
                    p.color = withAlpha(ringCol, 48)
                    canvas.drawArc(arcRect, -90f, 160f, false, p)

                    p.strokeWidth = arcStroke * 0.95f
                    p.color = withAlpha(ringCol, 215)
                    canvas.drawArc(arcRect, -90f, 160f, false, p)
                } else {
                    p.style = Paint.Style.STROKE
                    p.strokeCap = Paint.Cap.ROUND
                    p.strokeWidth = arcStroke * 1.9f
                    p.color = withAlpha(ringCol, if (dark) 62 else 46)
                    canvas.drawArc(arcRect, -110f, 215f, false, p)

                    p.strokeWidth = arcStroke * 0.9f
                    p.color = withAlpha(ringCol, if (dark) 115 else 95)
                    canvas.drawArc(arcRect, 128f, 92f, false, p)

                    p.strokeWidth = arcStroke
                    p.color = ringCol
                    canvas.drawArc(arcRect, -110f, 215f, false, p)
                }
            } else {
                p.style = Paint.Style.STROKE
                p.strokeCap = Paint.Cap.ROUND
                p.strokeWidth = arcStroke * 0.7f
                p.color = if (dark) withAlpha(NIGHT_MUTED, 52) else withAlpha(DAY_SHADOW, 60)
                canvas.drawArc(arcRect, -90f, 360f, false, p)
            }

            // 5. Center cap shadow
            p.style = Paint.Style.FILL
            p.color = if (dark) withAlpha(Color.BLACK, 165) else withAlpha(DAY_SHADOW, 92)
            canvas.drawCircle(cx, cy + px * 0.022f, capR + px * 0.012f, p)

            // 6. Raised Sand center cap
            p.shader = LinearGradient(
                cx, cy - capR, cx, cy + capR,
                intArrayOf(
                    if (dark) 0xFF302E2C.toInt() else 0xFFF5F3EF.toInt(),
                    spec.slab,
                    if (dark) 0xFF1E1D1C.toInt() else 0xFFE2DFDA.toInt(),
                ),
                null,
                Shader.TileMode.CLAMP,
            )
            canvas.drawCircle(cx, cy, capR, p)
            p.shader = null

            p.style = Paint.Style.STROKE
            p.strokeWidth = px * 0.012f
            p.color = if (dark) withAlpha(0xFFF5F2EC.toInt(), 36) else withAlpha(Color.WHITE, 225)
            canvas.drawCircle(cx, cy, capR - p.strokeWidth * 0.5f, p)

            drawPowerGlyph(canvas, cx, cy, capR * 0.45f, px * 0.048f, when {
                pausedHome -> AMBER
                lit -> accentColor
                else -> spec.ink
            })
            return bmp
        }

        // Non-Sand themes (Atlas 3, Studio 2, Mosaic 1, Classic 0)
        val discR = px * 0.415f
        when (spec.style) {
            3 -> {
                // Atlas: glass-rimmed disc, solid accent when active
                if (lit || pausedHome) {
                    p.style = Paint.Style.FILL
                    p.color = withAlpha(ringCol, if (dark) 58 else 42)
                    canvas.drawCircle(cx, cy, outerR, p)

                    p.shader = LinearGradient(
                        cx, cy - discR, cx, cy + discR,
                        intArrayOf(blend(ringCol, Color.WHITE, 0.14f), ringCol),
                        null,
                        Shader.TileMode.CLAMP,
                    )
                    canvas.drawCircle(cx, cy, discR, p)
                    p.shader = null

                    p.style = Paint.Style.STROKE
                    p.strokeWidth = px * 0.018f
                    p.color = withAlpha(Color.WHITE, if (dark) 88 else 120)
                    canvas.drawCircle(cx, cy, discR - p.strokeWidth * 0.5f, p)

                    drawPowerGlyph(canvas, cx, cy, discR * 0.42f, px * 0.056f, onIconCol)
                } else {
                    p.style = Paint.Style.FILL
                    p.color = spec.well
                    canvas.drawCircle(cx, cy, outerR * 0.94f, p)
                    p.style = Paint.Style.STROKE
                    p.strokeWidth = px * 0.024f
                    p.color = withAlpha(spec.ink, if (dark) 62 else 48)
                    canvas.drawCircle(cx, cy, outerR * 0.90f, p)
                    drawPowerGlyph(canvas, cx, cy, discR * 0.42f, px * 0.054f, spec.ink)
                }
            }
            1 -> {
                // Mosaic: bold solid Bento disc
                p.style = Paint.Style.FILL
                p.color = if (lit || pausedHome) ringCol else spec.well
                canvas.drawCircle(cx, cy, outerR * 0.92f, p)
                if (!(lit || pausedHome)) {
                    p.style = Paint.Style.STROKE
                    p.strokeWidth = px * 0.02f
                    p.color = withAlpha(spec.ink, 30)
                    canvas.drawCircle(cx, cy, outerR * 0.90f, p)
                }
                drawPowerGlyph(
                    canvas, cx, cy, outerR * 0.38f, px * 0.058f,
                    if (lit || pausedHome) onIconCol else spec.ink,
                )
            }
            2 -> {
                // Studio: architectural crisp outlined dial + accent arc
                p.style = Paint.Style.FILL
                p.color = if (lit || pausedHome) withAlpha(ringCol, if (dark) 28 else 20) else spec.well
                canvas.drawCircle(cx, cy, outerR * 0.92f, p)

                p.style = Paint.Style.STROKE
                p.strokeWidth = px * 0.022f
                p.color = withAlpha(spec.ink, if (dark) 48 else 42)
                canvas.drawCircle(cx, cy, outerR * 0.90f, p)

                if (lit || pausedHome) {
                    val arcR = outerR * 0.90f
                    p.strokeWidth = px * 0.038f
                    p.strokeCap = Paint.Cap.ROUND
                    p.color = ringCol
                    canvas.drawArc(
                        RectF(cx - arcR, cy - arcR, cx + arcR, cy + arcR),
                        -90f, if (connecting && !active) 140f else 225f, false, p,
                    )
                }
                drawPowerGlyph(
                    canvas, cx, cy, outerR * 0.36f, px * 0.052f,
                    if (lit || pausedHome) ringCol else spec.ink,
                )
            }
            else -> {
                // Classic: crisp technical ring button
                p.style = Paint.Style.FILL
                p.color = if (lit || pausedHome) withAlpha(ringCol, if (dark) 36 else 24) else spec.well
                canvas.drawCircle(cx, cy, outerR * 0.92f, p)

                p.style = Paint.Style.STROKE
                p.strokeWidth = px * 0.026f
                p.color = if (lit || pausedHome) ringCol else withAlpha(spec.ink, 72)
                canvas.drawCircle(cx, cy, outerR * 0.89f, p)

                if (connecting && !active) {
                    val arcR = outerR * 0.72f
                    p.strokeWidth = px * 0.028f
                    p.strokeCap = Paint.Cap.ROUND
                    p.color = withAlpha(ringCol, 180)
                    canvas.drawArc(
                        RectF(cx - arcR, cy - arcR, cx + arcR, cy + arcR),
                        -90f, 150f, false, p,
                    )
                }
                drawPowerGlyph(
                    canvas, cx, cy, outerR * 0.36f, px * 0.052f,
                    if (lit || pausedHome) ringCol else spec.ink,
                )
            }
        }
        return bmp
    }

    private fun drawPowerGlyph(
        canvas: Canvas,
        cx: Float,
        cy: Float,
        iconR: Float,
        strokeWidth: Float,
        color: Int,
    ) {
        val p = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.STROKE
            strokeCap = Paint.Cap.ROUND
            this.strokeWidth = strokeWidth
            this.color = color
        }
        canvas.drawArc(
            RectF(cx - iconR, cy - iconR + strokeWidth * 0.25f, cx + iconR, cy + iconR + strokeWidth * 0.25f),
            -55f, 290f, false, p,
        )
        canvas.drawLine(cx, cy - iconR * 1.18f + strokeWidth * 0.2f, cx, cy - iconR * 0.1f + strokeWidth * 0.2f, p)
    }

    /** Theme-aware circular lightning bolt button (next server). */
    fun drawBoltButton(
        sizeDp: Int,
        spec: WidgetSpec,
        active: Boolean,
    ): Bitmap {
        val dark = spec.dark
        val accentColor = spec.accent
        val scale = scaleFor(sizeDp)
        val px = (sizeDp * scale).toInt().coerceAtLeast(64)
        val bmp = Bitmap.createBitmap(px, px, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bmp)
        val cx = px / 2f
        val cy = px / 2f
        val outerR = px * 0.472f
        val innerR = px * 0.365f
        val p = Paint(Paint.ANTI_ALIAS_FLAG)

        if (spec.style == 4) {
            p.style = Paint.Style.FILL
            p.color = spec.shadow
            canvas.drawCircle(cx, cy + px * 0.025f, outerR + px * 0.018f, p)

            p.shader = LinearGradient(
                cx, cy - outerR, cx, cy + outerR,
                intArrayOf(spec.slabTop, spec.slabBottom),
                null,
                Shader.TileMode.CLAMP,
            )
            canvas.drawCircle(cx, cy, outerR, p)
            p.shader = null

            p.style = Paint.Style.STROKE
            p.strokeWidth = px * 0.014f
            p.color = spec.rim
            canvas.drawCircle(cx, cy, outerR - p.strokeWidth * 0.5f, p)

            p.style = Paint.Style.FILL
            p.color = spec.well
            canvas.drawCircle(cx, cy, innerR, p)

            p.style = Paint.Style.STROKE
            p.strokeWidth = px * 0.022f
            p.color = if (dark) withAlpha(Color.BLACK, 115) else withAlpha(DAY_SHADOW, 82)
            canvas.drawArc(
                RectF(cx - innerR, cy - innerR, cx + innerR, cy + innerR),
                200f, 140f, false, p,
            )
        } else {
            val r = outerR * 0.90f
            p.style = Paint.Style.FILL
            p.color = spec.well
            canvas.drawCircle(cx, cy, r, p)

            p.style = Paint.Style.STROKE
            p.strokeWidth = px * (if (spec.style == 0 || spec.style == 2) 0.026f else 0.020f)
            p.color = spec.border
            canvas.drawCircle(cx, cy, r, p)
        }

        val s = innerR * 1.24f
        val bolt = Path().apply {
            moveTo(cx + s * 0.08f, cy - s * 0.54f)
            lineTo(cx - s * 0.42f, cy + s * 0.08f)
            lineTo(cx - s * 0.02f, cy + s * 0.08f)
            lineTo(cx - s * 0.14f, cy + s * 0.54f)
            lineTo(cx + s * 0.42f, cy - s * 0.08f)
            lineTo(cx + s * 0.02f, cy - s * 0.08f)
            close()
        }
        p.style = Paint.Style.FILL
        p.color = if (active) accentColor else withAlpha(spec.muted, 150)
        canvas.drawPath(bolt, p)
        return bmp
    }

    /** Recessed/framed circular badge with clipped flat vector flag (or theme emblem when OFF/unknown). */
    fun drawFlagBadge(
        sizeDp: Int,
        spec: WidgetSpec,
        flagEmojiOrCode: String,
        active: Boolean,
        pausedHome: Boolean,
    ): Bitmap {
        val dark = spec.dark
        val accentColor = spec.accent
        val scale = scaleFor(sizeDp)
        val px = (sizeDp * scale).toInt().coerceAtLeast(64)
        val bmp = Bitmap.createBitmap(px, px, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bmp)
        val cx = px / 2f
        val cy = px / 2f
        val outerR = px * 0.475f
        val innerR = px * 0.395f

        val p = Paint(Paint.ANTI_ALIAS_FLAG)

        p.style = Paint.Style.FILL
        p.color = spec.well
        canvas.drawCircle(cx, cy, outerR, p)

        p.style = Paint.Style.STROKE
        p.strokeWidth = px * 0.018f
        p.color = if (spec.style == 4) spec.rim else spec.border
        canvas.drawCircle(cx, cy, outerR - p.strokeWidth * 0.5f, p)

        val iso = toIsoCode(flagEmojiOrCode)
        val clip = Path().apply { addCircle(cx, cy, innerR, Path.Direction.CW) }
        canvas.save()
        canvas.clipPath(clip)

        val bounds = RectF(cx - innerR, cy - innerR, cx + innerR, cy + innerR)
        val drewFlag = if (iso.isNotEmpty()) drawFlatFlag(canvas, bounds, iso) else false

        if (!drewFlag) {
            if (flagEmojiOrCode.isNotEmpty() && active) {
                p.style = Paint.Style.FILL
                p.color = spec.slab
                canvas.drawRect(bounds, p)
                p.textSize = innerR * 1.15f
                p.textAlign = Paint.Align.CENTER
                val fm = p.fontMetrics
                canvas.drawText(flagEmojiOrCode, cx, cy - (fm.ascent + fm.descent) / 2f, p)
            } else {
                p.style = Paint.Style.FILL
                p.color = spec.slab
                canvas.drawRect(bounds, p)

                val dotCol = when {
                    pausedHome -> AMBER
                    active -> accentColor
                    else -> spec.muted
                }
                p.style = Paint.Style.STROKE
                p.strokeWidth = innerR * 0.14f
                p.color = withAlpha(dotCol, if (active || pausedHome) 115 else 90)
                canvas.drawCircle(cx, cy, innerR * 0.54f, p)

                p.style = Paint.Style.FILL
                p.color = dotCol
                canvas.drawCircle(cx, cy, innerR * 0.24f, p)
            }
        }
        canvas.restore()

        p.style = Paint.Style.STROKE
        p.strokeWidth = px * 0.02f
        p.color = if (dark) withAlpha(Color.BLACK, 110) else withAlpha(DAY_SHADOW, 64)
        canvas.drawCircle(cx, cy, innerR, p)

        if (pausedHome) {
            val dr = px * 0.12f
            val dx = cx + outerR * 0.65f
            val dy = cy + outerR * 0.65f
            p.style = Paint.Style.FILL
            p.color = spec.slab
            canvas.drawCircle(dx, dy, dr * 1.25f, p)
            p.color = AMBER
            canvas.drawCircle(dx, dy, dr * 0.85f, p)
        }

        return bmp
    }

    private fun toIsoCode(raw: String): String {
        val s = raw.trim()
        if (s.length == 2 && s[0].isLetter() && s[1].isLetter()) return s.uppercase()
        val codes = ArrayList<Int>(2)
        var i = 0
        while (i < s.length) {
            val cp = s.codePointAt(i)
            i += Character.charCount(cp)
            if (cp in 0x1F1E6..0x1F1FF) {
                codes.add(cp)
                if (codes.size == 2) {
                    return String(
                        charArrayOf(
                            ('A'.code + codes[0] - 0x1F1E6).toChar(),
                            ('A'.code + codes[1] - 0x1F1E6).toChar(),
                        ),
                    )
                }
            } else {
                codes.clear()
            }
        }
        return ""
    }

    private fun hStripes(c: Canvas, r: RectF, vararg colors: Int) {
        val p = Paint(Paint.ANTI_ALIAS_FLAG)
        val h = r.height() / colors.size
        colors.forEachIndexed { idx, col ->
            p.color = col
            c.drawRect(r.left, r.top + idx * h, r.right, r.top + (idx + 1) * h + 0.5f, p)
        }
    }

    private fun vStripes(c: Canvas, r: RectF, vararg colors: Int) {
        val p = Paint(Paint.ANTI_ALIAS_FLAG)
        val w = r.width() / colors.size
        colors.forEachIndexed { idx, col ->
            p.color = col
            c.drawRect(r.left + idx * w, r.top, r.left + (idx + 1) * w + 0.5f, r.bottom, p)
        }
    }

    private fun nordicCross(c: Canvas, r: RectF, bg: Int, cross: Int, border: Int? = null) {
        val p = Paint(Paint.ANTI_ALIAS_FLAG)
        p.color = bg
        c.drawRect(r, p)
        val cx = r.left + r.width() * 0.42f
        val cy = r.centerY()
        if (border != null) {
            p.color = border
            val bw = r.width() * 0.21f
            c.drawRect(cx - bw / 2f, r.top, cx + bw / 2f, r.bottom, p)
            c.drawRect(r.left, cy - bw / 2f, r.right, cy + bw / 2f, p)
        }
        p.color = cross
        val cw = r.width() * (if (border != null) 0.12f else 0.18f)
        c.drawRect(cx - cw / 2f, r.top, cx + cw / 2f, r.bottom, p)
        c.drawRect(r.left, cy - cw / 2f, r.right, cy + cw / 2f, p)
    }

    private fun drawFlatFlag(c: Canvas, r: RectF, iso: String): Boolean {
        val p = Paint(Paint.ANTI_ALIAS_FLAG)
        when (iso) {
            "DE" -> hStripes(c, r, 0xFF181818.toInt(), 0xFFD62828.toInt(), 0xFFF7C948.toInt())
            "NL" -> hStripes(c, r, 0xFFAE1C28.toInt(), 0xFFF7F7F7.toInt(), 0xFF21468B.toInt())
            "RU" -> hStripes(c, r, 0xFFF7F7F7.toInt(), 0xFF0052B4.toInt(), 0xFFD80027.toInt())
            "AT" -> hStripes(c, r, 0xFFD80027.toInt(), 0xFFF7F7F7.toInt(), 0xFFD80027.toInt())
            "ES" -> hStripes(c, r, 0xFFAA151B.toInt(), 0xFFF1BF00.toInt(), 0xFFF1BF00.toInt(), 0xFFAA151B.toInt())
            "EE" -> hStripes(c, r, 0xFF0072CE.toInt(), 0xFF181818.toInt(), 0xFFF7F7F7.toInt())
            "LV" -> hStripes(c, r, 0xFF9E3039.toInt(), 0xFF9E3039.toInt(), 0xFFF7F7F7.toInt(), 0xFF9E3039.toInt(), 0xFF9E3039.toInt())
            "LT" -> hStripes(c, r, 0xFFFDB913.toInt(), 0xFF006A44.toInt(), 0xFFC1272D.toInt())
            "UA" -> hStripes(c, r, 0xFF0057B7.toInt(), 0xFFFFD700.toInt())
            "PL" -> hStripes(c, r, 0xFFF7F7F7.toInt(), 0xFFDC143C.toInt())
            "BG" -> hStripes(c, r, 0xFFF7F7F7.toInt(), 0xFF00966E.toInt(), 0xFFD62612.toInt())
            "HU" -> hStripes(c, r, 0xFFCD2A3E.toInt(), 0xFFF7F7F7.toInt(), 0xFF436F4D.toInt())
            "FR" -> vStripes(c, r, 0xFF0055A4.toInt(), 0xFFF7F7F7.toInt(), 0xFFEF4135.toInt())
            "IT" -> vStripes(c, r, 0xFF009246.toInt(), 0xFFF7F7F7.toInt(), 0xFFCE2B37.toInt())
            "IE" -> vStripes(c, r, 0xFF169B62.toInt(), 0xFFF7F7F7.toInt(), 0xFFFF883E.toInt())
            "BE" -> vStripes(c, r, 0xFF181818.toInt(), 0xFFFDDA24.toInt(), 0xFFEF3340.toInt())
            "RO" -> vStripes(c, r, 0xFF002B7F.toInt(), 0xFFFCD116.toInt(), 0xFFCE1126.toInt())
            "MD" -> vStripes(c, r, 0xFF0046AE.toInt(), 0xFFFFD200.toInt(), 0xFFCC092F.toInt())
            "AM" -> hStripes(c, r, 0xFFD90012.toInt(), 0xFF0033A0.toInt(), 0xFFF2A800.toInt())
            "FI" -> nordicCross(c, r, 0xFFF7F7F7.toInt(), 0xFF003580.toInt())
            "SE" -> nordicCross(c, r, 0xFF006AA7.toInt(), 0xFFFECC00.toInt())
            "DK" -> nordicCross(c, r, 0xFFC60C30.toInt(), 0xFFF7F7F7.toInt())
            "NO" -> nordicCross(c, r, 0xFFBA0C2F.toInt(), 0xFF00205B.toInt(), 0xFFF7F7F7.toInt())
            "CH" -> {
                p.color = 0xFFD52B1E.toInt()
                c.drawRect(r, p)
                p.color = Color.WHITE
                val t = r.width() * 0.17f
                val len = r.width() * 0.54f
                c.drawRect(r.centerX() - len / 2f, r.centerY() - t / 2f, r.centerX() + len / 2f, r.centerY() + t / 2f, p)
                c.drawRect(r.centerX() - t / 2f, r.centerY() - len / 2f, r.centerX() + t / 2f, r.centerY() + len / 2f, p)
            }
            "CZ" -> {
                hStripes(c, r, 0xFFF7F7F7.toInt(), 0xFFD7141A.toInt())
                p.color = 0xFF11457E.toInt()
                val path = Path().apply {
                    moveTo(r.left, r.top)
                    lineTo(r.left + r.width() * 0.52f, r.centerY())
                    lineTo(r.left, r.bottom)
                    close()
                }
                c.drawPath(path, p)
            }
            "JP" -> {
                p.color = 0xFFF7F7F7.toInt()
                c.drawRect(r, p)
                p.color = 0xFFBC002D.toInt()
                c.drawCircle(r.centerX(), r.centerY(), r.width() * 0.27f, p)
            }
            "SG" -> {
                hStripes(c, r, 0xFFEF3340.toInt(), 0xFFF7F7F7.toInt())
                p.color = Color.WHITE
                c.drawCircle(r.left + r.width() * 0.34f, r.top + r.height() * 0.32f, r.width() * 0.14f, p)
                p.color = 0xFFEF3340.toInt()
                c.drawCircle(r.left + r.width() * 0.39f, r.top + r.height() * 0.32f, r.width() * 0.12f, p)
            }
            "TR" -> {
                p.color = 0xFFE30A17.toInt()
                c.drawRect(r, p)
                p.color = Color.WHITE
                c.drawCircle(r.centerX() - r.width() * 0.08f, r.centerY(), r.width() * 0.22f, p)
                p.color = 0xFFE30A17.toInt()
                c.drawCircle(r.centerX() - r.width() * 0.01f, r.centerY(), r.width() * 0.17f, p)
                p.color = Color.WHITE
                c.drawCircle(r.centerX() + r.width() * 0.21f, r.centerY(), r.width() * 0.065f, p)
            }
            "US" -> {
                val stripes = 7
                val sh = r.height() / stripes
                for (i in 0 until stripes) {
                    p.color = if (i % 2 == 0) 0xFFB22234.toInt() else 0xFFF7F7F7.toInt()
                    c.drawRect(r.left, r.top + i * sh, r.right, r.top + (i + 1) * sh + 0.5f, p)
                }
                p.color = 0xFF3C3B6E.toInt()
                c.drawRect(r.left, r.top, r.left + r.width() * 0.5f, r.top + r.height() * 0.56f, p)
            }
            "GB" -> {
                p.color = 0xFF012169.toInt()
                c.drawRect(r, p)
                p.color = Color.WHITE
                p.strokeWidth = r.width() * 0.18f
                c.drawLine(r.left, r.top, r.right, r.bottom, p)
                c.drawLine(r.right, r.top, r.left, r.bottom, p)
                p.color = 0xFFC8102E.toInt()
                p.strokeWidth = r.width() * 0.09f
                c.drawLine(r.left, r.top, r.right, r.bottom, p)
                c.drawLine(r.right, r.top, r.left, r.bottom, p)
                p.color = Color.WHITE
                p.strokeWidth = r.width() * 0.26f
                c.drawLine(r.centerX(), r.top, r.centerX(), r.bottom, p)
                c.drawLine(r.left, r.centerY(), r.right, r.centerY(), p)
                p.color = 0xFFC8102E.toInt()
                p.strokeWidth = r.width() * 0.15f
                c.drawLine(r.centerX(), r.top, r.centerX(), r.bottom, p)
                c.drawLine(r.left, r.centerY(), r.right, r.centerY(), p)
            }
            "CA" -> {
                vStripes(c, r, 0xFFD80621.toInt(), 0xFFF7F7F7.toInt(), 0xFFF7F7F7.toInt(), 0xFFD80621.toInt())
                p.color = 0xFFD80621.toInt()
                c.drawCircle(r.centerX(), r.centerY(), r.width() * 0.13f, p)
            }
            "KZ" -> {
                p.color = 0xFF00AFCA.toInt()
                c.drawRect(r, p)
                p.color = 0xFFFEC50C.toInt()
                c.drawCircle(r.centerX(), r.centerY(), r.width() * 0.20f, p)
            }
            "HK" -> {
                p.color = 0xFFDE2910.toInt()
                c.drawRect(r, p)
                p.color = Color.WHITE
                for (k in 0 until 5) {
                    val ang = Math.toRadians(k * 72.0 - 90.0)
                    c.drawCircle(
                        r.centerX() + (cos(ang) * r.width() * 0.16f).toFloat(),
                        r.centerY() + (sin(ang) * r.width() * 0.16f).toFloat(),
                        r.width() * 0.065f,
                        p,
                    )
                }
            }
            "KR" -> {
                p.color = 0xFFF7F7F7.toInt()
                c.drawRect(r, p)
                p.color = 0xFFCD2E3A.toInt()
                val cr = r.width() * 0.24f
                c.drawArc(RectF(r.centerX() - cr, r.centerY() - cr, r.centerX() + cr, r.centerY() + cr), 180f, 180f, true, p)
                p.color = 0xFF0047A0.toInt()
                c.drawArc(RectF(r.centerX() - cr, r.centerY() - cr, r.centerX() + cr, r.centerY() + cr), 0f, 180f, true, p)
            }
            "AE" -> {
                hStripes(c, r, 0xFF00732F.toInt(), 0xFFF7F7F7.toInt(), 0xFF181818.toInt())
                p.color = 0xFFFF0000.toInt()
                c.drawRect(r.left, r.top, r.left + r.width() * 0.30f, r.bottom, p)
            }
            "GE" -> {
                p.color = 0xFFF7F7F7.toInt()
                c.drawRect(r, p)
                p.color = 0xFFFF0000.toInt()
                val w = r.width() * 0.16f
                c.drawRect(r.centerX() - w / 2f, r.top, r.centerX() + w / 2f, r.bottom, p)
                c.drawRect(r.left, r.centerY() - w / 2f, r.right, r.centerY() + w / 2f, p)
            }
            "IL" -> {
                p.color = 0xFFF7F7F7.toInt()
                c.drawRect(r, p)
                p.color = 0xFF0038B8.toInt()
                val bh = r.height() * 0.14f
                c.drawRect(r.left, r.top + r.height() * 0.14f, r.right, r.top + r.height() * 0.14f + bh, p)
                c.drawRect(r.left, r.bottom - r.height() * 0.14f - bh, r.right, r.bottom - r.height() * 0.14f, p)
                c.drawCircle(r.centerX(), r.centerY(), r.width() * 0.14f, Paint(Paint.ANTI_ALIAS_FLAG).apply {
                    style = Paint.Style.STROKE
                    strokeWidth = r.width() * 0.045f
                    color = 0xFF0038B8.toInt()
                })
            }
            "SK" -> {
                hStripes(c, r, 0xFFF7F7F7.toInt(), 0xFF0B4EA2.toInt(), 0xFFEE1C25.toInt())
            }
            "AU" -> {
                p.color = 0xFF00008B.toInt()
                c.drawRect(r, p)
                p.color = Color.WHITE
                c.drawCircle(r.left + r.width() * 0.72f, r.top + r.height() * 0.34f, r.width() * 0.06f, p)
                c.drawCircle(r.left + r.width() * 0.65f, r.top + r.height() * 0.65f, r.width() * 0.06f, p)
                c.drawCircle(r.left + r.width() * 0.80f, r.top + r.height() * 0.56f, r.width() * 0.05f, p)
            }
            else -> return false
        }
        return true
    }

    /** Small crisp status dot bitmap colored dynamically with the user's accent or amber/muted. */
    fun drawStatusDot(color: Int, sizeDp: Int = 10): Bitmap {
        val px = (sizeDp * 2.5f).toInt().coerceAtLeast(16)
        val bmp = Bitmap.createBitmap(px, px, Bitmap.Config.ARGB_8888)
        val c = Canvas(bmp)
        val p = Paint(Paint.ANTI_ALIAS_FLAG)
        p.color = withAlpha(color, 64)
        c.drawCircle(px / 2f, px / 2f, px * 0.46f, p)
        p.color = color
        c.drawCircle(px / 2f, px / 2f, px * 0.28f, p)
        return bmp
    }

    /** Full-width theme-matched signal/loss meter (24 slots). */
    fun drawSignalBar(
        spec: WidgetSpec,
        active: Boolean,
        pausedHome: Boolean,
        pings: IntArray,
    ): Bitmap {
        val dark = spec.dark
        val accentColor = spec.accent
        val w = 480
        val h = 56
        val bmp = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
        val c = Canvas(bmp)
        val p = Paint(Paint.ANTI_ALIAS_FLAG)

        if (spec.style == 4) {
            val trough = RectF(1f, 1f, w - 1f, h - 1f)
            val path = squirclePath(trough, h * 0.45f)

            p.style = Paint.Style.FILL
            p.color = spec.well
            c.drawPath(path, p)

            p.style = Paint.Style.STROKE
            p.strokeWidth = 2f
            p.color = if (dark) withAlpha(Color.BLACK, 130) else withAlpha(DAY_SHADOW, 88)
            c.drawPath(squirclePath(RectF(2f, 2f, w - 2f, h - 2f), h * 0.43f), p)

            p.strokeWidth = 1.5f
            p.color = spec.rim
            c.drawLine(h * 0.46f, h - 2f, w - h * 0.46f, h - 2f, p)
        } else if (spec.style == 3 || spec.style == 1) {
            val path = squirclePath(RectF(1f, 1f, w - 1f, h - 1f), h * 0.36f)
            p.style = Paint.Style.FILL
            p.color = withAlpha(spec.well, if (dark) 220 else 200)
            c.drawPath(path, p)
        }

        val slots = 24
        val padX = if (spec.style == 2 || spec.style == 0) 6f else 18f
        val step = (w - padX * 2f) / slots
        val capW = when (spec.style) {
            2 -> 6f
            0 -> (step * 0.58f).coerceIn(8f, 11f)
            1 -> (step * 0.62f).coerceIn(9f, 13f)
            else -> (step * 0.56f).coerceIn(9f, 12f)
        }
        val capRad = if (spec.style == 0) 3f else capW / 2f
        val cy = h / 2f

        val samples = if (active) {
            if (pings.isNotEmpty()) pings else {
                val cur = AvetService.currentPing
                if (cur != null && cur > 0) intArrayOf(cur) else IntArray(0)
            }
        } else {
            IntArray(0)
        }
        val offset = (slots - samples.size).coerceAtLeast(0)

        p.style = Paint.Style.FILL
        for (i in 0 until slots) {
            val cx = padX + step * i + step / 2f
            val idx = i - offset
            val bottomAligned = spec.style == 2 || spec.style == 0
            if (!active || idx < 0) {
                val dotH = if (bottomAligned) 6f else 13f
                p.color = when {
                    pausedHome && i >= slots - 4 -> withAlpha(AMBER, if (dark) 130 else 145)
                    dark -> withAlpha(spec.muted, 95)
                    else -> withAlpha(spec.muted, 115)
                }
                val top = if (bottomAligned) h - 8f - dotH else cy - dotH / 2f
                c.drawRoundRect(
                    RectF(cx - capW / 2f, top, cx + capW / 2f, top + dotH),
                    capRad,
                    capRad,
                    p,
                )
            } else {
                val v = samples[idx]
                val isNewest = i == slots - 1
                val capH: Float
                val col: Int
                when {
                    v < 0 -> {
                        capH = if (bottomAligned) 36f else 12f
                        col = 0xFFE25B3C.toInt()
                    }
                    v >= 220 -> {
                        val norm = ((v - 220) / 300f).coerceIn(0f, 1f)
                        capH = if (bottomAligned) 28f + norm * 14f else 26f + norm * 6f
                        col = accentColor
                    }
                    else -> {
                        val norm = (1f - (v / 220f)).coerceIn(0f, 1f)
                        capH = if (bottomAligned) 16f + norm * 24f else 24f + norm * 10f
                        col = if (isNewest) {
                            accentColor
                        } else if (spec.style == 4) {
                            if (dark) 0xFF8A8782.toInt() else 0xFF6D6A65.toInt()
                        } else {
                            withAlpha(spec.ink, if (dark) 170 else 145)
                        }
                    }
                }
                p.color = col
                val top = if (bottomAligned) h - 8f - capH else cy - capH / 2f
                c.drawRoundRect(
                    RectF(cx - capW / 2f, top, cx + capW / 2f, top + capH),
                    capRad,
                    capRad,
                    p,
                )
            }
        }

        return bmp
    }
}
