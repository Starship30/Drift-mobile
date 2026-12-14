package com.drift.schedule.widget

import android.content.Context
import android.content.res.Configuration
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.DpSize
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.datastore.preferences.core.Preferences
import androidx.datastore.preferences.core.booleanPreferencesKey
import androidx.datastore.preferences.core.intPreferencesKey
import androidx.datastore.preferences.core.stringPreferencesKey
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
import androidx.glance.appwidget.SizeMode
import androidx.glance.appwidget.action.ActionCallback
import androidx.glance.appwidget.action.actionRunCallback
import androidx.glance.appwidget.appWidgetBackground
import androidx.glance.appwidget.cornerRadius
import androidx.glance.appwidget.provideContent
import androidx.glance.appwidget.state.updateAppWidgetState
import androidx.glance.background
import androidx.glance.color.ColorProvider as DayNightColorProvider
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
import androidx.glance.unit.ColorProvider
import com.drift.schedule.MainActivity
import com.drift.schedule.R
import com.drift.schedule.data.AppPreferences
import com.drift.schedule.data.CachedSchedule
import com.drift.schedule.data.CourseEvent
import com.drift.schedule.data.CourseNoteRepository
import com.drift.schedule.data.CourseNotesSnapshot
import com.drift.schedule.data.ScheduleRepository
import com.drift.schedule.data.WidgetDayView
import com.drift.schedule.data.computeWidgetView
import com.drift.schedule.data.weekdayChinese
import java.time.LocalDateTime
import java.time.temporal.ChronoUnit

internal object IosWidgetColors {
    val primary = DayNightColorProvider(day = Color(0xFF000000), night = Color(0xFFFFFFFF))
    val secondary = DayNightColorProvider(day = Color(0xFF6C6C70), night = Color(0xFF98989F))
    val tertiary = DayNightColorProvider(day = Color(0xFF8E8E93), night = Color(0xFF636366))
    val accent = DayNightColorProvider(day = Color(0xFF007AFF), night = Color(0xFF0A84FF))
    val focusRowBg = DayNightColorProvider(day = Color(0x0D000000), night = Color(0x17FFFFFF))
    val mutedBar = DayNightColorProvider(day = Color(0x33000000), night = Color(0x38FFFFFF))
    val refreshChipBg = DayNightColorProvider(day = Color(0x0D000000), night = Color(0x18FFFFFF))
}

internal object WidgetDayStateKeys {
    val DAY_OFFSET = intPreferencesKey("day_offset")
    val SCHEDULE_SOURCE = stringPreferencesKey("schedule_source")
    val SHOWING_PARTNER = booleanPreferencesKey("showing_partner")
    val PARAM_DELTA = ActionParameters.Key<Int>("delta")
}

/**
 * 4x2 Standard Widget:
 * - Persists per-instance `dayOffset` via PreferencesGlanceStateDefinition
 * - Top bar supports `<` / date tap (reset to today) / `>` day switching
 * - Shows up to 3 courses (+N 节 overflow) with 1-line course note summaries
 */
class DriftScheduleWidget : GlanceAppWidget() {

    override val stateDefinition: GlanceStateDefinition<*> = PreferencesGlanceStateDefinition

    override val sizeMode: SizeMode = SizeMode.Responsive(
        setOf(
            DpSize(140.dp, 95.dp),
            DpSize(220.dp, 110.dp),
            DpSize(280.dp, 145.dp),
            DpSize(340.dp, 190.dp),
            DpSize(360.dp, 270.dp)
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
            val activeCached = if (isPartner) partnerCached!! else selfCached
            DriftWidget4x2Content(
                cached = activeCached,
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

class RefreshWidgetAction : ActionCallback {
    override suspend fun onAction(
        context: Context,
        glanceId: GlanceId,
        parameters: ActionParameters
    ) {
        WidgetRefreshScheduler.refreshNowAndScheduleNext(context)
    }
}

class ShiftDay4x2Action : ActionCallback {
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
        DriftScheduleWidget().update(context, glanceId)
    }
}

class ResetDay4x2Action : ActionCallback {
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
        DriftScheduleWidget().update(context, glanceId)
    }
}

/** In-place partner flip on desktop widget: preserves `DAY_OFFSET` without opening the app. */
class TogglePartner4x2Action : ActionCallback {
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
        DriftScheduleWidget().update(context, glanceId)
    }
}

@Composable
private fun DriftWidget4x2Content(
    cached: CachedSchedule,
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

    val view: WidgetDayView = if (dayOffset == 0) {
        computeWidgetView(cached.schedule, now)
    } else {
        val targetDate = now.toLocalDate().plusDays(dayOffset.toLong())
        val targetCourses = cached.schedule.eventsOn(targetDate)
        val status = if (targetCourses.isEmpty()) "无课" else "共 ${targetCourses.size} 节"
        WidgetDayView(
            displayDate = targetDate,
            courses = targetCourses,
            isTomorrow = dayOffset != 0,
            weekNumber = cached.schedule.weekNumberAt(targetDate),
            statusText = status
        )
    }

    val compact = size.height < 135.dp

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
                .padding(
                    horizontal = 13.dp,
                    vertical = if (compact) 8.dp else 10.dp
                )
        ) {
            // Header Row: < [Date · Week (tap to reset today)] >  Status  [Refresh]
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
                            actionRunCallback<ShiftDay4x2Action>(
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
                val prefix = when {
                    dayOffset == 0 && view.isTomorrow -> "明日预告 · "
                    dayOffset == -1 -> "昨天 · "
                    dayOffset == 1 -> "明天 · "
                    dayOffset != 0 -> "${if (dayOffset > 0) "+" else ""}${dayOffset}天 · "
                    else -> ""
                }
                val weekSuffix = if (view.weekNumber > 0) " · 第${view.weekNumber}周" else ""
                val titleText = "${partnerTag}${prefix}${view.displayDate.monthValue}月${view.displayDate.dayOfMonth}日 周${weekdayChinese(view.displayDate.dayOfWeek)}$weekSuffix"

                Text(
                    text = titleText,
                    style = TextStyle(
                        color = if (dayOffset != 0) IosWidgetColors.accent else IosWidgetColors.primary,
                        fontSize = 11.sp,
                        fontWeight = FontWeight.Bold
                    ),
                    maxLines = 1,
                    modifier = GlanceModifier
                        .defaultWeight()
                        .clickable(actionRunCallback<ResetDay4x2Action>())
                )

                Spacer(modifier = GlanceModifier.width(4.dp))

                Box(
                    modifier = GlanceModifier
                        .size(22.dp)
                        .cornerRadius(11.dp)
                        .background(IosWidgetColors.refreshChipBg)
                        .clickable(
                            actionRunCallback<ShiftDay4x2Action>(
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
                    text = view.statusText,
                    style = TextStyle(
                        color = IosWidgetColors.secondary,
                        fontSize = 9.sp
                    ),
                    maxLines = 1
                )

                if (canFlip) {
                    Spacer(modifier = GlanceModifier.width(4.dp))
                    val badgeBg = if (isPartner) androidx.glance.unit.ColorProvider(Color(0xFF30B0C7)) else androidx.glance.unit.ColorProvider(Color(0xFF007AFF))
                    Box(
                        modifier = GlanceModifier
                            .size(20.dp)
                            .cornerRadius(10.dp)
                            .background(badgeBg)
                            .clickable(actionRunCallback<TogglePartner4x2Action>()),
                        contentAlignment = Alignment.Center
                    ) {
                        Text(
                            text = if (isPartner) partnerInitial else "我",
                            style = TextStyle(
                                color = androidx.glance.unit.ColorProvider(Color.White),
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

            Spacer(modifier = GlanceModifier.height(if (compact) 4.dp else 6.dp))

            val courses = view.courses
            val maxVisible = when {
                size.height < 120.dp -> 2
                size.height < 185.dp -> 3
                size.height < 250.dp -> 5
                else -> 7
            }

            if (courses.isEmpty()) {
                Column(
                    modifier = GlanceModifier
                        .fillMaxWidth()
                        .defaultWeight(),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Text(
                        text = if (dayOffset == 0) "明日也无课，好好休息" else "当日无课，好好休息",
                        style = TextStyle(
                            color = IosWidgetColors.primary,
                            fontSize = 14.sp,
                            fontWeight = FontWeight.Bold
                        ),
                        maxLines = 1
                    )
                    Spacer(modifier = GlanceModifier.height(3.dp))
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
                val isShowingToday = dayOffset == 0 && !view.isTomorrow
                val focusCourse = if (isShowingToday) {
                    courses.firstOrNull { !it.start.isAfter(now) && it.end.isAfter(now) } ?: courses.first()
                } else {
                    courses.first()
                }

                Column(
                    modifier = GlanceModifier
                        .fillMaxWidth()
                        .defaultWeight()
                ) {
                    courses.take(maxVisible).forEachIndexed { index, course ->
                        val isFocus = course == focusCourse && isShowingToday
                        WidgetCourseRow(
                            course = course,
                            isFocus = isFocus,
                            isTomorrow = !isShowingToday,
                            now = now,
                            compact = compact,
                            noteText = notes.resolveFor(course)?.text
                        )
                        if (index < minOf(courses.size, maxVisible) - 1) {
                            Spacer(modifier = GlanceModifier.height(if (compact) 2.dp else 3.dp))
                        }
                    }
                }
            }

            val extraCount = (courses.size - maxVisible).coerceAtLeast(0)
            if (extraCount > 0 || cached.isDemo) {
                Row(
                    modifier = GlanceModifier.fillMaxWidth(),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    if (extraCount > 0) {
                        Text(
                            text = "+$extraCount 节",
                            style = TextStyle(
                                color = IosWidgetColors.secondary,
                                fontSize = 9.sp,
                                fontWeight = FontWeight.Medium
                            ),
                            maxLines = 1
                        )
                    }
                    Spacer(modifier = GlanceModifier.defaultWeight())
                    if (cached.isDemo) {
                        Text(
                            text = "示例数据",
                            style = TextStyle(
                                color = IosWidgetColors.tertiary,
                                fontSize = 8.sp
                            ),
                            maxLines = 1
                        )
                    }
                }
            }
        }
    }
}

@Composable
internal fun WidgetCourseRow(
    course: CourseEvent,
    isFocus: Boolean,
    isTomorrow: Boolean,
    now: LocalDateTime,
    compact: Boolean,
    isFinished: Boolean = false,
    noteText: String? = null
) {
    val rowModifier = if (isFocus) {
        GlanceModifier
            .fillMaxWidth()
            .cornerRadius(9.dp)
            .background(IosWidgetColors.focusRowBg)
            .padding(horizontal = 6.dp, vertical = if (compact) 3.dp else 4.dp)
    } else {
        GlanceModifier
            .fillMaxWidth()
            .padding(horizontal = 6.dp, vertical = if (compact) 2.dp else 3.dp)
    }

    val barColor: ColorProvider = when {
        isFocus -> IosWidgetColors.accent
        isFinished -> IosWidgetColors.mutedBar
        else -> IosWidgetColors.secondary
    }

    Row(
        modifier = rowModifier,
        verticalAlignment = Alignment.CenterVertically
    ) {
        Box(
            modifier = GlanceModifier
                .width(3.dp)
                .height(if (compact) 22.dp else 25.dp)
                .cornerRadius(2.dp)
                .background(barColor)
        ) {}

        Spacer(modifier = GlanceModifier.width(7.dp))

        Column(modifier = GlanceModifier.width(66.dp)) {
            Text(
                text = course.timeRangeLabel(),
                style = TextStyle(
                    color = if (isFocus) IosWidgetColors.accent else if (isFinished) IosWidgetColors.tertiary else IosWidgetColors.secondary,
                    fontSize = 10.sp,
                    fontWeight = FontWeight.Bold
                ),
                maxLines = 1
            )
            Text(
                text = course.sectionLabel(),
                style = TextStyle(
                    color = IosWidgetColors.tertiary,
                    fontSize = 9.sp
                ),
                maxLines = 1
            )
        }

        Spacer(modifier = GlanceModifier.width(6.dp))

        Column(modifier = GlanceModifier.defaultWeight()) {
            Text(
                text = course.title,
                style = TextStyle(
                    color = if (isFinished) IosWidgetColors.secondary else IosWidgetColors.primary,
                    fontSize = 12.sp,
                    fontWeight = FontWeight.Bold
                ),
                maxLines = 1
            )
            val subLine = if (!noteText.isNullOrBlank()) {
                "${course.room.ifBlank { "待定" }} · 备注: $noteText"
            } else {
                course.room.ifBlank { "教室待定" }
            }
            Text(
                text = subLine,
                style = TextStyle(
                    color = if (!noteText.isNullOrBlank()) IosWidgetColors.accent else IosWidgetColors.secondary,
                    fontSize = 9.sp
                ),
                maxLines = 1
            )
        }

        if (isFocus && !isTomorrow) {
            Spacer(modifier = GlanceModifier.width(6.dp))
            val badgeText = if (!course.start.isAfter(now)) {
                "进行中"
            } else {
                val mins = maxOf(1L, ChronoUnit.MINUTES.between(now, course.start) + 1L)
                "${mins}分钟后"
            }
            Text(
                text = badgeText,
                style = TextStyle(
                    color = IosWidgetColors.accent,
                    fontSize = 9.sp,
                    fontWeight = FontWeight.Bold
                ),
                maxLines = 1
            )
        } else if (isFinished) {
            Spacer(modifier = GlanceModifier.width(6.dp))
            Text(
                text = "已结束",
                style = TextStyle(
                    color = IosWidgetColors.tertiary,
                    fontSize = 8.sp
                ),
                maxLines = 1
            )
        }
    }
}
