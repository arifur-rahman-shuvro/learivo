package app.learivo

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.widget.RemoteViews
import java.util.Calendar

// The home-screen widget: today's due cards, streak and goal. It shows only numbers the app handed over,
// kept in a private file on this phone. It never reads the database or the network.
class LearivoWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        for (id in ids) manager.updateAppWidget(id, build(context))
    }

    companion object {
        private const val FILE = "learivo_widget"

        private fun today(): String {
            val c = Calendar.getInstance()
            return String.format("%04d-%02d-%02d", c.get(Calendar.YEAR), c.get(Calendar.MONTH) + 1, c.get(Calendar.DAY_OF_MONTH))
        }

        fun save(context: Context, data: Map<String, String>?) {
            val e = context.getSharedPreferences(FILE, Context.MODE_PRIVATE).edit().clear()
            data?.forEach { (k, v) -> e.putString(k, v) }
            e.apply()
            refresh(context)
        }

        fun refresh(context: Context) {
            val m = AppWidgetManager.getInstance(context)
            val ids = m.getAppWidgetIds(ComponentName(context, LearivoWidget::class.java))
            for (id in ids) m.updateAppWidget(id, build(context))
        }

        fun build(context: Context): RemoteViews {
            val p = context.getSharedPreferences(FILE, Context.MODE_PRIVATE)
            val views = RemoteViews(context.packageName, R.layout.learivo_widget)
            val day = p.getString("day", null)
            if (day == null) {
                views.setTextViewText(R.id.widget_line1, "Open Learivo")
                views.setTextViewText(R.id.widget_line2, "Sign in to see your day here.")
                views.setTextViewText(R.id.widget_line3, "")
            } else if (day != today()) {
                // New day: yesterday's counts would be wrong, so do not show them.
                views.setTextViewText(R.id.widget_line1, "Open Learivo to update")
                views.setTextViewText(R.id.widget_line2, p.getString("line2", "") ?: "")
                views.setTextViewText(R.id.widget_line3, "")
            } else {
                views.setTextViewText(R.id.widget_line1, p.getString("line1", "") ?: "")
                views.setTextViewText(R.id.widget_line2, p.getString("line2", "") ?: "")
                views.setTextViewText(R.id.widget_line3, p.getString("line3", "") ?: "")
            }
            val open = Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            val pending = PendingIntent.getActivity(context, 0, open, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
            views.setOnClickPendingIntent(R.id.widget_root, pending)
            return views
        }
    }
}
