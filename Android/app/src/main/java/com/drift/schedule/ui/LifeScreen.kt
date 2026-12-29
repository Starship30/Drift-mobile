package com.drift.schedule.ui

import android.content.Intent
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.pulltorefresh.PullToRefreshBox
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import kotlinx.coroutines.launch
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.drift.schedule.data.UtilityMeter
import com.drift.schedule.data.UtilityUsageStats
import com.drift.schedule.ui.theme.IosCircleIconButton
import com.drift.schedule.ui.theme.IosIcons
import com.drift.schedule.ui.theme.LiquidGlassDialogCard
import com.drift.schedule.ui.theme.LiquidGlassPillButton
import com.drift.schedule.ui.theme.LocalGlassPalette
import com.drift.schedule.ui.theme.iosCardSurface
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun LifeScreen(
    state: ScheduleUiState,
    viewModel: ScheduleViewModel,
    bottomContentPadding: Dp
) {
    val palette = LocalGlassPalette.current
    val context = LocalContext.current
    val utility = state.utility
    var showRealDormDialog by remember { mutableStateOf(false) }

    val lightMeter = utility.meters.firstOrNull { !it.isWater && !it.shortLabel.contains("空调") }
    val acMeter = utility.meters.firstOrNull { !it.isWater && (it.shortLabel.contains("空调") || it.eqptName.contains("空调") || it.eqptName.contains("末端")) }
        ?: utility.meters.filter { !it.isWater }.getOrNull(1)
    val waterMeter = utility.meters.firstOrNull { it.isWater }
    val netFee = utility.netFee

    val orangeWarn = if (palette.isDark) Color(0xFFFF9F0A) else Color(0xFFFF9500)
    val redWarn = palette.danger

    fun meterWarningColor(meter: UtilityMeter?): Color? {
        if (meter == null) return null
        return when {
            meter.isCriticalBalance -> redWarn
            meter.isLowBalance -> orangeWarn
            else -> null
        }
    }

    fun formatUsageSubtitle(meter: UtilityMeter?, stats: UtilityUsageStats?): String {
        if (meter == null) return "未绑定表具"
        if (stats == null) return "记录中..."
        return "日均 ${String.format("%.1f", stats.dailyAvg)}${meter.unit} · 约${stats.estimatedDays}天"
    }

    val updatedLabel = if (utility.updatedAtMillis > 0L) {
        Instant.ofEpochMilli(utility.updatedAtMillis)
            .atZone(ZoneId.systemDefault())
            .format(DateTimeFormatter.ofPattern("MM-dd HH:mm"))
    } else {
        "未同步"
    }

    PullToRefreshBox(
        isRefreshing = state.isRefreshingUtility,
        onRefresh = { viewModel.refreshUtilityBalances(silent = false) },
        modifier = Modifier
            .fillMaxSize()
            .background(palette.background)
    ) {
        Column(
            modifier = Modifier
                .fillMaxSize()
                .verticalScroll(rememberScrollState())
                .statusBarsPadding()
                .padding(bottom = bottomContentPadding + 16.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            // Unified iOS Centered Top Bar: Left Building (Dorm) | Center 校园生活 | Right Refresh
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .height(52.dp)
                    .padding(horizontal = 8.dp),
                contentAlignment = Alignment.Center
            ) {
                IosCircleIconButton(
                    icon = IosIcons.Building,
                    contentDescription = "绑定宿舍",
                    onClick = { showRealDormDialog = true },
                    modifier = Modifier.align(Alignment.CenterStart)
                )
                Text(
                    text = "校园生活",
                    color = palette.textPrimary,
                    fontSize = 20.sp,
                    fontWeight = FontWeight.Bold
                )
                if (state.isRefreshingUtility) {
                    Box(
                        modifier = Modifier
                            .align(Alignment.CenterEnd)
                            .size(48.dp),
                        contentAlignment = Alignment.Center
                    ) {
                        CircularProgressIndicator(
                            modifier = Modifier.size(18.dp),
                            strokeWidth = 2.dp,
                            color = palette.accent
                        )
                    }
                } else {
                    IosCircleIconButton(
                        icon = IosIcons.ArrowClockwise,
                        contentDescription = "刷新水电网费",
                        onClick = { viewModel.refreshUtilityBalances(silent = false) },
                        modifier = Modifier.align(Alignment.CenterEnd)
                    )
                }
            }

            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 16.dp),
                verticalArrangement = Arrangement.spacedBy(12.dp)
            ) {
                // Dorm caption: light-gray "楼栋 · 房间号" matching iOS 2×2 reference
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(horizontal = 4.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.SpaceBetween
                ) {
                    Text(
                        text = state.customDormLabel.ifBlank { utility.roomLabel }.ifBlank { "未绑定宿舍" },
                        color = palette.textSecondary,
                        fontSize = 14.sp,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                        modifier = Modifier.weight(1f)
                    )
                    if (utility.updatedAtMillis > 0L) {
                        Text(
                            text = "更新于 $updatedLabel",
                            color = palette.textTertiary,
                            fontSize = 12.sp
                        )
                    }
                }

                if (!utility.hasData) {
                    Box(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(20.dp))
                            .background(palette.solidCard)
                            .padding(vertical = 32.dp, horizontal = 20.dp),
                        contentAlignment = Alignment.Center
                    ) {
                        Column(horizontalAlignment = Alignment.CenterHorizontally) {
                            Icon(
                                imageVector = IosIcons.Bolt,
                                contentDescription = null,
                                tint = palette.accent,
                                modifier = Modifier.size(30.dp)
                            )
                            Spacer(modifier = Modifier.height(10.dp))
                            Text(
                                text = if (state.credentials.isConfigured) "下拉刷新或点左上角绑定宿舍" else "请先在「设置 → 校园账号」登录",
                                color = palette.textPrimary,
                                fontSize = 15.sp,
                                fontWeight = FontWeight.Medium
                            )
                        }
                    }
                } else {
                    // Restored 2×2 iOS Pure-White Large-Radius Grid (exact match to screenshot)
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.spacedBy(12.dp)
                    ) {
                        val lightStats = lightMeter?.let { utility.usageStats[it.historyKey] }
                        LifeMetricCard(
                            icon = IosIcons.Bolt,
                            iconBg = Color(0xFFFF9500),
                            title = "照明插座",
                            value = lightMeter?.surplusText ?: "--",
                            unit = lightMeter?.unit ?: "度",
                            subtitle = formatUsageSubtitle(lightMeter, lightStats),
                            warningColor = meterWarningColor(lightMeter),
                            liquidGlassEnabled = state.liquidGlassEnabled,
                            modifier = Modifier.weight(1f)
                        )

                        val acStats = acMeter?.let { utility.usageStats[it.historyKey] }
                        LifeMetricCard(
                            icon = IosIcons.Bolt,
                            iconBg = Color(0xFF34C759),
                            title = "空调电费",
                            value = acMeter?.surplusText ?: "--",
                            unit = acMeter?.unit ?: "度",
                            subtitle = formatUsageSubtitle(acMeter, acStats),
                            warningColor = meterWarningColor(acMeter),
                            liquidGlassEnabled = state.liquidGlassEnabled,
                            modifier = Modifier.weight(1f)
                        )
                    }

                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.spacedBy(12.dp)
                    ) {
                        val waterStats = waterMeter?.let { utility.usageStats[it.historyKey] }
                        LifeMetricCard(
                            icon = IosIcons.WaterDrop,
                            iconBg = Color(0xFF007AFF),
                            title = "生活用水",
                            value = waterMeter?.surplusText ?: "--",
                            unit = waterMeter?.unit ?: "吨",
                            subtitle = formatUsageSubtitle(waterMeter, waterStats),
                            warningColor = meterWarningColor(waterMeter),
                            liquidGlassEnabled = state.liquidGlassEnabled,
                            modifier = Modifier.weight(1f)
                        )

                        val daysLeft = netFee?.daysUntilExpire()
                        val isUnpaidNet = netFee != null && netFee.expireDate.isBlank() && netFee.planName == "未开通套餐"
                        val netValue = when {
                            netFee == null -> "--"
                            isUnpaidNet -> "未开通"
                            netFee.expireDate.length >= 10 -> netFee.expireDate.substring(5, 10)
                            else -> "¥${netFee.leftMoneyText}"
                        }
                        val netUnit = if (netFee != null && !isUnpaidNet && netFee.expireDate.length >= 10) "到期" else ""
                        val netSub = when {
                            netFee == null -> "暂未获取校园网"
                            isUnpaidNet -> "暂未购买校园网套餐"
                            daysLeft != null && daysLeft >= 0L -> "剩 $daysLeft 天 · ${netFee.planName}"
                            daysLeft != null -> "已到期 · ${netFee.planName}"
                            else -> netFee.planName
                        }
                        val netWarnColor = when {
                            isUnpaidNet -> null
                            daysLeft != null && daysLeft <= 1L -> redWarn
                            daysLeft != null && daysLeft <= 3L -> orangeWarn
                            else -> null
                        }
                        LifeMetricCard(
                            icon = IosIcons.Wifi,
                            iconBg = Color(0xFF5856D6),
                            title = "校园网",
                            value = netValue,
                            unit = netUnit,
                            subtitle = netSub,
                            warningColor = netWarnColor,
                            liquidGlassEnabled = state.liquidGlassEnabled,
                            modifier = Modifier.weight(1f)
                        )
                    }

                    // Compact Campus Network Details Card (hidden when student has no paid campus net plan)
                    val isUnpaidNetCard = netFee != null && netFee.expireDate.isBlank() && netFee.planName == "未开通套餐"
                    if (netFee != null && !isUnpaidNetCard && (netFee.usedFlowGbText.isNotBlank() || netFee.maxOnlineCount > 0)) {
                        Column(
                            modifier = Modifier
                                .fillMaxWidth()
                                .iosCardSurface(liquidGlassEnabled = state.liquidGlassEnabled, cornerRadius = 18.dp)
                                .padding(horizontal = 16.dp, vertical = 14.dp),
                            verticalArrangement = Arrangement.spacedBy(10.dp)
                        ) {
                            if (netFee.usedFlowGbText.isNotBlank()) {
                                LifeDetailRow(label = "本月已用流量", value = netFee.usedFlowGbText)
                            }
                            if (netFee.usedFlowGbText.isNotBlank() && netFee.maxOnlineCount > 0) {
                                HorizontalDivider(thickness = 0.5.dp, color = palette.separator)
                            }
                            if (netFee.maxOnlineCount > 0) {
                                LifeDetailRow(label = "当前在线终端", value = "${netFee.onlineCount} / ${netFee.maxOnlineCount} 台")
                            }
                        }
                    }

                    // Quick Action: Select Dorm & Launch WeChat (校园e码通) with iOS 26 Liquid Glass pills
                    if (utility.meters.isEmpty() && state.credentials.isConfigured) {
                        LiquidGlassPillButton(
                            text = "账号未自动绑定？点击选择真实宿舍",
                            onClick = { showRealDormDialog = true },
                            primary = false,
                            height = 46.dp,
                            modifier = Modifier.fillMaxWidth()
                        )
                    }

                    LiquidGlassPillButton(
                        text = "前往微信充值（校园e码通）",
                        icon = IosIcons.Paperplane,
                        onClick = {
                            val launchIntent = context.packageManager.getLaunchIntentForPackage("com.tencent.mm")
                            if (launchIntent != null) {
                                launchIntent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                                runCatching { context.startActivity(launchIntent) }
                            } else {
                                viewModel.postToast("未检测到微信客户端")
                            }
                        },
                        primary = true,
                        height = 48.dp,
                        modifier = Modifier.fillMaxWidth()
                    )
                }
            }
        }
    }

    if (showRealDormDialog) {
        RealDormTreePickerDialog(
            viewModel = viewModel,
            onDismiss = { showRealDormDialog = false },
            onSelected = { label, roomIdsCsv ->
                viewModel.saveDormSelection(label, roomIdsCsv)
                showRealDormDialog = false
            }
        )
    }
}

@Composable
internal fun RealDormTreePickerDialog(
    viewModel: ScheduleViewModel,
    onDismiss: () -> Unit,
    onSelected: (label: String, roomIdsCsv: String) -> Unit
) {
    val palette = LocalGlassPalette.current
    val scope = rememberCoroutineScope()
    var step by remember { mutableIntStateOf(0) } // 0=区域, 1=楼栋, 2=楼层, 3=宿舍
    var loading by remember { mutableStateOf(true) }
    var errorMsg by remember { mutableStateOf<String?>(null) }

    var areas by remember { mutableStateOf<List<Pair<String, String>>>(emptyList()) }
    var buildings by remember { mutableStateOf<List<Pair<String, String>>>(emptyList()) }
    var floors by remember { mutableStateOf<List<Pair<String, String>>>(emptyList()) }
    var rooms by remember { mutableStateOf<List<Pair<String, String>>>(emptyList()) }

    var chosenArea by remember { mutableStateOf<Pair<String, String>?>(null) }
    var chosenBldg by remember { mutableStateOf<Pair<String, String>?>(null) }
    var chosenFloor by remember { mutableStateOf<Pair<String, String>?>(null) }

    LaunchedEffect(Unit) {
        loading = true
        errorMsg = null
        viewModel.fetchDormAreas()
            .onSuccess { areas = it }
            .onFailure { errorMsg = it.message ?: "读取学校区域列表失败" }
        loading = false
    }

    LaunchedEffect(chosenArea) {
        val area = chosenArea ?: return@LaunchedEffect
        loading = true
        errorMsg = null
        viewModel.fetchDormBuildings(area.first)
            .onSuccess { buildings = it }
            .onFailure { errorMsg = it.message ?: "读取楼栋列表失败" }
        loading = false
    }

    LaunchedEffect(chosenBldg) {
        val bldg = chosenBldg ?: return@LaunchedEffect
        loading = true
        errorMsg = null
        viewModel.fetchDormFloors(bldg.first)
            .onSuccess { floors = it }
            .onFailure { errorMsg = it.message ?: "读取楼层列表失败" }
        loading = false
    }

    LaunchedEffect(chosenFloor) {
        val bldg = chosenBldg ?: return@LaunchedEffect
        val floor = chosenFloor ?: return@LaunchedEffect
        loading = true
        errorMsg = null
        viewModel.fetchDormRooms(bldg.first, floor.first)
            .onSuccess { rooms = it }
            .onFailure { errorMsg = it.message ?: "读取宿舍列表失败" }
        loading = false
    }

    val stepTitle = when (step) {
        0 -> "选择区域（1/4）"
        1 -> "选择楼栋（2/4）"
        2 -> "选择楼层（3/4）"
        else -> "选择宿舍（4/4）"
    }
    val breadcrumb = listOfNotNull(chosenArea?.second, chosenBldg?.second, chosenFloor?.second)
        .joinToString(" · ")

    val currentList: List<Pair<String, String>> = when (step) {
        0 -> areas
        1 -> buildings
        2 -> floors
        else -> {
            val nonAc = rooms.filterNot { it.second.contains("空调") }
            if (nonAc.isNotEmpty()) nonAc else rooms
        }
    }

    val stepLabels = listOf("区域", "楼栋", "楼层", "宿舍")
    LiquidGlassDialogCard(onDismissRequest = onDismiss) {
        Column(modifier = Modifier.fillMaxWidth()) {
            // Header row: circular Liquid Glass back button + centered title + circular close button
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .height(44.dp)
            ) {
                if (step > 0) {
                    IosCircleIconButton(
                        icon = IosIcons.ChevronLeft,
                        contentDescription = "上一步",
                        onClick = { step -= 1 },
                        circleSize = 34.dp,
                        modifier = Modifier.align(Alignment.CenterStart)
                    )
                }
                Column(
                    modifier = Modifier.align(Alignment.Center),
                    horizontalAlignment = Alignment.CenterHorizontally
                ) {
                    Text(
                        text = stepTitle,
                        color = palette.textPrimary,
                        fontSize = 16.sp,
                        fontWeight = FontWeight.Bold
                    )
                    if (breadcrumb.isNotBlank()) {
                        Text(
                            text = breadcrumb,
                            color = palette.accent,
                            fontSize = 11.sp,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis
                        )
                    }
                }
                IosCircleIconButton(
                    icon = IosIcons.Close,
                    contentDescription = "关闭",
                    onClick = onDismiss,
                    tint = palette.textSecondary,
                    circleSize = 34.dp,
                    modifier = Modifier.align(Alignment.CenterEnd)
                )
            }

            Spacer(modifier = Modifier.height(10.dp))

            // 4-step Liquid Glass step indicator pills
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.spacedBy(6.dp)
            ) {
                stepLabels.forEachIndexed { idx, label ->
                    val active = idx == step
                    val done = idx < step
                    Box(
                        modifier = Modifier
                            .weight(1f)
                            .clip(RoundedCornerShape(99.dp))
                            .background(
                                when {
                                    active -> palette.accent.copy(alpha = if (palette.isDark) 0.28f else 0.14f)
                                    done -> palette.accent.copy(alpha = if (palette.isDark) 0.14f else 0.07f)
                                    else -> if (palette.isDark) Color.White.copy(alpha = 0.06f) else Color.Black.copy(alpha = 0.04f)
                                }
                            )
                            .border(
                                BorderStroke(
                                    0.7.dp,
                                    if (active) palette.accent.copy(alpha = 0.45f)
                                    else if (palette.isDark) Color.White.copy(alpha = 0.10f) else Color.Black.copy(alpha = 0.06f)
                                ),
                                RoundedCornerShape(99.dp)
                            )
                            .clickable(enabled = done) { step = idx }
                            .padding(vertical = 5.dp),
                        contentAlignment = Alignment.Center
                    ) {
                        Text(
                            text = label,
                            fontSize = 11.sp,
                            fontWeight = if (active) FontWeight.SemiBold else FontWeight.Medium,
                            color = when {
                                active -> palette.accent
                                done -> palette.textPrimary
                                else -> palette.textTertiary
                            },
                            maxLines = 1
                        )
                    }
                }
            }

            Spacer(modifier = Modifier.height(12.dp))

            // Grouped glass list container
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .height(296.dp)
                    .clip(RoundedCornerShape(18.dp))
                    .background(if (palette.isDark) Color.White.copy(alpha = 0.05f) else Color.Black.copy(alpha = 0.03f))
                    .border(
                        BorderStroke(
                            0.7.dp,
                            if (palette.isDark) Color.White.copy(alpha = 0.10f) else Color.Black.copy(alpha = 0.06f)
                        ),
                        RoundedCornerShape(18.dp)
                    )
            ) {
                when {
                    loading -> {
                        CircularProgressIndicator(
                            color = palette.accent,
                            modifier = Modifier.align(Alignment.Center)
                        )
                    }
                    errorMsg != null -> {
                        Text(
                            text = errorMsg!!,
                            color = palette.danger,
                            fontSize = 13.sp,
                            modifier = Modifier
                                .align(Alignment.Center)
                                .padding(horizontal = 16.dp)
                        )
                    }
                    currentList.isEmpty() -> {
                        Text(
                            text = "暂无可选数据",
                            color = palette.textSecondary,
                            fontSize = 13.sp,
                            modifier = Modifier.align(Alignment.Center)
                        )
                    }
                    else -> {
                        Column(
                            modifier = Modifier
                                .fillMaxSize()
                                .verticalScroll(rememberScrollState())
                                .padding(horizontal = 6.dp, vertical = 4.dp)
                        ) {
                            currentList.forEachIndexed { idx, item ->
                                Row(
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .clip(RoundedCornerShape(12.dp))
                                        .clickable {
                                            when (step) {
                                                0 -> {
                                                    chosenArea = item
                                                    chosenBldg = null
                                                    chosenFloor = null
                                                    step = 1
                                                }
                                                1 -> {
                                                    chosenBldg = item
                                                    chosenFloor = null
                                                    step = 2
                                                }
                                                2 -> {
                                                    chosenFloor = item
                                                    step = 3
                                                }
                                                else -> {
                                                    fun normalizeRoomBase(raw: String): String {
                                                        return raw
                                                            .replace("空调末端", "")
                                                            .replace("空调", "")
                                                            .replace("（", "")
                                                            .replace("）", "")
                                                            .replace("(", "")
                                                            .replace(")", "")
                                                            .replace("-", "")
                                                            .replace(" ", "")
                                                            .trim()
                                                    }
                                                    val baseName = item.second
                                                        .replace("空调末端", "")
                                                        .replace("空调", "")
                                                        .replace("（）", "")
                                                        .replace("()", "")
                                                        .trim()
                                                    val normBase = normalizeRoomBase(item.second)
                                                    val digitsOnly = Regex("\\d+").findAll(normBase).joinToString("") { it.value }
                                                    val acPartner = rooms.firstOrNull { candidate ->
                                                        if (candidate.first == item.first) return@firstOrNull false
                                                        val candNorm = normalizeRoomBase(candidate.second)
                                                        val candIsAc = candidate.second.contains("空调") || item.second.contains("空调")
                                                        if (!candIsAc) return@firstOrNull false
                                                        if (candNorm.equals(normBase, ignoreCase = true)) return@firstOrNull true
                                                        if (digitsOnly.isNotEmpty()) {
                                                            val candDigits = Regex("\\d+").findAll(candNorm).joinToString("") { it.value }
                                                            candDigits == digitsOnly
                                                        } else false
                                                    }
                                                    val fullLabel = listOfNotNull(
                                                        chosenArea?.second,
                                                        chosenBldg?.second,
                                                        baseName
                                                    ).joinToString(" · ")
                                                    if (acPartner != null) {
                                                        val combinedIds = listOf(item.first, acPartner.first)
                                                            .distinct()
                                                            .joinToString(",")
                                                        onSelected(fullLabel, combinedIds)
                                                    } else {
                                                        val bldgName = chosenBldg?.second.orEmpty()
                                                        val bldgBase = bldgName.replace("空调", "").trim()
                                                        val acBldg = buildings.firstOrNull { b ->
                                                            b.first != chosenBldg?.first &&
                                                                b.second.contains("空调") &&
                                                                (bldgBase.isEmpty() || b.second.contains(bldgBase))
                                                        }
                                                        val floorId = chosenFloor?.first
                                                        if (acBldg != null && floorId != null) {
                                                            loading = true
                                                            scope.launch {
                                                                val siblingRooms = viewModel.fetchDormRooms(acBldg.first, floorId).getOrDefault(emptyList())
                                                                val sibMatch = siblingRooms.firstOrNull { cand ->
                                                                    val cn = normalizeRoomBase(cand.second)
                                                                    if (cn.equals(normBase, ignoreCase = true)) true
                                                                    else if (digitsOnly.isNotEmpty()) {
                                                                        Regex("\\d+").findAll(cn).joinToString("") { it.value } == digitsOnly
                                                                    } else false
                                                                }
                                                                loading = false
                                                                val combinedIds = listOfNotNull(item.first, sibMatch?.first)
                                                                    .distinct()
                                                                    .joinToString(",")
                                                                onSelected(fullLabel, combinedIds)
                                                            }
                                                        } else {
                                                            onSelected(fullLabel, item.first)
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                        .padding(horizontal = 12.dp, vertical = 12.dp),
                                    verticalAlignment = Alignment.CenterVertically
                                ) {
                                    Text(
                                        text = item.second,
                                        color = palette.textPrimary,
                                        fontSize = 15.sp,
                                        fontWeight = FontWeight.Medium,
                                        modifier = Modifier.weight(1f)
                                    )
                                    Icon(
                                        imageVector = IosIcons.ChevronRight,
                                        contentDescription = null,
                                        tint = palette.textTertiary,
                                        modifier = Modifier.size(18.dp)
                                    )
                                }
                                if (idx < currentList.lastIndex) {
                                    HorizontalDivider(
                                        thickness = 0.5.dp,
                                        color = palette.separator,
                                        modifier = Modifier.padding(horizontal = 10.dp)
                                    )
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun LifeHorizontalMeterCard(
    icon: ImageVector,
    iconTint: Color,
    iconBg: Color,
    title: String,
    subtitle: String,
    value: String,
    unit: String,
    warningColor: Color?
) {
    val palette = LocalGlassPalette.current
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(16.dp))
            .background(palette.solidCard)
            .padding(horizontal = 16.dp, vertical = 14.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Box(
            modifier = Modifier
                .size(42.dp)
                .clip(CircleShape)
                .background(iconBg),
            contentAlignment = Alignment.Center
        ) {
            Icon(
                imageVector = icon,
                contentDescription = null,
                tint = iconTint,
                modifier = Modifier.size(20.dp)
            )
        }
        Spacer(modifier = Modifier.width(12.dp))
        Column(modifier = Modifier.weight(1f)) {
            Text(
                text = title,
                color = palette.textPrimary,
                fontSize = 15.sp,
                fontWeight = FontWeight.SemiBold,
                maxLines = 1
            )
            Spacer(modifier = Modifier.height(2.dp))
            Text(
                text = subtitle,
                color = palette.textSecondary,
                fontSize = 12.sp,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis
            )
        }
        Spacer(modifier = Modifier.width(8.dp))
        Row(verticalAlignment = Alignment.Bottom) {
            Text(
                text = value,
                color = warningColor ?: palette.textPrimary,
                fontSize = 23.sp,
                fontWeight = FontWeight.Bold,
                style = TextStyle(fontFeatureSettings = "tnum")
            )
            if (unit.isNotBlank()) {
                Spacer(modifier = Modifier.width(3.dp))
                Text(
                    text = unit,
                    color = palette.textSecondary,
                    fontSize = 12.sp,
                    modifier = Modifier.padding(bottom = 3.dp)
                )
            }
        }
    }
}

@Composable
private fun LifeMetricCard(
    icon: ImageVector,
    iconBg: Color,
    title: String,
    value: String,
    unit: String,
    subtitle: String,
    warningColor: Color?,
    liquidGlassEnabled: Boolean,
    modifier: Modifier = Modifier
) {
    val palette = LocalGlassPalette.current
    Column(
        modifier = modifier
            .iosCardSurface(liquidGlassEnabled = liquidGlassEnabled, cornerRadius = 20.dp)
            .padding(14.dp)
    ) {
        Row(
            modifier = Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically
        ) {
            Box(
                modifier = Modifier
                    .size(28.dp)
                    .clip(RoundedCornerShape(8.dp))
                    .background(warningColor ?: iconBg),
                contentAlignment = Alignment.Center
            ) {
                Icon(
                    imageVector = icon,
                    contentDescription = null,
                    tint = Color.White,
                    modifier = Modifier.size(16.dp)
                )
            }
            Spacer(modifier = Modifier.width(8.dp))
            Text(
                text = title,
                color = palette.textSecondary,
                fontSize = 13.sp,
                fontWeight = FontWeight.Medium,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis
            )
        }

        Spacer(modifier = Modifier.height(14.dp))

        Row(verticalAlignment = Alignment.Bottom) {
            Text(
                text = value,
                color = warningColor ?: palette.textPrimary,
                fontSize = 24.sp,
                fontWeight = FontWeight.Bold,
                letterSpacing = (-0.5).sp,
                maxLines = 1
            )
            if (unit.isNotBlank()) {
                Spacer(modifier = Modifier.width(3.dp))
                Text(
                    text = unit,
                    color = palette.textSecondary,
                    fontSize = 12.sp,
                    modifier = Modifier.padding(bottom = 3.dp)
                )
            }
        }

        Spacer(modifier = Modifier.height(6.dp))

        Text(
            text = subtitle,
            color = warningColor ?: palette.textTertiary,
            fontSize = 11.sp,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis
        )
    }
}

@Composable
private fun LifeDetailRow(label: String, value: String) {
    val palette = LocalGlassPalette.current
    Row(
        modifier = Modifier.fillMaxWidth(),
        horizontalArrangement = Arrangement.SpaceBetween,
        verticalAlignment = Alignment.CenterVertically
    ) {
        Text(text = label, color = palette.textSecondary, fontSize = 14.sp)
        Text(
            text = value,
            color = palette.textPrimary,
            fontSize = 14.sp,
            fontWeight = FontWeight.Medium
        )
    }
}
