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
import androidx.glance.appwidget.action.actionRunCallback
import androidx.glance.appwidget.action.actionStartActivity
import androidx.glance.action.clickable
import androidx.glance.appwidget.GlanceAppWidget
import androidx.glance.appwidget.GlanceAppWidgetReceiver
import androidx.glance.appwidget.SizeMode
import androidx.glance.action.ActionParameters
import androidx.glance.appwidget.action.ActionCallback
import androidx.glance.appwidget.state.updateAppWidgetState
import androidx.glance.appwidget.appWidgetBackground
import androidx.glance.appwidget.cornerRadius
import androidx.glance.appwidget.provideContent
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
import com.drift.schedule.data.ScheduleRepository
import com.drift.schedule.data.WidgetDayView
import com.drift.schedule.data.computeWidgetView
import com.drift.schedule.data.weekdayChinese
import java.time.LocalDateTime
import java.time.temporal.ChronoUnit

/**
 * 2x2 Minimalist Widget: shows only the current ongoing or next upcoming course
 * (status, course name, time, room) + top-right refresh button.
 * Automatically switches to tomorrow's first class when today has no remaining classes.
 */
class DriftWidget2x2 : GlanceAppWidget() {

    override val stateDefinition: GlanceStateDefinition<*> = PreferencesGlanceStateDefinition

    override val sizeMode: SizeMode = SizeMode.Responsive(
        setOf(
            DpSize(90.dp, 90.dp),
            DpSize(120.dp, 120.dp),
            DpSize(160.dp, 160.dp),
            DpSize(220.dp, 140.dp),
            DpSize(220.dp, 220.dp)
        )
    )

    override suspend fun provideGlance(context: Context, id: GlanceId) {
        val repo = ScheduleRepository(context)
        val selfCached = repo.loadSchedule(ScheduleRepository.SOURCE_SELF)
        val partnerCached = if (repo.hasPartnerSchedule()) repo.loadSchedule(ScheduleRepository.SOURCE_PARTNER) else null
        val appPrefs = AppPreferences(context)
        val liquidGlassEnabled = appPrefs.liquidGlassEnabled
        val partnerInitial = appPrefs.partnerNickname.trim().take(1).ifBlank { "搭" }
        val now = LocalDateTime.now()

        provideContent {
            val prefs = currentState<Preferences>()
            val source = prefs[WidgetDayStateKeys.SCHEDULE_SOURCE] ?: ScheduleRepository.SOURCE_SELF
            val canFlip = source == ScheduleRepository.SOURCE_FLIP && partnerCached != null
            val isPartner = if (canFlip) {
                prefs[WidgetDayStateKeys.SHOWING_PARTNER] ?: false
            } else {
                source == ScheduleRepository.SOURCE_PARTNER && partnerCached != null
            }
            val activeCached = if (isPartner) partnerCached!! else selfCached
            val view = computeWidgetView(activeCached.schedule, now)
            DriftWidget2x2Content(
                view = view,
                now = now,
                isPartner = isPartner,
                canFlip = canFlip,
                partnerInitial = partnerInitial,
                liquidGlassEnabled = liquidGlassEnabled
            )
        }
    }
}

class TogglePartner2x2Action : ActionCallback {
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
        DriftWidget2x2().update(context, glanceId)
    }
}

class DriftWidget2x2Receiver : GlanceAppWidgetReceiver() {
    override val glanceAppWidget: GlanceAppWidget = DriftWidget2x2()

    override fun onEnabled(context: Context) {
        super.onEnabled(context)
        WidgetRefreshScheduler.scheduleDailyFallback(context)
        WidgetRefreshScheduler.scheduleDailyEarlyMorningSync(context)
        WidgetRefreshScheduler.scheduleNextTransition(context)
    }
}

@Composable
private fun DriftWidget2x2Content(
    view: WidgetDayView,
    now: LocalDateTime,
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

    val nextCourse = view.courses.firstOrNull { !it.start.isAfter(now) && it.end.isAfter(now) }
        ?: view.courses.firstOrNull()

    val baseStatus = when {
        nextCourse == null -> "无课"
        view.isTomorrow -> "明日首节"
        !nextCourse.start.isAfter(now) -> "进行中"
        else -> {
            val mins = maxOf(1L, ChronoUnit.MINUTES.between(now, nextCourse.start) + 1L)
            "${mins}分钟后"
        }
    }
    val statusText = if (isPartner) {
        "TA · 周${weekdayChinese(view.displayDate.dayOfWeek)} $baseStatus"
    } else {
        baseStatus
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
                .padding(13.dp)
        ) {
            // Top Row: Status + corner refresh icon
            Row(
                modifier = GlanceModifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically
            ) {
                Row(
                    modifier = GlanceModifier.defaultWeight(),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Box(
                        modifier = GlanceModifier
                            .size(6.dp)
                            .cornerRadius(3.dp)
                            .background(if (nextCourse != null) IosWidgetColors.accent else IosWidgetColors.tertiary)
                    ) {}
                    Spacer(modifier = GlanceModifier.width(5.dp))
                    Text(
                        text = statusText,
                        style = TextStyle(
                            color = if (nextCourse != null) IosWidgetColors.accent else IosWidgetColors.secondary,
                            fontSize = 11.sp,
                            fontWeight = FontWeight.Bold
                        ),
                        maxLines = 1
                    )
                }

                if (canFlip) {
                    val badgeBg = if (isPartner) androidx.glance.unit.ColorProvider(androidx.compose.ui.graphics.Color(0xFF30B0C7)) else androidx.glance.unit.ColorProvider(androidx.compose.ui.graphics.Color(0xFF007AFF))
                    Box(
                        modifier = GlanceModifier
                            .size(20.dp)
                            .cornerRadius(10.dp)
                            .background(badgeBg)
                            .clickable(actionRunCallback<TogglePartner2x2Action>()),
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
                    Spacer(modifier = GlanceModifier.width(4.dp))
                }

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

            Spacer(modifier = GlanceModifier.defaultWeight())

            if (nextCourse == null) {
                Text(
                    text = "明日也无课",
                    style = TextStyle(
                        color = IosWidgetColors.primary,
                        fontSize = 15.sp,
                        fontWeight = FontWeight.Bold
                    ),
                    maxLines = 1
                )
                Spacer(modifier = GlanceModifier.height(3.dp))
                Text(
                    text = "好好休息",
                    style = TextStyle(
                        color = IosWidgetColors.secondary,
                        fontSize = 11.sp
                    ),
                    maxLines = 1
                )
            } else {
                Text(
                    text = nextCourse.title,
                    style = TextStyle(
                        color = IosWidgetColors.primary,
                        fontSize = 15.sp,
                        fontWeight = FontWeight.Bold
                    ),
                    maxLines = 2
                )
                Spacer(modifier = GlanceModifier.height(6.dp))
                Text(
                    text = nextCourse.timeRangeLabel(),
                    style = TextStyle(
                        color = IosWidgetColors.accent,
                        fontSize = 11.sp,
                        fontWeight = FontWeight.Bold
                    ),
                    maxLines = 1
                )
                Spacer(modifier = GlanceModifier.height(2.dp))
                Text(
                    text = nextCourse.room.ifBlank { "教室待定" },
                    style = TextStyle(
                        color = IosWidgetColors.secondary,
                        fontSize = 11.sp
                    ),
                    maxLines = 1
                )
            }
        }
    }
}
