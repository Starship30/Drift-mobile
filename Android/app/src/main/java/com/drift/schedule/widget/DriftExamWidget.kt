package com.drift.schedule.widget

import android.content.Context
import android.content.res.Configuration
import androidx.compose.runtime.Composable
import androidx.compose.ui.unit.DpSize
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.glance.GlanceId
import androidx.glance.GlanceModifier
import androidx.glance.Image
import androidx.glance.ImageProvider
import androidx.glance.LocalContext
import androidx.glance.LocalSize
import androidx.glance.appwidget.action.actionStartActivity
import androidx.glance.action.clickable
import androidx.glance.appwidget.GlanceAppWidget
import androidx.glance.appwidget.GlanceAppWidgetReceiver
import androidx.glance.appwidget.SizeMode
import androidx.glance.appwidget.appWidgetBackground
import androidx.glance.appwidget.cornerRadius
import androidx.glance.appwidget.provideContent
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
import androidx.glance.layout.width
import androidx.glance.text.FontWeight
import androidx.glance.text.Text
import androidx.glance.text.TextStyle
import com.drift.schedule.MainActivity
import com.drift.schedule.data.AppPreferences
import com.drift.schedule.data.ExamItem
import com.drift.schedule.data.ExamRepository
import java.time.LocalDate
import java.time.LocalDateTime

/**
 * Minimalist 2x2 (resizable) Liquid Glass Exam Countdown Widget.
 * Displays the nearest upcoming exam's remaining days, subject, time, and classroom.
 */
class DriftExamWidget : GlanceAppWidget() {

    override val sizeMode: SizeMode = SizeMode.Responsive(
        setOf(
            DpSize(110.dp, 110.dp),
            DpSize(150.dp, 150.dp),
            DpSize(240.dp, 110.dp),
            DpSize(310.dp, 150.dp)
        )
    )

    override suspend fun provideGlance(context: Context, id: GlanceId) {
        val liquidGlassEnabled = AppPreferences(context).liquidGlassEnabled
        val upcoming = ExamRepository(context).load().upcoming(LocalDateTime.now())
        val nextExam = upcoming.firstOrNull()

        provideContent {
            DriftExamWidgetContent(
                nextExam = nextExam,
                totalUpcomingCount = upcoming.size,
                liquidGlassEnabled = liquidGlassEnabled
            )
        }
    }
}

class DriftExamWidgetReceiver : GlanceAppWidgetReceiver() {
    override val glanceAppWidget: GlanceAppWidget = DriftExamWidget()

    override fun onEnabled(context: Context) {
        super.onEnabled(context)
        WidgetRefreshScheduler.scheduleDailyFallback(context)
        WidgetRefreshScheduler.scheduleDailyEarlyMorningSync(context)
    }
}

@Composable
private fun DriftExamWidgetContent(
    nextExam: ExamItem?,
    totalUpcomingCount: Int,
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

    Box(
        modifier = GlanceModifier
            .fillMaxSize()
            .appWidgetBackground()
            .cornerRadius(cornerRadius)
            .clickable(actionStartActivity(MainActivity.createOpenTabIntent(context, MainActivity.TAB_ACADEMIC, 0)))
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
                .padding(horizontal = 14.dp, vertical = 12.dp)
        ) {
            Row(
                modifier = GlanceModifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically
            ) {
                Text(
                    text = "考试倒计时",
                    style = TextStyle(
                        color = IosWidgetColors.accent,
                        fontSize = 11.sp,
                        fontWeight = FontWeight.Bold
                    ),
                    maxLines = 1,
                    modifier = GlanceModifier.defaultWeight()
                )
                if (totalUpcomingCount > 1) {
                    Text(
                        text = "共${totalUpcomingCount}场",
                        style = TextStyle(
                            color = IosWidgetColors.tertiary,
                            fontSize = 10.sp
                        ),
                        maxLines = 1
                    )
                }
            }

            if (nextExam == null) {
                Box(
                    modifier = GlanceModifier.fillMaxSize(),
                    contentAlignment = Alignment.Center
                ) {
                    Text(
                        text = "暂无待考科目",
                        style = TextStyle(
                            color = IosWidgetColors.secondary,
                            fontSize = 13.sp,
                            fontWeight = FontWeight.Medium
                        ),
                        maxLines = 1
                    )
                }
            } else {
                val daysLeft = nextExam.daysRemainingFrom(LocalDate.now())
                val countdownValue = when {
                    daysLeft == null -> "--"
                    daysLeft <= 0L -> "今天"
                    daysLeft == 1L -> "明天"
                    else -> daysLeft.toString()
                }
                val countdownUnit = if (daysLeft != null && daysLeft >= 2L) "天后" else ""

                Spacer(modifier = GlanceModifier.height(6.dp))

                Row(verticalAlignment = Alignment.Bottom) {
                    Text(
                        text = countdownValue,
                        style = TextStyle(
                            color = IosWidgetColors.primary,
                            fontSize = 28.sp,
                            fontWeight = FontWeight.Bold
                        ),
                        maxLines = 1
                    )
                    if (countdownUnit.isNotEmpty()) {
                        Spacer(modifier = GlanceModifier.width(3.dp))
                        Text(
                            text = countdownUnit,
                            style = TextStyle(
                                color = IosWidgetColors.secondary,
                                fontSize = 12.sp,
                                fontWeight = FontWeight.Medium
                            ),
                            maxLines = 1
                        )
                    }
                }

                Spacer(modifier = GlanceModifier.defaultWeight())

                Text(
                    text = nextExam.courseName,
                    style = TextStyle(
                        color = IosWidgetColors.primary,
                        fontSize = 13.sp,
                        fontWeight = FontWeight.Bold
                    ),
                    maxLines = 1
                )
                Spacer(modifier = GlanceModifier.height(2.dp))
                val dateShort = if (nextExam.date.length >= 10) nextExam.date.substring(5, 10) else nextExam.date
                val timePart = listOf(dateShort, nextExam.timeStart).filter { it.isNotBlank() }.joinToString(" ")
                val roomPart = nextExam.placeName.substringAfterLast(" ").ifBlank { nextExam.placeName }
                val metaLine = listOf(timePart, roomPart).filter { it.isNotBlank() }.joinToString(" · ")
                Text(
                    text = metaLine.ifBlank { "考场待定" },
                    style = TextStyle(
                        color = IosWidgetColors.secondary,
                        fontSize = 10.sp
                    ),
                    maxLines = 1
                )
            }
        }
    }
}
