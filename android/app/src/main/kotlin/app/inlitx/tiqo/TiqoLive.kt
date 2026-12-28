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
import android.os.SystemClock
import android.text.format.DateFormat
import android.view.View
import android.widget.RemoteViews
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
        const val FOCUS_ID = 7101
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

        private fun action(c: Context, name: String, what: String, icon: Int) =
            Notification.Action.Builder(Icon.createWithResource(c, icon), name, call(c, what)).build()

        /** Android 16: arriba del todo, en la pantalla de bloqueo y como cápsula en la barra de estado. */
        private fun promote(b: Notification.Builder) {
            if (Build.VERSION.SDK_INT >= 36) b.addExtras(Bundle().apply { putBoolean("android.requestPromotedOngoing", true) })
        }

        /** Un tramo por cada cinco minutos, como los puntos del reloj, y Tiqo andando por encima. */
        private fun bar(c: Context, b: Notification.Builder, done: Long, total: Long, color: Int) {
            if (total <= 0) return
            val parts = (total / 300_000L).toInt().coerceIn(1, 12)
            val size = 1000 / parts
            val v = (done * size * parts / total).toInt().coerceIn(0, size * parts)
            if (Build.VERSION.SDK_INT >= 36) {
                b.setStyle(Notification.ProgressStyle()
                    .setStyledByProgress(true)
                    .setProgressSegments(List(parts) { Notification.ProgressStyle.Segment(size).setColor(color) })
                    .setProgressTrackerIcon(Icon.createWithResource(c, R.drawable.ic_stat_tiqo).setTint(color))
                    .setProgress(v))
            } else {
                b.setProgress(size * parts, v, false)
            }
        }

        /** Con la cápsula del sistema la tarjeta la pinta Android y no admite una propia. */
        private fun capsule(c: Context) = Build.VERSION.SDK_INT >= 36 && notes(c).canPostPromotedNotifications()

        private fun time(ms: Long): String {
            val t = ms.coerceAtLeast(0) / 1000
            return if (t >= 3600) "%d:%02d:%02d".format(t / 3600, t / 60 % 60, t % 60) else "%02d:%02d".format(t / 60, t % 60)
        }

        /** La tarjeta abierta: qué haces, la hora en grande, los puntos y dos botones redondos. */
        private fun card(c: Context, s: JSONObject, done: Long, total: Long, note: String, ticks: Boolean): RemoteViews {
            val open = total <= 0
            val running = s.optBoolean("running")
            val left = total - done
            val now = SystemClock.elapsedRealtime()
            return RemoteViews(c.packageName, R.layout.live_focus).apply {
                setTextViewText(R.id.live_title, s.optString("title"))
                setTextViewText(R.id.live_note, note)
                val alone = running && !ticks
                setViewVisibility(R.id.live_clock, if (alone) View.VISIBLE else View.GONE)
                setViewVisibility(R.id.live_still, if (alone) View.GONE else View.VISIBLE)
                if (alone) {
                    setChronometerCountDown(R.id.live_clock, !open)
                    setChronometer(R.id.live_clock, if (open) now - done else now + left, null, true)
                } else {
                    val t = time(if (open) done else left + 999)
                    setImageViewIcon(R.id.live_still, TiqoDots.clock(t, running))
                    setContentDescription(R.id.live_still, t)
                }
                if (running && s.optBoolean("strict")) {
                    setViewVisibility(R.id.live_main, View.GONE)
                } else {
                    setImageViewResource(R.id.live_main, if (running) R.drawable.ic_live_pause else R.drawable.ic_live_play)
                    setContentDescription(R.id.live_main, s.optString(if (running) "pause" else "resume"))
                    setOnClickPendingIntent(R.id.live_main, call(c, if (running) PAUSE else RESUME))
                }
                setContentDescription(R.id.live_finish, s.optString("finish"))
                setOnClickPendingIntent(R.id.live_finish, call(c, FINISH))
                if (open) setViewVisibility(R.id.live_dots, View.GONE)
                else setImageViewIcon(R.id.live_dots, TiqoDots.progress(done.toFloat() / total, s.optInt("color"), running))
            }
        }

        private fun ended(s: JSONObject): Boolean {
            val total = s.optLong("total") * 1000
            return s.optBoolean("running") && total > 0 && s.optLong("elapsed") * 1000 + System.currentTimeMillis() - s.optLong("since") >= total - 1500
        }

        private fun hours(c: Context, at: Long): String = DateFormat.getTimeFormat(c).format(Date(at))

        fun showFocus(c: Context) {
            alarms(c).cancel(call(c, TICK))
            alarms(c).cancel(call(c, DONE))
            val s = read(c, FOCUS)
            if (s == null) {
                TiqoLiveService.stop(remove = true)
                notes(c).cancel(FOCUS_ID)
                return
            }
            if (ended(s)) return finished(c, s)
            val running = s.optBoolean("running")
            val ticks = running && TiqoLiveService.start(c)
            if (!running) TiqoLiveService.stop(remove = false)
            notes(c).notify(FOCUS_ID, focusNote(c, ticks))
            val total = s.optLong("total") * 1000
            if (running && total > 0) {
                val now = System.currentTimeMillis()
                wake(c, DONE, now + total - done(s, now), exact = true)
                if (!ticks) wake(c, TICK, now + (total / 20).coerceAtLeast(60_000), quiet = true)
            }
        }

        private fun done(s: JSONObject, now: Long) = s.optLong("elapsed") * 1000 + if (s.optBoolean("running")) now - s.optLong("since") else 0

        /** Un segundo más. Si ya se acabó, lo cierra la alarma o quien llegue antes. */
        fun beat(c: Context) {
            val s = read(c, FOCUS) ?: return TiqoLiveService.stop(remove = true)
            val total = s.optLong("total") * 1000
            if (total > 0 && done(s, System.currentTimeMillis()) >= total) return finished(c, s)
            focusNote(c, true)?.let { notes(c).notify(FOCUS_ID, it) }
        }

        fun untilNext(c: Context): Long {
            val s = read(c, FOCUS) ?: return 1000
            val d = done(s, System.currentTimeMillis())
            return 1015 - d.mod(1000L)
        }

        fun blank(c: Context): Notification = builder(c, "tiqo_focus", "Focus").setSmallIcon(R.drawable.ic_stat_tiqo).build()

        /** La del Focus. Con [ticks] alguien la repinta cada segundo y la hora va en puntos; si no, la lleva el sistema. */
        fun focusNote(c: Context, ticks: Boolean): Notification? {
            val s = read(c, FOCUS) ?: return null
            val now = System.currentTimeMillis()
            val running = s.optBoolean("running")
            val total = s.optLong("total") * 1000
            val done = done(s, now)
            val open = total <= 0
            val left = total - done
            val until = if (!running) s.optString("paused") else if (open) s.optString("sub") else "${s.optString("sub")} · ${s.optString("until").replace("%s", hours(c, now + left))}"
            val own = !capsule(c)
            val b = builder(c, "tiqo_focus", "Focus")
                .setSmallIcon(R.drawable.ic_stat_tiqo)
                .setContentTitle(s.optString("title"))
                .setContentText(until)
                .setColor(s.optInt("color"))
                .setOngoing(true)
                .setOnlyAlertOnce(true)
                .setCategory(if (Build.VERSION.SDK_INT >= 31) Notification.CATEGORY_STOPWATCH else Notification.CATEGORY_PROGRESS)
                .setVisibility(Notification.VISIBILITY_PUBLIC)
                .setContentIntent(HomeWidgetLaunchIntent.getActivity(c, MainActivity::class.java, Uri.parse("tiqo://focus")))
            if (running) {
                b.setShowWhen(true).setUsesChronometer(true).setWhen(if (open) now - done else now + left + 999)
                if (!open) b.setChronometerCountDown(true)
            } else {
                b.setShowWhen(false)
            }
            if (own) {
                b.setStyle(Notification.DecoratedCustomViewStyle())
                    .setCustomBigContentView(card(c, s, done, total, if (running && !open) s.optString("until").replace("%s", hours(c, now + left)).replaceFirstChar { it.uppercase() } else if (running) s.optString("sub") else s.optString("still"), ticks))
            } else {
                if (ticks || !running) b.setLargeIcon(TiqoDots.tile(time(if (open) done else left + 999), running))
                if (!open) bar(c, b, done, total, if (running) s.optInt("color") else 0xFF9A9BA0.toInt())
                if (running && !s.optBoolean("strict")) b.addAction(action(c, s.optString("pause"), PAUSE, R.drawable.ic_live_pause))
                if (!running) b.addAction(action(c, s.optString("resume"), RESUME, R.drawable.ic_live_play))
                b.addAction(action(c, s.optString("finish"), FINISH, R.drawable.ic_live_check))
                promote(b)
            }
            return b.build()
        }

        private fun finished(c: Context, s: JSONObject) {
            TiqoLiveService.stop(remove = true)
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
            notes(c).notify(DONE_ID, b.setSmallIcon(R.drawable.ic_stat_tiqo)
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
                .setSmallIcon(R.drawable.ic_stat_tiqo)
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
