package com.eleven11.eleven11

import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.content.SharedPreferences
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.util.SizeF
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetPlugin
import es.antonborri.home_widget.HomeWidgetProvider
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Locale
import java.util.concurrent.TimeUnit

class Eleven11WidgetProvider : HomeWidgetProvider() {

    override fun onEnabled(context: Context) {
        super.onEnabled(context)
        Eleven11WidgetRefreshWorker.scheduleDaily(context)
    }

    override fun onDisabled(context: Context) {
        super.onDisabled(context)
        Eleven11WidgetRefreshWorker.cancel(context)
    }

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences
    ) {
        Eleven11WidgetRefreshWorker.scheduleDaily(context)
        for (appWidgetId in appWidgetIds) {
            updateSingleWidget(context, appWidgetManager, appWidgetId, widgetData)
        }
    }

    override fun onAppWidgetOptionsChanged(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetId: Int,
        newOptions: Bundle
    ) {
        super.onAppWidgetOptionsChanged(context, appWidgetManager, appWidgetId, newOptions)
        val widgetData = HomeWidgetPlugin.getData(context)
        updateSingleWidget(context, appWidgetManager, appWidgetId, widgetData, newOptions)
    }

    private fun updateSingleWidget(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetId: Int,
        widgetData: SharedPreferences,
        optionsOverride: Bundle? = null
    ) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            val compactViews = buildRemoteViews(context, widgetData, isWide = false)
            val wideViews = buildRemoteViews(context, widgetData, isWide = true)
            val sizeMap = mapOf(
                SizeF(110f, 110f) to compactViews,
                SizeF(230f, 110f) to wideViews
            )
            appWidgetManager.updateAppWidget(appWidgetId, RemoteViews(sizeMap))
        } else {
            val options = optionsOverride ?: appWidgetManager.getAppWidgetOptions(appWidgetId)
            val minWidth = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, 110)
            val isWide = minWidth >= 220
            val views = buildRemoteViews(context, widgetData, isWide = isWide)
            appWidgetManager.updateAppWidget(appWidgetId, views)
        }
    }

    private fun buildRemoteViews(
        context: Context,
        data: SharedPreferences,
        isWide: Boolean
    ): RemoteViews {
        val layoutId = if (isWide) {
            R.layout.widget_eleven11_wide
        } else {
            R.layout.widget_eleven11_compact
        }
        val views = RemoteViews(context.packageName, layoutId)

        val isLoggedIn = data.getBoolean(KEY_IS_LOGGED_IN, false)
        val currentStreak = data.getInt(KEY_CURRENT_STREAK, 0)
        val longestStreak = data.getInt(KEY_LONGEST_STREAK, 0)
        val rawLast7Days = data.getString(KEY_LAST_7_DAYS, "0000000") ?: "0000000"
        val syncDate = data.getString(KEY_SYNC_DATE, "") ?: ""
        val achievementsUnlocked = data.getInt(KEY_ACHIEVEMENTS_UNLOCKED, 0)
        val achievementsTotal = data.getInt(KEY_ACHIEVEMENTS_TOTAL, 0)
        val latestAchievement = data.getString(KEY_LATEST_ACHIEVEMENT, "") ?: ""
        val badgesCount = data.getInt(KEY_BADGES_COUNT, 0)
        val recentBadgesRaw = data.getString(KEY_RECENT_BADGES, "") ?: ""
        val lastUpdated = data.getString(KEY_LAST_UPDATED, "") ?: ""

        val showEmptyState = !isLoggedIn || (
            currentStreak == 0 &&
                longestStreak == 0 &&
                achievementsUnlocked == 0 &&
                badgesCount == 0 &&
                !rawLast7Days.contains('1')
            )

        // Root tap always opens the app (streaks screen when active, app home when empty/logged out)
        val rootUri = if (showEmptyState) {
            Uri.parse("com.eleven11.eleven11://home")
        } else {
            Uri.parse("com.eleven11.eleven11://streaks")
        }
        views.setOnClickPendingIntent(
            R.id.widget_root,
            HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java, rootUri)
        )

        if (showEmptyState) {
            views.setViewVisibility(R.id.widget_content_container, View.GONE)
            views.setViewVisibility(R.id.widget_empty_container, View.VISIBLE)
            views.setOnClickPendingIntent(
                R.id.widget_empty_cta,
                HomeWidgetLaunchIntent.getActivity(
                    context,
                    MainActivity::class.java,
                    Uri.parse("com.eleven11.eleven11://streaks")
                )
            )
            return views
        }

        views.setViewVisibility(R.id.widget_content_container, View.VISIBLE)
        views.setViewVisibility(R.id.widget_empty_container, View.GONE)

        // Streak section
        val streakText = "$currentStreak-day streak"
        views.setTextViewText(R.id.widget_streak_title, streakText)
        views.setOnClickPendingIntent(
            R.id.widget_streak_section,
            HomeWidgetLaunchIntent.getActivity(
                context,
                MainActivity::class.java,
                Uri.parse("com.eleven11.eleven11://streaks")
            )
        )

        if (isWide) {
            val longestLabel = if (longestStreak == 1) {
                "Longest: 1 day"
            } else {
                "Longest: $longestStreak days"
            }
            views.setTextViewText(R.id.widget_longest_streak, longestLabel)
        }

        // 7-day mini streak row (rolls forward automatically if date passed midnight)
        val adjustedDays = adjustDaysForMidnightRollover(rawLast7Days, syncDate)
        val dayLabels = buildLast7DayLabels()
        val dotIds = intArrayOf(
            R.id.day_dot_0,
            R.id.day_dot_1,
            R.id.day_dot_2,
            R.id.day_dot_3,
            R.id.day_dot_4,
            R.id.day_dot_5,
            R.id.day_dot_6
        )
        val labelIds = intArrayOf(
            R.id.day_label_0,
            R.id.day_label_1,
            R.id.day_label_2,
            R.id.day_label_3,
            R.id.day_label_4,
            R.id.day_label_5,
            R.id.day_label_6
        )
        for (i in 0 until 7) {
            views.setTextViewText(labelIds[i], dayLabels[i])
            val done = i < adjustedDays.length && adjustedDays[i] == '1'
            views.setImageViewResource(
                dotIds[i],
                if (done) R.drawable.widget_day_done else R.drawable.widget_day_missed
            )
        }

        // Achievements section
        views.setTextViewText(
            R.id.widget_achievements_count,
            "$achievementsUnlocked / $achievementsTotal unlocked"
        )
        val progressPercent = if (achievementsTotal > 0) {
            ((achievementsUnlocked * 100) / achievementsTotal).coerceIn(0, 100)
        } else {
            0
        }
        views.setProgressBar(R.id.widget_achievements_progress, 100, progressPercent, false)

        if (latestAchievement.isNotBlank()) {
            views.setTextViewText(R.id.widget_latest_achievement, "Latest: $latestAchievement")
            views.setViewVisibility(R.id.widget_latest_achievement, View.VISIBLE)
        } else {
            views.setTextViewText(R.id.widget_latest_achievement, "Unlock your first achievement")
            views.setViewVisibility(R.id.widget_latest_achievement, View.VISIBLE)
        }

        views.setOnClickPendingIntent(
            R.id.widget_achievements_section,
            HomeWidgetLaunchIntent.getActivity(
                context,
                MainActivity::class.java,
                Uri.parse("com.eleven11.eleven11://achievements")
            )
        )

        // Badges section
        views.setOnClickPendingIntent(
            R.id.widget_badges_section,
            HomeWidgetLaunchIntent.getActivity(
                context,
                MainActivity::class.java,
                Uri.parse("com.eleven11.eleven11://badges")
            )
        )

        if (isWide) {
            views.setTextViewText(R.id.widget_badges_count, "Badges ($badgesCount)")
            val recentBadges = recentBadgesRaw
                .split(',')
                .map { it.trim() }
                .filter { it.isNotEmpty() }
                .take(4)

            val slotIds = intArrayOf(
                R.id.badge_slot_0,
                R.id.badge_slot_1,
                R.id.badge_slot_2,
                R.id.badge_slot_3
            )
            val iconIds = intArrayOf(
                R.id.badge_icon_0,
                R.id.badge_icon_1,
                R.id.badge_icon_2,
                R.id.badge_icon_3
            )

            if (recentBadges.isEmpty()) {
                views.setViewVisibility(R.id.widget_badges_empty_label, View.VISIBLE)
                for (slotId in slotIds) {
                    views.setViewVisibility(slotId, View.GONE)
                }
            } else {
                views.setViewVisibility(R.id.widget_badges_empty_label, View.GONE)
                for (i in slotIds.indices) {
                    if (i < recentBadges.size) {
                        val badgeId = recentBadges[i]
                        views.setViewVisibility(slotIds[i], View.VISIBLE)
                        views.setImageViewResource(iconIds[i], drawableForBadge(badgeId))
                        views.setOnClickPendingIntent(
                            slotIds[i],
                            HomeWidgetLaunchIntent.getActivity(
                                context,
                                MainActivity::class.java,
                                Uri.parse("com.eleven11.eleven11://badges?id=$badgeId")
                            )
                        )
                    } else {
                        views.setViewVisibility(slotIds[i], View.GONE)
                    }
                }
            }
        } else {
            val badgeLabel = if (badgesCount == 1) "1 badge" else "$badgesCount badges"
            views.setTextViewText(R.id.widget_badges_count, badgeLabel)
        }

        // Last updated fallback footer
        val footerText = if (lastUpdated.isNotBlank()) "Updated $lastUpdated" else ""
        views.setTextViewText(R.id.widget_last_updated, footerText)

        return views
    }

    private fun drawableForBadge(badgeId: String): Int {
        return when (badgeId) {
            "firstGoal" -> R.drawable.ic_badge_first_goal
            "goalSetter" -> R.drawable.ic_badge_goal_setter
            "goalCrusher" -> R.drawable.ic_badge_goal_crusher
            "taskMaster" -> R.drawable.ic_badge_task_master
            "earlyBird" -> R.drawable.ic_badge_early_bird
            "nightOwl" -> R.drawable.ic_badge_night_owl
            "noteTaker" -> R.drawable.ic_badge_note_taker
            "planner" -> R.drawable.ic_badge_planner
            else -> R.drawable.ic_widget_trophy
        }
    }

    private fun buildLast7DayLabels(): Array<String> {
        val letters = arrayOf("S", "M", "T", "W", "T", "F", "S")
        val cal = Calendar.getInstance()
        cal.add(Calendar.DAY_OF_YEAR, -6)
        return Array(7) {
            val dayOfWeek = cal.get(Calendar.DAY_OF_WEEK) // 1 = Sunday .. 7 = Saturday
            val label = letters[(dayOfWeek - 1).coerceIn(0, 6)]
            cal.add(Calendar.DAY_OF_YEAR, 1)
            label
        }
    }

    private fun adjustDaysForMidnightRollover(raw7Days: String, syncDateStr: String): String {
        val normalized = raw7Days.padStart(7, '0').takeLast(7)
        if (syncDateStr.isBlank()) return normalized
        return try {
            val fmt = SimpleDateFormat("yyyy-MM-dd", Locale.US)
            val syncDate = fmt.parse(syncDateStr) ?: return normalized
            val todayCal = Calendar.getInstance().apply {
                set(Calendar.HOUR_OF_DAY, 0)
                set(Calendar.MINUTE, 0)
                set(Calendar.SECOND, 0)
                set(Calendar.MILLISECOND, 0)
            }
            val syncCal = Calendar.getInstance().apply {
                time = syncDate
                set(Calendar.HOUR_OF_DAY, 0)
                set(Calendar.MINUTE, 0)
                set(Calendar.SECOND, 0)
                set(Calendar.MILLISECOND, 0)
            }
            val diffDays = TimeUnit.MILLISECONDS.toDays(
                todayCal.timeInMillis - syncCal.timeInMillis
            ).toInt()
            when {
                diffDays <= 0 -> normalized
                diffDays >= 7 -> "0000000"
                else -> normalized.substring(diffDays) + "0".repeat(diffDays)
            }
        } catch (_: Exception) {
            normalized
        }
    }

    companion object {
        const val KEY_IS_LOGGED_IN = "widget_is_logged_in"
        const val KEY_CURRENT_STREAK = "widget_current_streak"
        const val KEY_LONGEST_STREAK = "widget_longest_streak"
        const val KEY_LAST_7_DAYS = "widget_last_7_days"
        const val KEY_SYNC_DATE = "widget_sync_date"
        const val KEY_ACHIEVEMENTS_UNLOCKED = "widget_achievements_unlocked"
        const val KEY_ACHIEVEMENTS_TOTAL = "widget_achievements_total"
        const val KEY_LATEST_ACHIEVEMENT = "widget_latest_achievement"
        const val KEY_BADGES_COUNT = "widget_badges_count"
        const val KEY_RECENT_BADGES = "widget_recent_badges"
        const val KEY_LAST_UPDATED = "widget_last_updated"

        fun refreshAllWidgets(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            val component = ComponentName(context, Eleven11WidgetProvider::class.java)
            val ids = manager.getAppWidgetIds(component)
            if (ids.isEmpty()) return
            val data = HomeWidgetPlugin.getData(context)
            val provider = Eleven11WidgetProvider()
            provider.onUpdate(context, manager, ids, data)
        }
    }
}
