package com.jusuiman.app

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.widget.RemoteViews
import org.json.JSONArray
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Locale

/**
 * 桌面小组件「橘岁满 · 今日」：只读本机 FlutterSharedPreferences 里的同一份数据，
 * 显示今日待做 / 完成、接下来的两件事和本月支出。点一下打开 App。
 */
class TodayWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
    ) {
        for (id in appWidgetIds) updateWidget(context, appWidgetManager, id)
    }

    companion object {
        private const val PREFS = "FlutterSharedPreferences"
        private const val DB_KEY = "flutter.jusuiman.db.v3"

        fun updateAll(context: Context) {
            try {
                val manager = AppWidgetManager.getInstance(context) ?: return
                val ids = manager.getAppWidgetIds(
                    ComponentName(context, TodayWidgetProvider::class.java),
                )
                for (id in ids) updateWidget(context, manager, id)
            } catch (_: Throwable) {
                // 小组件刷新失败不影响 App 本体
            }
        }

        private fun updateWidget(
            context: Context,
            manager: AppWidgetManager,
            widgetId: Int,
        ) {
            val views = RemoteViews(context.packageName, R.layout.widget_today)
            val now = Calendar.getInstance()
            val today = SimpleDateFormat("yyyy-MM-dd", Locale.US).format(now.time)
            val month = today.substring(0, 7)
            val dateText = "${now.get(Calendar.MONTH) + 1}月${now.get(Calendar.DAY_OF_MONTH)}日 · 周${
                "日一二三四五六"[now.get(Calendar.DAY_OF_WEEK) - 1]
            }"

            var doneToday = 0
            var openToday = 0
            var totalOpen = 0
            var monthExpenseMinor = 0L
            var loaded = false
            val todayLines = ArrayList<String>()
            val otherLines = ArrayList<String>()
            val carriedLines = ArrayList<String>()

            try {
                val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
                val raw = prefs.getString(DB_KEY, null)
                if (!raw.isNullOrEmpty()) {
                    val root = JSONObject(raw)
                    loaded = true

                    val tasks = root.optJSONArray("tasks") ?: JSONArray()
                    for (i in 0 until tasks.length()) {
                        val t = tasks.optJSONObject(i) ?: continue
                        val repeat = t.optString("repeat", "none")
                        val seriesId = t.optString("seriesId", "")
                        if (repeat != "none" && seriesId.isEmpty()) continue
                        val status = t.optString("status", "todo")
                        if (status == "dropped") continue
                        val done = status == "done"
                        val date = t.optString("date", "")
                        val time = t.optString("time", "")
                        val title = t.optString("title", "").ifBlank { "未命名的事" }
                        if (date == today) {
                            if (done) doneToday++ else openToday++
                        }
                        if (done) continue
                        totalOpen++
                        val timePrefix = if (time.isEmpty()) "" else "$time "
                        when {
                            date == today -> todayLines.add("$timePrefix$title")
                            date.isNotEmpty() && date < today ->
                                carriedLines.add("顺延 · $timePrefix$title")
                            else -> {
                                val day = if (date.length >= 10) "${date.substring(5, 7)}-${date.substring(8, 10)} " else ""
                                otherLines.add("$day$timePrefix$title")
                            }
                        }
                    }

                    val ledger = root.optJSONObject("ledger")
                    val txs = ledger?.optJSONArray("txs") ?: JSONArray()
                    for (i in 0 until txs.length()) {
                        val tx = txs.optJSONObject(i) ?: continue
                        if (tx.optString("status", "active") != "active") continue
                        if (tx.optString("type", "") != "expense") continue
                        if (!tx.optString("date", "").startsWith(month)) continue
                        monthExpenseMinor += tx.optLong("amountMinor", 0L)
                    }
                }
            } catch (_: Throwable) {
                // 数据读不到时显示引导文案
            }

            val lines = (carriedLines + todayLines + otherLines).take(2)
            views.setTextViewText(R.id.widget_title, "一隅 · 今天")
            views.setTextViewText(R.id.widget_date, dateText)
            if (!loaded) {
                views.setTextViewText(R.id.widget_next, "打开一隅，记下今天的第一件事")
                views.setTextViewText(R.id.widget_next2, "")
                views.setTextViewText(R.id.widget_stats_left, "数据只在本机")
                views.setTextViewText(R.id.widget_stats_right, "")
            } else {
                if (lines.isEmpty()) {
                    views.setTextViewText(R.id.widget_next, "今天还没有待做，歇一会儿也行。")
                    views.setTextViewText(R.id.widget_next2, "")
                } else {
                    views.setTextViewText(R.id.widget_next, lines[0])
                    views.setTextViewText(
                        R.id.widget_next2,
                        if (lines.size > 1) lines[1] else "",
                    )
                }
                val status = if (openToday == 0 && doneToday == 0) {
                    "今天还没排事 · 共 $totalOpen 件待做"
                } else {
                    "今日已做 $doneToday · 还剩 $openToday · 共 $totalOpen 件待做"
                }
                views.setTextViewText(R.id.widget_stats_left, status)
                views.setTextViewText(
                    R.id.widget_stats_right,
                    "本月支出 ${formatMoney(monthExpenseMinor)}",
                )
            }

            val intent = Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
            }
            val pending = PendingIntent.getActivity(
                context,
                0,
                intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
            views.setOnClickPendingIntent(R.id.widget_root, pending)
            manager.updateAppWidget(widgetId, views)
        }

        private fun formatMoney(minor: Long): String {
            return if (minor % 100L == 0L) {
                "¥${minor / 100L}"
            } else {
                String.format(Locale.CHINA, "¥%.2f", minor / 100.0)
            }
        }
    }
}
