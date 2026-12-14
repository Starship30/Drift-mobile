package com.drift.schedule.automation

import android.Manifest
import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.media.AudioManager
import android.os.Build
import android.os.Bundle
import androidx.annotation.RequiresApi
import androidx.core.app.NotificationCompat
import androidx.core.content.ContextCompat
import com.drift.schedule.MainActivity
import com.drift.schedule.R
import com.drift.schedule.data.AppPreferences
import com.drift.schedule.data.CourseEvent
import com.drift.schedule.data.ExamItem
import com.drift.schedule.data.ExamRepository
import com.drift.schedule.data.GradeLesson
import com.drift.schedule.data.ScheduleRepository
import com.drift.schedule.data.UtilitySnapshot
import java.time.LocalDateTime
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.temporal.ChronoUnit

class ClassAutomationReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val appContext = context.applicationContext
        when (intent.action) {
            ClassAutomationManager.ACTION_EXAM_REMINDER -> {
                ClassAutomationManager.handleExamReminderAlarm(appContext, intent)
            }
            ClassAutomationManager.ACTION_CLASS_REMINDER -> {
                ClassAutomationManager.handleClassReminderAlarm(appContext, intent)
            }
            else -> {
                ClassAutomationManager.evaluateAndSchedule(appContext)
            }
        }
    }
}

/**
 * Coordinates two AlarmManager-driven class automations strictly from local offline schedule:
 * 1. Auto-Mute (Vibrate / Stream Volume 0 — NEVER triggers Do Not Disturb):
 *    saves pre-class ringer mode & STREAM_RING / STREAM_NOTIFICATION volumes at class start,
 *    switches to RINGER_MODE_VIBRATE (keeping all messages/notifications deliverable), and
 *    restores original mode & volumes automatically at class end.
 * 2. Live Updates / Ongoing Class Progress Notification:
 *    - Android 16 (API 36+): uses official Live Updates API (`Notification.ProgressStyle`,
 *      `setShortCriticalText`, `android.requestPromotedOngoing`) so supported systems render
 *      the class progress directly in the native status-bar Live Update pill / Dynamic Island.
 *    - API < 36: smoothly falls back to a high-visibility ongoing progress notification.
 */
object ClassAutomationManager {

    private const val CHANNEL_ID = "drift_class_live_updates_v2"
    private const val CLASS_REMINDER_CHANNEL_ID = "drift_class_reminder_v2"
    private const val UTILITY_ALERT_CHANNEL_ID = "drift_utility_low_alert_v2"
    private const val EXAM_ALERT_CHANNEL_ID = "drift_exam_reminder"
    private const val GRADE_ALERT_CHANNEL_ID = "drift_grade_alert_v2"
    private const val NOTIFICATION_ID = 20261
    private const val UTILITY_ALERT_NOTIFICATION_ID = 20262
    private const val EXAM_ALERT_NOTIFICATION_ID = 20263
    private const val GRADE_ALERT_NOTIFICATION_ID = 20264
    private const val CLASS_REMINDER_NOTIFICATION_ID = 20265
    private const val UTILITY_ALERT_COOLDOWN_MS = 12 * 60 * 60 * 1000L
    private const val REQ_AUTOMATION_ALARM = 40101
    private const val REQ_EXAM_REMINDER_ALARM = 40201
    private const val REQ_CLASS_REMINDER_ALARM = 40301
    private const val ACTION_AUTOMATION_TICK = "com.drift.schedule.action.CLASS_AUTOMATION_TICK"
    const val ACTION_EXAM_REMINDER = "com.drift.schedule.action.EXAM_REMINDER"
    const val ACTION_CLASS_REMINDER = "com.drift.schedule.action.CLASS_REMINDER"
    private const val EXTRA_EXAM_TITLE = "exam_title"
    private const val EXTRA_EXAM_BODY = "exam_body"
    private const val EXTRA_CLASS_TITLE = "class_title"
    private const val EXTRA_CLASS_BODY = "class_body"
    private const val EXTRA_CLASS_KEY = "class_key"
    private const val EXTRA_REQUEST_PROMOTED_ONGOING = "android.requestPromotedOngoing"

    fun hasNotificationPermission(context: Context): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            ContextCompat.checkSelfPermission(
                context,
                Manifest.permission.POST_NOTIFICATIONS
            ) == PackageManager.PERMISSION_GRANTED
        } else {
            true
        }
    }

    fun evaluateAndSchedule(context: Context) {
        val appContext = context.applicationContext
        scheduleNextExamReminder(appContext)
        scheduleNextClassReminder(appContext)
        val prefs = AppPreferences(appContext)
        val autoMute = prefs.autoMuteEnabled
        val ongoingStatus = prefs.ongoingStatusNotificationEnabled

        if (!autoMute && prefs.isMutedByApp) {
            restoreOriginalAudioState(appContext, prefs)
        }
        if (!ongoingStatus) {
            cancelOngoingNotification(appContext)
        }
        if (!autoMute && !ongoingStatus) {
            cancelNextAlarm(appContext)
            return
        }

        val schedule = runCatching { ScheduleRepository(appContext).loadSchedule().schedule }.getOrNull()
        if (schedule == null) {
            cancelOngoingNotification(appContext)
            cancelNextAlarm(appContext)
            return
        }

        val now = LocalDateTime.now()
        val today = now.toLocalDate()
        val events = (schedule.eventsOn(today) + schedule.eventsOn(today.plusDays(1)))
            .sortedBy { it.start }

        val activeClass = events.firstOrNull { !now.isBefore(it.start) && now.isBefore(it.end) }
        val preClass = events.firstOrNull {
            val preStart = it.start.minusMinutes(15)
            !now.isBefore(preStart) && now.isBefore(it.start)
        }

        // 1. Handle Auto-Mute (pure Vibrate / Volume=0, never touches DND)
        if (autoMute) {
            if (activeClass != null) {
                applyClassMute(appContext, prefs)
            } else if (prefs.isMutedByApp) {
                restoreOriginalAudioState(appContext, prefs)
            }
        }

        // 2. Handle Live Updates / Ongoing Class Progress Notification
        if (ongoingStatus) {
            when {
                activeClass != null -> postLiveStatusNotification(appContext, activeClass, now, isOngoing = true)
                preClass != null -> postLiveStatusNotification(appContext, preClass, now, isOngoing = false)
                else -> cancelOngoingNotification(appContext)
            }
        }

        // 3. Schedule next precise AlarmManager wake-up
        val nextWake = computeNextWakeTime(now, events, autoMute, ongoingStatus, activeClass, preClass)
        if (nextWake != null) {
            scheduleExactOrIdleAlarm(appContext, nextWake)
        } else {
            cancelNextAlarm(appContext)
        }
    }

    fun restoreIfMuted(context: Context) {
        val appContext = context.applicationContext
        scheduleNextExamReminder(appContext)
        val prefs = AppPreferences(appContext)
        if (prefs.isMutedByApp) {
            restoreOriginalAudioState(appContext, prefs)
        }
    }

    private fun applyClassMute(context: Context, prefs: AppPreferences) {
        val audio = context.getSystemService(Context.AUDIO_SERVICE) as AudioManager
        if (!prefs.isMutedByApp) {
            prefs.prevRingerMode = audio.ringerMode
            prefs.prevRingVolume = runCatching { audio.getStreamVolume(AudioManager.STREAM_RING) }.getOrDefault(-1)
            prefs.prevNotificationVolume =
                runCatching { audio.getStreamVolume(AudioManager.STREAM_NOTIFICATION) }.getOrDefault(-1)
            prefs.isMutedByApp = true
        }
        // Switch strictly to VIBRATE (never RINGER_MODE_SILENT or setInterruptionFilter / DND)
        val switchedVibrate = runCatching {
            audio.ringerMode = AudioManager.RINGER_MODE_VIBRATE
            true
        }.getOrDefault(false)

        if (!switchedVibrate) {
            runCatching { audio.setStreamVolume(AudioManager.STREAM_RING, 0, 0) }
            runCatching { audio.setStreamVolume(AudioManager.STREAM_NOTIFICATION, 0, 0) }
        }
    }

    private fun restoreOriginalAudioState(context: Context, prefs: AppPreferences) {
        val audio = context.getSystemService(Context.AUDIO_SERVICE) as AudioManager
        val prevRinger = prefs.prevRingerMode
        if (prevRinger == AudioManager.RINGER_MODE_NORMAL || prevRinger == AudioManager.RINGER_MODE_VIBRATE) {
            runCatching { audio.ringerMode = prevRinger }
        }
        if (prevRinger == AudioManager.RINGER_MODE_NORMAL) {
            val prevRing = prefs.prevRingVolume
            if (prevRing >= 0) {
                runCatching { audio.setStreamVolume(AudioManager.STREAM_RING, prevRing, 0) }
            }
            val prevNotif = prefs.prevNotificationVolume
            if (prevNotif >= 0) {
                runCatching { audio.setStreamVolume(AudioManager.STREAM_NOTIFICATION, prevNotif, 0) }
            }
        }
        prefs.isMutedByApp = false
        prefs.prevRingerMode = -1
        prefs.prevRingVolume = -1
        prefs.prevNotificationVolume = -1
    }

    private fun ensureChannel(context: Context) {
        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (nm.getNotificationChannel(CHANNEL_ID) == null) {
            // IMPORTANCE_DEFAULT with null sound & vibration disabled is silent while remaining
            // eligible for Android 16+ Live Updates promotion.
            val channel = NotificationChannel(
                CHANNEL_ID,
                "课中实时进度通知",
                NotificationManager.IMPORTANCE_DEFAULT
            ).apply {
                description = "上课前 15 分钟至下课期间在锁屏与通知栏实时显示课程进度与下课倒计时"
                lockscreenVisibility = Notification.VISIBILITY_PUBLIC
                setShowBadge(false)
                enableVibration(false)
                setSound(null, null)
            }
            nm.createNotificationChannel(channel)
        }
    }

    private fun postLiveStatusNotification(
        context: Context,
        event: CourseEvent,
        now: LocalDateTime,
        isOngoing: Boolean
    ) {
        if (!hasNotificationPermission(context)) return
        ensureChannel(context)

        val openIntent = MainActivity.createOpenTabIntent(context, MainActivity.TAB_SCHEDULE)
        val contentPendingIntent = PendingIntent.getActivity(
            context,
            0,
            openIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        val roomLabel = event.room.ifBlank { "教室待定" }
        val totalMinutes = maxOf(1, ChronoUnit.MINUTES.between(event.start, event.end).toInt())

        val title: String
        val contentText: String
        val shortCritical: String
        val progress: Int
        val maxProgress: Int
        val targetMillis: Long

        val hmFormatter = DateTimeFormatter.ofPattern("HH:mm")
        if (isOngoing) {
            val elapsed = ChronoUnit.MINUTES.between(event.start, now).toInt().coerceIn(0, totalMinutes)
            val remaining = maxOf(1L, ChronoUnit.MINUTES.between(now, event.end) + 1L)
            title = event.title
            contentText = "$roomLabel · ${event.end.format(hmFormatter)} 下课（剩 $remaining 分钟）"
            shortCritical = "剩${remaining}分"
            progress = elapsed
            maxProgress = totalMinutes
            targetMillis = event.end.atZone(ZoneId.systemDefault()).toInstant().toEpochMilli()
        } else {
            val minsToStart = maxOf(1L, ChronoUnit.MINUTES.between(now, event.start) + 1L)
            title = "即将上课 · ${event.title}"
            contentText = "$roomLabel · ${event.start.format(hmFormatter)} 上课（$minsToStart 分钟后）"
            shortCritical = "${minsToStart}分后"
            progress = (15 - minsToStart.toInt()).coerceIn(0, 15)
            maxProgress = 15
            targetMillis = event.start.atZone(ZoneId.systemDefault()).toInstant().toEpochMilli()
        }

        val notification = if (Build.VERSION.SDK_INT >= 36) {
            buildApi36LiveUpdateNotification(
                context = context,
                title = title,
                contentText = contentText,
                shortCriticalText = shortCritical,
                progress = progress,
                maxProgress = maxProgress,
                targetMillis = targetMillis,
                contentPendingIntent = contentPendingIntent
            )
        } else {
            NotificationCompat.Builder(context, CHANNEL_ID)
                .setSmallIcon(R.drawable.ic_stat_schedule)
                .setContentTitle(title)
                .setContentText(contentText)
                .setOngoing(true)
                .setOnlyAlertOnce(true)
                .setSilent(true)
                .setCategory(NotificationCompat.CATEGORY_PROGRESS)
                .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
                .setProgress(maxProgress, progress, false)
                .setShowWhen(true)
                .setWhen(targetMillis)
                .setUsesChronometer(true)
                .setChronometerCountDown(true)
                .setContentIntent(contentPendingIntent)
                .build()
        }

        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        nm.notify(NOTIFICATION_ID, notification)
    }

    @RequiresApi(36)
    private fun buildApi36LiveUpdateNotification(
        context: Context,
        title: String,
        contentText: String,
        shortCriticalText: String,
        progress: Int,
        maxProgress: Int,
        targetMillis: Long,
        contentPendingIntent: PendingIntent
    ): Notification {
        val progressStyle = Notification.ProgressStyle()
            .setStyledByProgress(true)
            .setProgress(progress.coerceIn(0, maxProgress))
            .setProgressSegments(listOf(Notification.ProgressStyle.Segment(maxProgress)))

        val extras = Bundle().apply {
            putBoolean(EXTRA_REQUEST_PROMOTED_ONGOING, true)
        }

        return Notification.Builder(context, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_stat_schedule)
            .setContentTitle(title)
            .setContentText(contentText)
            .setShortCriticalText(shortCriticalText)
            .setStyle(progressStyle)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setCategory(Notification.CATEGORY_EVENT)
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .setWhen(targetMillis)
            .setShowWhen(true)
            .addExtras(extras)
            .setContentIntent(contentPendingIntent)
            .build()
    }

    fun cancelOngoingNotification(context: Context) {
        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        nm.cancel(NOTIFICATION_ID)
    }

    /**
     * Checks dormitory water/electricity balances against user's configured low-balance threshold
     * (and campus network plan expiry <= 2 days) and sends a deduplicated alert notification.
     */
    fun checkAndNotifyLowUtilityBalance(context: Context, snapshot: UtilitySnapshot) {
        val appContext = context.applicationContext
        scheduleNextExamReminder(appContext)
        val prefs = AppPreferences(appContext)
        if (!prefs.utilityLowAlertEnabled || !hasNotificationPermission(appContext)) return

        val userThreshold = prefs.utilityLowThreshold.toDouble()
        val waterThreshold = prefs.utilityWaterLowThreshold.toDouble()
        val warnings = mutableListOf<String>()
        for (meter in snapshot.meters) {
            val meterThreshold = if (meter.isWater) {
                waterThreshold
            } else {
                userThreshold
            }
            if (meter.surplus < meterThreshold) {
                warnings.add("${meter.shortLabel}仅剩 ${meter.surplusText}${meter.unit}")
            }
        }
        snapshot.netFee?.let { nf ->
            val days = nf.daysUntilExpire()
            if (days != null && days <= 3L) {
                val hint = if (days <= 0L) "已到期" else "剩 ${days} 天到期"
                warnings.add("校园网${hint}（${nf.expireDate}）")
            }
        }
        if (warnings.isEmpty()) return

        val nowMs = System.currentTimeMillis()
        if (nowMs - prefs.lastUtilityAlertMillis < UTILITY_ALERT_COOLDOWN_MS) return

        val nm = appContext.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (nm.getNotificationChannel(UTILITY_ALERT_CHANNEL_ID) == null) {
            val channel = NotificationChannel(
                UTILITY_ALERT_CHANNEL_ID,
                "宿舍余额低价预警",
                NotificationManager.IMPORTANCE_HIGH
            ).apply {
                description = "当宿舍电费/水费低于设定阈值或校园网即将到期时以横幅提醒充值"
            }
            nm.createNotificationChannel(channel)
        }

        val openIntent = MainActivity.createOpenTabIntent(appContext, MainActivity.TAB_LIFE)
        val pi = PendingIntent.getActivity(
            appContext,
            1,
            openIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        val alertBody = warnings.joinToString("，") + "，请及时充值。"
        val notification = NotificationCompat.Builder(appContext, UTILITY_ALERT_CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_stat_schedule)
            .setContentTitle("宿舍余额低价预警")
            .setContentText(alertBody)
            .setStyle(NotificationCompat.BigTextStyle().bigText(alertBody))
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setDefaults(NotificationCompat.DEFAULT_ALL)
            .setAutoCancel(true)
            .setContentIntent(pi)
            .build()

        nm.notify(UTILITY_ALERT_NOTIFICATION_ID, notification)
        if (prefs.floatingNotificationEnabled) {
            FloatingNotificationOverlay.show(
                context = appContext,
                title = "宿舍余额低价预警",
                body = alertBody,
                accentColor = android.graphics.Color.parseColor("#FF9500"),
                targetTab = MainActivity.TAB_LIFE
            )
        }
        prefs.lastUtilityAlertMillis = nowMs
    }

    /**
     * Schedules the nearest upcoming exam reminder via AlarmManager:
     * 1. Day before exam at 20:00
     * 2. 45 minutes before exam start
     * Automatically chains to the next exam reminder after firing.
     */
    fun scheduleNextExamReminder(context: Context) {
        val appContext = context.applicationContext
        val prefs = AppPreferences(appContext)
        val alarmManager = appContext.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        if (!prefs.examReminderEnabled) {
            alarmManager.cancel(buildExamReminderPendingIntent(appContext, "", ""))
            return
        }

        val now = LocalDateTime.now()
        val upcoming = ExamRepository(appContext).load().upcoming(now)
        if (upcoming.isEmpty()) {
            alarmManager.cancel(buildExamReminderPendingIntent(appContext, "", ""))
            return
        }

        data class ExamTrigger(val triggerAt: LocalDateTime, val title: String, val body: String)
        val triggers = mutableListOf<ExamTrigger>()
        for (exam in upcoming) {
            val startDt = exam.startDateTime() ?: continue
            val locationPart = buildString {
                if (exam.placeName.isNotBlank()) append(exam.placeName)
                if (exam.seatNo.isNotBlank()) {
                    if (isNotEmpty()) append(" · ")
                    append("座位 ${exam.seatNo}")
                }
            }.ifBlank { "考场待定" }

            val eveAt = startDt.toLocalDate().minusDays(1).atTime(20, 0)
            if (eveAt.isAfter(now)) {
                triggers.add(
                    ExamTrigger(
                        triggerAt = eveAt,
                        title = "明日考试提醒 · ${exam.courseName}",
                        body = "明天 ${exam.timeRangeLabel()} · $locationPart"
                    )
                )
            }
            val pre45 = startDt.minusMinutes(45)
            if (pre45.isAfter(now)) {
                triggers.add(
                    ExamTrigger(
                        triggerAt = pre45,
                        title = "考前 45 分钟 · ${exam.courseName}",
                        body = "今日 ${exam.timeRangeLabel()} · $locationPart"
                    )
                )
            }
        }

        val next = triggers.minByOrNull { it.triggerAt }
        if (next == null) {
            alarmManager.cancel(buildExamReminderPendingIntent(appContext, "", ""))
            return
        }

        val pi = buildExamReminderPendingIntent(appContext, next.title, next.body)
        val triggerMillis = next.triggerAt.atZone(ZoneId.systemDefault()).toInstant().toEpochMilli()
        val canExact = Build.VERSION.SDK_INT < Build.VERSION_CODES.S || alarmManager.canScheduleExactAlarms()
        runCatching {
            if (canExact) {
                alarmManager.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerMillis, pi)
            } else {
                alarmManager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerMillis, pi)
            }
        }.onFailure {
            runCatching { alarmManager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerMillis, pi) }
        }
    }

    fun handleExamReminderAlarm(context: Context, intent: Intent) {
        val appContext = context.applicationContext
        val prefs = AppPreferences(appContext)
        if (prefs.examReminderEnabled && hasNotificationPermission(appContext)) {
            val title = intent.getStringExtra(EXTRA_EXAM_TITLE).orEmpty().ifBlank { "考试提醒" }
            val body = intent.getStringExtra(EXTRA_EXAM_BODY).orEmpty()
            val nm = appContext.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                val ch = NotificationChannel(
                    EXAM_ALERT_CHANNEL_ID,
                    "考前提醒",
                    NotificationManager.IMPORTANCE_HIGH
                ).apply {
                    description = "考前一天 20:00 与考前 45 分钟提醒考场与座位号"
                }
                nm.createNotificationChannel(ch)
            }
            val openIntent = MainActivity.createOpenTabIntent(appContext, MainActivity.TAB_ACADEMIC, 0)
            val pi = PendingIntent.getActivity(
                appContext,
                2,
                openIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            val notification = NotificationCompat.Builder(appContext, EXAM_ALERT_CHANNEL_ID)
                .setSmallIcon(R.drawable.ic_stat_schedule)
                .setContentTitle(title)
                .setContentText(body)
                .setStyle(NotificationCompat.BigTextStyle().bigText(body))
                .setPriority(NotificationCompat.PRIORITY_HIGH)
                .setDefaults(NotificationCompat.DEFAULT_ALL)
                .setAutoCancel(true)
                .setContentIntent(pi)
                .build()
            nm.notify(EXAM_ALERT_NOTIFICATION_ID, notification)
            if (prefs.floatingNotificationEnabled) {
                FloatingNotificationOverlay.show(
                    context = appContext,
                    title = title,
                    body = body,
                    accentColor = android.graphics.Color.parseColor("#FF9500"),
                    targetTab = MainActivity.TAB_ACADEMIC,
                    academicSubTab = 0
                )
            }
        }
        scheduleNextExamReminder(appContext)
    }

    /**
     * Pushes a notification when background/manual sync detects newly published grades.
     * Caller ensures this is NOT invoked on the very first initial sync.
     */
    fun notifyNewGrades(context: Context, newLessons: List<GradeLesson>) {
        if (newLessons.isEmpty()) return
        val appContext = context.applicationContext
        val prefs = AppPreferences(appContext)
        if (!prefs.gradeAlertEnabled || !hasNotificationPermission(appContext)) return

        val nm = appContext.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val ch = NotificationChannel(
                GRADE_ALERT_CHANNEL_ID,
                "新出成绩提醒",
                NotificationManager.IMPORTANCE_HIGH
            ).apply {
                description = "教务系统发布新科目成绩时以横幅推送提醒"
            }
            nm.createNotificationChannel(ch)
        }

        val title = if (newLessons.size == 1) {
            "新出成绩 · ${newLessons.first().courseName}"
        } else {
            "新出 ${newLessons.size} 门科目成绩"
        }
        val body = newLessons.take(3).joinToString("、") { it.courseName } +
            if (newLessons.size > 3) " 等 ${newLessons.size} 门已出分，点此查看" else " 已出分，点此查看"

        val openIntent = MainActivity.createOpenTabIntent(appContext, MainActivity.TAB_ACADEMIC, 1)
        val pi = PendingIntent.getActivity(
            appContext,
            3,
            openIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        val notification = NotificationCompat.Builder(appContext, GRADE_ALERT_CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_stat_schedule)
            .setContentTitle(title)
            .setContentText(body)
            .setStyle(NotificationCompat.BigTextStyle().bigText(body))
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setDefaults(NotificationCompat.DEFAULT_ALL)
            .setAutoCancel(true)
            .setContentIntent(pi)
            .build()
        nm.notify(GRADE_ALERT_NOTIFICATION_ID, notification)
        if (prefs.floatingNotificationEnabled) {
            FloatingNotificationOverlay.show(
                context = appContext,
                title = title,
                body = body,
                accentColor = android.graphics.Color.parseColor("#34C759"),
                targetTab = MainActivity.TAB_ACADEMIC,
                academicSubTab = 1
            )
        }
    }

    /**
     * Schedules the next pre-class heads-up reminder (e.g. 15 minutes before class start)
     * strictly from local offline schedule. Chains automatically after each trigger.
     */
    fun scheduleNextClassReminder(context: Context) {
        val appContext = context.applicationContext
        val prefs = AppPreferences(appContext)
        val alarmManager = appContext.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        if (!prefs.classReminderEnabled) {
            alarmManager.cancel(buildClassReminderPendingIntent(appContext, "", "", ""))
            val nm = appContext.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            nm.cancel(CLASS_REMINDER_NOTIFICATION_ID)
            return
        }

        val schedule = runCatching { ScheduleRepository(appContext).loadSchedule().schedule }.getOrNull()
        if (schedule == null) {
            alarmManager.cancel(buildClassReminderPendingIntent(appContext, "", "", ""))
            return
        }

        val now = LocalDateTime.now()
        val leadMinutes = prefs.classReminderLeadMinutes.toLong()
        val today = now.toLocalDate()
        val hmFormatter = DateTimeFormatter.ofPattern("HH:mm")

        var nextEvent: CourseEvent? = null
        var nextTrigger: LocalDateTime? = null
        for (dayOffset in 0L..7L) {
            val dayEvents = schedule.eventsOn(today.plusDays(dayOffset)).sortedBy { it.start }
            for (ev in dayEvents) {
                val triggerAt = ev.start.minusMinutes(leadMinutes)
                if (triggerAt.isAfter(now)) {
                    nextEvent = ev
                    nextTrigger = triggerAt
                    break
                }
            }
            if (nextEvent != null) break
        }

        if (nextEvent == null || nextTrigger == null) {
            alarmManager.cancel(buildClassReminderPendingIntent(appContext, "", "", ""))
            return
        }

        val roomLabel = nextEvent.room.ifBlank { "教室待定" }
        val title = "上课提醒 · ${nextEvent.title}"
        val body = "${nextEvent.start.format(hmFormatter)} 开课（${leadMinutes} 分钟后）· $roomLabel"
        val key = "${nextEvent.start}|${nextEvent.title}"
        val pi = buildClassReminderPendingIntent(appContext, title, body, key)

        val triggerMillis = nextTrigger.atZone(ZoneId.systemDefault()).toInstant().toEpochMilli()
        val canExact = Build.VERSION.SDK_INT < Build.VERSION_CODES.S || alarmManager.canScheduleExactAlarms()
        runCatching {
            if (canExact) {
                alarmManager.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerMillis, pi)
            } else {
                alarmManager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerMillis, pi)
            }
        }.onFailure {
            runCatching { alarmManager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerMillis, pi) }
        }
    }

    fun handleClassReminderAlarm(context: Context, intent: Intent) {
        val appContext = context.applicationContext
        val prefs = AppPreferences(appContext)
        val key = intent.getStringExtra(EXTRA_CLASS_KEY).orEmpty()
        if (prefs.classReminderEnabled && (key.isBlank() || key != prefs.lastClassReminderKey)) {
            val title = intent.getStringExtra(EXTRA_CLASS_TITLE).orEmpty().ifBlank { "上课提醒" }
            val body = intent.getStringExtra(EXTRA_CLASS_BODY).orEmpty()
            if (key.isNotBlank()) {
                prefs.lastClassReminderKey = key
            }

            if (hasNotificationPermission(appContext)) {
                val nm = appContext.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    val ch = NotificationChannel(
                        CLASS_REMINDER_CHANNEL_ID,
                        "上课提醒",
                        NotificationManager.IMPORTANCE_HIGH
                    ).apply {
                        description = "上课前按设定时间提前以横幅与悬浮窗提醒教室和开课时间"
                    }
                    nm.createNotificationChannel(ch)
                }
                val openIntent = MainActivity.createOpenTabIntent(appContext, MainActivity.TAB_SCHEDULE)
                val pi = PendingIntent.getActivity(
                    appContext,
                    4,
                    openIntent,
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
                )
                val notification = NotificationCompat.Builder(appContext, CLASS_REMINDER_CHANNEL_ID)
                    .setSmallIcon(R.drawable.ic_stat_schedule)
                    .setContentTitle(title)
                    .setContentText(body)
                    .setStyle(NotificationCompat.BigTextStyle().bigText(body))
                    .setPriority(NotificationCompat.PRIORITY_HIGH)
                    .setDefaults(NotificationCompat.DEFAULT_ALL)
                    .setCategory(NotificationCompat.CATEGORY_REMINDER)
                    .setAutoCancel(true)
                    .setContentIntent(pi)
                    .build()
                nm.notify(CLASS_REMINDER_NOTIFICATION_ID, notification)
            }

            if (prefs.floatingNotificationEnabled) {
                FloatingNotificationOverlay.show(
                    context = appContext,
                    title = title,
                    body = body,
                    accentColor = android.graphics.Color.parseColor("#007AFF"),
                    targetTab = MainActivity.TAB_SCHEDULE
                )
            }
        }
        scheduleNextClassReminder(appContext)
    }

    private fun buildClassReminderPendingIntent(
        context: Context,
        title: String,
        body: String,
        key: String
    ): PendingIntent {
        val intent = Intent(context, ClassAutomationReceiver::class.java).apply {
            action = ACTION_CLASS_REMINDER
            putExtra(EXTRA_CLASS_TITLE, title)
            putExtra(EXTRA_CLASS_BODY, body)
            putExtra(EXTRA_CLASS_KEY, key)
        }
        return PendingIntent.getBroadcast(
            context,
            REQ_CLASS_REMINDER_ALARM,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
    }

    private fun buildExamReminderPendingIntent(context: Context, title: String, body: String): PendingIntent {
        val intent = Intent(context, ClassAutomationReceiver::class.java).apply {
            action = ACTION_EXAM_REMINDER
            putExtra(EXTRA_EXAM_TITLE, title)
            putExtra(EXTRA_EXAM_BODY, body)
        }
        return PendingIntent.getBroadcast(
            context,
            REQ_EXAM_REMINDER_ALARM,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
    }

    private fun computeNextWakeTime(
        now: LocalDateTime,
        events: List<CourseEvent>,
        autoMute: Boolean,
        ongoingStatus: Boolean,
        activeClass: CourseEvent?,
        preClass: CourseEvent?
    ): LocalDateTime? {
        val candidates = mutableListOf<LocalDateTime>()

        // During active or pre-class window, refresh progress bar every 5 minutes
        // (native Chronometer already ticks the countdown clock every second at zero CPU cost!)
        if (ongoingStatus && (activeClass != null || preClass != null)) {
            candidates.add(now.plusMinutes(5).withSecond(2).withNano(0))
        }

        for (event in events) {
            if (ongoingStatus) {
                val preStart = event.start.minusMinutes(15)
                if (preStart.isAfter(now)) candidates.add(preStart)
            }
            if (autoMute || ongoingStatus) {
                if (event.start.isAfter(now)) candidates.add(event.start)
                if (event.end.isAfter(now)) candidates.add(event.end)
            }
        }

        // Fallback next morning wake at 00:05 to schedule tomorrow's classes
        candidates.add(now.toLocalDate().plusDays(1).atTime(0, 5))

        return candidates.minOrNull()
    }

    private fun scheduleExactOrIdleAlarm(context: Context, triggerTime: LocalDateTime) {
        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val triggerMillis = triggerTime.atZone(ZoneId.systemDefault()).toInstant().toEpochMilli()
        val pendingIntent = buildAlarmPendingIntent(context)

        val canExact = Build.VERSION.SDK_INT < Build.VERSION_CODES.S || alarmManager.canScheduleExactAlarms()
        runCatching {
            if (canExact) {
                alarmManager.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerMillis, pendingIntent)
            } else {
                alarmManager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerMillis, pendingIntent)
            }
        }.onFailure {
            runCatching {
                alarmManager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerMillis, pendingIntent)
            }
        }
    }

    private fun cancelNextAlarm(context: Context) {
        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        alarmManager.cancel(buildAlarmPendingIntent(context))
    }

    private fun buildAlarmPendingIntent(context: Context): PendingIntent {
        val intent = Intent(context, ClassAutomationReceiver::class.java).apply {
            action = ACTION_AUTOMATION_TICK
        }
        return PendingIntent.getBroadcast(
            context,
            REQ_AUTOMATION_ALARM,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
    }
}
