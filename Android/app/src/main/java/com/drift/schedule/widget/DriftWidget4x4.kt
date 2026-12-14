package com.drift.schedule.widget

import android.content.Context
import android.content.res.Configuration
import androidx.compose.runtime.Composable
import androidx.compose.ui.unit.DpSize
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.datastore.preferences.core.Preferences
import androidx.glance.ColorFilter
import androidx.glance.GlanceId
import androidx.glance.GlanceModifier
import androidx.glance.Image
import androidx.glance.ImageProvider
import androidx.glance.LocalContext
import androidx.glance.LocalSize
import androidx.glance.action.ActionParameters
import androidx.glance.action.actionParametersOf
import androidx.glance.appwidget.action.actionStartActivity
import androidx.glance.action.clickable
import androidx.glance.appwidget.GlanceAppWidget
import androidx.glance.appwidget.GlanceAppWidgetReceiver
import androidx.glance.appwidget.SizeMode
import androidx.glance.appwidget.action.ActionCallback
import androidx.glance.appwidget.action.actionRunCallback
import androidx.glance.appwidget.appWidgetBackground
import androidx.glance.appwidget.cornerRadius
import androidx.glance.appwidget.lazy.LazyColumn
import androidx.glance.appwidget.lazy.items
import androidx.glance.appwidget.provideContent
import androidx.glance.appwidget.state.updateAppWidgetState
import androidx.glance.background
import androidx.glance.currentState
import androidx.glance.layout.Alignment
import androidx.glance.layout.Box
import androidx.glance.layout.Column
import androidx.glance.layout.ContentScale
import androidx.glance.layout.Row
import androidx.glance.layout.Spacer
import androidx.glance.layout.fillMaxSize
import androidx.glance.layout.fillMaxWidth
import androidx.glance.layout.height
import androidx.glance.layout.padding
import androidx.glance.layout.size
import androidx.glance.layout.width
import androidx.glance.state.GlanceStateDefinition
import androidx.glance.state.PreferencesGlanceStateDefinition
import androidx.glance.text.FontWeight
import androidx.glance.text.Text
import androidx.glance.text.TextStyle
import com.drift.schedule.MainActivity
import com.drift.schedule.R
import com.drift.schedule.data.AppPreferences
import com.drift.schedule.data.CourseEvent
import com.drift.schedule.data.CourseNoteRepository
import com.drift.schedule.data.CourseNotesSnapshot
import com.drift.schedule.data.ParsedSchedule
import com.drift.schedule.data.ScheduleRepository
import com.drift.schedule.data.weekdayChinese
import java.time.LocalDateTime

/**
 * 4x4 Full Overview Widget:
 * - Persists per-instance `dayOffset` via PreferencesGlanceStateDefinition
 * - Top bar supports `<` / date tap (reset to today) / `>` day navigation
 * - Scrollable Glance LazyColumn showing ALL courses + 1-line note summary + next day first-class footer
 */
class DriftWidget4x4 : GlanceAppWidget() {

    override val stateDefinition: GlanceStateDefinition<*> = PreferencesGlanceStateDefinition

    override val sizeMode: SizeMode = SizeMode.Responsive(
        setOf(
            DpSize(160.dp, 140.dp),
            DpSize(220.dp, 200.dp),
            DpSize(280.dp, 260.dp),
            DpSize(340.dp, 320.dp),
            DpSize(380.dp, 380.dp)
        )
    )

    override suspend fun provideGlance(context: Context, id: GlanceId) {
        val repo = ScheduleRepository(context)
        val selfCached = repo.loadSchedule(ScheduleRepository.SOURCE_SELF)
        val partnerCached = if (repo.hasPartnerSchedule()) repo.loadSchedule(ScheduleRepository.SOURCE_PARTNER) else null
        val notes = CourseNoteRepository(context).loadAll()
        val appPrefs = AppPreferences(context)
        val liquidGlassEnabled = appPrefs.liquidGlassEnabled
        val partnerInitial = appPrefs.partnerNickname.trim().take(1).ifBlank { "搭" }
        val now = LocalDateTime.now()

        provideContent {
            val prefs = currentState<Preferences>()
            val dayOffset = prefs[WidgetDayStateKeys.DAY_OFFSET] ?: 0
            val source = prefs[WidgetDayStateKeys.SCHEDULE_SOURCE] ?: ScheduleRepository.SOURCE_SELF
            val canFlip = source == ScheduleRepository.SOURCE_FLIP && partnerCached != null
            val isPartner = if (canFlip) {
                prefs[WidgetDayStateKeys.SHOWING_PARTNER] ?: false
            } else {
                source == ScheduleRepository.SOURCE_PARTNER && partnerCached != null
            }
            val activeSchedule = if (isPartner) partnerCached!!.schedule else selfCached.schedule
            DriftWidget4x4Content(
                schedule = activeSchedule,
                notes = notes,
                now = now,
                dayOffset = dayOffset,
                isPartner = isPartner,
                canFlip = canFlip,
                partnerInitial = partnerInitial,
                liquidGlassEnabled = liquidGlassEnabled
            )
        }
    }
}

class ShiftDay4x4Action : ActionCallback {
    override suspend fun onAction(
        context: Context,
        glanceId: GlanceId,
        parameters: ActionParameters
    ) {
        val delta = parameters[WidgetDayStateKeys.PARAM_DELTA] ?: 0
        updateAppWidgetState(context, PreferencesGlanceStateDefinition, glanceId) { prefs ->
            prefs.toMutablePreferences().apply {
                val current = this[WidgetDayStateKeys.DAY_OFFSET] ?: 0
                this[WidgetDayStateKeys.DAY_OFFSET] = (current + delta).coerceIn(-30, 30)
            }
        }
        DriftWidget4x4().update(context, glanceId)
    }
}

class ResetDay4x4Action : ActionCallback {
    override suspend fun onAction(
        context: Context,
        glanceId: GlanceId,
        parameters: ActionParameters
    ) {
        updateAppWidgetState(context, PreferencesGlanceStateDefinition, glanceId) { prefs ->
            prefs.toMutablePreferences().apply {
                this[WidgetDayStateKeys.DAY_OFFSET] = 0
            }
        }
        DriftWidget4x4().update(context, glanceId)
    }
}

class TogglePartner4x4Action : ActionCallback {
    override suspend fun onAction(
        context: Context,
        glanceId: GlanceId,
        parameters: ActionParameters
    ) {
        updateAppWidgetState(context, PreferencesGlanceStateDefinition, glanceId) { prefs ->
            prefs.toMutablePreferences().apply {
                val cur = this[WidgetDayStateKeys.SHOWING_PARTNER] ?: false
                this[WidgetDayStateKeys.SHOWING_PARTNER] = !cur
            }
        }
        DriftWidget4x4().update(context, glanceId)
    }
}

class DriftWidget4x4Receiver : GlanceAppWidgetReceiver() {
    override val glanceAppWidget: GlanceAppWidget = DriftWidget4x4()

    override fun onEnabled(context: Context) {
        super.onEnabled(context)
        WidgetRefreshScheduler.scheduleDailyFallback(context)
        WidgetRefreshScheduler.scheduleDailyEarlyMorningSync(context)
        WidgetRefreshScheduler.scheduleNextTransition(context)
    }
}

@Composable
private fun DriftWidget4x4Content(
    schedule: ParsedSchedule,
    notes: CourseNotesSnapshot,
    now: LocalDateTime,
    dayOffset: Int,
    isPartner: Boolean,
    canFlip: Boolean,
    partnerInitial: String,
    liquidGlassEnabled: Boolean
) {
    val context = LocalContext.current
    val size = LocalSize.current
    val isDark = (context.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK) ==
        Configuration.UI_MODE_NIGHT_YES
    val cornerRadius = LiquidGlassRenderer.resolveCornerRadiusDp(context)

    val bgBitmap = LiquidGlassRenderer.renderGlassBackground(
        context = context,
        widthDp = size.width.value,
        heightDp = size.height.value,
        cornerRadiusDp = cornerRadius.value,
        isDark = isDark,
        liquidGlassEnabled = liquidGlassEnabled
    )

    val today = now.toLocalDate()
    val displayDate = today.plusDays(dayOffset.toLong())
    val isViewingToday = dayOffset == 0
    val dayCourses = schedule.eventsOn(displayDate)
    val nextDayFirst: CourseEvent? = schedule.eventsOn(displayDate.plusDays(1)).firstOrNull()
    val weekNum = schedule.weekNumberAt(displayDate)

    val statusText = if (isViewingToday) {
        val remainingCount = dayCourses.count { it.end.isAfter(now) }
        when {
            dayCourses.isEmpty() -> "今日无课"
            remainingCount == 0 -> "已结课"
            else -> "余 $remainingCount/${dayCourses.size} 节"
        }
    } else {
        if (dayCourses.isEmpty()) "无课" else "共 ${dayCourses.size} 节"
    }

    val focusCourse = if (isViewingToday) {
        dayCourses.firstOrNull { !it.start.isAfter(now) && it.end.isAfter(now) }
            ?: dayCourses.firstOrNull { it.end.isAfter(now) }
    } else {
        null
    }

    Box(
        modifier = GlanceModifier
            .fillMaxSize()
            .appWidgetBackground()
            .cornerRadius(cornerRadius)
            .clickable(actionStartActivity(MainActivity.createOpenTabIntent(context, MainActivity.TAB_SCHEDULE)))
    ) {
        Image(
            provider = ImageProvider(bgBitmap),
            contentDescription = null,
            contentScale = ContentScale.FillBounds,
            modifier = GlanceModifier.fillMaxSize()
        )

        Column(
            modifier = GlanceModifier
                .fillMaxSize()
                .padding(horizontal = 13.dp, vertical = 11.dp)
        ) {
            // Header Row: < [Date · Week (tap to reset)] >  Status  [Refresh]
            Row(
                modifier = GlanceModifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically
            ) {
                Box(
                    modifier = GlanceModifier
                        .size(22.dp)
                        .cornerRadius(11.dp)
                        .background(IosWidgetColors.refreshChipBg)
                        .clickable(
                            actionRunCallback<ShiftDay4x4Action>(
                                actionParametersOf(WidgetDayStateKeys.PARAM_DELTA to -1)
                            )
                        ),
                    contentAlignment = Alignment.Center
                ) {
                    Text(
                        text = "‹",
                        style = TextStyle(
                            color = IosWidgetColors.primary,
                            fontSize = 14.sp,
                            fontWeight = FontWeight.Bold
                        )
                    )
                }

                Spacer(modifier = GlanceModifier.width(5.dp))

                val partnerTag = if (isPartner) "TA · " else ""
                val prefix = when (dayOffset) {
                    0 -> ""
                    -1 -> "昨天 · "
                    1 -> "明天 · "
                    else -> "${if (dayOffset > 0) "+" else ""}${dayOffset}天 · "
                }
                val weekSuffix = if (weekNum > 0) " · 第${weekNum}周" else ""
                Text(
                    text = "${partnerTag}${prefix}${displayDate.monthValue}月${displayDate.dayOfMonth}日 周${weekdayChinese(displayDate.dayOfWeek)}$weekSuffix",
                    style = TextStyle(
                        color = if (dayOffset != 0) IosWidgetColors.accent else IosWidgetColors.primary,
                        fontSize = 11.sp,
                        fontWeight = FontWeight.Bold
                    ),
                    maxLines = 1,
                    modifier = GlanceModifier
                        .defaultWeight()
                        .clickable(actionRunCallback<ResetDay4x4Action>())
                )

                Spacer(modifier = GlanceModifier.width(4.dp))

                Box(
                    modifier = GlanceModifier
                        .size(22.dp)
                        .cornerRadius(11.dp)
                        .background(IosWidgetColors.refreshChipBg)
                        .clickable(
                            actionRunCallback<ShiftDay4x4Action>(
                                actionParametersOf(WidgetDayStateKeys.PARAM_DELTA to 1)
                            )
                        ),
                    contentAlignment = Alignment.Center
                ) {
                    Text(
                        text = "›",
                        style = TextStyle(
                            color = IosWidgetColors.primary,
                            fontSize = 14.sp,
                            fontWeight = FontWeight.Bold
                        )
                    )
                }

                Spacer(modifier = GlanceModifier.width(5.dp))

                Text(
                    text = statusText,
                    style = TextStyle(
                        color = IosWidgetColors.secondary,
                        fontSize = 9.sp
                    ),
                    maxLines = 1
                )

                if (canFlip) {
                    Spacer(modifier = GlanceModifier.width(4.dp))
                    val badgeBg = if (isPartner) androidx.glance.unit.ColorProvider(androidx.compose.ui.graphics.Color(0xFF30B0C7)) else androidx.glance.unit.ColorProvider(androidx.compose.ui.graphics.Color(0xFF007AFF))
                    Box(
                        modifier = GlanceModifier
                            .size(20.dp)
                            .cornerRadius(10.dp)
                            .background(badgeBg)
                            .clickable(actionRunCallback<TogglePartner4x4Action>()),
                        contentAlignment = Alignment.Center
                    ) {
                        Text(
                            text = if (isPartner) partnerInitial else "我",
                            style = TextStyle(
                                color = androidx.glance.unit.ColorProvider(androidx.compose.ui.graphics.Color.White),
                                fontSize = 10.sp,
                                fontWeight = FontWeight.Bold
                            ),
                            maxLines = 1
                        )
                    }
                }

                Spacer(modifier = GlanceModifier.width(5.dp))

                Box(
                    modifier = GlanceModifier
                        .size(22.dp)
                        .cornerRadius(11.dp)
                        .background(IosWidgetColors.refreshChipBg)
                        .clickable(actionRunCallback<RefreshWidgetAction>()),
                    contentAlignment = Alignment.Center
                ) {
                    Image(
                        provider = ImageProvider(R.drawable.ic_widget_refresh),
                        contentDescription = "刷新小组件",
                        colorFilter = ColorFilter.tint(IosWidgetColors.secondary),
                        modifier = GlanceModifier.size(12.dp)
                    )
                }
            }

            Spacer(modifier = GlanceModifier.height(8.dp))

            // Scrollable full-day course list
            if (dayCourses.isEmpty()) {
                Column(
                    modifier = GlanceModifier
                        .fillMaxWidth()
                        .defaultWeight(),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Text(
                        text = if (isViewingToday) "今日无课，好好休息" else "当日无课，好好休息",
                        style = TextStyle(
                            color = IosWidgetColors.primary,
                            fontSize = 15.sp,
                            fontWeight = FontWeight.Bold
                        ),
                        maxLines = 1
                    )
                    Spacer(modifier = GlanceModifier.height(4.dp))
                    Text(
                        text = if (dayOffset != 0) "轻点顶部日期回到今天" else "留一点时间，给自己。",
                        style = TextStyle(
                            color = IosWidgetColors.secondary,
                            fontSize = 11.sp
                        ),
                        maxLines = 1
                    )
                }
            } else {
                LazyColumn(
                    modifier = GlanceModifier
                        .fillMaxWidth()
                        .defaultWeight()
                ) {
                    items(dayCourses) { course ->
                        val isFocus = course == focusCourse
                        val isFinished = isViewingToday && !course.end.isAfter(now)
                        Column(
                            modifier = GlanceModifier
                                .fillMaxWidth()
                                .padding(bottom = 4.dp)
                        ) {
                            WidgetCourseRow(
                                course = course,
                                isFocus = isFocus,
                                isTomorrow = !isViewingToday,
                                now = now,
                                compact = false,
                                isFinished = isFinished,
                                noteText = notes.resolveFor(course)?.text
                            )
                        }
                    }
                }
            }

            Spacer(modifier = GlanceModifier.height(6.dp))

            // Compact Next-Day First-Class Preview Footer
            Row(
                modifier = GlanceModifier
                    .fillMaxWidth()
                    .cornerRadius(9.dp)
                    .background(IosWidgetColors.focusRowBg)
                    .padding(horizontal = 9.dp, vertical = 6.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                Text(
                    text = if (isViewingToday) "明日首节" else "次日首节",
                    style = TextStyle(
                        color = IosWidgetColors.accent,
                        fontSize = 10.sp,
                        fontWeight = FontWeight.Bold
                    ),
                    maxLines = 1
                )
                Spacer(modifier = GlanceModifier.width(7.dp))
                val previewText = if (nextDayFirst == null) {
                    "无课，好好休息"
                } else {
                    val roomPart = if (nextDayFirst.room.isNotBlank()) " · ${nextDayFirst.room}" else ""
                    "${nextDayFirst.timeRangeLabel().substringBefore("-")} ${nextDayFirst.title}$roomPart"
                }
                Text(
                    text = previewText,
                    style = TextStyle(
                        color = IosWidgetColors.secondary,
                        fontSize = 10.sp
                    ),
                    maxLines = 1,
                    modifier = GlanceModifier.defaultWeight()
                )
            }
        }
    }
}
