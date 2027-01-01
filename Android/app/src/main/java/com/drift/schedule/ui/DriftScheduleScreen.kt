package com.drift.schedule.ui

import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.animateDpAsState
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInHorizontally
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutHorizontally
import androidx.compose.animation.slideOutVertically
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.detectDragGesturesAfterLongPress
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.displayCutout
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBars
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.layout.WindowInsetsSides
import androidx.compose.foundation.layout.only
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.blur
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.RoundRect
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.ClipOp
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipPath
import androidx.compose.ui.graphics.drawscope.scale
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.zIndex
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.layer.drawLayer
import androidx.compose.ui.graphics.lerp
import androidx.compose.ui.graphics.rememberGraphicsLayer
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.input.pointer.positionChange
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInRoot
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.platform.LocalViewConfiguration
import androidx.compose.ui.text.PlatformTextStyle
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlin.math.abs
import kotlin.math.roundToInt
import kotlin.math.sqrt
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LifecycleEventEffect
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.drift.schedule.MainActivity
import com.drift.schedule.data.AppUpdater
import com.drift.schedule.data.CourseEvent
import com.drift.schedule.data.CourseNotesSnapshot
import com.drift.schedule.data.NoteScope
import com.drift.schedule.data.DEFAULT_COLLEGE_PERIODS
import com.drift.schedule.data.ParsedSchedule
import com.drift.schedule.data.ResolvedCourseNote
import com.drift.schedule.data.ScheduleOverride
import com.drift.schedule.data.ScheduleOverrideScope
import com.drift.schedule.data.ScheduleOverrideType
import com.drift.schedule.data.WidgetBackgroundStore
import com.drift.schedule.data.formatMinutes
import com.drift.schedule.data.weekdayChinese
import com.drift.schedule.ui.theme.CourseColorTheme
import com.drift.schedule.ui.theme.CoursePalette
import com.drift.schedule.ui.theme.FloatingGlassBar
import com.drift.schedule.ui.theme.LiquidGlassDropletOverlay
import com.drift.schedule.ui.theme.LiquidGlassMenuItem
import com.drift.schedule.ui.theme.LiquidGlassPopoverMenu
import com.drift.schedule.ui.theme.IosCircleIconButton
import com.drift.schedule.ui.theme.IosIcons
import com.drift.schedule.ui.theme.IosPillTextField
import com.drift.schedule.ui.theme.LiquidGlassSupport
import com.drift.schedule.ui.theme.LocalGlassPalette
import com.drift.schedule.ui.theme.iosCardSurface
import com.drift.schedule.ui.theme.iosGlassPebbleSurface
import com.drift.schedule.ui.theme.lerpFloat
import com.drift.schedule.ui.theme.rememberLiquidGlassDropletPhysics
import java.time.DayOfWeek
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.temporal.ChronoUnit
import java.time.temporal.TemporalAdjusters

data class NavTabRequest(
    val tab: String,
    val academicSubTab: Int = 0,
    val nonce: Long = 0L
)

private enum class DriftTab(val label: String, val icon: ImageVector) {
    SCHEDULE("课表", IosIcons.Calendar),
    LIFE("生活", IosIcons.Bolt),
    ACADEMIC("学业", IosIcons.GraduationCap),
    SETTINGS("设置", IosIcons.Gear)
}

@Composable
fun DriftScheduleScreen(
    viewModel: ScheduleViewModel,
    navRequest: NavTabRequest? = null
) {
    val state by viewModel.uiState.collectAsStateWithLifecycle()
    val palette = LocalGlassPalette.current
    val density = LocalDensity.current
    var currentTab by remember { mutableStateOf(DriftTab.SCHEDULE) }
    var isSettingsInSubPage by remember { mutableStateOf(false) }
    var settingsOpenPartnerNonce by remember { mutableStateOf(0L) }
    var requestedAcademicSubTab by remember { mutableIntStateOf(0) }
    var academicSubTabNonce by remember { mutableStateOf(0L) }
    var activeToastMessage by remember { mutableStateOf<String?>(null) }

    LaunchedEffect(currentTab) {
        if (currentTab != DriftTab.SETTINGS) {
            isSettingsInSubPage = false
        }
    }

    LaunchedEffect(navRequest?.nonce) {
        val req = navRequest ?: return@LaunchedEffect
        currentTab = when (req.tab) {
            MainActivity.TAB_LIFE -> DriftTab.LIFE
            MainActivity.TAB_ACADEMIC -> {
                requestedAcademicSubTab = req.academicSubTab.coerceIn(0, 1)
                academicSubTabNonce = req.nonce
                DriftTab.ACADEMIC
            }
            MainActivity.TAB_SETTINGS -> DriftTab.SETTINGS
            else -> DriftTab.SCHEDULE
        }
    }

    // Shared backdrop layer for the docked iOS Tab Bar & Morphing Liquid Glass Popover Menu
    val tabBackdropLayer = rememberGraphicsLayer()
    var tabBackdropRootOffset by remember { mutableStateOf(Offset.Zero) }
    var tabBarHeightPx by remember { mutableIntStateOf(0) }
    var showPartnerMenu by remember { mutableStateOf(false) }
    var partnerMenuAnchorTopRight by remember { mutableStateOf(Offset.Zero) }
    val partnerMenuMorph = remember { Animatable(0f) }
    val rootContext = LocalContext.current
    var pendingCrashLog by remember {
        mutableStateOf(MainActivity.consumeLastCrashLog(rootContext.applicationContext))
    }

    // Show captured crash stack trace from any previous unexpected exit so we can diagnose instantly
    val crashText = pendingCrashLog
    if (crashText != null) {
        AlertDialog(
            onDismissRequest = { pendingCrashLog = null },
            containerColor = palette.solidCard,
            title = { Text("上次异常退出日志", fontWeight = FontWeight.Bold, fontSize = 17.sp) },
            text = {
                Text(
                    text = crashText.take(1500),
                    fontSize = 11.sp,
                    lineHeight = 15.sp,
                    color = palette.textSecondary
                )
            },
            confirmButton = {
                Button(onClick = {
                    runCatching {
                        val cm = rootContext.getSystemService(android.content.Context.CLIPBOARD_SERVICE) as android.content.ClipboardManager
                        cm.setPrimaryClip(android.content.ClipData.newPlainText("Drift Crash Log", crashText))
                    }
                    activeToastMessage = "已复制崩溃日志到剪贴板"
                    pendingCrashLog = null
                }) {
                    Text("复制日志")
                }
            },
            dismissButton = {
                TextButton(onClick = { pendingCrashLog = null }) {
                    Text("关闭", color = palette.textSecondary)
                }
            }
        )
    }

    val navBarBottom = WindowInsets.navigationBars.asPaddingValues().calculateBottomPadding()
    val bottomBarInsetDp = with(density) {
        val measured = if (tabBarHeightPx > 0) tabBarHeightPx.toDp() + 20.dp else navBarBottom + 108.dp
        maxOf(measured, navBarBottom + 108.dp)
    }

            // Silent foreground startup sync (>20 min cooldown, never blocks local cache)
    LifecycleEventEffect(Lifecycle.Event.ON_START) {
        viewModel.triggerSilentStartupSyncIfNeeded()
    }

    LaunchedEffect(Unit) {
        viewModel.initStartupUpdateCheck()
    }

    // In-App Auto-Update Dialog
    val updateManifest = state.availableUpdate
    if (state.showUpdateDialog && updateManifest != null) {
        val ctx = LocalContext.current
        AlertDialog(
            onDismissRequest = {
                if (!state.isDownloadingUpdate) {
                    viewModel.dismissUpdateDialog()
                }
            },
            containerColor = palette.solidCard,
            title = {
                Text(
                    text = if (updateManifest.isForced) "发现重要更新 v${updateManifest.versionName}" else "发现新版本 v${updateManifest.versionName}",
                    fontWeight = FontWeight.Bold,
                    fontSize = 17.sp,
                    color = palette.textPrimary
                )
            },
            text = {
                Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    if (updateManifest.changelog.isNotBlank()) {
                        Text(
                            text = updateManifest.changelog,
                            fontSize = 13.sp,
                            lineHeight = 19.sp,
                            color = palette.textSecondary
                        )
                    }
                    if (state.isDownloadingUpdate) {
                        Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                            LinearProgressIndicator(
                                progress = { (state.updateDownloadProgress / 100f).coerceIn(0f, 1f) },
                                modifier = Modifier.fillMaxWidth()
                            )
                            Text(
                                text = "正在下载并校验安装包… ${state.updateDownloadProgress}%",
                                fontSize = 12.sp,
                                color = palette.accent
                            )
                        }
                    }
                    val errMsg = state.updateError
                    if (!errMsg.isNullOrBlank()) {
                        Text(
                            text = errMsg,
                            fontSize = 12.sp,
                            color = palette.danger
                        )
                    }
                }
            },
            confirmButton = {
                when {
                    state.isDownloadingUpdate -> {}
                    !state.downloadedUpdateApkPath.isNullOrBlank() -> {
                        Button(onClick = { viewModel.installDownloadedUpdate() }) {
                            Text("立即安装")
                        }
                    }
                    !state.updateError.isNullOrBlank() -> {
                        Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                            OutlinedButton(onClick = { AppUpdater.openOfficialWebsite(ctx) }) {
                                Text("前往官网下载")
                            }
                            Button(onClick = { viewModel.downloadUpdate() }) {
                                Text("重试")
                            }
                        }
                    }
                    else -> {
                        Button(onClick = { viewModel.downloadUpdate() }) {
                            Text("立即更新")
                        }
                    }
                }
            },
            dismissButton = {
                if (!state.isDownloadingUpdate) {
                    Row(horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                        if (!updateManifest.isForced) {
                            TextButton(onClick = { viewModel.ignoreCurrentUpdate() }) {
                                Text("忽略此版本", color = palette.textSecondary)
                            }
                        }
                        TextButton(onClick = { viewModel.dismissUpdateDialog() }) {
                            Text("取消", color = palette.textSecondary)
                        }
                    }
                }
            }
        )
    }

    if (!state.disclaimerAccepted) {
        AlertDialog(
            onDismissRequest = { /* require explicit acknowledgment once */ },
            title = {
                Text(
                    text = "使用声明与免责提示",
                    fontWeight = FontWeight.Bold,
                    fontSize = 18.sp
                )
            },
            text = {
                Text(
                    text = "1. 非官方工具：Drift 为学生个人开发的第三方校园辅助工具，与韩山师范学院官方及教务、后勤部门无任何隶属或授权关系。\n\n" +
                        "2. 数据仅供参考：课表、考试、成绩、水电与校园网数据实时拉取自学校公开接口，可能受网络波动、系统维护或临时调课影响而产生延迟或误差，请务必以学校官方教务系统与通知为准。开发者不对因数据偏差或提醒延迟造成的迟到、漏考、断水断电等后果承担责任。\n\n" +
                        "3. 本地隐私安全：本应用无第三方账号云库，登录凭证仅加密保存在本机，绝不保存明文密码，亦不上传或收集个人隐私数据。\n\n" +
                        "继续使用即表示你已阅读并同意上述声明（可随时在「设置 → 关于 Drift」查看完整条款）。",
                    fontSize = 13.sp,
                    lineHeight = 19.sp
                )
            },
            confirmButton = {
                Button(onClick = { viewModel.acceptDisclaimer() }) {
                    Text("我已知晓并同意")
                }
            }
        )
    }

    LaunchedEffect(state.snackbarMessage) {
        val msg = state.snackbarMessage
        if (msg != null) {
            activeToastMessage = msg
            viewModel.consumeMessage()
        }
    }

    LaunchedEffect(activeToastMessage) {
        val current = activeToastMessage ?: return@LaunchedEffect
        delay(3000L)
        if (activeToastMessage == current) {
            activeToastMessage = null
        }
    }

    Scaffold(
        containerColor = palette.background
    ) { _ ->
        Box(
            modifier = Modifier
                .fillMaxSize()
                .background(palette.background)
        ) {
            // Active Tab Content (adaptive for edge-to-edge phones, foldables & tablets)
            Box(
                modifier = Modifier
                    .fillMaxSize()
                    .windowInsetsPadding(WindowInsets.displayCutout.only(WindowInsetsSides.Horizontal))
                    .onGloballyPositioned { coords ->
                        val pos = coords.positionInRoot()
                        if ((pos - tabBackdropRootOffset).getDistanceSquared() > 1f) {
                            tabBackdropRootOffset = pos
                        }
                    }
                    .drawWithContent {
                        if (state.liquidGlassEnabled && LiquidGlassSupport.isAgslSupported && size.width >= 1f && size.height >= 1f) {
                            tabBackdropLayer.record {
                                drawRect(palette.background)
                                this@drawWithContent.drawContent()
                            }
                            drawLayer(tabBackdropLayer)
                        } else {
                            this@drawWithContent.drawContent()
                        }
                    },
                contentAlignment = Alignment.TopCenter
            ) {
                Box(
                    modifier = Modifier
                        .fillMaxSize()
                        .widthIn(max = 720.dp)
                ) {
                    when (currentTab) {
                        DriftTab.SCHEDULE -> ScheduleMainPage(
                            state = state,
                            viewModel = viewModel,
                            bottomContentPadding = bottomBarInsetDp,
                            partnerMenuMorphProvider = { partnerMenuMorph.value },
                            onPartnerAnchorPositioned = { topRightInRoot ->
                                if ((topRightInRoot - partnerMenuAnchorTopRight).getDistanceSquared() > 1f) {
                                    partnerMenuAnchorTopRight = topRightInRoot
                                }
                            },
                            onOpenPartnerMenu = { showPartnerMenu = true },
                            onOpenAccountSettings = { currentTab = DriftTab.SETTINGS },
                            onOpenPartnerSettings = {
                                settingsOpenPartnerNonce = System.nanoTime()
                                currentTab = DriftTab.SETTINGS
                            }
                        )
                        DriftTab.LIFE -> LifeScreen(
                            state = state,
                            viewModel = viewModel,
                            bottomContentPadding = bottomBarInsetDp
                        )
                        DriftTab.ACADEMIC -> AcademicScreen(
                            state = state,
                            viewModel = viewModel,
                            bottomContentPadding = bottomBarInsetDp,
                            requestedSubTab = requestedAcademicSubTab,
                            subTabNonce = academicSubTabNonce,
                            onConsumeSubTabNonce = { academicSubTabNonce = 0L }
                        )
                        DriftTab.SETTINGS -> SettingsScreen(
                            state = state,
                            viewModel = viewModel,
                            bottomContentPadding = bottomBarInsetDp,
                            openPartnerNonce = settingsOpenPartnerNonce,
                            onConsumeOpenPartnerNonce = { settingsOpenPartnerNonce = 0L },
                            onSubPageChanged = { isSettingsInSubPage = it }
                        )
                    }
                }
            }

            // iOS 26 Floating Full-Capsule Liquid Glass Bottom Tab Bar (auto-hides in Settings sub-pages)
            AnimatedVisibility(
                visible = !(currentTab == DriftTab.SETTINGS && isSettingsInSubPage),
                enter = slideInVertically(initialOffsetY = { it }) + fadeIn(tween(180)),
                exit = slideOutVertically(targetOffsetY = { it }) + fadeOut(tween(150)),
                modifier = Modifier
                    .align(Alignment.BottomCenter)
                    .fillMaxWidth()
            ) {
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .onGloballyPositioned { coords ->
                        tabBarHeightPx = coords.size.height
                    }
                    .navigationBarsPadding()
                    .windowInsetsPadding(WindowInsets.displayCutout.only(WindowInsetsSides.Horizontal))
                    .padding(horizontal = 16.dp, vertical = 10.dp),
                contentAlignment = Alignment.Center
            ) {
                val tabs = DriftTab.entries
                val selectedTabIndex = tabs.indexOf(currentTab).coerceAtLeast(0)
                val coroutineScope = rememberCoroutineScope()
                val haptic = LocalHapticFeedback.current
                val touchSlop = LocalViewConfiguration.current.touchSlop
                val physics = rememberLiquidGlassDropletPhysics(maxOverscrollDp = 7.dp)
                var barRootOffset by remember { mutableStateOf(Offset.Zero) }
                val isDropletActive by remember(state.liquidGlassEnabled) {
                    derivedStateOf { state.liquidGlassEnabled && physics.morph.value > 0.005f }
                }

                val barHeightDp = 62.dp
                val innerPadDp = 4.dp
                val barHeightPx = with(density) { barHeightDp.toPx() }
                val innerPadPx = with(density) { innerPadDp.toPx() }
                val innerHeightPx = (barHeightPx - innerPadPx * 2f).coerceAtLeast(1f)
                val restPillColor = if (palette.isDark) {
                    Color.White.copy(alpha = 0.16f)
                } else {
                    Color.Black.copy(alpha = 0.068f)
                }

                BoxWithConstraints(
                    modifier = Modifier
                        .widthIn(max = 440.dp)
                        .fillMaxWidth()
                        .height(barHeightDp)
                        .onGloballyPositioned { coords ->
                            val pos = coords.positionInRoot()
                            if ((pos - barRootOffset).getDistanceSquared() > 1f) {
                                barRootOffset = pos
                            }
                        }
                        .graphicsLayer {
                            val m = if (state.liquidGlassEnabled) physics.morph.value else 0f
                            val shift = physics.overscrollPx.value * 0.22f
                            translationX = shift
                            val edgeRatio = if (physics.maxOverscrollPx > 0f) {
                                (abs(physics.overscrollPx.value) / physics.maxOverscrollPx).coerceIn(0f, 1f)
                            } else 0f
                            // Subtle buoyant bar lift + elastic horizontal pull (matching iOS 26 App Store)
                            scaleX = lerpFloat(1f, 1.016f, m) + edgeRatio * 0.014f
                            scaleY = lerpFloat(1f, 1.022f, m)
                        }
                ) {
                    val tabCount = tabs.size
                    val tabWidth = (maxWidth - innerPadDp * 2) / tabCount
                    val tabWidthPx = with(density) { tabWidth.toPx() }
                    val maxOffsetPx = (tabWidthPx * (tabCount - 1)).coerceAtLeast(0f)

                    val indicatorOffsetPx = remember { Animatable(selectedTabIndex * tabWidthPx) }
                    var isDragging by remember { mutableStateOf(false) }
                    var hoverIndex by remember { mutableIntStateOf(selectedTabIndex) }
                    val latestCurrentTab by rememberUpdatedState(currentTab)

                    // Keep indicator synchronized on external/programmatic tab changes or width resize
                    LaunchedEffect(selectedTabIndex, tabWidthPx) {
                        if (!isDragging && tabWidthPx > 0f) {
                            hoverIndex = selectedTabIndex
                            indicatorOffsetPx.animateTo(
                                targetValue = tabWidthPx * selectedTabIndex,
                                animationSpec = spring(
                                    dampingRatio = 0.76f,
                                    stiffness = 360f
                                )
                            )
                        }
                    }

                    Box(
                        modifier = Modifier
                            .fillMaxSize()
                            .pointerInput(tabWidthPx, tabCount) {
                                if (tabWidthPx <= 0f) return@pointerInput
                                awaitEachGesture {
                                    val down = awaitFirstDown(requireUnconsumed = false)
                                    val downX = (down.position.x - innerPadPx).coerceIn(0f, maxOffsetPx + tabWidthPx)
                                    physics.onPressDown()
                                    var hasDragged = false
                                    var totalDragX = 0f
                                    var unclampedX = indicatorOffsetPx.value
                                    var lastTimeMs = down.uptimeMillis
                                    var completedNormally = false

                                    try {
                                        while (true) {
                                            val event = awaitPointerEvent()
                                            val change = event.changes.firstOrNull { it.id == down.id }
                                                ?: break

                                            if (!change.pressed) {
                                                change.consume()
                                                break
                                            }

                                            val dx = change.positionChange().x
                                            val dtMs = (change.uptimeMillis - lastTimeMs).coerceAtLeast(1L)
                                            lastTimeMs = change.uptimeMillis
                                            totalDragX += dx

                                            if (!hasDragged && abs(totalDragX) > touchSlop) {
                                                hasDragged = true
                                                isDragging = true
                                                // If user began dragging outside the active pill, snap pill to finger center
                                                val grabbedInsidePill = downX in indicatorOffsetPx.value..(indicatorOffsetPx.value + tabWidthPx)
                                                unclampedX = if (grabbedInsidePill) {
                                                    indicatorOffsetPx.value + totalDragX
                                                } else {
                                                    (change.position.x - innerPadPx) - tabWidthPx * 0.5f
                                                }
                                                val excess = when {
                                                    unclampedX < 0f -> unclampedX
                                                    unclampedX > maxOffsetPx -> unclampedX - maxOffsetPx
                                                    else -> 0f
                                                }
                                                physics.onDragStep(totalDragX, dtMs, excess)
                                                val clamped = unclampedX.coerceIn(0f, maxOffsetPx)
                                                coroutineScope.launch {
                                                    indicatorOffsetPx.snapTo(clamped)
                                                }
                                                val idx = ((clamped + tabWidthPx * 0.5f) / tabWidthPx).toInt().coerceIn(0, tabCount - 1)
                                                if (idx != hoverIndex) {
                                                    hoverIndex = idx
                                                    haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                                                }
                                                change.consume()
                                            } else if (hasDragged && dx != 0f) {
                                                unclampedX += dx
                                                val excess = when {
                                                    unclampedX < 0f -> unclampedX
                                                    unclampedX > maxOffsetPx -> unclampedX - maxOffsetPx
                                                    else -> 0f
                                                }
                                                physics.onDragStep(dx, dtMs, excess)
                                                val clamped = unclampedX.coerceIn(0f, maxOffsetPx)
                                                coroutineScope.launch {
                                                    indicatorOffsetPx.snapTo(clamped)
                                                }
                                                val idx = ((clamped + tabWidthPx * 0.5f) / tabWidthPx).toInt().coerceIn(0, tabCount - 1)
                                                if (idx != hoverIndex) {
                                                    hoverIndex = idx
                                                    haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                                                }
                                                change.consume()
                                            }
                                        }

                                        completedNormally = true
                                        isDragging = false
                                        val prevIdx = tabs.indexOf(latestCurrentTab).coerceAtLeast(0)
                                        val targetIdx = if (hasDragged) {
                                            ((indicatorOffsetPx.value + tabWidthPx * 0.5f) / tabWidthPx)
                                                .toInt()
                                                .coerceIn(0, tabCount - 1)
                                        } else {
                                            (downX / tabWidthPx).toInt().coerceIn(0, tabCount - 1)
                                        }
                                        hoverIndex = targetIdx
                                        physics.onRelease(wasDrag = hasDragged, jumpSteps = abs(targetIdx - prevIdx))
                                        currentTab = tabs[targetIdx]
                                        coroutineScope.launch {
                                            indicatorOffsetPx.animateTo(
                                                targetValue = targetIdx * tabWidthPx,
                                                animationSpec = spring(
                                                    dampingRatio = 0.76f,
                                                    stiffness = 360f
                                                )
                                            )
                                        }
                                    } finally {
                                        isDragging = false
                                        if (!completedNormally) {
                                            physics.onRelease(wasDrag = true, jumpSteps = 0)
                                        }
                                    }
                                }
                            }
                    ) {
                        // Layer A: Outer 62dp Frosted Liquid Glass Capsule Backdrop
                        // Uses unscaled parent root offset so scaling the bar NEVER triggers 120Hz recompositions!
                        FloatingGlassBar(
                            backdropLayer = tabBackdropLayer,
                            backdropRootOffset = tabBackdropRootOffset,
                            liquidGlassEnabled = state.liquidGlassEnabled,
                            cornerRadius = 31.dp,
                            shape = CircleShape,
                            unscaledRootOffsetProvider = { barRootOffset },
                            modifier = Modifier.fillMaxSize()
                        ) {}

                        // Layer B: Sharp Foreground (resting pill + unselected & optically magnified active Tabs)
                        // Drawn directly with ZERO offscreen GraphicsLayer.record -> 0 stale drag lag & 0 RenderThread races!
                        Box(
                            modifier = Modifier.fillMaxSize()
                        ) {
                            // Resting flat soft-gray pill (matches iOS 26 idle state; fades out as crystal droplet inflates)
                            Box(
                                modifier = Modifier
                                    .padding(innerPadDp)
                                    .offset {
                                        IntOffset((indicatorOffsetPx.value + physics.overscrollPx.value).roundToInt(), 0)
                                    }
                                    .width(tabWidth)
                                    .fillMaxSize()
                                    .graphicsLayer {
                                        alpha = if (state.liquidGlassEnabled) {
                                            (1f - physics.morph.value * 3.8f).coerceIn(0f, 1f)
                                        } else {
                                            1f
                                        }
                                    }
                                    .clip(CircleShape)
                                    .background(restPillColor)
                            )

                            // Unselected Neutral Tabs (punched out inside the active pill/droplet via ClipOp.Difference -> 0 black/blue ghosting!)
                            val inactiveColor = if (palette.isDark) Color(0xFFAEAEB2) else Color(0xFF2C2C2E)
                            Row(
                                modifier = Modifier
                                    .fillMaxSize()
                                    .padding(innerPadDp)
                                    .drawWithContent {
                                        val m = if (state.liquidGlassEnabled) physics.morph.value else 0f
                                        val stretch = (1f + physics.jellyStretch.value).coerceIn(0.90f, 1.15f)
                                        val cx = indicatorOffsetPx.value + physics.overscrollPx.value + tabWidthPx * 0.5f
                                        val cy = size.height * 0.5f
                                        val scaledW = tabWidthPx * lerpFloat(1f, 1.13f, m) * stretch
                                        val scaledH = size.height * lerpFloat(1f, 1.32f, m) / sqrt(stretch)
                                        val radius = scaledH * 0.5f
                                        val clip = Path().apply {
                                            addRoundRect(
                                                RoundRect(
                                                    left = cx - scaledW * 0.5f,
                                                    top = cy - scaledH * 0.5f,
                                                    right = cx + scaledW * 0.5f,
                                                    bottom = cy + scaledH * 0.5f,
                                                    cornerRadius = CornerRadius(radius, radius)
                                                )
                                            )
                                        }
                                        clipPath(clip, clipOp = ClipOp.Difference) {
                                            this@drawWithContent.drawContent()
                                        }
                                    },
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                tabs.forEach { tab ->
                                    Column(
                                        modifier = Modifier
                                            .weight(1f)
                                            .fillMaxSize(),
                                        horizontalAlignment = Alignment.CenterHorizontally,
                                        verticalArrangement = Arrangement.Center
                                    ) {
                                        Icon(
                                            imageVector = tab.icon,
                                            contentDescription = tab.label,
                                            tint = inactiveColor,
                                            modifier = Modifier.size(23.dp)
                                        )
                                        Spacer(modifier = Modifier.height(2.dp))
                                        Text(
                                            text = tab.label,
                                            color = inactiveColor,
                                            style = TextStyle(
                                                fontSize = 11.sp,
                                                lineHeight = 13.sp,
                                                fontWeight = FontWeight.Medium,
                                                platformStyle = PlatformTextStyle(includeFontPadding = false)
                                            ),
                                            maxLines = 1
                                        )
                                    }
                                }
                            }

                            // Active iOS Blue Tabs dynamically clipped to the live lens pill
                            // (Placed inside barCompositeLayer so the overflowing droplet refracts & magnifies them!)
                            Row(
                                modifier = Modifier
                                    .fillMaxSize()
                                    .padding(innerPadDp)
                                    .drawWithContent {
                                        val m = if (state.liquidGlassEnabled) physics.morph.value else 0f
                                        val stretch = (1f + physics.jellyStretch.value).coerceIn(0.90f, 1.15f)
                                        val cx = indicatorOffsetPx.value + physics.overscrollPx.value + tabWidthPx * 0.5f
                                        val cy = size.height * 0.5f
                                        val scaledW = tabWidthPx * lerpFloat(1f, 1.13f, m) * stretch
                                        val scaledH = size.height * lerpFloat(1f, 1.32f, m) / sqrt(stretch)
                                        val radius = scaledH * 0.5f
                                        val clip = Path().apply {
                                            addRoundRect(
                                                RoundRect(
                                                    left = cx - scaledW * 0.5f,
                                                    top = cy - scaledH * 0.5f,
                                                    right = cx + scaledW * 0.5f,
                                                    bottom = cy + scaledH * 0.5f,
                                                    cornerRadius = CornerRadius(radius, radius)
                                                )
                                            )
                                        }
                                        clipPath(clip) {
                                            val mag = lerpFloat(1f, 1.11f, m)
                                            if (mag > 1.001f) {
                                                scale(scaleX = mag, scaleY = mag, pivot = Offset(cx, cy)) {
                                                    this@drawWithContent.drawContent()
                                                }
                                            } else {
                                                this@drawWithContent.drawContent()
                                            }
                                        }
                                    },
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                tabs.forEach { tab ->
                                    Column(
                                        modifier = Modifier
                                            .weight(1f)
                                            .fillMaxSize(),
                                        horizontalAlignment = Alignment.CenterHorizontally,
                                        verticalArrangement = Arrangement.Center
                                    ) {
                                        Icon(
                                            imageVector = tab.icon,
                                            contentDescription = null,
                                            tint = palette.accent,
                                            modifier = Modifier.size(23.dp)
                                        )
                                        Spacer(modifier = Modifier.height(2.dp))
                                        Text(
                                            text = tab.label,
                                            color = palette.accent,
                                            style = TextStyle(
                                                fontSize = 11.sp,
                                                lineHeight = 13.sp,
                                                fontWeight = FontWeight.SemiBold,
                                                platformStyle = PlatformTextStyle(includeFontPadding = false)
                                            ),
                                            maxLines = 1
                                        )
                                    }
                                }
                            }
                        }

                        // Overflowing iOS 26 Crystal Liquid Glass Droplet Lens (ON TOP of bar & text!)
                        if (isDropletActive) {
                            LiquidGlassDropletOverlay(
                                liquidGlassEnabled = state.liquidGlassEnabled,
                                morphProvider = { physics.morph.value },
                                jellyStretchProvider = { physics.jellyStretch.value },
                                centerXProvider = {
                                    innerPadPx + indicatorOffsetPx.value + physics.overscrollPx.value + tabWidthPx * 0.5f
                                },
                                centerYProvider = { barHeightPx * 0.5f },
                                baseWidthPx = tabWidthPx,
                                baseHeightPx = innerHeightPx,
                                expandScaleX = 1.13f,
                                expandScaleY = 1.32f,
                                cornerRadiusDp = null
                            )
                        }
                    }
                }
            }
            }

            // iOS 26 Photos-style Morphing Liquid Glass Popover Menu (replaces Material DropdownMenu)
            val partnerMenuItems = remember(
                state.hasPartnerSchedule,
                state.scheduleViewMode,
                state.partnerNickname
            ) {
                buildList {
                    if (state.hasPartnerSchedule) {
                        add(
                            LiquidGlassMenuItem(
                                label = "仅看自己",
                                icon = IosIcons.Person,
                                selected = state.scheduleViewMode == "self",
                                onClick = { viewModel.setScheduleViewMode("self") }
                            )
                        )
                        add(
                            LiquidGlassMenuItem(
                                label = "双人叠加",
                                icon = IosIcons.People,
                                selected = state.scheduleViewMode == "overlay",
                                onClick = { viewModel.setScheduleViewMode("overlay") }
                            )
                        )
                        add(
                            LiquidGlassMenuItem(
                                label = "仅看对方（${state.partnerNickname}）",
                                icon = IosIcons.Eye,
                                selected = state.scheduleViewMode == "partner",
                                dividerAfter = true,
                                onClick = { viewModel.setScheduleViewMode("partner") }
                            )
                        )
                    }
                    add(
                        LiquidGlassMenuItem(
                            label = "搭子课表绑定与同步设置",
                            icon = IosIcons.People,
                            dividerAfter = true,
                            onClick = {
                                settingsOpenPartnerNonce = System.nanoTime()
                                currentTab = DriftTab.SETTINGS
                            }
                        )
                    )
                    add(
                        LiquidGlassMenuItem(
                            label = "账号与全部设置",
                            icon = IosIcons.Gear,
                            isSecondary = true,
                            onClick = { currentTab = DriftTab.SETTINGS }
                        )
                    )
                }
            }
            val showPartnerBadgeInMenu = state.hasPartnerSchedule && state.scheduleViewMode != "self"
            val partnerInitialInMenu = state.partnerNickname.trim().firstOrNull()?.toString() ?: "搭"
            LiquidGlassPopoverMenu(
                expanded = showPartnerMenu && currentTab == DriftTab.SCHEDULE,
                onDismiss = { showPartnerMenu = false },
                items = partnerMenuItems,
                anchorTopRightInRoot = partnerMenuAnchorTopRight,
                backdropLayer = tabBackdropLayer,
                backdropRootOffset = tabBackdropRootOffset,
                liquidGlassEnabled = state.liquidGlassEnabled,
                morphAnim = partnerMenuMorph,
                menuWidth = 244.dp,
                anchorIconContent = {
                    if (showPartnerBadgeInMenu) {
                        Box(
                            modifier = Modifier
                                .fillMaxSize()
                                .clip(CircleShape)
                                .background(Color(0xFF14B8A6)),
                            contentAlignment = Alignment.Center
                        ) {
                            Text(
                                text = partnerInitialInMenu,
                                color = Color.White,
                                fontSize = 14.sp,
                                fontWeight = FontWeight.Bold
                            )
                        }
                    } else {
                        Icon(
                            imageVector = IosIcons.Person,
                            contentDescription = "个人与搭子课表",
                            tint = palette.accent,
                            modifier = Modifier.size(18.dp)
                        )
                    }
                }
            )

            // iOS-style Top Floating Pill Toast (replaces Android Material black bottom Snackbar)
            AnimatedVisibility(
                visible = activeToastMessage != null,
                enter = slideInVertically(initialOffsetY = { -it }) + fadeIn(),
                exit = slideOutVertically(targetOffsetY = { -it }) + fadeOut(),
                modifier = Modifier
                    .align(Alignment.TopCenter)
                    .statusBarsPadding()
                    .padding(top = 10.dp, start = 20.dp, end = 20.dp)
            ) {
                val toastText = activeToastMessage.orEmpty()
                val isError = toastText.contains("失败") || toastText.contains("错误") ||
                    toastText.contains("拒绝") || toastText.contains("异常") || toastText.contains("HTTP")
                val toastBg = if (palette.isDark) Color(0xF21C1C1E) else Color(0xF7FFFFFF)
                val toastBorder = if (palette.isDark) Color.White.copy(alpha = 0.14f) else Color.Black.copy(alpha = 0.08f)
                Row(
                    modifier = Modifier
                        .shadow(
                            elevation = if (palette.isDark) 10.dp else 12.dp,
                            shape = RoundedCornerShape(24.dp),
                            ambientColor = Color.Black.copy(alpha = if (palette.isDark) 0.40f else 0.10f),
                            spotColor = Color.Black.copy(alpha = if (palette.isDark) 0.45f else 0.12f)
                        )
                        .clip(RoundedCornerShape(24.dp))
                        .background(toastBg)
                        .border(BorderStroke(0.5.dp, toastBorder), RoundedCornerShape(24.dp))
                        .clickable { activeToastMessage = null }
                        .padding(horizontal = 16.dp, vertical = 11.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Box(
                        modifier = Modifier
                            .size(7.dp)
                            .clip(CircleShape)
                            .background(if (isError) palette.danger else palette.accent)
                    )
                    Spacer(modifier = Modifier.width(10.dp))
                    Text(
                        text = toastText,
                        color = palette.textPrimary,
                        fontSize = 13.sp,
                        fontWeight = FontWeight.Medium,
                        maxLines = 3,
                        overflow = TextOverflow.Ellipsis
                    )
                }
            }
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class, ExperimentalFoundationApi::class)
@Composable
private fun ScheduleMainPage(
    state: ScheduleUiState,
    viewModel: ScheduleViewModel,
    bottomContentPadding: Dp,
    partnerMenuMorphProvider: () -> Float = { 0f },
    onPartnerAnchorPositioned: (Offset) -> Unit = {},
    onOpenPartnerMenu: () -> Unit = {},
    onOpenAccountSettings: () -> Unit,
    onOpenPartnerSettings: () -> Unit = onOpenAccountSettings
) {
    val palette = LocalGlassPalette.current
    val context = LocalContext.current
    val density = LocalDensity.current
    val haptic = LocalHapticFeedback.current
    val coroutineScope = rememberCoroutineScope()

    var editingNoteEvent by remember { mutableStateOf<CourseEvent?>(null) }
    var deletingCourseTarget by remember { mutableStateOf<Pair<CourseEvent, Int>?>(null) }
    var longPressedEvent by remember { mutableStateOf<CourseEvent?>(null) }
    var editingOverrideEvent by remember { mutableStateOf<CourseEvent?>(null) }
    var editingFocusReschedule by remember { mutableStateOf(false) }
    var addingCustomSlot by remember { mutableStateOf<Triple<Int, Int, Int>?>(null) } // (weekday, startSec, week)
    var pendingDragMove by remember { mutableStateOf<PendingDragReschedule?>(null) }
    var isDraggingCourse by remember { mutableStateOf(false) }
    var showWeekJumpDialog by remember { mutableStateOf(false) }
    var isPeekingPartner by remember { mutableStateOf(false) }
    var isPartnerBtnPressed by remember { mutableStateOf(false) }

    val now = remember(state.selectedDate, state.cached) { LocalDateTime.now() }
    val today = now.toLocalDate()
    val ownSchedule = state.cached.schedule
    val partnerSchedule = state.partnerSchedule
    val partnerInitial = state.partnerNickname.trim().take(1).ifBlank { "搭" }
    val partnerTeal = if (palette.isDark) Color(0xFF40C8E0) else Color(0xFF30B0C7)
    val showingPartnerFull = partnerSchedule != null && (isPeekingPartner || state.scheduleViewMode == "partner")
    val overlayPartner = partnerSchedule != null && !isPeekingPartner && state.scheduleViewMode == "overlay"
    val schedule = if (showingPartnerFull) partnerSchedule!! else ownSchedule
    val currentActualWeek = ownSchedule.weekNumberAt(today)
    val selectedWeek = ownSchedule.weekNumberAt(state.selectedDate).coerceIn(1, 30)
    val selectedDayIndex = state.selectedDate.dayOfWeek.value - 1 // 0..6

    // HorizontalPager for seamless 1:1 finger-tracking week swiping (weeks 1..30)
    val weekPagerState = rememberPagerState(
        initialPage = (selectedWeek - 1).coerceIn(0, 29),
        pageCount = { 30 }
    )
    // Sync pager -> ViewModel when user swipes
    LaunchedEffect(weekPagerState.currentPage) {
        val pageWeek = weekPagerState.currentPage + 1
        if (pageWeek != selectedWeek) {
            val targetMonday = schedule.semesterStart.plusWeeks((pageWeek - 1).toLong())
            viewModel.selectDate(targetMonday.plusDays(selectedDayIndex.toLong()))
        }
    }
    // Sync ViewModel -> pager when user taps < / > / Today / Jump
    LaunchedEffect(selectedWeek) {
        val targetPage = (selectedWeek - 1).coerceIn(0, 29)
        if (weekPagerState.currentPage != targetPage) {
            weekPagerState.animateScrollToPage(targetPage)
        }
    }

    // Main schedule wallpaper bitmap (optional)
    val mainBgBitmap = remember(state.hasMainBg, state.mainBgVersion) {
        if (state.hasMainBg) WidgetBackgroundStore.loadMainBackground(context) else null
    }

    val headerSurface = if (mainBgBitmap != null) {
        if (palette.isDark) Color(0xCC1C1C1E) else Color(0xE6FFFFFF)
    } else {
        palette.solidCard
    }

    Box(
        modifier = Modifier
            .fillMaxSize()
            .background(palette.background)
    ) {
        // Optional Main Schedule Wallpaper behind course content
        if (mainBgBitmap != null) {
            val blurMod = if (state.mainBgBlurRadius > 0.5f) {
                Modifier.blur(state.mainBgBlurRadius.dp)
            } else {
                Modifier
            }
            Image(
                bitmap = mainBgBitmap.asImageBitmap(),
                contentDescription = null,
                contentScale = ContentScale.Crop,
                modifier = Modifier
                    .fillMaxSize()
                    .then(blurMod)
            )
            Box(
                modifier = Modifier
                    .fillMaxSize()
                    .background(
                        if (palette.isDark) Color.Black.copy(alpha = state.mainBgDimAlpha)
                        else Color.White.copy(alpha = state.mainBgDimAlpha)
                    )
            )
        }

        Column(modifier = Modifier.fillMaxSize()) {
            // === Merged Sticky White Header (ZERO drop shadow, 0.5dp bottom hairline) ===
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .background(headerSurface)
                    .statusBarsPadding()
            ) {
                // Row 1: Symmetrical centered title bar
                Box(
                    modifier = Modifier
                        .fillMaxWidth()
                        .height(52.dp)
                        .padding(horizontal = 8.dp),
                    contentAlignment = Alignment.Center
                ) {
                    // Left: Grid / List switch
                    IosCircleIconButton(
                        icon = if (state.isWeekGridView) IosIcons.ListAgenda else IosIcons.Grid,
                        contentDescription = if (state.isWeekGridView) "切回日列表" else "切到周网格",
                        onClick = { viewModel.toggleWeekGridView() },
                        modifier = Modifier.align(Alignment.CenterStart)
                    )

                    // Center: Title
                    Text(
                        text = "课表",
                        color = palette.textPrimary,
                        fontSize = 20.sp,
                        fontWeight = FontWeight.Bold
                    )

                    // Right: Refresh + Account
                    Row(
                        modifier = Modifier.align(Alignment.CenterEnd),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        if (state.isSyncing) {
                            Box(
                                modifier = Modifier.size(48.dp),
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
                                contentDescription = "刷新课表",
                                onClick = { viewModel.syncNow() }
                            )
                        }
                        // Right-most circular Liquid Glass Pebble button: reuses Person slot for partner mode + hold-to-peek
                        Box {
                            val showPartnerAvatar = state.hasPartnerSchedule && (isPeekingPartner || state.scheduleViewMode != "self")
                            Box(
                                modifier = Modifier
                                    .size(48.dp)
                                    .onGloballyPositioned { coords ->
                                        val pos = coords.positionInRoot()
                                        // Top-right corner of the 36dp circle inside the 48dp touch target
                                        val insetPx = (coords.size.width - with(density) { 36.dp.toPx() }) * 0.5f
                                        onPartnerAnchorPositioned(
                                            Offset(
                                                x = pos.x + coords.size.width - insetPx,
                                                y = pos.y + insetPx
                                            )
                                        )
                                    }
                                    .graphicsLayer {
                                        // Hands off seamlessly to the unified PathOperation.Union liquid glass silhouette while menu morphs!
                                        val m = partnerMenuMorphProvider().coerceIn(0f, 1f)
                                        alpha = if (m > 0.008f) 0f else 1f
                                    }
                                    .clip(CircleShape)
                                    .pointerInput(state.hasPartnerSchedule) {
                                        detectTapGestures(
                                            onPress = {
                                                isPartnerBtnPressed = true
                                                var peekTriggered = false
                                                val peekJob = if (state.hasPartnerSchedule) {
                                                    coroutineScope.launch {
                                                        delay(280L)
                                                        peekTriggered = true
                                                        haptic.performHapticFeedback(HapticFeedbackType.LongPress)
                                                        isPeekingPartner = true
                                                    }
                                                } else null
                                                val released = tryAwaitRelease()
                                                peekJob?.cancel()
                                                isPartnerBtnPressed = false
                                                if (peekTriggered) {
                                                    isPeekingPartner = false
                                                } else if (released) {
                                                    onOpenPartnerMenu()
                                                }
                                            }
                                        )
                                    },
                                contentAlignment = Alignment.Center
                            ) {
                                Box(
                                    modifier = Modifier
                                        .size(36.dp)
                                        .iosGlassPebbleSurface(
                                            liquidGlassEnabled = state.liquidGlassEnabled,
                                            shape = CircleShape,
                                            isPressed = isPartnerBtnPressed,
                                            accentFill = if (showPartnerAvatar) partnerTeal else null
                                        ),
                                    contentAlignment = Alignment.Center
                                ) {
                                    if (showPartnerAvatar) {
                                        Text(
                                            text = partnerInitial,
                                            color = Color.White,
                                            fontSize = 14.sp,
                                            fontWeight = FontWeight.Bold
                                        )
                                    } else {
                                        Icon(
                                            imageVector = IosIcons.Person,
                                            contentDescription = "搭子对照与账户",
                                            tint = palette.accent,
                                            modifier = Modifier.size(18.dp)
                                        )
                                    }
                                }
                                if (state.hasPartnerSchedule && !showPartnerAvatar) {
                                    Box(
                                        modifier = Modifier
                                            .align(Alignment.BottomEnd)
                                            .padding(end = 6.dp, bottom = 6.dp)
                                            .size(9.dp)
                                            .clip(CircleShape)
                                            .background(partnerTeal)
                                            .border(1.5.dp, headerSurface, CircleShape)
                                    )
                                }
                            }
                        }
                    }
                }

                AnimatedVisibility(visible = state.isSyncing && state.syncProgress.isNotEmpty()) {
                    Text(
                        text = state.syncProgress,
                        color = palette.accent,
                        fontSize = 12.sp,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                        modifier = Modifier.padding(horizontal = 20.dp, vertical = 2.dp)
                    )
                }

                // Row 2: Week number + "本周" badge + date/semester + dynamic "今天" pill + < > buttons
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(start = 18.dp, end = 12.dp, top = 4.dp, bottom = 6.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Column(
                        modifier = Modifier
                            .weight(1f)
                            .clip(RoundedCornerShape(8.dp))
                            .clickable { showWeekJumpDialog = true }
                            .padding(vertical = 2.dp)
                    ) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Text(
                                text = "第 $selectedWeek 周",
                                color = palette.textPrimary,
                                fontSize = 22.sp,
                                fontWeight = FontWeight.Bold,
                                letterSpacing = (-0.4).sp
                            )
                            if (selectedWeek == currentActualWeek) {
                                Spacer(modifier = Modifier.width(8.dp))
                                Box(
                                    modifier = Modifier
                                        .clip(RoundedCornerShape(99.dp))
                                        .background(palette.accentSoft)
                                        .padding(horizontal = 8.dp, vertical = 2.dp)
                                ) {
                                    Text(
                                        text = "本周",
                                        color = palette.accent,
                                        fontSize = 11.sp,
                                        fontWeight = FontWeight.SemiBold
                                    )
                                }
                            }
                        }
                        Spacer(modifier = Modifier.height(2.dp))
                        val dateSubtitle = buildString {
                            append("${state.selectedDate.monthValue}月${state.selectedDate.dayOfMonth}日")
                            if (schedule.semesterCode.isNotBlank()) {
                                append(" · ")
                                append(schedule.semesterCode)
                            }
                        }
                        Text(
                            text = dateSubtitle,
                            color = palette.textSecondary,
                            fontSize = 12.sp,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis
                        )
                    }

                    // Dynamic "今天" capsule slides in ONLY when navigated away from today
                    AnimatedVisibility(
                        visible = state.selectedDate != today,
                        enter = slideInHorizontally(initialOffsetX = { it / 2 }) + fadeIn(tween(180)),
                        exit = slideOutHorizontally(targetOffsetX = { it / 2 }) + fadeOut(tween(150))
                    ) {
                        Box(
                            modifier = Modifier
                                .padding(end = 6.dp)
                                .clip(RoundedCornerShape(99.dp))
                                .background(palette.accentSoft)
                                .clickable { viewModel.jumpToToday() }
                                .padding(horizontal = 11.dp, vertical = 6.dp)
                        ) {
                            Text(
                                text = "今天",
                                color = palette.accent,
                                fontSize = 12.sp,
                                fontWeight = FontWeight.SemiBold
                            )
                        }
                    }

                    // Symmetrical < > Liquid Glass Pebble circular buttons
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        val prevInteraction = remember { MutableInteractionSource() }
                        val prevPressed by prevInteraction.collectIsPressedAsState()
                        val nextInteraction = remember { MutableInteractionSource() }
                        val nextPressed by nextInteraction.collectIsPressedAsState()

                        Box(
                            modifier = Modifier
                                .size(34.dp)
                                .iosGlassPebbleSurface(
                                    liquidGlassEnabled = state.liquidGlassEnabled,
                                    shape = CircleShape,
                                    isPressed = prevPressed
                                )
                                .clickable(
                                    interactionSource = prevInteraction,
                                    indication = null
                                ) { viewModel.shiftWeek(-1) },
                            contentAlignment = Alignment.Center
                        ) {
                            Icon(
                                imageVector = IosIcons.ChevronLeft,
                                contentDescription = "上一周",
                                tint = palette.accent,
                                modifier = Modifier.size(16.dp)
                            )
                        }
                        Box(
                            modifier = Modifier
                                .size(34.dp)
                                .iosGlassPebbleSurface(
                                    liquidGlassEnabled = state.liquidGlassEnabled,
                                    shape = CircleShape,
                                    isPressed = nextPressed
                                )
                                .clickable(
                                    interactionSource = nextInteraction,
                                    indication = null
                                ) { viewModel.shiftWeek(1) },
                            contentAlignment = Alignment.Center
                        ) {
                            Icon(
                                imageVector = IosIcons.ChevronRight,
                                contentDescription = "下一周",
                                tint = palette.accent,
                                modifier = Modifier.size(16.dp)
                            )
                        }
                    }
                }

                // Row 3: HorizontalPager Weekday Strip (Day View)
                AnimatedVisibility(visible = !state.isWeekGridView) {
                    HorizontalPager(
                        state = weekPagerState,
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(horizontal = 10.dp)
                            .padding(bottom = 8.dp)
                    ) { page ->
                        val pageMonday = schedule.semesterStart.plusWeeks(page.toLong())
                        val pageDays = remember(pageMonday) { (0L..6L).map { pageMonday.plusDays(it) } }
                        val highlightDate = if (page + 1 == selectedWeek) {
                            state.selectedDate
                        } else {
                            pageDays[selectedDayIndex.coerceIn(0, 6)]
                        }
                        SpringSlidingWeekdayStrip(
                            weekDays = pageDays,
                            selectedDate = highlightDate,
                            today = today,
                            liquidGlassEnabled = false,
                            hasCourseOn = { day -> schedule.eventsOn(day).isNotEmpty() },
                            onSelectDate = { viewModel.selectDate(it) }
                        )
                    }
                }

                HorizontalDivider(thickness = 0.5.dp, color = palette.separator)
            }

            // === Course Content Area ===
            if (state.isWeekGridView) {
                // Single-screen unified Week Grid (NO vertical scroll — dynamically scales slotHeight to fit all sections)
                HorizontalPager(
                    state = weekPagerState,
                    userScrollEnabled = !isDraggingCourse,
                    modifier = Modifier
                        .fillMaxWidth()
                        .weight(1f)
                        .padding(
                            start = 6.dp,
                            end = 6.dp,
                            top = 4.dp,
                            bottom = bottomContentPadding - 8.dp
                        )
                ) { page ->
                    val pageWeek = page + 1
                    val pageMonday = schedule.semesterStart.plusWeeks(page.toLong())
                    val pageDays = remember(pageMonday) { (0L..6L).map { pageMonday.plusDays(it) } }

                    WeekGridScheduleCard(
                        schedule = schedule,
                        weekDays = pageDays,
                        today = today,
                        colorTheme = state.courseColorTheme,
                        liquidGlassEnabled = state.liquidGlassEnabled,
                        partnerSchedule = if (overlayPartner) partnerSchedule else null,
                        partnerInitial = partnerInitial,
                        modifier = Modifier.fillMaxSize(),
                        onCourseClick = { editingNoteEvent = it },
                        onDragStateChanged = { isDraggingCourse = it },
                        onCourseDropped = { event, targetDay, targetStart, targetEnd ->
                            pendingDragMove = PendingDragReschedule(
                                event = event,
                                week = pageWeek,
                                targetDay = targetDay,
                                targetStart = targetStart,
                                targetEnd = targetEnd
                            )
                        },
                        onEmptyCellLongPress = { weekday, section ->
                            haptic.performHapticFeedback(HapticFeedbackType.LongPress)
                            addingCustomSlot = Triple(weekday, section, pageWeek)
                        }
                    )
                }
            } else {
                val targetDayCourses = remember(schedule, state.selectedDate) { schedule.eventsOn(state.selectedDate) }
                val partnerDayCourses = remember(partnerSchedule, state.selectedDate, overlayPartner) {
                    if (overlayPartner && partnerSchedule != null) partnerSchedule.eventsOn(state.selectedDate) else emptyList()
                }
                val targetNextDay = state.selectedDate.plusDays(1)
                val targetNextDayCourses = remember(schedule, targetNextDay) { schedule.eventsOn(targetNextDay) }
                val isViewingToday = state.selectedDate == today
                val focusEvent = if (isViewingToday) {
                    targetDayCourses.firstOrNull { !it.start.isAfter(now) && it.end.isAfter(now) }
                        ?: targetDayCourses.firstOrNull { it.end.isAfter(now) }
                } else {
                    null
                }

                LazyColumn(
                    modifier = Modifier
                        .fillMaxSize()
                        .pointerInput(state.selectedDate) {
                            var accum = 0f
                            detectHorizontalDragGestures(
                                onDragStart = { accum = 0f },
                                onHorizontalDrag = { _, dragAmount -> accum += dragAmount },
                                onDragEnd = {
                                    if (accum < -90f) {
                                        viewModel.selectDate(state.selectedDate.plusDays(1))
                                    } else if (accum > 90f) {
                                        viewModel.selectDate(state.selectedDate.minusDays(1))
                                    }
                                    accum = 0f
                                }
                            )
                        },
                    contentPadding = PaddingValues(
                        start = 16.dp,
                        end = 16.dp,
                        top = 12.dp,
                        bottom = bottomContentPadding + 16.dp
                    ),
                    verticalArrangement = Arrangement.spacedBy(10.dp)
                ) {
                    if (targetDayCourses.isEmpty() && partnerDayCourses.isEmpty()) {
                        item(key = "empty_day") {
                            Box(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .iosCardSurface(
                                        liquidGlassEnabled = state.liquidGlassEnabled,
                                        cornerRadius = 16.dp,
                                        hasWallpaper = mainBgBitmap != null
                                    )
                            ) {
                                Column(
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .padding(vertical = 40.dp, horizontal = 24.dp),
                                    horizontalAlignment = Alignment.CenterHorizontally
                                ) {
                                    Text(
                                        text = "当日无课",
                                        color = palette.textPrimary,
                                        fontSize = 16.sp,
                                        fontWeight = FontWeight.SemiBold
                                    )
                                    Spacer(modifier = Modifier.height(4.dp))
                                    Text(
                                        text = "留一点时间，给自己。",
                                        color = palette.textSecondary,
                                        fontSize = 13.sp
                                    )
                                }
                            }
                        }
                    } else {
                        // In overlay mode, interleave own courses + partner-only courses (when self is free) chronologically
                        val partnerOnlyCourses = if (overlayPartner) {
                            partnerDayCourses.filter { p ->
                                targetDayCourses.none { own -> p.start.isBefore(own.end) && p.end.isAfter(own.start) }
                            }
                        } else emptyList()

                        val mergedDayRows: List<Pair<CourseEvent, Boolean>> =
                            (targetDayCourses.map { it to false } + partnerOnlyCourses.map { it to true })
                                .sortedBy { it.first.start }

                        items(
                            items = mergedDayRows,
                            key = { (ev, isPartnerOnly) ->
                                "${if (isPartnerOnly) "p_" else "s_"}${ev.rule.stableCourseKey}_${ev.startSection}_${ev.endSection}_${ev.rule.overrideId ?: ""}"
                            }
                        ) { (event, isPartnerOnly) ->
                            if (isPartnerOnly) {
                                // Subtle teal-accented partner course card during self's free slot
                                Box(
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .iosCardSurface(
                                            liquidGlassEnabled = state.liquidGlassEnabled,
                                            highlighted = false,
                                            cornerRadius = 16.dp,
                                            hasWallpaper = mainBgBitmap != null
                                        )
                                ) {
                                    Row(
                                        modifier = Modifier
                                            .fillMaxWidth()
                                            .padding(horizontal = 14.dp, vertical = 12.dp),
                                        verticalAlignment = Alignment.CenterVertically
                                    ) {
                                        Box(
                                            modifier = Modifier
                                                .width(3.dp)
                                                .height(38.dp)
                                                .clip(RoundedCornerShape(99.dp))
                                                .background(partnerTeal.copy(alpha = 0.72f))
                                        )
                                        Spacer(modifier = Modifier.width(12.dp))
                                        Column(modifier = Modifier.weight(1f)) {
                                            Row(
                                                modifier = Modifier.fillMaxWidth(),
                                                verticalAlignment = Alignment.CenterVertically
                                            ) {
                                                Box(
                                                    modifier = Modifier
                                                        .clip(RoundedCornerShape(99.dp))
                                                        .background(partnerTeal.copy(alpha = 0.16f))
                                                        .padding(horizontal = 6.dp, vertical = 1.dp)
                                                ) {
                                                    Text(
                                                        text = partnerInitial,
                                                        color = partnerTeal,
                                                        fontSize = 10.sp,
                                                        fontWeight = FontWeight.Bold
                                                    )
                                                }
                                                Spacer(modifier = Modifier.width(6.dp))
                                                Text(
                                                    text = event.title,
                                                    color = palette.textPrimary.copy(alpha = 0.85f),
                                                    fontSize = 15.sp,
                                                    fontWeight = FontWeight.Medium,
                                                    maxLines = 1,
                                                    overflow = TextOverflow.Ellipsis,
                                                    modifier = Modifier.weight(1f)
                                                )
                                                Spacer(modifier = Modifier.width(8.dp))
                                                Text(
                                                    text = event.sectionLabel(),
                                                    color = partnerTeal,
                                                    fontSize = 11.sp,
                                                    fontWeight = FontWeight.Medium
                                                )
                                            }
                                            Spacer(modifier = Modifier.height(4.dp))
                                            Text(
                                                text = buildString {
                                                    append(event.timeRangeLabel())
                                                    if (event.room.isNotBlank()) {
                                                        append("  ")
                                                        append(event.room)
                                                    }
                                                },
                                                color = palette.textSecondary,
                                                fontSize = 12.sp,
                                                maxLines = 1,
                                                overflow = TextOverflow.Ellipsis
                                            )
                                        }
                                    }
                                }
                            } else {
                                val note = if (showingPartnerFull) null else state.notes.resolveFor(event)
                                val partnerOverlayHint = remember(event, partnerDayCourses, partnerInitial) {
                                    if (partnerDayCourses.isEmpty()) return@remember null
                                    val overlapping = partnerDayCourses.firstOrNull { p ->
                                        p.start.isBefore(event.end) && p.end.isAfter(event.start)
                                    } ?: return@remember null
                                    if (overlapping.title.trim().equals(event.title.trim(), ignoreCase = true)) {
                                        "共同"
                                    } else {
                                        val detail = overlapping.room.ifBlank {
                                            "${overlapping.timeRangeLabel().substringAfter("-")}下课"
                                        }
                                        "$partnerInitial · $detail"
                                    }
                                }
                                IosCourseCard(
                                    event = event,
                                    note = note,
                                    colorTheme = state.courseColorTheme,
                                    isToday = isViewingToday,
                                    isFocus = event == focusEvent,
                                    now = now,
                                    liquidGlassEnabled = state.liquidGlassEnabled,
                                    hasWallpaper = mainBgBitmap != null,
                                    partnerOverlayHint = partnerOverlayHint,
                                    onClick = { if (!showingPartnerFull) editingNoteEvent = event },
                                    onLongClick = {
                                        if (!showingPartnerFull) {
                                            haptic.performHapticFeedback(HapticFeedbackType.LongPress)
                                            longPressedEvent = event
                                        }
                                    }
                                )
                            }
                        }
                    }

                    item(key = "tomorrow_preview") {
                        Spacer(modifier = Modifier.height(6.dp))
                        TomorrowPreviewSection(
                            isActuallyTomorrow = isViewingToday,
                            nextDate = targetNextDay,
                            courses = targetNextDayCourses,
                            notes = state.notes,
                            liquidGlassEnabled = state.liquidGlassEnabled,
                            onCourseClick = { editingNoteEvent = it }
                        )
                    }
                }
            }
        }
    }

    // Week Jump Dialog
    if (showWeekJumpDialog) {
        var weekInput by remember(selectedWeek) { mutableStateOf(selectedWeek.toString()) }
        val parsedWeek = weekInput.trim().toIntOrNull()
        val isValidWeek = parsedWeek != null && parsedWeek in 1..30
        AlertDialog(
            onDismissRequest = { showWeekJumpDialog = false },
            containerColor = palette.solidCard,
            titleContentColor = palette.textPrimary,
            textContentColor = palette.textSecondary,
            title = { Text(text = "跳转至指定周次", fontSize = 17.sp, fontWeight = FontWeight.SemiBold) },
            text = {
                Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    Text(text = "输入第 1 – 30 周快速切换课表视图", fontSize = 13.sp, color = palette.textSecondary)
                    OutlinedTextField(
                        value = weekInput,
                        onValueChange = { raw -> weekInput = raw.filter { it.isDigit() }.take(2) },
                        singleLine = true,
                        label = { Text("目标周次") },
                        placeholder = { Text("例如 14") },
                        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number),
                        modifier = Modifier.fillMaxWidth()
                    )
                }
            },
            confirmButton = {
                TextButton(
                    onClick = {
                        if (isValidWeek) {
                            viewModel.jumpToWeek(parsedWeek!!)
                            showWeekJumpDialog = false
                        }
                    },
                    enabled = isValidWeek
                ) {
                    Text("跳转", color = if (isValidWeek) palette.accent else palette.textTertiary, fontWeight = FontWeight.SemiBold)
                }
            },
            dismissButton = {
                Row(horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                    TextButton(onClick = {
                        viewModel.jumpToToday()
                        showWeekJumpDialog = false
                    }) { Text("回到本周", color = palette.accent) }
                    TextButton(onClick = { showWeekJumpDialog = false }) { Text("取消", color = palette.textSecondary) }
                }
            }
        )
    }

    fun handleCourseSkip(event: CourseEvent, targetWeek: Int, scope: ScheduleOverrideScope) {
        if (event.rule.isCustom && event.rule.overrideId != null) {
            val existing = state.overrides.firstOrNull { it.id == event.rule.overrideId }
            val currentWeeks = existing?.weeks?.takeIf { it.isNotEmpty() } ?: event.rule.weeks
            val remaining = when (scope) {
                ScheduleOverrideScope.SINGLE_WEEK -> currentWeeks.filter { it != targetWeek }
                ScheduleOverrideScope.FROM_WEEK -> currentWeeks.filter { it < targetWeek }
                ScheduleOverrideScope.ALL_WEEKS -> emptyList()
            }
            if (remaining.isEmpty()) {
                viewModel.removeOverride(event.rule.overrideId)
            } else if (existing != null) {
                viewModel.addOrUpdateOverride(
                    existing.copy(
                        scope = if (remaining.size == 1) ScheduleOverrideScope.SINGLE_WEEK.raw else ScheduleOverrideScope.ALL_WEEKS.raw,
                        targetWeek = if (remaining.size == 1) remaining.first() else null,
                        weeks = remaining
                    ),
                    toast = when (scope) {
                        ScheduleOverrideScope.SINGLE_WEEK -> "已删除「${event.title}」第 $targetWeek 周日程"
                        ScheduleOverrideScope.FROM_WEEK -> "已删除「${event.title}」第 $targetWeek 周及后续日程"
                        ScheduleOverrideScope.ALL_WEEKS -> "已删除自建日程「${event.title}」"
                    }
                )
            }
            return
        }

        val toast = when (scope) {
            ScheduleOverrideScope.SINGLE_WEEK -> "已将「${event.title}」第 $targetWeek 周设为停课"
            ScheduleOverrideScope.FROM_WEEK -> "已隐藏「${event.title}」第 $targetWeek 周及后续周次"
            ScheduleOverrideScope.ALL_WEEKS -> "已隐藏整门课程「${event.title}」"
        }
        viewModel.addOrUpdateOverride(
            ScheduleOverride(
                type = ScheduleOverrideType.SKIP.raw,
                courseKey = event.rule.stableCourseKey,
                scope = scope.raw,
                targetWeek = if (scope == ScheduleOverrideScope.ALL_WEEKS) null else targetWeek,
                name = event.title
            ),
            toast = toast
        )
    }

    // Course Note Editor ModalBottomSheet (Tap)
    val noteEvent = editingNoteEvent
    if (noteEvent != null) {
        val noteEventWeek = ownSchedule.weekNumberAt(noteEvent.start.toLocalDate()).coerceIn(1, 30)
        val sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)
        ModalBottomSheet(
            onDismissRequest = { editingNoteEvent = null },
            sheetState = sheetState,
            containerColor = palette.solidCard
        ) {
            CourseNoteSheetContent(
                event = noteEvent,
                eventWeek = noteEventWeek,
                notes = state.notes,
                onSave = { scope, text ->
                    viewModel.saveCourseNote(noteEvent, scope, text)
                    editingNoteEvent = null
                },
                onDelete = { scope ->
                    viewModel.deleteCourseNote(noteEvent, scope)
                    editingNoteEvent = null
                },
                onRequestDeleteCourse = if (!showingPartnerFull) {
                    {
                        editingNoteEvent = null
                        deletingCourseTarget = noteEvent to noteEventWeek
                    }
                } else null,
                onRestoreDefault = if (noteEvent.rule.isLocallyModified) {
                    {
                        if (noteEvent.rule.isCustom && noteEvent.rule.overrideId != null) {
                            viewModel.removeOverride(noteEvent.rule.overrideId)
                        } else {
                            viewModel.resetCourseToDefault(noteEvent.rule.stableCourseKey)
                        }
                        editingNoteEvent = null
                    }
                } else null
            )
        }
    }

    // Course Delete / Skip 3-Choice Action Sheet
    val delTarget = deletingCourseTarget
    if (delTarget != null) {
        val (delEvent, delWeek) = delTarget
        CourseDeleteActionSheet(
            event = delEvent,
            targetWeek = delWeek,
            onDismiss = { deletingCourseTarget = null },
            onSkipThisWeek = { handleCourseSkip(delEvent, delWeek, ScheduleOverrideScope.SINGLE_WEEK) },
            onSkipFromWeek = { handleCourseSkip(delEvent, delWeek, ScheduleOverrideScope.FROM_WEEK) },
            onHideAllWeeks = { handleCourseSkip(delEvent, delWeek, ScheduleOverrideScope.ALL_WEEKS) }
        )
    }

    // Day View Long-Press Action Sheet
    val lpEvent = longPressedEvent
    if (lpEvent != null) {
        val lpWeek = ownSchedule.weekNumberAt(lpEvent.start.toLocalDate()).coerceIn(1, 30)
        CourseLongPressActionSheet(
            event = lpEvent,
            currentWeek = lpWeek,
            onDismiss = { longPressedEvent = null },
            onEditDetails = {
                editingFocusReschedule = false
                editingOverrideEvent = lpEvent
            },
            onPickColor = { colorIdx ->
                viewModel.addOrUpdateOverride(
                    ScheduleOverride(
                        type = if (lpEvent.rule.isCustom) ScheduleOverrideType.CUSTOM.raw else ScheduleOverrideType.MODIFY.raw,
                        id = if (lpEvent.rule.isCustom && lpEvent.rule.overrideId != null) lpEvent.rule.overrideId else java.util.UUID.randomUUID().toString(),
                        courseKey = lpEvent.rule.stableCourseKey,
                        scope = ScheduleOverrideScope.ALL_WEEKS.raw,
                        name = if (lpEvent.rule.isCustom) lpEvent.title else null,
                        location = if (lpEvent.rule.isCustom) lpEvent.room else null,
                        teacher = if (lpEvent.rule.isCustom) lpEvent.teacher else null,
                        dayOfWeek = if (lpEvent.rule.isCustom) lpEvent.rule.weekday else null,
                        startSection = if (lpEvent.rule.isCustom) lpEvent.startSection else null,
                        endSection = if (lpEvent.rule.isCustom) lpEvent.endSection else null,
                        weeks = if (lpEvent.rule.isCustom) lpEvent.rule.weeks else null,
                        colorIndex = colorIdx
                    ),
                    toast = "已更换课程配色"
                )
            },
            onReschedule = {
                editingFocusReschedule = true
                editingOverrideEvent = lpEvent
            },
            onSkipThisWeek = { handleCourseSkip(lpEvent, lpWeek, ScheduleOverrideScope.SINGLE_WEEK) },
            onSkipFromWeek = { handleCourseSkip(lpEvent, lpWeek, ScheduleOverrideScope.FROM_WEEK) },
            onHideAllWeeks = { handleCourseSkip(lpEvent, lpWeek, ScheduleOverrideScope.ALL_WEEKS) },
            onRestoreDefault = {
                viewModel.resetCourseToDefault(lpEvent.rule.stableCourseKey)
            }
        )
    }

    // Edit Course / Reschedule Dialog
    val editEv = editingOverrideEvent
    if (editEv != null) {
        EditCourseOverrideDialog(
            event = editEv,
            currentWeek = selectedWeek,
            focusReschedule = editingFocusReschedule,
            onDismiss = { editingOverrideEvent = null },
            onSave = { override -> viewModel.addOrUpdateOverride(override) }
        )
    }

    // Add Custom Event Dialog (Week Grid empty cell long-press)
    val customSlot = addingCustomSlot
    if (customSlot != null) {
        AddCustomEventDialog(
            initialWeekday = customSlot.first,
            initialStartSection = customSlot.second,
            currentWeek = customSlot.third,
            onDismiss = { addingCustomSlot = null },
            onSave = { override -> viewModel.addOrUpdateOverride(override, toast = "已添加自建日程") }
        )
    }

    // Drag-to-Reschedule Confirm Dialog (Week Grid drop)
    val dragMove = pendingDragMove
    if (dragMove != null) {
        DragRescheduleConfirmDialog(
            event = dragMove.event,
            currentWeek = dragMove.week,
            targetDay = dragMove.targetDay,
            targetStartSection = dragMove.targetStart,
            targetEndSection = dragMove.targetEnd,
            onDismiss = { pendingDragMove = null },
            onApplySingleWeek = {
                viewModel.addOrUpdateOverride(
                    ScheduleOverride(
                        type = ScheduleOverrideType.MODIFY.raw,
                        courseKey = dragMove.event.rule.stableCourseKey,
                        scope = ScheduleOverrideScope.SINGLE_WEEK.raw,
                        targetWeek = dragMove.week,
                        name = dragMove.event.title,
                        dayOfWeek = dragMove.targetDay,
                        startSection = dragMove.targetStart,
                        endSection = dragMove.targetEnd
                    ),
                    toast = "已调整第 ${dragMove.week} 周上课时间"
                )
            },
            onApplyAllWeeks = {
                viewModel.addOrUpdateOverride(
                    ScheduleOverride(
                        type = if (dragMove.event.rule.isCustom) ScheduleOverrideType.CUSTOM.raw else ScheduleOverrideType.MODIFY.raw,
                        id = if (dragMove.event.rule.isCustom && dragMove.event.rule.overrideId != null) dragMove.event.rule.overrideId else java.util.UUID.randomUUID().toString(),
                        courseKey = dragMove.event.rule.stableCourseKey,
                        scope = ScheduleOverrideScope.ALL_WEEKS.raw,
                        name = dragMove.event.title,
                        location = dragMove.event.room,
                        teacher = dragMove.event.teacher,
                        dayOfWeek = dragMove.targetDay,
                        startSection = dragMove.targetStart,
                        endSection = dragMove.targetEnd,
                        weeks = if (dragMove.event.rule.isCustom) dragMove.event.rule.weeks else null,
                        colorIndex = dragMove.event.rule.colorIndexOverride
                    ),
                    toast = "已调整全部周次上课时间"
                )
            }
        )
    }
}

private data class PendingDragReschedule(
    val event: CourseEvent,
    val week: Int,
    val targetDay: Int,
    val targetStart: Int,
    val targetEnd: Int
)

@Composable
private fun SpringSlidingWeekdayStrip(
    weekDays: List<LocalDate>,
    selectedDate: LocalDate,
    today: LocalDate,
    liquidGlassEnabled: Boolean,
    hasCourseOn: (LocalDate) -> Boolean,
    onSelectDate: (LocalDate) -> Unit
) {
    val palette = LocalGlassPalette.current
    val density = LocalDensity.current
    val coroutineScope = rememberCoroutineScope()
    val selectedIndex = (selectedDate.dayOfWeek.value - 1).coerceIn(0, 6)
    val stripHeight = 56.dp

    // High-contrast iOS Indigo for days with classes; low-saturation muted gray for empty days
    val hasClassNumberColor = if (palette.isDark) Color(0xFF818CF8) else Color(0xFF4F46E5)
    val emptyDayNumberColor = if (palette.isDark) Color(0xFF636366) else Color(0xFFAEAEB2)

    BoxWithConstraints(
        modifier = Modifier
            .fillMaxWidth()
            .height(stripHeight)
    ) {
        val cellWidth = maxWidth / 7
        val cellWidthPx = with(density) { cellWidth.toPx() }
        val maxOffsetPx = (cellWidthPx * 6f).coerceAtLeast(0f)

        val indicatorOffsetPx = remember { Animatable(selectedIndex * cellWidthPx) }
        var isPressed by remember { mutableStateOf(false) }
        var isDragging by remember { mutableStateOf(false) }
        var hoverIndex by remember { mutableIntStateOf(selectedIndex) }
        val latestWeekDays by rememberUpdatedState(weekDays)
        val haptic = LocalHapticFeedback.current
        val hPadDp = 3.dp
        val vPadDp = 2.dp
        val hPadPx = with(density) { hPadDp.toPx() }
        val vPadPx = with(density) { vPadDp.toPx() }
        val pillShape = RoundedCornerShape(14.dp)
        val pillScale by animateFloatAsState(
            targetValue = if (isPressed || isDragging) 1.03f else 1f,
            animationSpec = spring(dampingRatio = 0.80f, stiffness = 500f),
            label = "weekdayTabScale"
        )
        val activePillBg = palette.accent.copy(alpha = if (palette.isDark) 0.22f else 0.12f)
        val activePillBorder = palette.accent.copy(alpha = if (palette.isDark) 0.55f else 0.34f)

        LaunchedEffect(selectedIndex, cellWidthPx) {
            if (!isDragging) {
                hoverIndex = selectedIndex
                indicatorOffsetPx.animateTo(
                    targetValue = selectedIndex * cellWidthPx,
                    animationSpec = spring(
                        dampingRatio = 0.80f,
                        stiffness = 440f
                    )
                )
            }
        }

        Box(
            modifier = Modifier
                .fillMaxSize()
                .pointerInput(cellWidthPx) {
                    val touchSlop = viewConfiguration.touchSlop
                    awaitEachGesture {
                        val down = awaitFirstDown(requireUnconsumed = false)
                        val downX = down.position.x
                        isPressed = true
                        var dragged = false

                        while (true) {
                            val event = awaitPointerEvent()
                            val change = event.changes.firstOrNull { it.id == down.id } ?: break
                            if (!change.pressed) break
                            val currX = change.position.x
                            if (!dragged && kotlin.math.abs(currX - downX) > touchSlop) {
                                dragged = true
                                isDragging = true
                            }
                            if (dragged) {
                                change.consume()
                                val targetOffset = (currX - cellWidthPx * 0.5f).coerceIn(0f, maxOffsetPx)
                                coroutineScope.launch { indicatorOffsetPx.snapTo(targetOffset) }
                                val idx = ((targetOffset + cellWidthPx * 0.5f) / cellWidthPx)
                                    .toInt()
                                    .coerceIn(0, 6)
                                if (idx != hoverIndex) {
                                    hoverIndex = idx
                                    haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                                }
                            }
                        }

                        isPressed = false
                        isDragging = false
                        val targetIdx = if (dragged) {
                            ((indicatorOffsetPx.value + cellWidthPx * 0.5f) / cellWidthPx)
                                .toInt()
                                .coerceIn(0, 6)
                        } else {
                            (downX / cellWidthPx).toInt().coerceIn(0, 6)
                        }
                        hoverIndex = targetIdx
                        onSelectDate(latestWeekDays[targetIdx])
                        coroutineScope.launch {
                            indicatorOffsetPx.animateTo(
                                targetValue = targetIdx * cellWidthPx,
                                animationSpec = spring(
                                    dampingRatio = 0.80f,
                                    stiffness = 440f
                                )
                            )
                        }
                    }
                }
        ) {
            // Clean iOS sliding weekday option tab highlight (no awkward square liquid-glass distortion)
            Box(
                modifier = Modifier
                    .offset { IntOffset(indicatorOffsetPx.value.roundToInt(), 0) }
                    .width(cellWidth)
                    .fillMaxSize()
                    .padding(horizontal = hPadDp, vertical = vPadDp)
                    .graphicsLayer {
                        scaleX = pillScale
                        scaleY = pillScale
                    }
                    .clip(pillShape)
                    .background(activePillBg)
                    .border(BorderStroke(0.8.dp, activePillBorder), pillShape)
            )

            // Unselected dates
            Row(
                modifier = Modifier.fillMaxSize(),
                verticalAlignment = Alignment.CenterVertically
            ) {
                weekDays.forEach { day ->
                    val isToday = day == today
                    val hasCourses = remember(day, weekDays) { hasCourseOn(day) }
                    Column(
                        modifier = Modifier
                            .weight(1f)
                            .fillMaxSize(),
                        horizontalAlignment = Alignment.CenterHorizontally,
                        verticalArrangement = Arrangement.Center
                    ) {
                        Text(
                            text = weekdayChinese(day.dayOfWeek),
                            color = when {
                                isToday -> palette.accent
                                hasCourses -> palette.textSecondary
                                else -> emptyDayNumberColor
                            },
                            fontSize = 11.sp,
                            fontWeight = if (isToday) FontWeight.SemiBold else FontWeight.Medium
                        )
                        Spacer(modifier = Modifier.height(4.dp))
                        Text(
                            text = day.dayOfMonth.toString(),
                            color = when {
                                isToday -> palette.accent
                                hasCourses -> hasClassNumberColor
                                else -> emptyDayNumberColor
                            },
                            fontSize = 15.sp,
                            fontWeight = when {
                                isToday -> FontWeight.Bold
                                hasCourses -> FontWeight.SemiBold
                                else -> FontWeight.Normal
                            }
                        )
                    }
                }
            }

            // Active iOS Blue dates dynamically clipped to the moving weekday tab highlight
            Row(
                modifier = Modifier
                    .fillMaxSize()
                    .drawWithContent {
                        val cx = indicatorOffsetPx.value + cellWidthPx * 0.5f
                        val cy = size.height * 0.5f
                        val scaledW = (cellWidthPx - hPadPx * 2f) * pillScale
                        val scaledH = (size.height - vPadPx * 2f) * pillScale
                        val cornerPx = minOf(14.dp.toPx() * pillScale, scaledH * 0.5f)
                        val clip = Path().apply {
                            addRoundRect(
                                RoundRect(
                                    left = cx - scaledW * 0.5f,
                                    top = cy - scaledH * 0.5f,
                                    right = cx + scaledW * 0.5f,
                                    bottom = cy + scaledH * 0.5f,
                                    cornerRadius = CornerRadius(cornerPx, cornerPx)
                                )
                            )
                        }
                        clipPath(clip) {
                            this@drawWithContent.drawContent()
                        }
                    },
                verticalAlignment = Alignment.CenterVertically
            ) {
                weekDays.forEach { day ->
                    Column(
                        modifier = Modifier
                            .weight(1f)
                            .fillMaxSize(),
                        horizontalAlignment = Alignment.CenterHorizontally,
                        verticalArrangement = Arrangement.Center
                    ) {
                        Text(
                            text = weekdayChinese(day.dayOfWeek),
                            color = palette.accent,
                            fontSize = 11.sp,
                            fontWeight = FontWeight.SemiBold
                        )
                        Spacer(modifier = Modifier.height(4.dp))
                        Text(
                            text = day.dayOfMonth.toString(),
                            color = palette.accent,
                            fontSize = 15.sp,
                            fontWeight = FontWeight.Bold
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun BottomCapsuleAction(
    label: String,
    active: Boolean,
    enabled: Boolean = true,
    onClick: () -> Unit,
    icon: @Composable () -> Unit
) {
    val palette = LocalGlassPalette.current
    Row(
        modifier = Modifier
            .clip(RoundedCornerShape(22.dp))
            .background(if (active) palette.accentSoft else Color.Transparent)
            .clickable(enabled = enabled, onClick = onClick)
            .padding(horizontal = 14.dp, vertical = 8.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        icon()
        Spacer(modifier = Modifier.width(5.dp))
        Text(
            text = label,
            color = if (active) palette.accent else palette.textPrimary,
            fontSize = 13.sp,
            fontWeight = FontWeight.Medium
        )
    }
}

@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun IosCourseCard(
    event: CourseEvent,
    note: ResolvedCourseNote?,
    colorTheme: CourseColorTheme,
    isToday: Boolean,
    isFocus: Boolean,
    now: LocalDateTime,
    liquidGlassEnabled: Boolean,
    hasWallpaper: Boolean = false,
    partnerOverlayHint: String? = null,
    onClick: () -> Unit,
    onLongClick: () -> Unit
) {
    val palette = LocalGlassPalette.current
    val courseAccent = CoursePalette.accentColor(
        title = event.title,
        theme = colorTheme,
        isDark = palette.isDark,
        colorIndexOverride = event.rule.colorIndexOverride
    )
    val isFinished = isToday && !event.end.isAfter(now)

    Box(
        modifier = Modifier
            .fillMaxWidth()
            .iosCardSurface(
                liquidGlassEnabled = liquidGlassEnabled,
                highlighted = isFocus,
                cornerRadius = 16.dp,
                hasWallpaper = hasWallpaper
            )
            .combinedClickable(
                onClick = onClick,
                onLongClick = onLongClick
            )
    ) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 14.dp, vertical = 14.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            Box(
                modifier = Modifier
                    .width(3.5.dp)
                    .height(44.dp)
                    .clip(RoundedCornerShape(99.dp))
                    .background(if (isFinished) palette.separator else courseAccent)
            )

            Spacer(modifier = Modifier.width(12.dp))

            Column(modifier = Modifier.weight(1f)) {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    verticalAlignment = Alignment.Top
                ) {
                    Text(
                        text = event.title,
                        color = if (isFinished) palette.textSecondary else palette.textPrimary,
                        fontSize = 16.sp,
                        fontWeight = FontWeight.SemiBold,
                        maxLines = 2,
                        overflow = TextOverflow.Ellipsis,
                        modifier = Modifier.weight(1f)
                    )
                    Spacer(modifier = Modifier.width(10.dp))
                    Box(
                        modifier = Modifier
                            .clip(RoundedCornerShape(99.dp))
                            .background(courseAccent.copy(alpha = if (palette.isDark) 0.22f else 0.13f))
                            .padding(horizontal = 9.dp, vertical = 3.dp)
                    ) {
                        Text(
                            text = event.sectionLabel(),
                            color = courseAccent,
                            fontSize = 11.sp,
                            fontWeight = FontWeight.SemiBold,
                            maxLines = 1
                        )
                    }
                }

                Spacer(modifier = Modifier.height(6.dp))

                val metaText = buildString {
                    append(event.timeRangeLabel())
                    if (event.room.isNotBlank()) {
                        append("  ")
                        append(event.room)
                    }
                    if (event.teacher.isNotBlank()) {
                        append("  ")
                        append(event.teacher)
                    }
                }
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Text(
                        text = metaText,
                        color = palette.textSecondary,
                        fontSize = 12.5.sp,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                        modifier = Modifier.weight(1f)
                    )
                    if (!partnerOverlayHint.isNullOrBlank()) {
                        Spacer(modifier = Modifier.width(8.dp))
                        val tealColor = if (palette.isDark) Color(0xFF40C8E0) else Color(0xFF30B0C7)
                        Box(
                            modifier = Modifier
                                .clip(RoundedCornerShape(99.dp))
                                .background(tealColor.copy(alpha = if (palette.isDark) 0.20f else 0.14f))
                                .padding(horizontal = 7.dp, vertical = 2.dp)
                        ) {
                            Text(
                                text = partnerOverlayHint,
                                color = tealColor,
                                fontSize = 10.5.sp,
                                fontWeight = FontWeight.Medium,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis
                            )
                        }
                    }
                }

                if (note != null) {
                    Spacer(modifier = Modifier.height(6.dp))
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Icon(
                            imageVector = IosIcons.PencilLine,
                            contentDescription = null,
                            tint = palette.accent,
                            modifier = Modifier.size(13.dp)
                        )
                        Spacer(modifier = Modifier.width(4.dp))
                        Text(
                            text = note.text,
                            color = palette.textSecondary,
                            fontSize = 12.sp,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun TomorrowPreviewSection(
    isActuallyTomorrow: Boolean,
    nextDate: LocalDate,
    courses: List<CourseEvent>,
    notes: CourseNotesSnapshot,
    liquidGlassEnabled: Boolean,
    onCourseClick: (CourseEvent) -> Unit
) {
    val palette = LocalGlassPalette.current
    val prefix = if (isActuallyTomorrow) "明日预告" else "次日预告"

    Column(modifier = Modifier.fillMaxWidth()) {
        Text(
            text = "$prefix · ${nextDate.monthValue}月${nextDate.dayOfMonth}日 周${weekdayChinese(nextDate.dayOfWeek)}",
            color = palette.textSecondary,
            fontSize = 12.sp,
            fontWeight = FontWeight.Medium,
            modifier = Modifier.padding(start = 6.dp, bottom = 8.dp)
        )

        Box(
            modifier = Modifier
                .fillMaxWidth()
                .iosCardSurface(
                    liquidGlassEnabled = liquidGlassEnabled,
                    cornerRadius = 18.dp
                )
        ) {
            if (courses.isEmpty()) {
                Text(
                    text = if (isActuallyTomorrow) "明日无课，好好休息" else "次日无课",
                    color = palette.textSecondary,
                    fontSize = 13.sp,
                    modifier = Modifier.padding(horizontal = 16.dp, vertical = 14.dp)
                )
            } else {
                Column(modifier = Modifier.fillMaxWidth()) {
                    courses.forEachIndexed { index, course ->
                        val note = notes.resolveFor(course)
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .clickable { onCourseClick(course) }
                                .padding(horizontal = 14.dp, vertical = 11.dp),
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Text(
                                text = course.timeRangeLabel().substringBefore("-"),
                                color = palette.accent,
                                fontSize = 12.sp,
                                fontWeight = FontWeight.SemiBold,
                                modifier = Modifier.width(44.dp)
                            )
                            Column(modifier = Modifier.weight(1f)) {
                                Text(
                                    text = course.title,
                                    color = palette.textPrimary,
                                    fontSize = 13.sp,
                                    fontWeight = FontWeight.Medium,
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis
                                )
                                if (note != null) {
                                    Text(
                                        text = "备注 · ${note.text}",
                                        color = palette.textTertiary,
                                        fontSize = 11.sp,
                                        maxLines = 1,
                                        overflow = TextOverflow.Ellipsis
                                    )
                                }
                            }
                            Spacer(modifier = Modifier.width(8.dp))
                            Text(
                                text = course.room.ifBlank { "待定" },
                                color = palette.textSecondary,
                                fontSize = 12.sp,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis
                            )
                        }
                        if (index < courses.lastIndex) {
                            HorizontalDivider(
                                thickness = 0.5.dp,
                                color = palette.separator,
                                modifier = Modifier.padding(horizontal = 14.dp)
                            )
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun CourseNoteSheetContent(
    event: CourseEvent,
    eventWeek: Int,
    notes: CourseNotesSnapshot,
    onSave: (NoteScope, String) -> Unit,
    onDelete: (NoteScope) -> Unit,
    onRequestDeleteCourse: (() -> Unit)? = null,
    onRestoreDefault: (() -> Unit)? = null
) {
    val palette = LocalGlassPalette.current
    val initialSessionNote = notes.sessionNoteFor(event)
    val initialCourseNote = notes.courseNoteFor(event)

    var selectedScope by remember(event) {
        mutableStateOf(
            if (initialSessionNote.isNotEmpty() || initialCourseNote.isEmpty()) NoteScope.SESSION else NoteScope.COURSE
        )
    }
    var text by remember(event, selectedScope) {
        mutableStateOf(
            if (selectedScope == NoteScope.SESSION) initialSessionNote else initialCourseNote
        )
    }

    Column(
        modifier = Modifier
            .fillMaxWidth()
            .navigationBarsPadding()
            .padding(horizontal = 20.dp, vertical = 8.dp)
    ) {
        Text(
            text = event.title,
            fontSize = 17.sp,
            fontWeight = FontWeight.SemiBold,
            color = palette.textPrimary,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis
        )
        Spacer(modifier = Modifier.height(2.dp))
        Text(
            text = "第 $eventWeek 周 · ${event.start.toLocalDate()} · ${event.timeRangeLabel()} · ${event.room.ifBlank { "教室待定" }}",
            fontSize = 12.sp,
            color = palette.textSecondary
        )
        if (onRestoreDefault != null || onRequestDeleteCourse != null) {
            Spacer(modifier = Modifier.height(10.dp))
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                if (onRequestDeleteCourse != null) {
                    Box(
                        modifier = Modifier
                            .weight(1f)
                            .clip(RoundedCornerShape(10.dp))
                            .background(palette.danger.copy(alpha = if (palette.isDark) 0.20f else 0.10f))
                            .clickable { onRequestDeleteCourse() }
                            .padding(vertical = 9.dp),
                        contentAlignment = Alignment.Center
                    ) {
                        Text(
                            text = if (event.rule.isCustom) "删除日程" else "删除 / 停课",
                            color = palette.danger,
                            fontSize = 13.sp,
                            fontWeight = FontWeight.SemiBold
                        )
                    }
                }
                if (onRestoreDefault != null && !event.rule.isCustom) {
                    Box(
                        modifier = Modifier
                            .weight(1f)
                            .clip(RoundedCornerShape(10.dp))
                            .background(palette.accent.copy(alpha = if (palette.isDark) 0.20f else 0.10f))
                            .clickable { onRestoreDefault() }
                            .padding(vertical = 9.dp),
                        contentAlignment = Alignment.Center
                    ) {
                        Text(
                            text = "恢复教务默认",
                            color = palette.accent,
                            fontSize = 13.sp,
                            fontWeight = FontWeight.SemiBold
                        )
                    }
                }
            }
        }

        Spacer(modifier = Modifier.height(14.dp))

        // iOS Segmented Control for Scope
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(10.dp))
                .background(if (palette.isDark) Color(0x18FFFFFF) else Color(0x0F000000))
                .padding(3.dp)
        ) {
            listOf(
                NoteScope.SESSION to "仅本次课",
                NoteScope.COURSE to "整门课程"
            ).forEach { (scope, label) ->
                val active = selectedScope == scope
                Box(
                    modifier = Modifier
                        .weight(1f)
                        .clip(RoundedCornerShape(8.dp))
                        .background(if (active) palette.solidCard else Color.Transparent)
                        .clickable { selectedScope = scope }
                        .padding(vertical = 7.dp),
                    contentAlignment = Alignment.Center
                ) {
                    Text(
                        text = label,
                        fontSize = 13.sp,
                        fontWeight = if (active) FontWeight.SemiBold else FontWeight.Normal,
                        color = if (active) palette.textPrimary else palette.textSecondary
                    )
                }
            }
        }

        Spacer(modifier = Modifier.height(12.dp))

        IosPillTextField(
            value = text,
            onValueChange = { text = it },
            placeholder = if (selectedScope == NoteScope.SESSION) "记录本次课作业、带书或调教室提醒"
            else "记录整门课通用备注（如考试要求、教师邮箱）",
            singleLine = false,
            minLines = 3,
            maxLines = 5
        )

        Spacer(modifier = Modifier.height(14.dp))

        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.spacedBy(10.dp)
        ) {
            if (text.isNotBlank() ||
                (selectedScope == NoteScope.SESSION && initialSessionNote.isNotEmpty()) ||
                (selectedScope == NoteScope.COURSE && initialCourseNote.isNotEmpty())
            ) {
                TextButton(
                    onClick = { onDelete(selectedScope) }
                ) {
                    Text("删除备注", color = palette.danger)
                }
            }
            Spacer(modifier = Modifier.weight(1f))
            Button(onClick = { onSave(selectedScope, text) }) {
                Text("保存备注")
            }
        }
        Spacer(modifier = Modifier.height(8.dp))
    }
}

private fun buildProgressStatsSummary(schedule: ParsedSchedule, now: LocalDateTime): String {
    val today = now.toLocalDate()
    val sunday = today.with(TemporalAdjusters.nextOrSame(DayOfWeek.SUNDAY))
    var remainingWeekClasses = 0
    var cursor = today
    while (!cursor.isAfter(sunday)) {
        val events = schedule.eventsOn(cursor)
        remainingWeekClasses += if (cursor == today) {
            events.count { it.end.isAfter(now) }
        } else {
            events.size
        }
        cursor = cursor.plusDays(1)
    }

    val tomorrowFirst = schedule.eventsOn(today.plusDays(1)).firstOrNull()
    val tomorrowHint = when {
        tomorrowFirst == null -> "明日无课"
        tomorrowFirst.start.hour >= 9 -> "明日无早八"
        else -> "明日首节 ${tomorrowFirst.timeRangeLabel().substringBefore("-")}"
    }

    val maxWeek = (schedule.courses.flatMap { it.weeks }.maxOrNull() ?: 18).coerceAtLeast(1)
    val totalDays = (maxWeek * 7).toDouble()
    val elapsedDays = ChronoUnit.DAYS.between(schedule.semesterStart, today).toDouble()
    val pct = ((elapsedDays / totalDays) * 100.0).toInt().coerceIn(0, 100)

    return "本周剩余 $remainingWeekClasses 节 · $tomorrowHint · 学期进度 $pct%"
}

@Composable
private fun WeekGridScheduleCard(
    schedule: ParsedSchedule,
    weekDays: List<LocalDate>,
    today: LocalDate,
    colorTheme: CourseColorTheme,
    liquidGlassEnabled: Boolean,
    partnerSchedule: ParsedSchedule? = null,
    partnerInitial: String = "搭",
    modifier: Modifier = Modifier,
    onCourseClick: (CourseEvent) -> Unit,
    onDragStateChanged: (Boolean) -> Unit = {},
    onCourseDropped: (CourseEvent, Int, Int, Int) -> Unit = { _, _, _, _ -> },
    onEmptyCellLongPress: (Int, Int) -> Unit = { _, _ -> }
) {
    val palette = LocalGlassPalette.current
    val density = LocalDensity.current
    val haptic = LocalHapticFeedback.current
    val dayEvents = remember(schedule, weekDays) {
        weekDays.map { schedule.eventsOn(it) }
    }
    val partnerDayEvents = remember(partnerSchedule, weekDays) {
        if (partnerSchedule != null) weekDays.map { partnerSchedule.eventsOn(it) } else List(7) { emptyList() }
    }
    val partnerTeal = if (palette.isDark) Color(0xFF40C8E0) else Color(0xFF30B0C7)
    val maxSection = remember(dayEvents, partnerDayEvents) {
        val ownMax = dayEvents.flatten().maxOfOrNull { it.endSection } ?: 11
        val partnerMax = partnerDayEvents.flatten().maxOfOrNull { it.endSection } ?: 11
        maxOf(11, ownMax, partnerMax).coerceAtMost(12)
    }
    val leftAxisWidth = 36.dp
    val leftAxisWidthPx = with(density) { leftAxisWidth.toPx() }

    // Drag-to-reschedule state
    var draggingEvent by remember { mutableStateOf<CourseEvent?>(null) }
    var dragOriginCol by remember { mutableIntStateOf(0) }
    var dragOriginTopPx by remember { mutableStateOf(0f) }
    var dragDelta by remember { mutableStateOf(Offset.Zero) }
    var dragTargetCol by remember { mutableIntStateOf(0) }
    var dragTargetStartSec by remember { mutableIntStateOf(1) }

    Column(
        modifier = modifier.fillMaxSize()
    ) {
        // Lightweight Column Headers (Mon..Sun)
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(vertical = 2.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            Spacer(modifier = Modifier.width(leftAxisWidth))
            weekDays.forEach { day ->
                val isToday = day == today
                Column(
                    modifier = Modifier.weight(1f),
                    horizontalAlignment = Alignment.CenterHorizontally
                ) {
                    Text(
                        text = weekdayChinese(day.dayOfWeek),
                        color = if (isToday) palette.accent else palette.textSecondary,
                        fontSize = 10.5.sp,
                        fontWeight = if (isToday) FontWeight.SemiBold else FontWeight.Medium
                    )
                    Spacer(modifier = Modifier.height(1.dp))
                    Box(
                        modifier = Modifier
                            .size(20.dp)
                            .clip(CircleShape)
                            .background(if (isToday) palette.accent else Color.Transparent),
                        contentAlignment = Alignment.Center
                    ) {
                        Text(
                            text = day.dayOfMonth.toString(),
                            color = if (isToday) Color.White else palette.textPrimary,
                            fontSize = 10.5.sp,
                            fontWeight = if (isToday) FontWeight.Bold else FontWeight.Medium
                        )
                    }
                }
            }
        }

        Spacer(modifier = Modifier.height(4.dp))
        HorizontalDivider(thickness = 0.5.dp, color = palette.separator)

        // Single-screen dynamic-height grid body: divides remaining screen height evenly across maxSection
        BoxWithConstraints(
            modifier = Modifier
                .fillMaxWidth()
                .weight(1f)
        ) {
            val totalGridWidthPx = with(density) { maxWidth.toPx() }.coerceAtLeast(1f)
            val totalGridHeightPx = with(density) { maxHeight.toPx() }.coerceAtLeast(1f)
            val slotHeight = maxHeight / maxSection
            val slotHeightPx = totalGridHeightPx / maxSection.toFloat()
            val colWidthPx = ((totalGridWidthPx - leftAxisWidthPx) / 7f).coerceAtLeast(1f)
            val colWidthDp = with(density) { colWidthPx.toDp() }
            val isTight = slotHeight < 42.dp

            // Background 0.5dp hairline period dividers
            Column(modifier = Modifier.fillMaxSize()) {
                for (p in 1..maxSection) {
                    Box(
                        modifier = Modifier
                            .fillMaxWidth()
                            .height(slotHeight)
                    ) {
                        if (p > 1) {
                            HorizontalDivider(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .padding(start = leftAxisWidth),
                                thickness = 0.5.dp,
                                color = if (palette.isDark) Color.White.copy(alpha = 0.08f) else Color.Black.copy(alpha = 0.055f)
                            )
                        }
                    }
                }
            }

            Row(modifier = Modifier.fillMaxSize()) {
                // Left period numbers + exact start/end times column
                Column(
                    modifier = Modifier
                        .width(leftAxisWidth)
                        .fillMaxHeight()
                ) {
                    for (p in 1..maxSection) {
                        val pt = schedule.periods[p]?.takeIf { it.startMinutes >= 0 && it.endMinutes > it.startMinutes }
                            ?: DEFAULT_COLLEGE_PERIODS[p]
                        Column(
                            modifier = Modifier
                                .fillMaxWidth()
                                .height(slotHeight),
                            horizontalAlignment = Alignment.CenterHorizontally,
                            verticalArrangement = Arrangement.Center
                        ) {
                            Text(
                                text = p.toString(),
                                color = palette.textPrimary,
                                style = TextStyle(
                                    fontSize = if (isTight) 9.sp else 10.sp,
                                    fontWeight = FontWeight.Bold,
                                    lineHeight = if (isTight) 9.5.sp else 11.sp,
                                    platformStyle = PlatformTextStyle(includeFontPadding = false)
                                )
                            )
                            if (pt != null && pt.startMinutes >= 0) {
                                Text(
                                    text = formatMinutes(pt.startMinutes),
                                    color = palette.textSecondary,
                                    style = TextStyle(
                                        fontSize = 7.sp,
                                        lineHeight = 8.sp,
                                        fontFeatureSettings = "tnum",
                                        platformStyle = PlatformTextStyle(includeFontPadding = false)
                                    ),
                                    maxLines = 1
                                )
                                Text(
                                    text = formatMinutes(pt.endMinutes),
                                    color = palette.textTertiary,
                                    style = TextStyle(
                                        fontSize = 7.sp,
                                        lineHeight = 8.sp,
                                        fontFeatureSettings = "tnum",
                                        platformStyle = PlatformTextStyle(includeFontPadding = false)
                                    ),
                                    maxLines = 1
                                )
                            }
                        }
                    }
                }

                // 7 Day Columns
                dayEvents.forEachIndexed { colIndex, events ->
                    Box(
                        modifier = Modifier
                            .weight(1f)
                            .fillMaxHeight()
                            .pointerInput(colIndex, maxSection, slotHeightPx) {
                                detectTapGestures(
                                    onLongPress = { offset ->
                                        val sec = ((offset.y / slotHeightPx).toInt() + 1).coerceIn(1, maxSection)
                                        val occupied = events.any { sec in it.startSection..it.endSection }
                                        if (!occupied) {
                                            onEmptyCellLongPress(colIndex + 1, sec)
                                        }
                                    }
                                )
                            }
                    ) {
                        events.forEach { event ->
                            val startSec = event.startSection.coerceIn(1, maxSection)
                            val endSec = event.endSection.coerceIn(startSec, maxSection)
                            val span = (endSec - startSec + 1)
                            val topOffset = slotHeight * (startSec - 1)
                            val blockHeight = slotHeight * span

                            val accent = CoursePalette.accentColor(
                                title = event.title,
                                theme = colorTheme,
                                isDark = palette.isDark,
                                colorIndexOverride = event.rule.colorIndexOverride
                            )
                            val fill = accent.copy(alpha = if (palette.isDark) 0.18f else 0.14f)
                            val titleTextColor = if (palette.isDark) {
                                lerp(accent, Color.White, 0.52f)
                            } else {
                                lerp(accent, Color.Black, 0.38f)
                            }
                            val roomTextColor = titleTextColor.copy(alpha = 0.78f)
                            val shape = RoundedCornerShape(7.dp)
                            val isBeingDragged = draggingEvent == event

                            Row(
                                modifier = Modifier
                                    .offset(y = topOffset)
                                    .fillMaxWidth()
                                    .height(blockHeight)
                                    .padding(horizontal = 1.dp, vertical = 1.dp)
                                    .graphicsLayer { alpha = if (isBeingDragged) 0.25f else 1f }
                                    .clip(shape)
                                    .background(fill)
                                    .clickable { onCourseClick(event) }
                                    .pointerInput(event, colIndex, colWidthPx, slotHeightPx, maxSection) {
                                        detectDragGesturesAfterLongPress(
                                            onDragStart = {
                                                haptic.performHapticFeedback(HapticFeedbackType.LongPress)
                                                draggingEvent = event
                                                dragOriginCol = colIndex
                                                dragOriginTopPx = (startSec - 1) * slotHeightPx
                                                dragDelta = Offset.Zero
                                                dragTargetCol = colIndex
                                                dragTargetStartSec = startSec
                                                onDragStateChanged(true)
                                            },
                                            onDrag = { change, dragAmount ->
                                                change.consume()
                                                dragDelta += dragAmount
                                                val newCol = (dragOriginCol + (dragDelta.x / colWidthPx).roundToInt()).coerceIn(0, 6)
                                                val newStart = (((dragOriginTopPx + dragDelta.y) / slotHeightPx).roundToInt() + 1)
                                                    .coerceIn(1, (maxSection - span + 1).coerceAtLeast(1))
                                                if (newCol != dragTargetCol || newStart != dragTargetStartSec) {
                                                    haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                                                }
                                                dragTargetCol = newCol
                                                dragTargetStartSec = newStart
                                            },
                                            onDragEnd = {
                                                val movedEvent = draggingEvent
                                                val finalDay = dragTargetCol + 1
                                                val finalStart = dragTargetStartSec
                                                val finalEnd = (finalStart + span - 1).coerceAtMost(maxSection)
                                                draggingEvent = null
                                                dragDelta = Offset.Zero
                                                onDragStateChanged(false)
                                                if (movedEvent != null &&
                                                    (finalDay != movedEvent.rule.weekday || finalStart != movedEvent.startSection)
                                                ) {
                                                    onCourseDropped(movedEvent, finalDay, finalStart, finalEnd)
                                                }
                                            },
                                            onDragCancel = {
                                                draggingEvent = null
                                                dragDelta = Offset.Zero
                                                onDragStateChanged(false)
                                            }
                                        )
                                    }
                                    .padding(start = 2.dp, end = 2.dp, top = 2.dp, bottom = 2.dp)
                            ) {
                                Box(
                                    modifier = Modifier
                                        .width(2.5.dp)
                                        .fillMaxHeight()
                                        .clip(RoundedCornerShape(99.dp))
                                        .background(accent)
                                )
                                Spacer(modifier = Modifier.width(2.5.dp))
                                val innerHeightDp = (blockHeight.value - 6f).coerceAtLeast(14f)
                                val titleLineHeightSp = if (isTight) 10.5f else 11.5f
                                val roomLineHeightSp = if (isTight) 8.5f else 9.5f
                                val showRoom = event.room.isNotBlank()
                                val overlapPartner = partnerDayEvents.getOrElse(colIndex) { emptyList() }
                                    .firstOrNull { p -> p.start.isBefore(event.end) && p.end.isAfter(event.start) }
                                val titleMaxLines = ((innerHeightDp - (if (overlapPartner != null) 10f else 0f)) / titleLineHeightSp)
                                    .toInt()
                                    .coerceAtLeast(1)

                                Column(
                                    modifier = Modifier
                                        .weight(1f)
                                        .fillMaxHeight()
                                ) {
                                    Text(
                                        text = event.title,
                                        color = titleTextColor,
                                        fontSize = if (isTight) 9.sp else 10.sp,
                                        lineHeight = titleLineHeightSp.sp,
                                        fontWeight = FontWeight.SemiBold,
                                        maxLines = titleMaxLines,
                                        overflow = TextOverflow.Ellipsis,
                                        modifier = Modifier.weight(1f, fill = false)
                                    )
                                    if (showRoom) {
                                        Spacer(modifier = Modifier.height(1.dp))
                                        Text(
                                            text = event.room,
                                            color = roomTextColor,
                                            fontSize = if (isTight) 7.5.sp else 8.sp,
                                            lineHeight = roomLineHeightSp.sp,
                                            softWrap = true,
                                            maxLines = Int.MAX_VALUE
                                        )
                                    }
                                    if (overlapPartner != null) {
                                        Spacer(modifier = Modifier.height(1.dp))
                                        val tag = if (overlapPartner.title.trim().equals(event.title.trim(), ignoreCase = true)) {
                                            "共同"
                                        } else {
                                            "$partnerInitial·有课"
                                        }
                                        Text(
                                            text = tag,
                                            color = partnerTeal,
                                            fontSize = 7.5.sp,
                                            lineHeight = 8.5.sp,
                                            fontWeight = FontWeight.Bold,
                                            maxLines = 1
                                        )
                                    }
                                }
                                }
                            }

                            // Non-overlapping partner courses overlaid in soft teal on free slots
                            val pEvents = partnerDayEvents.getOrElse(colIndex) { emptyList() }
                            pEvents.filter { p ->
                                events.none { own -> p.start.isBefore(own.end) && p.end.isAfter(own.start) }
                            }.forEach { pEvent ->
                                val startSec = pEvent.startSection.coerceIn(1, maxSection)
                                val endSec = pEvent.endSection.coerceIn(startSec, maxSection)
                                val span = (endSec - startSec + 1)
                                val topOffset = slotHeight * (startSec - 1)
                                val blockHeight = slotHeight * span
                                val shape = RoundedCornerShape(7.dp)

                                Row(
                                    modifier = Modifier
                                        .offset(y = topOffset)
                                        .fillMaxWidth()
                                        .height(blockHeight)
                                        .padding(horizontal = 1.dp, vertical = 1.dp)
                                        .clip(shape)
                                        .background(partnerTeal.copy(alpha = if (palette.isDark) 0.16f else 0.12f))
                                        .padding(start = 2.dp, end = 2.dp, top = 2.dp, bottom = 2.dp)
                                ) {
                                    Box(
                                        modifier = Modifier
                                            .width(2.5.dp)
                                            .fillMaxHeight()
                                            .clip(RoundedCornerShape(99.dp))
                                            .background(partnerTeal.copy(alpha = 0.8f))
                                    )
                                    Spacer(modifier = Modifier.width(2.5.dp))
                                    val pInnerHeightDp = (blockHeight.value - 6f).coerceAtLeast(14f)
                                    val pTitleMaxLines = (pInnerHeightDp / 10.5f).toInt().coerceAtLeast(1)
                                    Column(
                                        modifier = Modifier
                                            .weight(1f)
                                            .fillMaxHeight()
                                    ) {
                                        Text(
                                            text = "$partnerInitial·${pEvent.title}",
                                            color = if (palette.isDark) lerp(partnerTeal, Color.White, 0.45f) else lerp(partnerTeal, Color.Black, 0.35f),
                                            fontSize = if (isTight) 8.5.sp else 9.5.sp,
                                            lineHeight = 10.5.sp,
                                            fontWeight = FontWeight.Medium,
                                            maxLines = pTitleMaxLines,
                                            overflow = TextOverflow.Ellipsis,
                                            modifier = Modifier.weight(1f, fill = false)
                                        )
                                        if (pEvent.room.isNotBlank()) {
                                            Text(
                                                text = pEvent.room,
                                                color = palette.textSecondary,
                                                fontSize = 7.sp,
                                                lineHeight = 8.5.sp,
                                                softWrap = true,
                                                maxLines = Int.MAX_VALUE
                                            )
                                        }
                                    }
                                }
                            }
                    }
                }
            }

            // Blue dashed target drop outline + floating drag preview card
            val activeDrag = draggingEvent
            if (activeDrag != null) {
                val span = (activeDrag.endSection - activeDrag.startSection + 1).coerceAtLeast(1)
                val targetLeftDp = leftAxisWidth + colWidthDp * dragTargetCol
                val targetTopDp = slotHeight * (dragTargetStartSec - 1)
                val targetHeightDp = slotHeight * span
                val accent = palette.accent

                // Dashed drop indicator
                Canvas(
                    modifier = Modifier
                        .offset(x = targetLeftDp, y = targetTopDp)
                        .width(colWidthDp)
                        .height(targetHeightDp)
                        .padding(2.dp)
                        .zIndex(5f)
                ) {
                    drawRoundRect(
                        color = accent.copy(alpha = 0.12f),
                        cornerRadius = CornerRadius(8.dp.toPx(), 8.dp.toPx())
                    )
                    drawRoundRect(
                        color = accent,
                        cornerRadius = CornerRadius(8.dp.toPx(), 8.dp.toPx()),
                        style = Stroke(
                            width = 1.5.dp.toPx(),
                            pathEffect = PathEffect.dashPathEffect(floatArrayOf(10f, 8f), 0f)
                        )
                    )
                }

                // Floating preview card following finger
                val previewOffsetX = (leftAxisWidthPx + dragOriginCol * colWidthPx + dragDelta.x).roundToInt()
                val previewOffsetY = (dragOriginTopPx + dragDelta.y).roundToInt()
                Box(
                    modifier = Modifier
                        .offset { IntOffset(previewOffsetX, previewOffsetY) }
                        .width(colWidthDp)
                        .height(targetHeightDp)
                        .zIndex(10f)
                        .graphicsLayer {
                            scaleX = 1.05f
                            scaleY = 1.05f
                            shadowElevation = 12f
                        }
                        .clip(RoundedCornerShape(8.dp))
                        .background(accent.copy(alpha = 0.90f))
                        .padding(4.dp)
                ) {
                    Text(
                        text = activeDrag.title,
                        color = Color.White,
                        fontSize = 10.sp,
                        fontWeight = FontWeight.Bold,
                        maxLines = 3,
                        overflow = TextOverflow.Ellipsis
                    )
                }
            }
        }
    }
}
