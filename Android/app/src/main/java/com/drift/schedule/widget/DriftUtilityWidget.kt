package com.drift.schedule.widget

import android.content.Context
import android.content.res.Configuration
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.DpSize
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.glance.ColorFilter
import androidx.glance.GlanceId
import androidx.glance.GlanceModifier
import androidx.glance.Image
import androidx.glance.ImageProvider
import androidx.glance.LocalContext
import androidx.glance.LocalSize
import androidx.glance.action.ActionParameters
import androidx.glance.appwidget.action.actionStartActivity
import androidx.glance.action.clickable
import androidx.glance.appwidget.GlanceAppWidget
import androidx.glance.appwidget.GlanceAppWidgetReceiver
import androidx.glance.appwidget.SizeMode
import androidx.glance.appwidget.action.ActionCallback
import androidx.glance.appwidget.action.actionRunCallback
import androidx.glance.appwidget.appWidgetBackground
import androidx.glance.appwidget.cornerRadius
import androidx.glance.appwidget.provideContent
import androidx.glance.appwidget.updateAll
import androidx.glance.background
import androidx.glance.color.ColorProvider as DayNightColorProvider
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
import androidx.glance.text.FontWeight
import androidx.glance.text.Text
import androidx.glance.text.TextStyle
import com.drift.schedule.MainActivity
import com.drift.schedule.R
import com.drift.schedule.data.AppPreferences
import com.drift.schedule.data.CredentialStore
import com.drift.schedule.data.ScheduleRepository
import com.drift.schedule.data.SchoolSyncClient
import com.drift.schedule.data.UtilityMeter
import com.drift.schedule.data.UtilityRepository
import com.drift.schedule.data.UtilitySnapshot
import com.drift.schedule.data.UtilitySyncClient
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter

private object UtilityWidgetColors {
    val danger = DayNightColorProvider(day = Color(0xFFFF3B30), night = Color(0xFFFF453A))
    val water = DayNightColorProvider(day = Color(0xFF007AFF), night = Color(0xFF0A84FF))
    val elec = DayNightColorProvider(day = Color(0xFF34C759), night = Color(0xFF30D158))
}

/**
 * Minimalist Dormitory Water & Electricity Desktop Widget:
 * - Supports 4x1 wide strip, 4x2 card, and 2x2 compact square via SizeMode.Responsive
 * - Uses the exact same top-bar Liquid Glass renderer & blurred custom photo support
 * - Highlights balances < 10 in iOS red; top-right button triggers live refresh
 */
class DriftUtilityWidget : GlanceAppWidget() {

    override val sizeMode: SizeMode = SizeMode.Responsive(
        setOf(
            DpSize(110.dp, 110.dp),
            DpSize(150.dp, 150.dp),
            DpSize(240.dp, 78.dp),
            DpSize(310.dp, 110.dp),
            DpSize(340.dp, 160.dp)
        )
    )

    override suspend fun provideGlance(context: Context, id: GlanceId) {
        val prefs = AppPreferences(context)
        val snapshot = UtilityRepository(context).load()
        val liquidGlassEnabled = prefs.liquidGlassEnabled
        val customDormLabel = prefs.customDormLabel

        provideContent {
            DriftUtilityWidgetContent(
                snapshot = snapshot,
                customDormLabel = customDormLabel,
                liquidGlassEnabled = liquidGlassEnabled
            )
        }
    }
}

class RefreshUtilityWidgetAction : ActionCallback {
    override suspend fun onAction(
        context: Context,
        glanceId: GlanceId,
        parameters: ActionParameters
    ) {
        val appContext = context.applicationContext
        val credStore = CredentialStore(appContext)
        val scheduleRepo = ScheduleRepository(appContext)
        val utilityRepo = UtilityRepository(appContext)
        val schoolClient = SchoolSyncClient(credStore, scheduleRepo)
        val utilityClient = UtilitySyncClient(credStore, utilityRepo, schoolClient)
        runCatching { utilityClient.fetchAndCache() }
        DriftUtilityWidget().updateAll(appContext)
    }
}

class DriftUtilityWidgetReceiver : GlanceAppWidgetReceiver() {
    override val glanceAppWidget: GlanceAppWidget = DriftUtilityWidget()

    override fun onEnabled(context: Context) {
        super.onEnabled(context)
        WidgetRefreshScheduler.scheduleDailyFallback(context)
        WidgetRefreshScheduler.scheduleDailyEarlyMorningSync(context)
    }
}

@Composable
private fun DriftUtilityWidgetContent(
    snapshot: UtilitySnapshot,
    customDormLabel: String,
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

    val isWide = size.width >= 210.dp
    val isCompactHeight = size.height < 96.dp

    Box(
        modifier = GlanceModifier
            .fillMaxSize()
            .appWidgetBackground()
            .cornerRadius(cornerRadius)
            .clickable(actionStartActivity(MainActivity.createOpenTabIntent(context, MainActivity.TAB_LIFE)))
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
                .padding(horizontal = 14.dp, vertical = if (isCompactHeight) 9.dp else 12.dp)
        ) {
            // Header row: Room label + Update time + Refresh button
            Row(
                modifier = GlanceModifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically
            ) {
                Text(
                    text = customDormLabel.ifBlank { snapshot.roomLabel }.ifBlank { "宿舍水电" },
                    style = TextStyle(
                        color = IosWidgetColors.primary,
                        fontSize = 12.sp,
                        fontWeight = FontWeight.Bold
                    ),
                    maxLines = 1,
                    modifier = GlanceModifier.defaultWeight()
                )

                if (snapshot.updatedAtMillis > 0L && isWide) {
                    val timeLabel = Instant.ofEpochMilli(snapshot.updatedAtMillis)
                        .atZone(ZoneId.systemDefault())
                        .format(DateTimeFormatter.ofPattern("HH:mm"))
                    Text(
                        text = timeLabel,
                        style = TextStyle(
                            color = IosWidgetColors.tertiary,
                            fontSize = 10.sp
                        ),
                        maxLines = 1
                    )
                    Spacer(modifier = GlanceModifier.width(6.dp))
                }

                Box(
                    modifier = GlanceModifier
                        .size(26.dp)
                        .clickable(actionRunCallback<RefreshUtilityWidgetAction>()),
                    contentAlignment = Alignment.Center
                ) {
                    Image(
                        provider = ImageProvider(R.drawable.ic_widget_refresh),
                        contentDescription = "刷新水电",
                        colorFilter = ColorFilter.tint(IosWidgetColors.accent),
                        modifier = GlanceModifier.size(14.dp)
                    )
                }
            }

            Spacer(modifier = GlanceModifier.height(if (isCompactHeight) 4.dp else 8.dp))

            val allMeters = buildList {
                addAll(snapshot.meters.take(3))
                snapshot.netFee?.let { nf ->
                    val isUnpaid = nf.planName == "未开通套餐" || (nf.expireDate.isBlank() && nf.leftMoney <= 0.0)
                    if (!isUnpaid) {
                        val expireDisplay = if (nf.expireDate.length >= 10) nf.expireDate.substring(5, 10) else nf.leftMoneyText
                        val expireUnit = if (nf.expireDate.length >= 10) "到期" else "元"
                        add(
                            UtilityMeter(
                                areaName = "",
                                roomId = "",
                                eqptId = "netfee",
                                categoryName = nf.planName,
                                shortLabel = "校园网",
                                eqptName = nf.planName,
                                surplus = if (nf.isExpiringSoon) 0.0 else 99.0,
                                surplusText = expireDisplay,
                                unit = expireUnit,
                                isWater = false
                            )
                        )
                    }
                }
            }

            if (allMeters.isEmpty()) {
                Box(
                    modifier = GlanceModifier.fillMaxSize(),
                    contentAlignment = Alignment.Center
                ) {
                    Text(
                        text = "轻点右上角刷新",
                        style = TextStyle(
                            color = IosWidgetColors.secondary,
                            fontSize = 12.sp
                        ),
                        maxLines = 1
                    )
                }
            } else if (isWide) {
                Row(
                    modifier = GlanceModifier
                        .fillMaxWidth()
                        .defaultWeight(),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    allMeters.take(4).forEachIndexed { idx, meter ->
                        if (idx > 0) Spacer(modifier = GlanceModifier.width(5.dp))
                        WideMeterTile(
                            meter = meter,
                            compact = isCompactHeight,
                            modifier = GlanceModifier.defaultWeight()
                        )
                    }
                }
            } else {
                Column(
                    modifier = GlanceModifier
                        .fillMaxWidth()
                        .defaultWeight(),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    allMeters.take(4).forEachIndexed { idx, meter ->
                        if (idx > 0) Spacer(modifier = GlanceModifier.height(6.dp))
                        CompactMeterRow(meter = meter)
                    }
                }
            }
        }
    }
}

@Composable
private fun WideMeterTile(
    meter: UtilityMeter,
    compact: Boolean,
    modifier: GlanceModifier = GlanceModifier
) {
    val valueColor = when {
        meter.isLowBalance -> UtilityWidgetColors.danger
        meter.isWater -> UtilityWidgetColors.water
        else -> IosWidgetColors.primary
    }
    Column(
        modifier = modifier
            .cornerRadius(12.dp)
            .background(IosWidgetColors.focusRowBg)
            .padding(horizontal = 8.dp, vertical = if (compact) 4.dp else 7.dp)
    ) {
        Text(
            text = meter.shortLabel,
            style = TextStyle(
                color = IosWidgetColors.secondary,
                fontSize = 10.sp,
                fontWeight = FontWeight.Medium
            ),
            maxLines = 1
        )
        Spacer(modifier = GlanceModifier.height(2.dp))
        Row(verticalAlignment = Alignment.Bottom) {
            Text(
                text = meter.surplusText,
                style = TextStyle(
                    color = valueColor,
                    fontSize = if (compact) 14.sp else 16.sp,
                    fontWeight = FontWeight.Bold
                ),
                maxLines = 1
            )
            Spacer(modifier = GlanceModifier.width(2.dp))
            Text(
                text = meter.unit,
                style = TextStyle(
                    color = IosWidgetColors.secondary,
                    fontSize = 10.sp
                ),
                maxLines = 1
            )
        }
    }
}

@Composable
private fun CompactMeterRow(meter: UtilityMeter) {
    val valueColor = when {
        meter.isLowBalance -> UtilityWidgetColors.danger
        meter.isWater -> UtilityWidgetColors.water
        else -> UtilityWidgetColors.elec
    }
    Row(
        modifier = GlanceModifier.fillMaxWidth(),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Text(
            text = meter.shortLabel,
            style = TextStyle(
                color = IosWidgetColors.secondary,
                fontSize = 12.sp
            ),
            maxLines = 1,
            modifier = GlanceModifier.defaultWeight()
        )
        Text(
            text = "${meter.surplusText}${meter.unit}",
            style = TextStyle(
                color = valueColor,
                fontSize = 13.sp,
                fontWeight = FontWeight.Bold
            ),
            maxLines = 1
        )
    }
}
