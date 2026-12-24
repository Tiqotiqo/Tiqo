package app.inlitx.tiqo

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.content.res.Configuration
import android.graphics.BitmapFactory
import android.graphics.drawable.Icon
import android.net.Uri
import android.os.Build
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider
import java.io.File
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

abstract class TiqoWidget(private val kind: String, private val open: String, private val plus: String? = null) : HomeWidgetProvider() {
    override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray, widgetData: SharedPreferences) {
        val day = SimpleDateFormat("yyyyMMdd", Locale.US).format(Date())
        val fallback = widgetData.getString("w_${kind}_$day", null)
        for (id in appWidgetIds) {
            val views = RemoteViews(context.packageName, R.layout.tiqo_widget)
            val own = widgetData.getString("w_${id}_$day", null)?.let { File(it) }?.takeIf { it.exists() }
            val file = own ?: fallback?.let { File(it) }
            val bmp = file?.takeIf { it.exists() }?.let { BitmapFactory.decodeFile(it.absolutePath) }
            if (bmp != null) {
                val night = file.takeIf { it === own }?.let { widgetData.getString("w_${id}_${day}_n", null) }?.let { File(it) }?.takeIf { it.exists() }?.let { BitmapFactory.decodeFile(it.absolutePath) }
                if (night != null && Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                    views.setIcon(R.id.widget_image, "setImageIcon", Icon.createWithBitmap(bmp), Icon.createWithBitmap(night))
                } else {
                    val dark = context.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK == Configuration.UI_MODE_NIGHT_YES
                    views.setImageViewBitmap(R.id.widget_image, if (dark && night != null) night else bmp)
                }
                views.setViewVisibility(R.id.widget_empty, View.GONE)
                views.setViewVisibility(R.id.widget_image, View.VISIBLE)
            } else {
                views.setViewVisibility(R.id.widget_image, View.GONE)
                views.setViewVisibility(R.id.widget_empty, View.VISIBLE)
            }
            views.setOnClickPendingIntent(R.id.widget_root, HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java, Uri.parse("tiqo://$open")))
            if (plus != null) {
                views.setViewVisibility(R.id.widget_plus, View.VISIBLE)
                views.setOnClickPendingIntent(R.id.widget_plus, HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java, Uri.parse("tiqo://$plus")))
            } else {
                views.setViewVisibility(R.id.widget_plus, View.GONE)
            }
            appWidgetManager.updateAppWidget(id, views)
        }
    }
}

class TodayWidget : TiqoWidget("today", "today", "add")
class HabitsWidget : TiqoWidget("habits", "habits")
class WeekWidget : TiqoWidget("week", "calendar")
class FocusWidget : TiqoWidget("focus", "focus")
class CountdownWidget : TiqoWidget("countdown", "countdowns")
