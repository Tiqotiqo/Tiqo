package app.inlitx.tiqo

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.graphics.drawable.Icon
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.text.format.DateFormat
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.Date
import org.json.JSONArray
import org.json.JSONObject

/**
 * El Focus y la clase que toca, como notificación en curso. El estado vive aquí, en las preferencias: los botones
 * y las alarmas siguen funcionando con la app cerrada, y Dart recoge después lo que haya pasado.
 */
class TiqoLive(private val context: Context, messenger: BinaryMessenger) : MethodChannel.MethodCallHandler {
    private val channel = MethodChannel(messenger, "tiqo/live")

    init {
        channel.setMethodCallHandler(this)
        current = this
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        val store = store(context)
        when (call.method) {
            "focus" -> {
                val json = call.arguments as? String
                read(context, FOCUS)?.let { if (ended(it)) finished(context, it) }
                if (inFront) notes(context).cancel(DONE_ID)
                store.edit().putString(FOCUS, json).remove(TOUCHED).apply()
                showFocus(context)
                result.success(null)
            }
            "classes" -> {
                store.edit().putString(CLASSES, call.arguments as? String).apply()
                showClasses(context)
                result.success(null)
            }
            "take" -> {
                val touched = store.getString(TOUCHED, null)
                store.edit().remove(TOUCHED).apply()
                result.success(touched)
            }
            else -> result.notImplemented()
        }
    }

    private fun tell(state: String) {
        channel.invokeMethod("touched", state, object : MethodChannel.Result {
            override fun success(value: Any?) {
                store(context).edit().remove(TOUCHED).apply()
            }

            override fun error(code: String, message: String?, details: Any?) {}
            override fun notImplemented() {}
        })
    }

    fun close() {
        channel.setMethodCallHandler(null)
        if (current === this) current = null
    }

    companion object {
        private const val FOCUS = "focus"
        private const val CLASSES = "classes"
        private const val TOUCHED = "touched"
        private const val FOCUS_ID = 7101
        private const val CLASS_ID = 7102
        private const val DONE_ID = 7103
        private const val LEAD = 20 * 60_000L

        const val PAUSE = "app.inlitx.tiqo.live.PAUSE"
        const val RESUME = "app.inlitx.tiqo.live.RESUME"
        const val FINISH = "app.inlitx.tiqo.live.FINISH"
        const val TICK = "app.inlitx.tiqo.live.TICK"
        const val DONE = "app.inlitx.tiqo.live.DONE"
        const val CLASS = "app.inlitx.tiqo.live.CLASS"

        private var current: TiqoLive? = null

        /** Con la app delante, el final del Focus ya se ve y se oye en ella. */
        var inFront = false

        private fun store(c: Context): SharedPreferences = c.getSharedPreferences("tiqo_live", Context.MODE_PRIVATE)
        private fun notes(c: Context) = c.getSystemService(NotificationManager::class.java)
        private fun alarms(c: Context) = c.getSystemService(AlarmManager::class.java)
        private fun read(c: Context, key: String) = store(c).getString(key, null)?.let { runCatching { JSONObject(it) }.getOrNull() }

        private fun call(c: Context, action: String): PendingIntent = PendingIntent.getBroadcast(
            c, action.hashCode(), Intent(c, TiqoLiveReceiver::class.java).setAction(action),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        private fun wake(c: Context, action: String, at: Long, exact: Boolean = false, quiet: Boolean = false) {
            val a = alarms(c)
            val what = call(c, action)
            when {
                quiet -> a.set(AlarmManager.RTC, at, what)
                exact && (Build.VERSION.SDK_INT < Build.VERSION_CODES.S || a.canScheduleExactAlarms()) -> a.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, what)
                else -> a.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, what)
            }
        }

        private fun builder(c: Context, id: String, name: String): Notification.Builder {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
                @Suppress("DEPRECATION")
                return Notification.Builder(c).setPriority(Notification.PRIORITY_LOW)
            }
            val channel = NotificationChannel(id, name, NotificationManager.IMPORTANCE_LOW)
            channel.setShowBadge(false)
            channel.lockscreenVisibility = Notification.VISIBILITY_PUBLIC
            notes(c).createNotificationChannel(channel)
            return Notification.Builder(c, id)
        }

        private fun action(c: Context, name: String, what: String) =
            Notification.Action.Builder(Icon.createWithResource(c, R.drawable.ic_stat_notify), name, call(c, what)).build()

        /** Android 16: arriba del todo, en la pantalla de bloqueo y como cápsula en la barra de estado. */
        private fun promote(b: Notification.Builder) {
            if (Build.VERSION.SDK_INT >= 36) b.addExtras(Bundle().apply { putBoolean("android.requestPromotedOngoing", true) })
        }

        private fun bar(b: Notification.Builder, done: Long, total: Long, color: Int) {
            if (total <= 0) return
            val v = (done * 1000 / total).toInt().coerceIn(0, 1000)
            if (Build.VERSION.SDK_INT >= 36) {
                b.setStyle(Notification.ProgressStyle()
                    .setStyledByProgress(true)
                    .setProgressSegments(listOf(Notification.ProgressStyle.Segment(1000).setColor(color)))
                    .setProgress(v))
            } else {
                b.setProgress(1000, v, false)
            }
        }

        private fun ended(s: JSONObject): Boolean {
            val total = s.optLong("total") * 1000
            return s.optBoolean("running") && total > 0 && s.optLong("elapsed") * 1000 + System.currentTimeMillis() - s.optLong("since") >= total - 1500
        }

        private fun hours(c: Context, at: Long): String = DateFormat.getTimeFormat(c).format(Date(at))

        fun showFocus(c: Context) {
            val s = read(c, FOCUS)
            alarms(c).cancel(call(c, TICK))
            alarms(c).cancel(call(c, DONE))
            if (s == null) {
                notes(c).cancel(FOCUS_ID)
                return
            }
            val now = System.currentTimeMillis()
            val running = s.optBoolean("running")
            val total = s.optLong("total") * 1000
            val since = s.optLong("since")
            val done = s.optLong("elapsed") * 1000 + if (running) now - since else 0
            val open = total <= 0
            val left = total - done
            if (!open && running && left <= 0) return finished(c, s)
            val b = builder(c, "tiqo_focus", "Focus")
                .setSmallIcon(R.drawable.ic_stat_notify)
                .setContentTitle(s.optString("title"))
                .setContentText(if (running) s.optString("sub") else s.optString("paused"))
                .setColor(s.optInt("color"))
                .setOngoing(true)
                .setOnlyAlertOnce(true)
                .setCategory(if (Build.VERSION.SDK_INT >= 31) Notification.CATEGORY_STOPWATCH else Notification.CATEGORY_PROGRESS)
                .setVisibility(Notification.VISIBILITY_PUBLIC)
                .setContentIntent(HomeWidgetLaunchIntent.getActivity(c, MainActivity::class.java, Uri.parse("tiqo://focus")))
            if (running) {
                b.setShowWhen(true).setUsesChronometer(true).setWhen(if (open) now - done else now + left)
                if (!open) b.setChronometerCountDown(true)
            } else {
                b.setShowWhen(false)
            }
            if (!open) bar(b, done, total, s.optInt("color"))
            if (running && !s.optBoolean("strict")) b.addAction(action(c, s.optString("pause"), PAUSE))
            if (!running) b.addAction(action(c, s.optString("resume"), RESUME))
            b.addAction(action(c, s.optString("finish"), FINISH))
            promote(b)
            notes(c).notify(FOCUS_ID, b.build())
            if (running && !open) {
                wake(c, DONE, now + left, exact = true)
                wake(c, TICK, now + (total / 20).coerceAtLeast(60_000), quiet = true)
            }
        }

        private fun finished(c: Context, s: JSONObject) {
            notes(c).cancel(FOCUS_ID)
            alarms(c).cancel(call(c, TICK))
            store(c).edit().remove(FOCUS).apply()
            if (inFront) return
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                notes(c).createNotificationChannel(NotificationChannel("tiqo_focus_done", s.optString("doneChannel"), NotificationManager.IMPORTANCE_HIGH))
            }
            @Suppress("DEPRECATION")
            val b = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) Notification.Builder(c, "tiqo_focus_done")
            else Notification.Builder(c).setPriority(Notification.PRIORITY_HIGH).setDefaults(Notification.DEFAULT_ALL)
            notes(c).notify(DONE_ID, b.setSmallIcon(R.drawable.ic_stat_notify)
                .setContentTitle(s.optString("doneTitle"))
                .setContentText(s.optString("doneText"))
                .setColor(s.optInt("color"))
                .setCategory(Notification.CATEGORY_ALARM)
                .setAutoCancel(true)
                .setContentIntent(HomeWidgetLaunchIntent.getActivity(c, MainActivity::class.java, Uri.parse("tiqo://focus")))
                .build())
        }

        fun done(c: Context) {
            val s = read(c, FOCUS) ?: return
            finished(c, s)
        }

        /** Un botón de la notificación: se aplica aquí mismo y se le cuenta a Dart, ahora o cuando vuelva. */
        fun touch(c: Context, action: String) {
            val s = read(c, FOCUS) ?: return notes(c).cancel(FOCUS_ID)
            val now = System.currentTimeMillis()
            if (s.optBoolean("running")) s.put("elapsed", s.optLong("elapsed") + (now - s.optLong("since")) / 1000)
            s.put("since", now)
            s.put("running", action == RESUME)
            val said = JSONObject()
                .put("running", action == RESUME)
                .put("elapsed", s.optLong("elapsed"))
                .put("since", now)
                .put("finish", action == FINISH)
                .toString()
            store(c).edit().putString(FOCUS, if (action == FINISH) null else s.toString()).putString(TOUCHED, said).apply()
            showFocus(c)
            current?.tell(said)
        }

        /** Enseña la clase que está en marcha o la que empieza en nada, y deja puesta la alarma del siguiente cambio. */
        fun showClasses(c: Context) {
            alarms(c).cancel(call(c, CLASS))
            val s = read(c, CLASSES)
            val list = s?.optJSONArray("items") ?: JSONArray()
            val now = System.currentTimeMillis()
            var on: JSONObject? = null
            var next = Long.MAX_VALUE
            for (i in 0 until list.length()) {
                val x = list.optJSONObject(i) ?: continue
                val start = x.optLong("start")
                val end = x.optLong("end")
                if (now >= start - LEAD && now < end && (on == null || start > on.optLong("start"))) on = x
                for (at in longArrayOf(start - LEAD, start, end)) if (at in (now + 1) until next) next = at
            }
            if (next != Long.MAX_VALUE) wake(c, CLASS, next)
            if (s == null || on == null) {
                notes(c).cancel(CLASS_ID)
                return
            }
            val start = on.optLong("start")
            val end = on.optLong("end")
            val inside = now >= start
            val room = on.optString("sub")
            val hour = if (inside) s.optString("until").replace("%s", hours(c, end)) else s.optString("from").replace("%s", hours(c, start))
            val b = builder(c, "tiqo_classes", s.optString("channel"))
                .setSmallIcon(R.drawable.ic_stat_notify)
                .setContentTitle(on.optString("title"))
                .setContentText(if (room.isEmpty()) hour else "$hour · $room")
                .setColor(on.optInt("color"))
                .setOngoing(true)
                .setOnlyAlertOnce(true)
                .setCategory(Notification.CATEGORY_EVENT)
                .setVisibility(Notification.VISIBILITY_PUBLIC)
                .setShowWhen(true)
                .setUsesChronometer(true)
                .setChronometerCountDown(true)
                .setWhen(if (inside) end else start)
                .setContentIntent(HomeWidgetLaunchIntent.getActivity(c, MainActivity::class.java, Uri.parse("tiqo://calendar")))
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) b.setTimeoutAfter(end - now)
            promote(b)
            notes(c).notify(CLASS_ID, b.build())
        }
    }
}

class TiqoLiveReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        when (intent.action) {
            TiqoLive.PAUSE, TiqoLive.RESUME, TiqoLive.FINISH -> TiqoLive.touch(context, intent.action!!)
            TiqoLive.TICK -> TiqoLive.showFocus(context)
            TiqoLive.DONE -> TiqoLive.done(context)
            TiqoLive.CLASS -> TiqoLive.showClasses(context)
            Intent.ACTION_BOOT_COMPLETED, Intent.ACTION_MY_PACKAGE_REPLACED, Intent.ACTION_TIME_CHANGED, Intent.ACTION_TIMEZONE_CHANGED -> {
                TiqoLive.showFocus(context)
                TiqoLive.showClasses(context)
            }
        }
    }
}
