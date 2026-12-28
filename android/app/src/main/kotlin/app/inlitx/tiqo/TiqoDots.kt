package app.inlitx.tiqo

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.drawable.Icon
import java.io.ByteArrayOutputStream

/** La hora del Focus con los mismos puntos que en la app. */
object TiqoDots {
    private const val TILE = 0xFF0B0C0E.toInt()
    private const val OFF = 0xFF26272B.toInt()
    private const val STILL = 0xFF9A9BA0.toInt()
    private const val LIT = 0xFFF7F7F5.toInt()

    private val glyphs = mapOf(
        '0' to "01110 10001 10011 10101 11001 10001 01110",
        '1' to "00100 01100 00100 00100 00100 00100 01110",
        '2' to "01110 10001 00001 00010 00100 01000 11111",
        '3' to "11111 00010 00100 00010 00001 10001 01110",
        '4' to "00010 00110 01010 10010 11111 00010 00010",
        '5' to "11111 10000 11110 00001 00001 10001 01110",
        '6' to "00110 01000 10000 11110 10001 10001 01110",
        '7' to "11111 00001 00010 00100 01000 01000 01000",
        '8' to "01110 10001 10001 01110 10001 10001 01110",
        '9' to "01110 10001 10001 01111 00001 00010 01100",
        ':' to "0 0 1 0 1 0 0",
    ).mapValues { it.value.split(' ') }

    private fun columns(text: String) = text.sumOf { (glyphs[it] ?: glyphs.getValue('0'))[0].length } + text.length - 1

    private fun write(canvas: Canvas, text: String, x: Float, y: Float, pitch: Float, lit: Int, off: Int?) {
        val p = Paint(Paint.ANTI_ALIAS_FLAG)
        var col = 0
        for (ch in text) {
            val g = glyphs[ch] ?: glyphs.getValue('0')
            for (r in 0 until 7) for (k in g[r].indices) {
                p.color = if (g[r][k] == '1') lit else off ?: continue
                canvas.drawCircle(x + (col + k + .5f) * pitch, y + (r + .5f) * pitch, pitch * if (off == null) .47f else .38f, p)
            }
            col += g[0].length + 1
        }
    }

    /** La fila de puntos de debajo: lo que llevas. */
    private fun row(canvas: Canvas, x: Float, y: Float, width: Float, n: Int, radius: Float, v: Float, lit: Int) {
        val p = Paint(Paint.ANTI_ALIAS_FLAG)
        val step = (width - radius * 2) / (n - 1)
        for (i in 0 until n) {
            p.color = if (i < v * n) lit else 0xFF33343A.toInt()
            canvas.drawCircle(x + radius + i * step, y, radius, p)
        }
    }

    private fun icon(bmp: Bitmap): Icon {
        val out = ByteArrayOutputStream()
        bmp.compress(Bitmap.CompressFormat.PNG, 100, out)
        bmp.recycle()
        return out.toByteArray().let { Icon.createWithData(it, 0, it.size) }
    }

    /** El Focus en pequeño, para la cápsula abierta: su pantalla negra y la hora. Lo apagado no se pinta: a ese tamaño estorba. */
    fun tile(time: String, running: Boolean): Icon {
        val w = 480
        val h = 270
        val bmp = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
        val c = Canvas(bmp)
        c.drawRoundRect(0f, 0f, w.toFloat(), h.toFloat(), 80f, 80f, Paint(Paint.ANTI_ALIAS_FLAG).apply { color = TILE })
        val pitch = (w - 56f) / columns(time)
        write(c, time, 28f, (h - pitch * 7) / 2, pitch, if (running) LIT else STILL, null)
        return icon(bmp)
    }

    /** La hora sola, para la tarjeta propia. */
    fun clock(time: String, running: Boolean): Icon {
        val pitch = 18f
        val bmp = Bitmap.createBitmap((columns(time) * pitch).toInt(), (pitch * 7).toInt(), Bitmap.Config.ARGB_8888)
        write(Canvas(bmp), time, 0f, 0f, pitch, if (running) LIT else STILL, OFF)
        return icon(bmp)
    }

    fun progress(v: Float, color: Int, running: Boolean): Icon {
        val bmp = Bitmap.createBitmap(946, 18, Bitmap.Config.ARGB_8888)
        row(Canvas(bmp), 0f, 9f, 946f, 30, 8f, v, if (running) color else STILL)
        return icon(bmp)
    }
}
