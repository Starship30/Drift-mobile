package com.drift.schedule

import android.app.Application
import com.drift.schedule.automation.ClassAutomationManager
import com.drift.schedule.data.SchoolSyncClient
import com.drift.schedule.widget.WidgetRefreshScheduler

class DriftScheduleApp : Application() {
    override fun onCreate() {
        super.onCreate()
        SchoolSyncClient.migrateAuthCacheIfNeeded(this)
        WidgetRefreshScheduler.scheduleDailyFallback(this)
        WidgetRefreshScheduler.scheduleDailyEarlyMorningSync(this)
        WidgetRefreshScheduler.scheduleNextTransition(this)
        ClassAutomationManager.evaluateAndSchedule(this)
    }
}
