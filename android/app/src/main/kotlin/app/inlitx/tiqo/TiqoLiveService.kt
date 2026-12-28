package app.inlitx.tiqo

import android.app.Notification
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager

/** Mientras corre el Focus, repinta su hora cada segundo. Con la pantalla apagada no hace nada. */
class TiqoLiveService : Service() {
    private val main = Handler(Looper.getMainLooper())
    private val beat = Runnable { tick() }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        on = this
        val note = TiqoLive.focusNote(this, true)
        val shown = runCatching { front(note ?: TiqoLive.blank(this)) }.isSuccess
        if (note == null || !shown) {
            leave(remove = note == null)
            return START_NOT_STICKY
        }
        next()
        return START_NOT_STICKY
    }

    private fun front(note: Notification) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            startForeground(TiqoLive.FOCUS_ID, note, ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE)
        } else {
            startForeground(TiqoLive.FOCUS_ID, note)
        }
    }

    private fun tick() {
        if (getSystemService(PowerManager::class.java).isInteractive) TiqoLive.beat(this)
        if (on === this) next()
    }

    private fun next() {
        main.removeCallbacks(beat)
        main.postDelayed(beat, TiqoLive.untilNext(this))
    }

    private fun leave(remove: Boolean) {
        main.removeCallbacks(beat)
        if (on === this) on = null
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            stopForeground(if (remove) STOP_FOREGROUND_REMOVE else STOP_FOREGROUND_DETACH)
        } else {
            @Suppress("DEPRECATION")
            stopForeground(remove)
        }
        stopSelf()
    }

    override fun onDestroy() {
        main.removeCallbacks(beat)
        if (on === this) on = null
        super.onDestroy()
    }

    companion object {
        private var on: TiqoLiveService? = null

        /** Falso si el sistema no deja: entonces la notificación lleva su cronómetro y se apaña sola. */
        fun start(c: Context): Boolean {
            if (on != null) return true
            val i = Intent(c, TiqoLiveService::class.java)
            return runCatching { if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) c.startForegroundService(i) else c.startService(i) }.isSuccess
        }

        fun stop(remove: Boolean) {
            on?.leave(remove)
        }
    }
}
