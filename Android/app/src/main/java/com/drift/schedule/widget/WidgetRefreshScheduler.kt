package com.drift.schedule.widget

import android.content.Context
import androidx.glance.appwidget.GlanceAppWidgetManager
import androidx.glance.appwidget.state.updateAppWidgetState
import androidx.glance.appwidget.updateAll
import androidx.glance.state.PreferencesGlanceStateDefinition
import androidx.work.Constraints
import androidx.work.CoroutineWorker
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.ExistingWorkPolicy
import androidx.work.NetworkType
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.WorkerParameters
import com.drift.schedule.automation.ClassAutomationManager
import com.drift.schedule.data.AppPreferences
import com.drift.schedule.data.CredentialStore
import com.drift.schedule.data.ExamRepository
import com.drift.schedule.data.GradeRepository
import com.drift.schedule.data.PartnerSyncFetchResult
import com.drift.schedule.data.ScheduleRepository
import com.drift.schedule.data.ScheduleShareClient
import com.drift.schedule.data.SchoolSyncClient
import com.drift.schedule.data.SyncResult
import com.drift.schedule.data.UtilityRepository
import com.drift.schedule.data.UtilitySyncClient
import com.drift.schedule.data.nextTransitionTime
import java.time.Duration
import java.time.LocalDateTime
import java.time.LocalTime
import java.util.concurrent.TimeUnit

/**
 * Offline daily fallback worker: re-renders the widget from local JSON cache
 * and ensures the next class-transition redraw is scheduled.
 */
class DailyScheduleRefreshWorker(
    appContext: Context,
    params: WorkerParameters
) : CoroutineWorker(appContext, params) {

    override suspend fun doWork(): Result {
        return runCatching {
            WidgetRefreshScheduler.resetAllWidgetDayOffsets(applicationContext)
            WidgetRefreshScheduler.updateAllWidgets(applicationContext)
            WidgetRefreshScheduler.scheduleNextTransition(applicationContext)
            Result.success()
        }.getOrElse {
            Result.retry()
        }
    }
}

/**
 * Offline transition worker: fires near the next class start, class end, or midnight
 * to keep "进行中 / XX分钟后 / 明日预告" fresh without any network calls.
 */
class TransitionRefreshWorker(
    appContext: Context,
    params: WorkerParameters
) : CoroutineWorker(appContext, params) {

    override suspend fun doWork(): Result {
        return runCatching {
            WidgetRefreshScheduler.updateAllWidgets(applicationContext)
            WidgetRefreshScheduler.scheduleNextTransition(applicationContext)
            Result.success()
        }.getOrElse {
            Result.success()
        }
    }
}

/**
 * Daily early-morning (~03:30) background sync worker (requires network).
 * Pulls latest schedule if credentials are configured, then redraws the widget.
 */
class DailyAutoSyncWorker(
    appContext: Context,
    params: WorkerParameters
) : CoroutineWorker(appContext, params) {

    override suspend fun doWork(): Result {
        val context = applicationContext
        val credStore = CredentialStore(context)
        val appPrefs = AppPreferences(context)
        val repo = ScheduleRepository(context)

        val hasCampus = credStore.getCredentials().isConfigured && !credStore.authBlocked
        val remoteUrl = appPrefs.remoteJsonUrl

        if (hasCampus || remoteUrl.isNotBlank()) {
            val syncClient = SchoolSyncClient(credStore, repo)
            var result: SyncResult = if (hasCampus) {
                syncClient.synchronize(manual = false)
            } else {
                syncClient.fetchRemoteJson(remoteUrl)
            }
            if (result is SyncResult.Failure && hasCampus && remoteUrl.isNotBlank()) {
                result = syncClient.fetchRemoteJson(remoteUrl)
            }
            if (result is SyncResult.Success) {
                appPrefs.lastAutoSyncMillis = System.currentTimeMillis()
                // Auto-push updated own schedule if long-term sharing or paired sync is enabled (never uploads notes)
                val deviceId = appPrefs.getOrCreateDeviceId()
                val pushSyncId = credStore.myShareSyncId.ifBlank { appPrefs.partnerSyncId }
                if ((appPrefs.autoShareMyScheduleEnabled || appPrefs.partnerBidirectionalShare) &&
                    pushSyncId.isNotBlank()
                ) {
                    ScheduleShareClient.pushSyncSchedule(
                        syncId = pushSyncId,
                        writeToken = credStore.myShareWriteToken,
                        rawJson = result.schedule.rawJson,
                        configuredBaseUrl = appPrefs.shareApiBaseUrl,
                        deviceId = deviceId
                    )
                }
            }
        }

        // Also refresh dormitory water & electricity balances and exams/grades silently if campus credentials are configured
        if (hasCampus) {
            val syncClient = SchoolSyncClient(credStore, repo)
            runCatching {
                val utilityClient = UtilitySyncClient(credStore, UtilityRepository(context), syncClient)
                utilityClient.fetchAndCache().onSuccess { snapshot ->
                    ClassAutomationManager.checkAndNotifyLowUtilityBalance(context, snapshot)
                }
            }
            runCatching {
                syncClient.synchronizeAcademic(
                    examRepository = ExamRepository(context),
                    gradeRepository = GradeRepository(context),
                    manual = false
                ).onSuccess { academic ->
                    ClassAutomationManager.scheduleNextExamReminder(context)
                    if (academic.gradeResult.hadPreviousCache && academic.gradeResult.newlyPublished.isNotEmpty()) {
                        ClassAutomationManager.notifyNewGrades(context, academic.gradeResult.newlyPublished)
                    }
                }
            }
        }

        // Pull subscribed partner schedule if bound to an 8-char syncId
        val partnerSyncId = appPrefs.partnerSyncId.ifBlank { credStore.myShareSyncId }
        if (partnerSyncId.isNotBlank()) {
            when (val partnerRes = ScheduleShareClient.fetchSyncSchedule(
                syncId = partnerSyncId,
                since = appPrefs.partnerUpdatedAt,
                configuredBaseUrl = appPrefs.shareApiBaseUrl,
                deviceId = appPrefs.getOrCreateDeviceId()
            )) {
                is PartnerSyncFetchResult.Updated -> {
                    if (repo.savePartnerJson(partnerRes.rawJson).isSuccess) {
                        appPrefs.partnerUpdatedAt = partnerRes.updatedAt
                        appPrefs.partnerShareStopped = false
                    }
                }
                is PartnerSyncFetchResult.Stopped -> {
                    appPrefs.partnerShareStopped = true
                }
                else -> Unit
            }
        }

        return runCatching {
            WidgetRefreshScheduler.resetAllWidgetDayOffsets(context)
            WidgetRefreshScheduler.updateAllWidgets(context)
            WidgetRefreshScheduler.scheduleNextTransition(context)
            Result.success()
        }.getOrElse {
            Result.retry()
        }
    }
}

object WidgetRefreshScheduler {

    private const val DAILY_WORK_NAME = "drift_schedule_daily_fallback"
    private const val DAILY_AUTO_SYNC_WORK_NAME = "drift_schedule_daily_auto_sync"
    private const val TRANSITION_WORK_NAME = "drift_schedule_next_transition"
    private val TARGET_SYNC_TIME: LocalTime = LocalTime.of(3, 30)

    fun scheduleDailyFallback(context: Context) {
        val request = PeriodicWorkRequestBuilder<DailyScheduleRefreshWorker>(
            24, TimeUnit.HOURS
        ).build()
        WorkManager.getInstance(context.applicationContext).enqueueUniquePeriodicWork(
            DAILY_WORK_NAME,
            ExistingPeriodicWorkPolicy.KEEP,
            request
        )
    }

    fun scheduleDailyEarlyMorningSync(context: Context) {
        val now = LocalDateTime.now()
        var target = now.toLocalDate().atTime(TARGET_SYNC_TIME)
        if (!target.isAfter(now.plusMinutes(1))) {
            target = target.plusDays(1)
        }
        val initialDelayMs = Duration.between(now, target).toMillis().coerceAtLeast(60_000L)

        val constraints = Constraints.Builder()
            .setRequiredNetworkType(NetworkType.CONNECTED)
            .build()

        val request = PeriodicWorkRequestBuilder<DailyAutoSyncWorker>(
            24, TimeUnit.HOURS
        )
            .setInitialDelay(initialDelayMs, TimeUnit.MILLISECONDS)
            .setConstraints(constraints)
            .build()

        WorkManager.getInstance(context.applicationContext).enqueueUniquePeriodicWork(
            DAILY_AUTO_SYNC_WORK_NAME,
            ExistingPeriodicWorkPolicy.KEEP,
            request
        )
    }

    fun scheduleNextTransition(context: Context) {
        val appContext = context.applicationContext
        val schedule = runCatching { ScheduleRepository(appContext).loadSchedule().schedule }.getOrNull()
        val now = LocalDateTime.now()
        val next = nextTransitionTime(schedule, now)
        val delayMs = Duration.between(now, next).toMillis().coerceIn(15_000L, 6 * 60 * 60 * 1000L)

        val request = OneTimeWorkRequestBuilder<TransitionRefreshWorker>()
            .setInitialDelay(delayMs, TimeUnit.MILLISECONDS)
            .build()

        WorkManager.getInstance(appContext).enqueueUniqueWork(
            TRANSITION_WORK_NAME,
            ExistingWorkPolicy.REPLACE,
            request
        )
    }

    suspend fun resetAllWidgetDayOffsets(context: Context) {
        val appContext = context.applicationContext
        val manager = GlanceAppWidgetManager(appContext)
        runCatching {
            for (id in manager.getGlanceIds(DriftScheduleWidget::class.java)) {
                updateAppWidgetState(appContext, PreferencesGlanceStateDefinition, id) { prefs ->
                    prefs.toMutablePreferences().apply {
                        this[WidgetDayStateKeys.DAY_OFFSET] = 0
                    }
                }
            }
        }
        runCatching {
            for (id in manager.getGlanceIds(DriftWidget4x4::class.java)) {
                updateAppWidgetState(appContext, PreferencesGlanceStateDefinition, id) { prefs ->
                    prefs.toMutablePreferences().apply {
                        this[WidgetDayStateKeys.DAY_OFFSET] = 0
                    }
                }
            }
        }
    }

    suspend fun setWidgetScheduleSource(context: Context, widgetType: String, source: String) {
        val appContext = context.applicationContext
        val manager = GlanceAppWidgetManager(appContext)
        when (widgetType) {
            "2x2" -> {
                runCatching {
                    for (id in manager.getGlanceIds(DriftWidget2x2::class.java)) {
                        updateAppWidgetState(appContext, PreferencesGlanceStateDefinition, id) { prefs ->
                            prefs.toMutablePreferences().apply {
                                this[WidgetDayStateKeys.SCHEDULE_SOURCE] = source
                            }
                        }
                    }
                    DriftWidget2x2().updateAll(appContext)
                }
            }
            "4x2" -> {
                runCatching {
                    for (id in manager.getGlanceIds(DriftScheduleWidget::class.java)) {
                        updateAppWidgetState(appContext, PreferencesGlanceStateDefinition, id) { prefs ->
                            prefs.toMutablePreferences().apply {
                                this[WidgetDayStateKeys.SCHEDULE_SOURCE] = source
                            }
                        }
                    }
                    DriftScheduleWidget().updateAll(appContext)
                }
            }
            "4x4" -> {
                runCatching {
                    for (id in manager.getGlanceIds(DriftWidget4x4::class.java)) {
                        updateAppWidgetState(appContext, PreferencesGlanceStateDefinition, id) { prefs ->
                            prefs.toMutablePreferences().apply {
                                this[WidgetDayStateKeys.SCHEDULE_SOURCE] = source
                            }
                        }
                    }
                    DriftWidget4x4().updateAll(appContext)
                }
            }
        }
    }

    suspend fun updateAllWidgets(context: Context) {
        val appContext = context.applicationContext
        val manager = GlanceAppWidgetManager(appContext)
        runCatching {
            if (manager.getGlanceIds(DriftWidget2x2::class.java).isNotEmpty()) {
                DriftWidget2x2().updateAll(appContext)
            }
        }
        runCatching {
            if (manager.getGlanceIds(DriftScheduleWidget::class.java).isNotEmpty()) {
                DriftScheduleWidget().updateAll(appContext)
            }
        }
        runCatching {
            if (manager.getGlanceIds(DriftWidget4x4::class.java).isNotEmpty()) {
                DriftWidget4x4().updateAll(appContext)
            }
        }
        runCatching {
            if (manager.getGlanceIds(DriftUtilityWidget::class.java).isNotEmpty()) {
                DriftUtilityWidget().updateAll(appContext)
            }
        }
        runCatching {
            if (manager.getGlanceIds(DriftExamWidget::class.java).isNotEmpty()) {
                DriftExamWidget().updateAll(appContext)
            }
        }
        runCatching { ClassAutomationManager.evaluateAndSchedule(appContext) }
    }

    suspend fun refreshNowAndScheduleNext(context: Context) {
        val appContext = context.applicationContext
        updateAllWidgets(appContext)
        scheduleDailyFallback(appContext)
        scheduleDailyEarlyMorningSync(appContext)
        scheduleNextTransition(appContext)
    }

    fun cancelAll(context: Context) {
        val wm = WorkManager.getInstance(context.applicationContext)
        wm.cancelUniqueWork(DAILY_WORK_NAME)
        wm.cancelUniqueWork(TRANSITION_WORK_NAME)
    }
}
