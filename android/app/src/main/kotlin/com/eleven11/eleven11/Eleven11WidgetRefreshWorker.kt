package com.eleven11.eleven11

import android.content.Context
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.Worker
import androidx.work.WorkerParameters
import java.util.Calendar
import java.util.concurrent.TimeUnit

/**
 * Battery-friendly daily WorkManager job that refreshes the Eleven11 widget
 * shortly after local midnight so the 7-day streak row rolls over cleanly
 * without polling the network or starting the Flutter engine.
 */
class Eleven11WidgetRefreshWorker(
    context: Context,
    workerParams: WorkerParameters
) : Worker(context, workerParams) {

    override fun doWork(): Result {
        Eleven11WidgetProvider.refreshAllWidgets(applicationContext)
        return Result.success()
    }

    companion object {
        private const val UNIQUE_WORK_NAME = "eleven11_daily_widget_refresh"

        fun scheduleDaily(context: Context) {
            val initialDelayMs = millisUntilNextPostMidnight()
            val request = PeriodicWorkRequestBuilder<Eleven11WidgetRefreshWorker>(
                24, TimeUnit.HOURS
            )
                .setInitialDelay(initialDelayMs, TimeUnit.MILLISECONDS)
                .build()

            WorkManager.getInstance(context).enqueueUniquePeriodicWork(
                UNIQUE_WORK_NAME,
                ExistingPeriodicWorkPolicy.KEEP,
                request
            )
        }

        fun cancel(context: Context) {
            WorkManager.getInstance(context).cancelUniqueWork(UNIQUE_WORK_NAME)
        }

        private fun millisUntilNextPostMidnight(): Long {
            val now = Calendar.getInstance()
            val next = Calendar.getInstance().apply {
                add(Calendar.DAY_OF_YEAR, 1)
                set(Calendar.HOUR_OF_DAY, 0)
                set(Calendar.MINUTE, 15)
                set(Calendar.SECOND, 0)
                set(Calendar.MILLISECOND, 0)
            }
            return (next.timeInMillis - now.timeInMillis).coerceAtLeast(
                TimeUnit.MINUTES.toMillis(15)
            )
        }
    }
}
