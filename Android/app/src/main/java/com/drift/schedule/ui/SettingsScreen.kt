package com.drift.schedule.ui

import android.Manifest
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import android.provider.Settings
import android.widget.Toast
import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInHorizontally
import androidx.compose.animation.slideOutHorizontally
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilledTonalButton
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Slider
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LifecycleEventEffect
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.input.VisualTransformation
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.drift.schedule.BuildConfig
import com.drift.schedule.R
import com.drift.schedule.automation.ClassAutomationManager
import com.drift.schedule.data.ScheduleRepository
import com.drift.schedule.data.SyncDiagnosticLog
import com.drift.schedule.ui.theme.CourseColorTheme
import com.drift.schedule.ui.theme.IosIcons
import com.drift.schedule.ui.theme.IosOptionTabRow
import com.drift.schedule.ui.theme.IosPillTextField
import com.drift.schedule.ui.theme.IosSwitch
import com.drift.schedule.ui.theme.LiquidGlassSupport
import com.drift.schedule.ui.theme.LocalGlassPalette
import java.io.File
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter

const val FEEDBACK_EMAIL = "rex.zhuang401@gmail.com"

private enum class SettingsRoute(val title: String) {
    ROOT("设置"),
    ACCOUNT("校园账号"),
    UTILITY("宿舍水电与网费"),
    SCHEDULE_DATA("课表与数据"),
    PARTNER("双人课表"),
    NOTIFICATIONS("通知与提醒"),
    APPEARANCE("外观与小组件"),
    ABOUT("关于与反馈"),
    FEEDBACK("问题反馈"),
    DISCLAIMER("免责声明")
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun SettingsScreen(
    state: ScheduleUiState,
    viewModel: ScheduleViewModel,
    bottomContentPadding: Dp,
    openPartnerNonce: Long = 0L,
    onSubPageChanged: (Boolean) -> Unit = {}
) {
    val palette = LocalGlassPalette.current
    val context = LocalContext.current
    val clipboard = LocalClipboardManager.current

    var currentRoute by remember { mutableStateOf(SettingsRoute.ROOT) }
    var showImportSheet by remember { mutableStateOf(false) }

    LaunchedEffect(openPartnerNonce) {
        if (openPartnerNonce != 0L) {
            currentRoute = SettingsRoute.PARTNER
        }
    }

    LaunchedEffect(currentRoute) {
        onSubPageChanged(currentRoute != SettingsRoute.ROOT)
    }

    BackHandler(enabled = currentRoute != SettingsRoute.ROOT) {
        currentRoute = when (currentRoute) {
            SettingsRoute.DISCLAIMER, SettingsRoute.FEEDBACK -> SettingsRoute.ABOUT
            else -> SettingsRoute.ROOT
        }
    }

    val jsonFilePicker = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.OpenDocument()
    ) { uri: Uri? ->
        if (uri != null) {
            viewModel.importJsonUri(uri) {
                showImportSheet = false
            }
        }
    }

    val partnerFilePicker = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.OpenDocument()
    ) { uri: Uri? ->
        if (uri != null) {
            viewModel.importPartnerJsonUri(uri)
        }
    }

    var pendingWidgetBgCropUri by remember { mutableStateOf<Uri?>(null) }
    var pendingMainBgCropUri by remember { mutableStateOf<Uri?>(null) }

    val widgetBgPicker = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.PickVisualMedia()
    ) { uri: Uri? ->
        if (uri != null) {
            pendingWidgetBgCropUri = uri
        }
    }

    val mainBgPicker = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.PickVisualMedia()
    ) { uri: Uri? ->
        if (uri != null) {
            pendingMainBgCropUri = uri
        }
    }

    var pendingAvatarCropUri by remember { mutableStateOf<Uri?>(null) }

    val avatarPicker = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.PickVisualMedia()
    ) { uri: Uri? ->
        if (uri != null) {
            pendingAvatarCropUri = uri
        }
    }

    val notificationPermLauncher = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.RequestPermission()
    ) { granted ->
        if (granted) {
            viewModel.setOngoingStatusNotificationEnabled(true)
        } else {
            Toast.makeText(context, "未授予通知权限，无法显示课中实况通知。", Toast.LENGTH_SHORT).show()
        }
    }

    AnimatedContent(
        targetState = currentRoute,
        transitionSpec = {
            if (targetState == SettingsRoute.ROOT) {
                (slideInHorizontally(tween(240)) { -it / 3 } + fadeIn(tween(200))) togetherWith
                    (slideOutHorizontally(tween(240)) { it } + fadeOut(tween(180)))
            } else {
                (slideInHorizontally(tween(240)) { it } + fadeIn(tween(200))) togetherWith
                    (slideOutHorizontally(tween(240)) { -it / 3 } + fadeOut(tween(180)))
            }
        },
        label = "iosSettingsNav"
    ) { route ->
        when (route) {
            SettingsRoute.ROOT -> SettingsRootPage(
                state = state,
                bottomContentPadding = bottomContentPadding,
                onNavigate = { currentRoute = it },
                onPickAvatar = {
                    avatarPicker.launch(
                        PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly)
                    )
                }
            )
            SettingsRoute.ACCOUNT -> SettingsSubPageScaffold(
                title = route.title,
                bottomContentPadding = bottomContentPadding,
                onBack = { currentRoute = SettingsRoute.ROOT }
            ) {
                AccountSettingsContent(
                    state = state,
                    viewModel = viewModel,
                    onPickAvatar = {
                        avatarPicker.launch(
                            PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly)
                        )
                    }
                )
            }
            SettingsRoute.UTILITY -> SettingsSubPageScaffold(
                title = route.title,
                bottomContentPadding = bottomContentPadding,
                onBack = { currentRoute = SettingsRoute.ROOT }
            ) {
                UtilitySettingsContent(state = state, viewModel = viewModel)
            }
            SettingsRoute.SCHEDULE_DATA -> SettingsSubPageScaffold(
                title = route.title,
                bottomContentPadding = bottomContentPadding,
                onBack = { currentRoute = SettingsRoute.ROOT }
            ) {
                ScheduleDataSettingsContent(
                    state = state,
                    viewModel = viewModel,
                    onOpenImportSheet = { showImportSheet = true }
                )
            }
            SettingsRoute.PARTNER -> SettingsSubPageScaffold(
                title = route.title,
                bottomContentPadding = bottomContentPadding,
                onBack = { currentRoute = SettingsRoute.ROOT }
            ) {
                PartnerSettingsContent(
                    state = state,
                    viewModel = viewModel,
                    onPickPartnerFile = {
                        partnerFilePicker.launch(arrayOf("application/json", "text/plain", "*/*"))
                    }
                )
            }
            SettingsRoute.NOTIFICATIONS -> SettingsSubPageScaffold(
                title = route.title,
                bottomContentPadding = bottomContentPadding,
                onBack = { currentRoute = SettingsRoute.ROOT }
            ) {
                NotificationsSettingsContent(
                    state = state,
                    viewModel = viewModel,
                    onRequestNotificationPermission = {
                        notificationPermLauncher.launch(Manifest.permission.POST_NOTIFICATIONS)
                    }
                )
            }
            SettingsRoute.APPEARANCE -> SettingsSubPageScaffold(
                title = route.title,
                bottomContentPadding = bottomContentPadding,
                onBack = { currentRoute = SettingsRoute.ROOT }
            ) {
                AppearanceSettingsContent(
                    state = state,
                    viewModel = viewModel,
                    onPickMainBg = {
                        mainBgPicker.launch(
                            PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly)
                        )
                    },
                    onPickWidgetBg = {
                        widgetBgPicker.launch(
                            PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly)
                        )
                    }
                )
            }
            SettingsRoute.ABOUT -> SettingsSubPageScaffold(
                title = route.title,
                bottomContentPadding = bottomContentPadding,
                onBack = { currentRoute = SettingsRoute.ROOT }
            ) {
                AboutSettingsContent(
                    state = state,
                    viewModel = viewModel,
                    onOpenFeedback = { currentRoute = SettingsRoute.FEEDBACK },
                    onOpenDisclaimer = { currentRoute = SettingsRoute.DISCLAIMER }
                )
            }
            SettingsRoute.FEEDBACK -> SettingsSubPageScaffold(
                title = route.title,
                bottomContentPadding = bottomContentPadding,
                onBack = { currentRoute = SettingsRoute.ABOUT }
            ) {
                FeedbackSettingsContent()
            }
            SettingsRoute.DISCLAIMER -> SettingsSubPageScaffold(
                title = route.title,
                bottomContentPadding = bottomContentPadding,
                onBack = { currentRoute = SettingsRoute.ABOUT }
            ) {
                DisclaimerSettingsContent()
            }
        }
    }

    // Unified Import & Subscription Bottom Sheet (3 clean options)
    if (pendingAvatarCropUri != null) {
        AvatarCropDialog(
            uri = pendingAvatarCropUri!!,
            isCircular = true,
            aspectRatio = 1f,
            outputWidth = 320,
            outputHeight = 320,
            title = "移动和缩放头像",
            onDismiss = { pendingAvatarCropUri = null },
            onConfirm = { croppedBitmap ->
                pendingAvatarCropUri = null
                viewModel.saveAccountAvatarBitmap(croppedBitmap)
            }
        )
    }

    if (pendingMainBgCropUri != null) {
        AvatarCropDialog(
            uri = pendingMainBgCropUri!!,
            isCircular = false,
            aspectRatio = 9f / 16f,
            outputWidth = 720,
            outputHeight = 1280,
            title = "框选主课表壁纸区域",
            onDismiss = { pendingMainBgCropUri = null },
            onConfirm = { croppedBitmap ->
                pendingMainBgCropUri = null
                viewModel.saveMainBackgroundBitmap(croppedBitmap)
            }
        )
    }

    if (pendingWidgetBgCropUri != null) {
        AvatarCropDialog(
            uri = pendingWidgetBgCropUri!!,
            isCircular = false,
            aspectRatio = 1.6f,
            outputWidth = 960,
            outputHeight = 600,
            title = "框选小组件背景区域",
            onDismiss = { pendingWidgetBgCropUri = null },
            onConfirm = { croppedBitmap ->
                pendingWidgetBgCropUri = null
                viewModel.saveWidgetBackgroundBitmap(croppedBitmap)
            }
        )
    }

    if (showImportSheet) {
        val sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)
        var showRemoteInput by remember { mutableStateOf(state.remoteJsonUrl.isNotBlank()) }
        var remoteUrlInput by remember(state.remoteJsonUrl) { mutableStateOf(state.remoteJsonUrl) }

        ModalBottomSheet(
            onDismissRequest = { showImportSheet = false },
            sheetState = sheetState,
            containerColor = palette.solidCard
        ) {
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .navigationBarsPadding()
                    .padding(horizontal = 20.dp, vertical = 8.dp)
            ) {
                Text(
                    text = "导入与订阅课表",
                    fontSize = 18.sp,
                    fontWeight = FontWeight.SemiBold,
                    color = palette.textPrimary
                )
                Spacer(modifier = Modifier.height(4.dp))
                Text(
                    text = "选择一种方式更新本地离线课表 JSON：",
                    fontSize = 12.sp,
                    color = palette.textSecondary
                )

                Spacer(modifier = Modifier.height(14.dp))

                IosNavigationRow(
                    icon = IosIcons.Clipboard,
                    title = "从剪贴板导入",
                    subtitle = "读取当前剪贴板中的标准课表 JSON",
                    onClick = {
                        val clip = clipboard.getText()?.text.orEmpty()
                        viewModel.importJsonText(clip) {
                            showImportSheet = false
                        }
                    }
                )

                Spacer(modifier = Modifier.height(6.dp))
                HorizontalDivider(thickness = 0.5.dp, color = palette.separator)
                Spacer(modifier = Modifier.height(6.dp))

                IosNavigationRow(
                    icon = IosIcons.Folder,
                    title = "选择本地 .json 文件",
                    subtitle = "从手机文件管理中导入课表文件",
                    onClick = {
                        jsonFilePicker.launch(arrayOf("application/json", "text/plain", "*/*"))
                    }
                )

                Spacer(modifier = Modifier.height(6.dp))
                HorizontalDivider(thickness = 0.5.dp, color = palette.separator)
                Spacer(modifier = Modifier.height(6.dp))

                IosNavigationRow(
                    icon = IosIcons.Link,
                    title = "远程 JSON 订阅链接",
                    subtitle = if (state.remoteJsonUrl.isNotBlank()) "已配置，点击展开修改或立即拉取" else "输入 https:// 课表链接，外网自动回退",
                    onClick = { showRemoteInput = !showRemoteInput }
                )

                if (showRemoteInput) {
                    Spacer(modifier = Modifier.height(10.dp))
                    IosPillTextField(
                        value = remoteUrlInput,
                        onValueChange = { remoteUrlInput = it },
                        placeholder = "https://example.com/schedule.json",
                        singleLine = true
                    )
                    Spacer(modifier = Modifier.height(10.dp))
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.spacedBy(8.dp)
                    ) {
                        OutlinedButton(
                            onClick = { viewModel.saveRemoteJsonUrl(remoteUrlInput) },
                            modifier = Modifier.weight(1f)
                        ) {
                            Text("保存链接")
                        }
                        Button(
                            onClick = {
                                viewModel.syncFromRemoteUrl(remoteUrlInput)
                                showImportSheet = false
                            },
                            enabled = !state.isSyncing && remoteUrlInput.isNotBlank(),
                            modifier = Modifier.weight(1f)
                        ) {
                            Icon(IosIcons.ArrowDownCircle, contentDescription = null, modifier = Modifier.size(16.dp))
                            Spacer(modifier = Modifier.width(6.dp))
                            Text("立即拉取")
                        }
                    }
                }
                Spacer(modifier = Modifier.height(14.dp))
            }
        }
    }
}

@Composable
private fun SettingsRootPage(
    state: ScheduleUiState,
    bottomContentPadding: Dp,
    onNavigate: (SettingsRoute) -> Unit,
    onPickAvatar: () -> Unit
) {
    val palette = LocalGlassPalette.current
    val schedule = state.cached.schedule

    val accountTitle = when {
        state.credentials.username.isNotBlank() -> state.credentials.username
        state.credentials.mobile.isNotBlank() -> state.credentials.mobile
        else -> "登录校园账号"
    }
    val accountSubtitle = if (state.credentials.isConfigured) {
        "韩山师范学院 · 教务凭证有效"
    } else {
        "登录后自动同步课表、宿舍水电与网费"
    }
    val partnerValue = when {
        state.partnerShareStopped -> "对方已停"
        state.partnerSyncId.isNotBlank() -> "已绑定"
        state.autoShareMyScheduleEnabled -> "共享中"
        state.hasPartnerSchedule -> "已导入"
        else -> "未绑定"
    }
    val dormValue = state.customDormLabel.ifBlank { state.utility.roomLabel }.ifBlank { "未绑定" }
    val notifyValue = if (state.classReminderEnabled) "课前 ${state.classReminderLeadMinutes} 分" else "关闭"
    val appearanceValue = if (state.liquidGlassEnabled) "液态玻璃" else "纯色卡片"

    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(palette.background)
            .verticalScroll(rememberScrollState())
            .statusBarsPadding()
            .padding(
                start = 16.dp,
                end = 16.dp,
                top = 0.dp,
                bottom = bottomContentPadding + 20.dp
            ),
        verticalArrangement = Arrangement.spacedBy(16.dp)
    ) {
        // Unified Centered Top Bar Title
        Box(
            modifier = Modifier
                .fillMaxWidth()
                .height(52.dp),
            contentAlignment = Alignment.Center
        ) {
            Text(
                text = "设置",
                color = palette.textPrimary,
                fontSize = 20.sp,
                fontWeight = FontWeight.Bold
            )
        }

        // Group 1: Profile Card (with camera edit badge) + 双人课表
        IosGroupedCard {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .clickable { onNavigate(SettingsRoute.ACCOUNT) }
                    .padding(horizontal = 16.dp, vertical = 14.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                Box(
                    modifier = Modifier
                        .size(56.dp)
                        .clickable { onPickAvatar() }
                ) {
                    AccountAvatar(
                        size = 54.dp,
                        iconSize = 30.dp,
                        isConfigured = state.credentials.isConfigured,
                        avatarVersion = state.accountAvatarVersion
                    )
                    Box(
                        modifier = Modifier
                            .align(Alignment.BottomEnd)
                            .size(20.dp)
                            .clip(CircleShape)
                            .background(palette.accent)
                            .border(1.5.dp, palette.solidCard, CircleShape),
                        contentAlignment = Alignment.Center
                    ) {
                        Icon(
                            imageVector = IosIcons.Camera,
                            contentDescription = "更换头像",
                            tint = Color.White,
                            modifier = Modifier.size(11.dp)
                        )
                    }
                }
                Spacer(modifier = Modifier.width(14.dp))
                Column(modifier = Modifier.weight(1f)) {
                    Text(
                        text = accountTitle,
                        fontSize = 19.sp,
                        fontWeight = FontWeight.Bold,
                        color = palette.textPrimary,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis
                    )
                    Spacer(modifier = Modifier.height(2.dp))
                    Text(
                        text = accountSubtitle,
                        fontSize = 13.sp,
                        color = palette.textSecondary,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis
                    )
                }
                Spacer(modifier = Modifier.width(6.dp))
                Icon(
                    imageVector = IosIcons.ChevronRight,
                    contentDescription = null,
                    tint = palette.textTertiary,
                    modifier = Modifier.size(18.dp)
                )
            }
            IosInsetDivider()
            IosSettingsBadgeRow(
                icon = IosIcons.People,
                badgeColor = Color(0xFF30B0C7),
                title = "搭子课表",
                value = partnerValue,
                onClick = { onNavigate(SettingsRoute.PARTNER) }
            )
        }

        // Group 2: 宿舍水电与网费 + 课表与数据
        IosGroupedCard {
            IosSettingsBadgeRow(
                icon = IosIcons.Bolt,
                badgeColor = Color(0xFFFF9500),
                title = "宿舍水电与网费",
                value = dormValue,
                onClick = { onNavigate(SettingsRoute.UTILITY) }
            )
            IosInsetDivider()
            IosSettingsBadgeRow(
                icon = IosIcons.ArrowUpDown,
                badgeColor = Color(0xFF32ADE6),
                title = "课表与数据",
                value = "${schedule.courses.size} 组课程",
                onClick = { onNavigate(SettingsRoute.SCHEDULE_DATA) }
            )
        }

        // Group 3: 外观与小组件 + 通知与提醒
        IosGroupedCard {
            IosSettingsBadgeRow(
                icon = IosIcons.Sparkles,
                badgeColor = Color(0xFFAF52DE),
                title = "外观与小组件",
                value = appearanceValue,
                onClick = { onNavigate(SettingsRoute.APPEARANCE) }
            )
            IosInsetDivider()
            IosSettingsBadgeRow(
                icon = IosIcons.Bell,
                badgeColor = Color(0xFFFF3B30),
                title = "通知与提醒",
                value = notifyValue,
                onClick = { onNavigate(SettingsRoute.NOTIFICATIONS) }
            )
        }

        // Group 4: 关于与反馈
        IosGroupedCard {
            IosSettingsBadgeRow(
                icon = IosIcons.Gear,
                badgeColor = Color(0xFF8E8E93),
                title = "关于与反馈",
                value = "v${BuildConfig.VERSION_NAME}",
                badgeCount = if (state.availableUpdate != null) 1 else 0,
                onClick = { onNavigate(SettingsRoute.ABOUT) }
            )
        }
    }
}

@Composable
private fun SettingsSubPageIntroCard(
    icon: ImageVector,
    badgeColor: Color,
    title: String,
    description: String
) {
    val palette = LocalGlassPalette.current
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(16.dp))
            .background(palette.solidCard)
            .padding(horizontal = 24.dp, vertical = 22.dp),
        horizontalAlignment = Alignment.CenterHorizontally
    ) {
        Box(
            modifier = Modifier
                .size(60.dp)
                .clip(RoundedCornerShape(14.dp))
                .background(badgeColor),
            contentAlignment = Alignment.Center
        ) {
            Icon(
                imageVector = icon,
                contentDescription = null,
                tint = Color.White,
                modifier = Modifier.size(30.dp)
            )
        }
        Spacer(modifier = Modifier.height(12.dp))
        Text(
            text = title,
            fontSize = 18.sp,
            fontWeight = FontWeight.Bold,
            color = palette.textPrimary,
            textAlign = TextAlign.Center
        )
        Spacer(modifier = Modifier.height(6.dp))
        Text(
            text = description,
            fontSize = 13.sp,
            lineHeight = 19.sp,
            color = palette.textSecondary,
            textAlign = TextAlign.Center
        )
    }
}

@Composable
private fun SettingsSubPageScaffold(
    title: String,
    bottomContentPadding: Dp,
    onBack: () -> Unit,
    content: @Composable ColumnScope.() -> Unit
) {
    val palette = LocalGlassPalette.current
    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(palette.background)
            .verticalScroll(rememberScrollState())
            .statusBarsPadding()
            .padding(
                start = 16.dp,
                end = 16.dp,
                top = 8.dp,
                bottom = bottomContentPadding + 20.dp
            ),
        verticalArrangement = Arrangement.spacedBy(16.dp)
    ) {
        // iOS Sub-page Navigation Bar: "< 设置" + centered title
        Box(
            modifier = Modifier
                .fillMaxWidth()
                .height(38.dp)
        ) {
            Row(
                modifier = Modifier
                    .align(Alignment.CenterStart)
                    .clip(RoundedCornerShape(10.dp))
                    .clickable(onClick = onBack)
                    .padding(end = 10.dp, top = 4.dp, bottom = 4.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                Icon(
                    imageVector = IosIcons.ChevronLeft,
                    contentDescription = "返回设置",
                    tint = palette.accent,
                    modifier = Modifier.size(24.dp)
                )
                Text(
                    text = "设置",
                    color = palette.accent,
                    fontSize = 16.sp,
                    fontWeight = FontWeight.Medium
                )
            }
            Text(
                text = title,
                color = palette.textPrimary,
                fontSize = 17.sp,
                fontWeight = FontWeight.SemiBold,
                modifier = Modifier.align(Alignment.Center)
            )
        }

        content()
    }
}

@Composable
private fun AccountAvatar(
    size: Dp,
    iconSize: Dp,
    isConfigured: Boolean,
    avatarVersion: Long,
    modifier: Modifier = Modifier
) {
    val palette = LocalGlassPalette.current
    val context = LocalContext.current
    val avatarBitmap = remember(avatarVersion) {
        if (avatarVersion <= 0L) {
            null
        } else {
            val file = File(context.filesDir, ScheduleViewModel.ACCOUNT_AVATAR_FILE)
            if (file.exists()) {
                runCatching { BitmapFactory.decodeFile(file.absolutePath)?.asImageBitmap() }.getOrNull()
            } else {
                null
            }
        }
    }
    Box(
        modifier = modifier
            .size(size)
            .clip(CircleShape)
            .background(if (isConfigured) palette.accent else Color(0xFFAEAEB2)),
        contentAlignment = Alignment.Center
    ) {
        if (avatarBitmap != null) {
            Image(
                bitmap = avatarBitmap,
                contentDescription = "校园账号头像",
                contentScale = ContentScale.Crop,
                modifier = Modifier.fillMaxSize()
            )
        } else {
            Icon(
                imageVector = IosIcons.Person,
                contentDescription = null,
                tint = Color.White,
                modifier = Modifier.size(iconSize)
            )
        }
    }
}

@Composable
private fun AccountSettingsContent(
    state: ScheduleUiState,
    viewModel: ScheduleViewModel,
    onPickAvatar: () -> Unit
) {
    val palette = LocalGlassPalette.current
    var loginTab by remember { mutableStateOf(0) }
    var username by remember(state.credentials) { mutableStateOf(state.credentials.username) }
    var password by remember { mutableStateOf("") }
    var mobile by remember(state.credentials) { mutableStateOf(state.credentials.mobile) }
    var smsCode by remember { mutableStateOf("") }

    // Apple Account-style centered header
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .padding(vertical = 8.dp),
        horizontalAlignment = Alignment.CenterHorizontally
    ) {
        AccountAvatar(
            size = 72.dp,
            iconSize = 36.dp,
            isConfigured = true,
            avatarVersion = state.accountAvatarVersion,
            modifier = Modifier.clickable { onPickAvatar() }
        )
        Spacer(modifier = Modifier.height(6.dp))
        Row(
            horizontalArrangement = Arrangement.spacedBy(14.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            Text(
                text = if (state.accountAvatarVersion > 0L) "更换头像" else "设置自定义头像",
                fontSize = 13.sp,
                color = palette.accent,
                fontWeight = FontWeight.Medium,
                modifier = Modifier
                    .clickable { onPickAvatar() }
                    .padding(horizontal = 4.dp, vertical = 2.dp)
            )
            if (state.accountAvatarVersion > 0L) {
                Text(
                    text = "恢复默认",
                    fontSize = 13.sp,
                    color = palette.textSecondary,
                    modifier = Modifier
                        .clickable { viewModel.clearAccountAvatar() }
                        .padding(horizontal = 4.dp, vertical = 2.dp)
                )
            }
        }
        Spacer(modifier = Modifier.height(8.dp))
        Text(
            text = if (state.credentials.isConfigured) {
                state.credentials.username.ifBlank { state.credentials.mobile }
            } else {
                "登录校园账号"
            },
            fontSize = 20.sp,
            fontWeight = FontWeight.Bold,
            color = palette.textPrimary
        )
        Spacer(modifier = Modifier.height(4.dp))
        Text(
            text = "使用学校统一认证账号，一站式同步课表、宿舍水电与校园网",
            fontSize = 12.sp,
            color = palette.textSecondary
        )
    }

    // iOS Segmented Control
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(10.dp))
            .background(if (palette.isDark) Color(0x1CFFFFFF) else Color(0x0F000000))
            .padding(3.dp)
    ) {
        listOf("账号密码", "手机号验证码").forEachIndexed { idx, label ->
            val selected = loginTab == idx
            Box(
                modifier = Modifier
                    .weight(1f)
                    .clip(RoundedCornerShape(8.dp))
                    .background(if (selected) palette.solidCard else Color.Transparent)
                    .clickable { loginTab = idx }
                    .padding(vertical = 7.dp),
                contentAlignment = Alignment.Center
            ) {
                Text(
                    text = label,
                    fontSize = 13.sp,
                    fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Normal,
                    color = if (selected) palette.textPrimary else palette.textSecondary
                )
            }
        }
    }

    if (loginTab == 0) {
        // Pure iPhone Settings inset grouped form
        IosGroupedCard {
            IosFormRow(
                label = "学号",
                value = username,
                onValueChange = { username = it },
                placeholder = "请输入学号"
            )
            HorizontalDivider(
                modifier = Modifier.padding(start = 16.dp),
                thickness = 0.5.dp,
                color = palette.separator
            )
            IosFormRow(
                label = "密码",
                value = password,
                onValueChange = { password = it },
                placeholder = if (state.credentials.hasActiveToken) "已有登录凭证（留空沿用）" else "仅换取凭证，不保存密码",
                visualTransformation = PasswordVisualTransformation()
            )
        }
        Text(
            text = "安全说明：本地仅加密保存登录凭证（Token），绝不存储密码；凭证失效时重新验证即可。",
            fontSize = 11.sp,
            color = palette.textTertiary,
            modifier = Modifier.padding(horizontal = 4.dp)
        )

        Button(
            onClick = {
                viewModel.saveAccountAndSync(username, password)
                password = ""
            },
            enabled = !state.isSyncing,
            shape = RoundedCornerShape(14.dp),
            modifier = Modifier
                .fillMaxWidth()
                .height(48.dp)
        ) {
            if (state.isSyncing) {
                CircularProgressIndicator(modifier = Modifier.size(16.dp), strokeWidth = 2.dp, color = Color.White)
            } else {
                Icon(IosIcons.ArrowClockwise, contentDescription = null, modifier = Modifier.size(18.dp))
            }
            Spacer(modifier = Modifier.width(6.dp))
            Text("登录并同步", fontSize = 16.sp, fontWeight = FontWeight.SemiBold)
        }
    } else {
        IosGroupedCard {
            IosFormRow(
                label = "手机号",
                value = mobile,
                onValueChange = { mobile = it.filter { ch -> ch.isDigit() }.take(11) },
                placeholder = "11 位手机号"
            )
            HorizontalDivider(
                modifier = Modifier.padding(start = 16.dp),
                thickness = 0.5.dp,
                color = palette.separator
            )
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 16.dp, vertical = 6.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                Text(
                    text = "验证码",
                    fontSize = 15.sp,
                    color = palette.textPrimary,
                    modifier = Modifier.width(64.dp)
                )
                Box(modifier = Modifier.weight(1f)) {
                    BasicTextField(
                        value = smsCode,
                        onValueChange = { smsCode = it.filter { ch -> ch.isDigit() }.take(8) },
                        singleLine = true,
                        textStyle = TextStyle(color = palette.textPrimary, fontSize = 15.sp),
                        cursorBrush = SolidColor(palette.accent),
                        modifier = Modifier.fillMaxWidth(),
                        decorationBox = { inner ->
                            if (smsCode.isEmpty()) {
                                Text("短信验证码", color = palette.textTertiary, fontSize = 15.sp)
                            }
                            inner()
                        }
                    )
                }
                TextButton(
                    onClick = { viewModel.sendSmsCode(mobile) },
                    enabled = !state.isSendingSms && state.smsCooldownSeconds == 0 && mobile.length == 11,
                    contentPadding = PaddingValues(horizontal = 6.dp, vertical = 0.dp)
                ) {
                    Text(
                        text = when {
                            state.isSendingSms -> "发送中"
                            state.smsCooldownSeconds > 0 -> "${state.smsCooldownSeconds}s"
                            else -> "获取验证码"
                        },
                        fontSize = 13.sp,
                        color = palette.accent
                    )
                }
            }
        }

        Button(
            onClick = {
                viewModel.loginWithSmsAndSync(mobile, smsCode)
                smsCode = ""
            },
            enabled = !state.isSyncing && mobile.length == 11 && smsCode.isNotBlank(),
            shape = RoundedCornerShape(14.dp),
            modifier = Modifier
                .fillMaxWidth()
                .height(48.dp)
        ) {
            if (state.isSyncing) {
                CircularProgressIndicator(modifier = Modifier.size(16.dp), strokeWidth = 2.dp, color = Color.White)
            } else {
                Icon(IosIcons.ArrowClockwise, contentDescription = null, modifier = Modifier.size(18.dp))
            }
            Spacer(modifier = Modifier.width(6.dp))
            Text("验证码登录并同步", fontSize = 16.sp, fontWeight = FontWeight.SemiBold)
        }
    }

    if (state.isSyncing && state.syncProgress.isNotEmpty()) {
        Text(
            text = state.syncProgress,
            fontSize = 12.sp,
            color = palette.accent,
            modifier = Modifier.padding(horizontal = 4.dp)
        )
    }

    // Secondary iOS action group
    IosGroupedCard {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .clickable(enabled = !state.isSyncing) { viewModel.syncNow() }
                .padding(horizontal = 16.dp, vertical = 14.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            Text(
                text = "立即同步课表与水电",
                fontSize = 15.sp,
                color = palette.accent,
                fontWeight = FontWeight.Medium
            )
        }
        HorizontalDivider(
            modifier = Modifier.padding(start = 16.dp),
            thickness = 0.5.dp,
            color = palette.separator
        )
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .clickable { viewModel.clearCredentialsAndCache() }
                .padding(horizontal = 16.dp, vertical = 14.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            Text(
                text = "退出登录并清除本地缓存",
                fontSize = 15.sp,
                color = palette.danger,
                fontWeight = FontWeight.Medium
            )
        }
    }
}

@Composable
private fun IosFormRow(
    label: String,
    value: String,
    onValueChange: (String) -> Unit,
    placeholder: String,
    visualTransformation: VisualTransformation = VisualTransformation.None
) {
    val palette = LocalGlassPalette.current
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = 16.dp, vertical = 14.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Text(
            text = label,
            fontSize = 15.sp,
            color = palette.textPrimary,
            modifier = Modifier.width(64.dp)
        )
        Box(modifier = Modifier.weight(1f)) {
            BasicTextField(
                value = value,
                onValueChange = onValueChange,
                singleLine = true,
                visualTransformation = visualTransformation,
                textStyle = TextStyle(color = palette.textPrimary, fontSize = 15.sp),
                cursorBrush = SolidColor(palette.accent),
                modifier = Modifier.fillMaxWidth(),
                decorationBox = { inner ->
                    if (value.isEmpty()) {
                        Text(placeholder, color = palette.textTertiary, fontSize = 15.sp)
                    }
                    inner()
                }
            )
        }
    }
}

@Composable
private fun UtilitySettingsContent(
    state: ScheduleUiState,
    viewModel: ScheduleViewModel
) {
    val palette = LocalGlassPalette.current
    var showDormPicker by remember { mutableStateOf(false) }
    val dormLabel = state.customDormLabel.ifBlank { state.utility.roomLabel }.ifBlank { "自动识别" }

    // Clean configuration-only iOS grouped card (live balances live exclusively on LifeScreen)
    IosSettingsSection(title = "宿舍与刷新") {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(10.dp))
                .clickable { showDormPicker = true }
                .padding(vertical = 8.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            Text(
                text = "当前宿舍",
                fontSize = 15.sp,
                color = palette.textPrimary,
                modifier = Modifier.weight(1f)
            )
            Text(
                text = dormLabel,
                fontSize = 14.sp,
                color = palette.textSecondary,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis
            )
            Spacer(modifier = Modifier.width(4.dp))
            Icon(
                imageVector = IosIcons.ChevronRight,
                contentDescription = null,
                tint = palette.textTertiary,
                modifier = Modifier.size(18.dp)
            )
        }

        if (state.selectedDormRoomId.isNotBlank()) {
            HorizontalDivider(thickness = 0.5.dp, color = palette.separator, modifier = Modifier.padding(vertical = 4.dp))
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(10.dp))
                    .clickable { viewModel.clearDormSelection() }
                    .padding(vertical = 8.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                Text(
                    text = "恢复自动识别宿舍",
                    fontSize = 15.sp,
                    color = palette.textSecondary
                )
            }
        }

        HorizontalDivider(thickness = 0.5.dp, color = palette.separator, modifier = Modifier.padding(vertical = 4.dp))

        Row(
            modifier = Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(10.dp))
                .clickable(enabled = !state.isRefreshingUtility) {
                    viewModel.refreshUtilityBalances(silent = false)
                }
                .padding(vertical = 8.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.SpaceBetween
        ) {
            Text(
                text = if (state.isRefreshingUtility) "正在刷新…" else "立即刷新水电与校园网",
                fontSize = 15.sp,
                fontWeight = FontWeight.Medium,
                color = palette.accent
            )
            if (state.isRefreshingUtility) {
                CircularProgressIndicator(modifier = Modifier.size(16.dp), strokeWidth = 2.dp, color = palette.accent)
            }
        }
    }

    IosSettingsSection(title = "低余额预警") {
        Row(
            modifier = Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically
        ) {
            Text(
                text = "低余额本地通知预警",
                fontSize = 15.sp,
                color = palette.textPrimary,
                modifier = Modifier.weight(1f)
            )
            IosSwitch(
                checked = state.utilityLowAlertEnabled,
                onCheckedChange = { viewModel.setUtilityLowAlertEnabled(it) }
            )
        }

        if (state.utilityLowAlertEnabled) {
            Spacer(modifier = Modifier.height(10.dp))
            HorizontalDivider(thickness = 0.5.dp, color = palette.separator)
            Spacer(modifier = Modifier.height(10.dp))
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically
            ) {
                Text(text = "电费阈值", fontSize = 14.sp, color = palette.textPrimary)
                Text(text = "${state.utilityLowThreshold.toInt()} 度", fontSize = 14.sp, color = palette.textSecondary)
            }
            Slider(
                value = state.utilityLowThreshold.coerceIn(1f, 50f),
                onValueChange = { viewModel.setUtilityLowThreshold(it) },
                valueRange = 1f..50f
            )

            HorizontalDivider(thickness = 0.5.dp, color = palette.separator)
            Spacer(modifier = Modifier.height(10.dp))
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically
            ) {
                Text(text = "水费阈值", fontSize = 14.sp, color = palette.textPrimary)
                Text(text = String.format("%.1f 吨", state.utilityWaterLowThreshold), fontSize = 14.sp, color = palette.textSecondary)
            }
            Slider(
                value = state.utilityWaterLowThreshold.coerceIn(0.5f, 15f),
                onValueChange = { viewModel.setUtilityWaterLowThreshold((it * 2f).toInt() / 2f) },
                valueRange = 0.5f..15f
            )
        }
    }

    if (showDormPicker) {
        RealDormTreePickerDialog(
            viewModel = viewModel,
            onDismiss = { showDormPicker = false },
            onSelected = { label, roomIdsCsv ->
                viewModel.saveDormSelection(label, roomIdsCsv)
                showDormPicker = false
            }
        )
    }
}

@Composable
private fun ScheduleDataSettingsContent(
    state: ScheduleUiState,
    viewModel: ScheduleViewModel,
    onOpenImportSheet: () -> Unit
) {
    val palette = LocalGlassPalette.current
    val context = LocalContext.current
    val clipboard = LocalClipboardManager.current
    val schedule = state.cached.schedule
    var manualStartInput by remember(schedule.semesterStart) {
        mutableStateOf(schedule.semesterStart.toString())
    }
    var showCustomPeriodsDialog by remember { mutableStateOf(false) }

    IosSettingsSection(title = "导入、导出与同步") {
        IosNavigationRow(
            icon = IosIcons.ArrowDownCircle,
            title = "导入与订阅课表",
            onClick = onOpenImportSheet
        )
        HorizontalDivider(thickness = 0.5.dp, color = palette.separator, modifier = Modifier.padding(vertical = 6.dp))
        IosNavigationRow(
            icon = IosIcons.DocOnDoc,
            title = "复制合并课表 JSON",
            onClick = {
                val exported = viewModel.exportMergedScheduleJson()
                clipboard.setText(AnnotatedString(exported))
                Toast.makeText(context, "已复制合并课表 JSON（含 ${state.overrides.size} 条本地调整）", Toast.LENGTH_SHORT).show()
            }
        )
        HorizontalDivider(thickness = 0.5.dp, color = palette.separator, modifier = Modifier.padding(vertical = 6.dp))
        IosNavigationRow(
            icon = IosIcons.ArrowClockwise,
            title = "全量同步整学期课表",
            onClick = { viewModel.syncFullSemesterNow() }
        )
        HorizontalDivider(thickness = 0.5.dp, color = palette.separator, modifier = Modifier.padding(vertical = 6.dp))
        IosNavigationRow(
            icon = IosIcons.Calendar,
            title = "节数自定义时间",
            subtitle = if (state.hasCustomPeriods) "已自定义" else "学校默认",
            onClick = { showCustomPeriodsDialog = true }
        )
    }

    if (showCustomPeriodsDialog) {
        CustomPeriodsEditorDialog(
            currentPeriods = schedule.periods,
            onDismiss = { showCustomPeriodsDialog = false },
            onResetDefault = {
                viewModel.resetCustomPeriods()
                showCustomPeriodsDialog = false
            },
            onSave = { updated ->
                viewModel.saveCustomPeriods(updated)
                showCustomPeriodsDialog = false
            }
        )
    }

    IosSettingsSection(title = "手动调整管理（${state.overrides.size} 条）") {
        if (state.overrides.isEmpty()) {
            Text(
                text = "暂无手动调整",
                fontSize = 13.sp,
                color = palette.textSecondary
            )
        } else {
            state.overrides.forEachIndexed { idx, ov ->
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(vertical = 6.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Column(modifier = Modifier.weight(1f)) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Text(
                                text = ov.summaryTitle,
                                fontSize = 14.sp,
                                fontWeight = FontWeight.SemiBold,
                                color = palette.textPrimary,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                                modifier = Modifier.weight(1f, fill = false)
                            )
                            Spacer(modifier = Modifier.width(6.dp))
                            Box(
                                modifier = Modifier
                                    .clip(RoundedCornerShape(99.dp))
                                    .background(palette.accentSoft)
                                    .padding(horizontal = 7.dp, vertical = 2.dp)
                            ) {
                                Text(
                                    text = ov.summaryBadge,
                                    fontSize = 10.sp,
                                    fontWeight = FontWeight.Medium,
                                    color = palette.accent
                                )
                            }
                        }
                        Spacer(modifier = Modifier.height(2.dp))
                        Text(
                            text = ov.summarySubtitle,
                            fontSize = 12.sp,
                            color = palette.textSecondary,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis
                        )
                    }
                    TextButton(
                        onClick = { viewModel.removeOverride(ov.id) },
                        contentPadding = PaddingValues(horizontal = 8.dp, vertical = 2.dp)
                    ) {
                        Text("还原", color = palette.danger, fontSize = 13.sp)
                    }
                }
                if (idx < state.overrides.lastIndex) {
                    HorizontalDivider(thickness = 0.5.dp, color = palette.separator)
                }
            }
            Spacer(modifier = Modifier.height(8.dp))
            OutlinedButton(
                onClick = { viewModel.clearAllOverrides() },
                modifier = Modifier.fillMaxWidth()
            ) {
                Text("一键清空全部手动调整", color = palette.danger)
            }
        }
    }

    IosSettingsSection(title = "学期校准与缓存状态") {
        val syncLabel = if (schedule.lastSyncTimeMillis > 0L) {
            Instant.ofEpochMilli(schedule.lastSyncTimeMillis)
                .atZone(ZoneId.systemDefault())
                .format(DateTimeFormatter.ofPattern("yyyy-MM-dd HH:mm"))
        } else {
            "暂无云端同步记录"
        }
        Text(
            text = "当前数据：${if (state.cached.isDemo) "示例课表" else "本地离线课表"} · 共 ${schedule.courses.size} 组课程\n" +
                "第 1 周周一：${schedule.semesterStart}（${if (state.hasManualSemesterStartOverride) "已手动校准" else "自动识别"}）\n" +
                "上次同步：$syncLabel",
            fontSize = 12.sp,
            color = palette.textSecondary
        )
        Spacer(modifier = Modifier.height(10.dp))
        IosPillTextField(
            value = manualStartInput,
            onValueChange = { manualStartInput = it },
            placeholder = "YYYY-MM-DD（自动对齐周一）",
            singleLine = true
        )
        Spacer(modifier = Modifier.height(10.dp))
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.spacedBy(8.dp)
        ) {
            FilledTonalButton(
                onClick = { viewModel.setManualSemesterStartOverride(manualStartInput) },
                modifier = Modifier.weight(1f)
            ) {
                Text("校准首周日期")
            }
            if (state.hasManualSemesterStartOverride) {
                OutlinedButton(onClick = { viewModel.clearManualSemesterStartOverride() }) {
                    Text("恢复自动")
                }
            }
        }
        Spacer(modifier = Modifier.height(6.dp))
        TextButton(
            onClick = { viewModel.resetToDemoData() },
            contentPadding = PaddingValues(0.dp)
        ) {
            Text("恢复示例课表", color = palette.textSecondary, fontSize = 13.sp)
        }
    }
}

@Composable
private fun PartnerSettingsContent(
    state: ScheduleUiState,
    viewModel: ScheduleViewModel,
    onPickPartnerFile: () -> Unit
) {
    val palette = LocalGlassPalette.current
    val context = LocalContext.current
    val clipboard = LocalClipboardManager.current

    var smartInput by remember { mutableStateOf("") }
    var serverUrlInput by remember(state.shareApiBaseUrl) { mutableStateOf(state.shareApiBaseUrl) }
    var showAdvancedServer by remember { mutableStateOf(false) }

    IosSettingsSection(title = "分享模式") {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(10.dp))
                .background(if (palette.isDark) Color(0x1EFFFFFF) else Color(0x0F000000))
                .padding(3.dp)
        ) {
            listOf(true to "双向共享", false to "单向分享").forEach { (isBidi, label) ->
                val active = state.partnerBidirectionalShare == isBidi
                Box(
                    modifier = Modifier
                        .weight(1f)
                        .clip(RoundedCornerShape(8.dp))
                        .background(if (active) palette.solidCard else Color.Transparent)
                        .clickable { viewModel.setPartnerBidirectionalShare(isBidi) }
                        .padding(vertical = 7.dp),
                    contentAlignment = Alignment.Center
                ) {
                    Text(
                        text = label,
                        fontSize = 13.sp,
                        fontWeight = if (active) FontWeight.SemiBold else FontWeight.Medium,
                        color = if (active) palette.textPrimary else palette.textSecondary
                    )
                }
            }
        }
    }

    IosSettingsSection(title = "共享我的课表") {
        Row(
            modifier = Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically
        ) {
            Text(
                text = "自动共享我的课表",
                fontSize = 15.sp,
                fontWeight = FontWeight.Medium,
                color = palette.textPrimary,
                modifier = Modifier.weight(1f)
            )
            Spacer(modifier = Modifier.width(12.dp))
            IosSwitch(
                checked = state.autoShareMyScheduleEnabled,
                onCheckedChange = { viewModel.setAutoShareMySchedule(it) }
            )
        }

        if (state.autoShareMyScheduleEnabled && state.myShareSyncId.isNotBlank()) {
            Spacer(modifier = Modifier.height(10.dp))
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(14.dp))
                    .background(if (palette.isDark) Color(0x18FFFFFF) else Color(0x0A000000))
                    .padding(horizontal = 14.dp, vertical = 10.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                Column(modifier = Modifier.weight(1f)) {
                    Text(
                        text = state.myShareSyncId,
                        fontSize = 20.sp,
                        fontWeight = FontWeight.Bold,
                        color = palette.accent,
                        maxLines = 1
                    )
                    Text(
                        text = "8 位长期同步码 · 课表变动自动同步",
                        fontSize = 11.sp,
                        color = palette.textSecondary
                    )
                }
                FilledTonalButton(
                    onClick = {
                        clipboard.setText(AnnotatedString(state.myShareSyncId))
                        Toast.makeText(context, "已复制 8 位同步码：${state.myShareSyncId}", Toast.LENGTH_SHORT).show()
                    }
                ) {
                    Text("复制", fontSize = 13.sp)
                }
            }
            Spacer(modifier = Modifier.height(4.dp))
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.SpaceBetween
            ) {
                TextButton(
                    onClick = { viewModel.resetMyShareSyncCode() },
                    enabled = !state.isSharingBusy,
                    contentPadding = PaddingValues(0.dp)
                ) {
                    Text("重置同步码", fontSize = 13.sp)
                }
                TextButton(
                    onClick = { viewModel.stopAutoShareMySchedule() },
                    enabled = !state.isSharingBusy,
                    contentPadding = PaddingValues(0.dp)
                ) {
                    Text("停止共享", color = palette.danger, fontSize = 13.sp)
                }
            }
        }

        Spacer(modifier = Modifier.height(10.dp))
        OutlinedButton(
            onClick = { viewModel.generateMyShareCode() },
            enabled = !state.isSharingBusy,
            modifier = Modifier.fillMaxWidth()
        ) {
            Text("生成 6 位一次性邀请码（或离线口令）")
        }

        if (state.generatedShareValue.isNotBlank()) {
            Spacer(modifier = Modifier.height(10.dp))
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(14.dp))
                    .background(if (palette.isDark) Color(0x18FFFFFF) else Color(0x0A000000))
                    .padding(horizontal = 14.dp, vertical = 10.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                Column(modifier = Modifier.weight(1f)) {
                    Text(
                        text = if (state.generatedShareIsShortCode) state.generatedShareValue else state.generatedShareValue.take(26) + "…",
                        fontSize = if (state.generatedShareIsShortCode) 20.sp else 13.sp,
                        fontWeight = FontWeight.Bold,
                        color = palette.accent,
                        maxLines = 1
                    )
                    val pairHint = when {
                        !state.generatedShareIsShortCode -> "纯本地离线压缩口令"
                        state.partnerPairStatus == "paired" && state.hasPartnerSchedule -> "已完成双向配对 · 同步码 ${state.partnerSyncId}"
                        state.partnerSyncId.isNotBlank() -> "24 小时内有效 · 等待对方配对中（每 3 秒自动检测）"
                        else -> "24 小时内有效"
                    }
                    Text(
                        text = pairHint,
                        fontSize = 11.sp,
                        color = palette.textSecondary
                    )
                }
                FilledTonalButton(
                    onClick = {
                        clipboard.setText(AnnotatedString(state.generatedShareValue))
                        Toast.makeText(context, "已复制到剪贴板", Toast.LENGTH_SHORT).show()
                    }
                ) {
                    Text("复制", fontSize = 13.sp)
                }
            }
        }
    }

    // Lightweight 3-second polling while share view is open and waiting for partner B to redeem
    LaunchedEffect(state.partnerSyncId, state.partnerPairStatus, state.hasPartnerSchedule) {
        if (state.partnerSyncId.isNotBlank() && (state.partnerPairStatus == "pending" || !state.hasPartnerSchedule)) {
            while (true) {
                val paired = viewModel.pollPairedSyncStatusOnce()
                if (paired) break
                kotlinx.coroutines.delay(3000L)
            }
        }
    }

    IosSettingsSection(title = "订阅 / 导入 TA 的课表") {
        if (state.partnerSyncId.isNotBlank()) {
            Text(
                text = if (state.partnerShareStopped) "对方已停止共享（已保留本地最后缓存）" else "当前已订阅同步码：${state.partnerSyncId}",
                fontSize = 12.sp,
                color = if (state.partnerShareStopped) palette.danger else palette.accent
            )
            Spacer(modifier = Modifier.height(8.dp))
        }
        IosPillTextField(
            value = smartInput,
            onValueChange = { smartInput = it },
            placeholder = "输入 8 位同步码 / 6 位短码 / 口令 / JSON",
            singleLine = true
        )
        Spacer(modifier = Modifier.height(10.dp))
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.spacedBy(8.dp)
        ) {
            OutlinedButton(
                onClick = {
                    val clip = clipboard.getText()?.text.orEmpty()
                    if (clip.isNotBlank()) {
                        smartInput = clip
                        viewModel.importPartnerSmartInput(clip)
                    }
                },
                enabled = !state.isSharingBusy,
                modifier = Modifier.weight(1f)
            ) {
                Text("粘贴并导入")
            }
            Button(
                onClick = { viewModel.importPartnerSmartInput(smartInput) },
                enabled = smartInput.isNotBlank() && !state.isSharingBusy,
                modifier = Modifier.weight(1f)
            ) {
                Text("立即导入")
            }
        }

        Spacer(modifier = Modifier.height(6.dp))
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.SpaceBetween
        ) {
            TextButton(onClick = onPickPartnerFile, contentPadding = PaddingValues(0.dp)) {
                Text("选择本地 .json 文件", fontSize = 13.sp)
            }
            TextButton(
                onClick = { showAdvancedServer = !showAdvancedServer },
                contentPadding = PaddingValues(0.dp)
            ) {
                Text(if (showAdvancedServer) "收起服务器设置" else "高级：中转服务器", fontSize = 13.sp)
            }
        }

        if (showAdvancedServer) {
            Spacer(modifier = Modifier.height(6.dp))
            IosPillTextField(
                value = serverUrlInput,
                onValueChange = { serverUrlInput = it },
                placeholder = "https://starbase401.top/api/drift",
                singleLine = true
            )
            Spacer(modifier = Modifier.height(8.dp))
            FilledTonalButton(
                onClick = { viewModel.saveShareApiBaseUrl(serverUrlInput) },
                modifier = Modifier.fillMaxWidth()
            ) {
                Text("保存中转服务器地址")
            }
        }

        if (state.hasPartnerSchedule) {
            Spacer(modifier = Modifier.height(10.dp))
            HorizontalDivider(thickness = 0.5.dp, color = palette.separator)
            Spacer(modifier = Modifier.height(10.dp))
            var nickInput by remember(state.partnerNickname) { mutableStateOf(state.partnerNickname) }
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                Text(text = "搭子简称", fontSize = 13.sp, color = palette.textSecondary)
                Box(modifier = Modifier.weight(1f)) {
                    IosPillTextField(
                        value = nickInput,
                        onValueChange = { nickInput = it.take(4) },
                        placeholder = "如 宇 / 搭",
                        singleLine = true
                    )
                }
                TextButton(
                    onClick = { viewModel.setPartnerNickname(nickInput) },
                    contentPadding = PaddingValues(horizontal = 8.dp, vertical = 2.dp)
                ) {
                    Text("保存", fontSize = 13.sp)
                }
            }
            Spacer(modifier = Modifier.height(10.dp))
            WidgetSourceToggleRow(
                label = "2×2 极简小组件",
                currentSource = state.widget2x2Source,
                onSelect = { viewModel.setWidgetScheduleSource("2x2", it) }
            )
            Spacer(modifier = Modifier.height(6.dp))
            WidgetSourceToggleRow(
                label = "4×2 标准小组件",
                currentSource = state.widget4x2Source,
                onSelect = { viewModel.setWidgetScheduleSource("4x2", it) }
            )
            Spacer(modifier = Modifier.height(6.dp))
            WidgetSourceToggleRow(
                label = "4×4 全览小组件",
                currentSource = state.widget4x4Source,
                onSelect = { viewModel.setWidgetScheduleSource("4x4", it) }
            )
            Spacer(modifier = Modifier.height(8.dp))
            TextButton(
                onClick = { viewModel.clearPartnerSchedule() },
                contentPadding = PaddingValues(0.dp)
            ) {
                Text("清除 TA 的课表与订阅", color = palette.danger, fontSize = 13.sp)
            }
        }
    }
}

@Composable
private fun NotificationsSettingsContent(
    state: ScheduleUiState,
    viewModel: ScheduleViewModel,
    onRequestNotificationPermission: () -> Unit
) {
    val palette = LocalGlassPalette.current
    val context = LocalContext.current

    IosSettingsSection(title = "课程提醒") {
        Row(
            modifier = Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically
        ) {
            Text(
                text = "上课提醒",
                fontSize = 15.sp,
                fontWeight = FontWeight.Medium,
                color = palette.textPrimary,
                modifier = Modifier.weight(1f)
            )
            Spacer(modifier = Modifier.width(12.dp))
            IosSwitch(
                checked = state.classReminderEnabled,
                onCheckedChange = { wantEnable ->
                    if (wantEnable && Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
                        !ClassAutomationManager.hasNotificationPermission(context)
                    ) {
                        onRequestNotificationPermission()
                    }
                    viewModel.setClassReminderEnabled(wantEnable)
                }
            )
        }

        if (state.classReminderEnabled) {
            Spacer(modifier = Modifier.height(10.dp))
            val leadOptions = listOf(10, 15, 20, 30)
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(10.dp))
                    .background(if (palette.isDark) Color(0x1EFFFFFF) else Color(0x0F000000))
                    .padding(3.dp)
            ) {
                leadOptions.forEach { mins ->
                    val selected = state.classReminderLeadMinutes == mins
                    Box(
                        modifier = Modifier
                            .weight(1f)
                            .clip(RoundedCornerShape(8.dp))
                            .background(if (selected) palette.solidCard else Color.Transparent)
                            .clickable { viewModel.setClassReminderLeadMinutes(mins) }
                            .padding(vertical = 6.dp),
                        contentAlignment = Alignment.Center
                    ) {
                        Text(
                            text = "提前 ${mins} 分",
                            fontSize = 12.sp,
                            fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Medium,
                            color = if (selected) palette.textPrimary else palette.textSecondary
                        )
                    }
                }
            }
        }

        Spacer(modifier = Modifier.height(12.dp))
        HorizontalDivider(thickness = 0.5.dp, color = palette.separator)
        Spacer(modifier = Modifier.height(12.dp))

        Row(
            modifier = Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically
        ) {
            Text(
                text = "上课自动静音",
                fontSize = 15.sp,
                fontWeight = FontWeight.Medium,
                color = palette.textPrimary,
                modifier = Modifier.weight(1f)
            )
            Spacer(modifier = Modifier.width(12.dp))
            IosSwitch(
                checked = state.autoMuteEnabled,
                onCheckedChange = { viewModel.setAutoMuteEnabled(it) }
            )
        }

        Spacer(modifier = Modifier.height(12.dp))
        HorizontalDivider(thickness = 0.5.dp, color = palette.separator)
        Spacer(modifier = Modifier.height(12.dp))

        Row(
            modifier = Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically
        ) {
            Text(
                text = "课中实时进度通知",
                fontSize = 15.sp,
                fontWeight = FontWeight.Medium,
                color = palette.textPrimary,
                modifier = Modifier.weight(1f)
            )
            Spacer(modifier = Modifier.width(12.dp))
            IosSwitch(
                checked = state.ongoingStatusNotificationEnabled,
                onCheckedChange = { wantEnable ->
                    if (wantEnable && Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
                        !ClassAutomationManager.hasNotificationPermission(context)
                    ) {
                        onRequestNotificationPermission()
                    } else {
                        viewModel.setOngoingStatusNotificationEnabled(wantEnable)
                    }
                }
            )
        }
    }

    IosSettingsSection(title = "通知悬浮窗") {
        var hasOverlayPerm by remember { mutableStateOf(Settings.canDrawOverlays(context)) }
        LifecycleEventEffect(Lifecycle.Event.ON_RESUME) {
            hasOverlayPerm = Settings.canDrawOverlays(context)
        }
        Row(
            modifier = Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically
        ) {
            Text(
                text = "顶部悬浮窗提醒",
                fontSize = 15.sp,
                fontWeight = FontWeight.Medium,
                color = palette.textPrimary,
                modifier = Modifier.weight(1f)
            )
            Spacer(modifier = Modifier.width(12.dp))
            IosSwitch(
                checked = state.floatingNotificationEnabled && hasOverlayPerm,
                onCheckedChange = { wantEnable ->
                    if (wantEnable && !Settings.canDrawOverlays(context)) {
                        viewModel.setFloatingNotificationEnabled(true)
                        val intent = Intent(
                            Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                            Uri.parse("package:${context.packageName}")
                        ).apply { addFlags(Intent.FLAG_ACTIVITY_NEW_TASK) }
                        runCatching { context.startActivity(intent) }
                            .onFailure {
                                Toast.makeText(context, "请到系统设置中授予悬浮窗权限", Toast.LENGTH_LONG).show()
                            }
                    } else {
                        viewModel.setFloatingNotificationEnabled(wantEnable)
                    }
                }
            )
        }

        Spacer(modifier = Modifier.height(10.dp))
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.spacedBy(8.dp)
        ) {
            FilledTonalButton(
                onClick = {
                    if (!Settings.canDrawOverlays(context)) {
                        val intent = Intent(
                            Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                            Uri.parse("package:${context.packageName}")
                        ).apply { addFlags(Intent.FLAG_ACTIVITY_NEW_TASK) }
                        runCatching { context.startActivity(intent) }
                        Toast.makeText(context, "请先授予「悬浮窗」权限后再预览", Toast.LENGTH_SHORT).show()
                    } else {
                        viewModel.previewFloatingNotification()
                    }
                },
                modifier = Modifier.weight(1f)
            ) {
                Text("预览悬浮窗", fontSize = 13.sp)
            }
            OutlinedButton(
                onClick = {
                    val intent = Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).apply {
                        putExtra(Settings.EXTRA_APP_PACKAGE, context.packageName)
                        addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    }
                    runCatching { context.startActivity(intent) }
                },
                modifier = Modifier.weight(1f)
            ) {
                Text("系统横幅设置", fontSize = 13.sp)
            }
        }
    }

    IosSettingsSection(title = "学业与成绩提醒") {
        Row(
            modifier = Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically
        ) {
            Text(
                text = "考前提醒",
                fontSize = 15.sp,
                color = palette.textPrimary,
                modifier = Modifier.weight(1f)
            )
            Spacer(modifier = Modifier.width(12.dp))
            IosSwitch(
                checked = state.examReminderEnabled,
                onCheckedChange = { wantEnable ->
                    if (wantEnable && !ClassAutomationManager.hasNotificationPermission(context) &&
                        Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU
                    ) {
                        onRequestNotificationPermission()
                    }
                    viewModel.setExamReminderEnabled(wantEnable)
                }
            )
        }

        HorizontalDivider(
            thickness = 0.5.dp,
            color = palette.separator,
            modifier = Modifier.padding(vertical = 12.dp)
        )

        Row(
            modifier = Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically
        ) {
            Text(
                text = "新出成绩提醒",
                fontSize = 15.sp,
                color = palette.textPrimary,
                modifier = Modifier.weight(1f)
            )
            Spacer(modifier = Modifier.width(12.dp))
            IosSwitch(
                checked = state.gradeAlertEnabled,
                onCheckedChange = { wantEnable ->
                    if (wantEnable && !ClassAutomationManager.hasNotificationPermission(context) &&
                        Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU
                    ) {
                        onRequestNotificationPermission()
                    }
                    viewModel.setGradeAlertEnabled(wantEnable)
                }
            )
        }
    }

    IosGroupedCard {
        Box(
            modifier = Modifier
                .fillMaxWidth()
                .clickable { viewModel.rescheduleAllNotifications() }
                .padding(horizontal = 16.dp, vertical = 14.dp)
        ) {
            Text(
                text = "立即重新排程未来 7 天本地通知",
                fontSize = 15.sp,
                fontWeight = FontWeight.Medium,
                color = palette.accent
            )
        }
    }
}

@Composable
private fun AppearanceSettingsContent(
    state: ScheduleUiState,
    viewModel: ScheduleViewModel,
    onPickMainBg: () -> Unit,
    onPickWidgetBg: () -> Unit
) {
    val palette = LocalGlassPalette.current
    var previewWidgetSize by remember { mutableIntStateOf(0) } // 0 = 2x2, 1 = 4x2, 2 = 4x4

    IosSettingsSection(title = "外观与主题") {
        val modes = listOf("system" to "跟随系统", "light" to "浅色", "dark" to "纯黑夜间")
        val selectedModeIdx = modes.indexOfFirst { it.first == state.themeMode }.coerceAtLeast(0)
        IosOptionTabRow(
            options = modes.map { it.second },
            selectedIndex = selectedModeIdx,
            onSelect = { idx -> viewModel.setThemeMode(modes[idx].first) },
            height = 38.dp,
            cornerRadius = 99.dp,
            fontSize = 13.dp
        )
    }

    IosSettingsSection(title = "界面材质与配色") {
        Row(
            modifier = Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically
        ) {
            Text(
                text = "液态玻璃效果",
                fontSize = 15.sp,
                fontWeight = FontWeight.Medium,
                color = palette.textPrimary,
                modifier = Modifier.weight(1f)
            )
            Spacer(modifier = Modifier.width(12.dp))
            IosSwitch(
                checked = state.liquidGlassEnabled,
                onCheckedChange = { viewModel.setLiquidGlassEnabled(it) }
            )
        }

        Spacer(modifier = Modifier.height(12.dp))
        HorizontalDivider(thickness = 0.5.dp, color = palette.separator)
        Spacer(modifier = Modifier.height(12.dp))

        Text(
            text = "课程色卡",
            fontSize = 15.sp,
            fontWeight = FontWeight.Medium,
            color = palette.textPrimary
        )
        Spacer(modifier = Modifier.height(8.dp))
        val colorThemes = CourseColorTheme.entries
        val selectedThemeIdx = colorThemes.indexOf(state.courseColorTheme).coerceAtLeast(0)
        val themeSwatchDots = colorThemes.map { theme ->
            when (theme) {
                CourseColorTheme.CLASSIC -> Color(0xFF007AFF)
                CourseColorTheme.APPLE -> Color(0xFFFF9500)
                CourseColorTheme.MORANDI -> Color(0xFF6E8898)
                CourseColorTheme.MONOCHROME -> Color(0xFF636366)
            }
        }
        IosOptionTabRow(
            options = colorThemes.map { it.label },
            selectedIndex = selectedThemeIdx,
            onSelect = { idx -> viewModel.setCourseColorTheme(colorThemes[idx]) },
            optionDots = themeSwatchDots,
            height = 36.dp,
            cornerRadius = 99.dp,
            fontSize = 12.dp
        )
    }

    IosSettingsSection(title = "主页面课程表壁纸") {
        IosNavigationRow(
            icon = IosIcons.Photo,
            title = "从相册选择主课表壁纸",
            subtitle = if (state.hasMainBg) "已启用自定义主课表壁纸（点击更换）" else "支持三分线裁剪与旋转，仅作用于课表主页",
            onClick = onPickMainBg
        )
        if (state.hasMainBg) {
            Spacer(modifier = Modifier.height(10.dp))
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically
            ) {
                Text(
                    text = "主课表遮罩透明度（${(state.mainBgDimAlpha * 100).toInt()}%）",
                    fontSize = 12.sp,
                    color = palette.textSecondary
                )
                TextButton(
                    onClick = { viewModel.clearMainBackground() },
                    contentPadding = PaddingValues(horizontal = 6.dp, vertical = 0.dp)
                ) {
                    Text("恢复默认", color = palette.danger, fontSize = 12.sp)
                }
            }
            Slider(
                value = state.mainBgDimAlpha,
                onValueChange = { viewModel.setMainBgDimAlpha(it) },
                valueRange = 0f..0.75f
            )
            Text(
                text = "主课表背景模糊度（${state.mainBgBlurRadius.toInt()} dp）",
                fontSize = 12.sp,
                color = palette.textSecondary
            )
            Slider(
                value = state.mainBgBlurRadius,
                onValueChange = { viewModel.setMainBgBlurRadius(it) },
                valueRange = 0f..25f
            )
        }
    }

    IosSettingsSection(title = "桌面小组件透明度与壁纸") {
        // Real-time 2x2 / 4x2 / 4x4 preview size option tabs
        IosOptionTabRow(
            options = listOf("2×2 极简", "4×2 标准", "4×4 全览"),
            selectedIndex = previewWidgetSize,
            onSelect = { previewWidgetSize = it },
            height = 36.dp,
            cornerRadius = 99.dp,
            fontSize = 12.dp
        )
        Spacer(modifier = Modifier.height(10.dp))
        val previewHeight = when (previewWidgetSize) {
            0 -> 96.dp
            1 -> 96.dp
            else -> 148.dp
        }
        val previewCourses = state.cached.schedule.eventsOn(java.time.LocalDate.now()).take(if (previewWidgetSize == 2) 3 else 1)
        val previewWallpaper = if (palette.isDark) {
            Brush.linearGradient(
                listOf(Color(0xFF1A2A4A), Color(0xFF2D1E42), Color(0xFF14353B))
            )
        } else {
            Brush.linearGradient(
                listOf(Color(0xFF9AC5FF), Color(0xFFD8B8FF), Color(0xFFA7E3D8))
            )
        }
        val previewCardFill = if (!state.widgetTransparentEnabled) {
            if (palette.isDark) Color(0xFF1C1C1E) else Color.White
        } else {
            if (palette.isDark) Color(0xFF121216).copy(alpha = state.widgetBgOpacity)
            else Color.White.copy(alpha = state.widgetBgOpacity)
        }
        val previewBorder = if (state.widgetTransparentEnabled && state.liquidGlassEnabled) {
            if (palette.isDark) Color.White.copy(alpha = 0.28f) else Color.White.copy(alpha = 0.72f)
        } else {
            palette.solidCardBorder
        }
        // Simulated desktop wallpaper backdrop so transparency changes are visible live
        Box(
            modifier = Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(20.dp))
                .background(previewWallpaper)
                .padding(12.dp)
        ) {
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .height(previewHeight)
                    .clip(RoundedCornerShape(16.dp))
                    .background(previewCardFill)
                    .border(BorderStroke(0.75.dp, previewBorder), RoundedCornerShape(16.dp))
                    .padding(12.dp)
            ) {
                Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    Text(
                        text = when (previewWidgetSize) {
                            0 -> "2×2 小组件预览"
                            1 -> "4×2 课表小组件预览"
                            else -> "4×4 全天课表预览"
                        },
                        fontSize = 11.sp,
                        fontWeight = FontWeight.SemiBold,
                        color = palette.accent
                    )
                    if (previewCourses.isEmpty()) {
                        Text(text = "今日无课 · 留一点时间给自己", fontSize = 13.sp, color = palette.textSecondary)
                    } else {
                        previewCourses.forEach { ev ->
                            Text(
                                text = "${ev.timeRangeLabel()}  ${ev.title}  ${ev.room}",
                                fontSize = 12.sp,
                                color = palette.textPrimary,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis
                            )
                        }
                    }
                }
            }
        }

        Spacer(modifier = Modifier.height(14.dp))
        Row(
            modifier = Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically
        ) {
            Text(
                text = "小组件透明效果",
                fontSize = 15.sp,
                fontWeight = FontWeight.Medium,
                color = palette.textPrimary,
                modifier = Modifier.weight(1f)
            )
            Spacer(modifier = Modifier.width(12.dp))
            IosSwitch(
                checked = state.widgetTransparentEnabled,
                onCheckedChange = { viewModel.setWidgetTransparentEnabled(it) }
            )
        }

        if (state.widgetTransparentEnabled) {
            Spacer(modifier = Modifier.height(10.dp))
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically
            ) {
                Text(
                    text = "背景不透明度（${(state.widgetBgOpacity * 100).toInt()}%）",
                    fontSize = 13.sp,
                    color = palette.textSecondary
                )
                Text(
                    text = when {
                        state.widgetBgOpacity <= 0.15f -> "全透玻璃"
                        state.widgetBgOpacity >= 0.92f -> "实底卡片"
                        else -> "磨砂玻璃"
                    },
                    fontSize = 12.sp,
                    color = palette.accent,
                    fontWeight = FontWeight.Medium
                )
            }
            Slider(
                value = state.widgetBgOpacity,
                onValueChange = { viewModel.setWidgetBgOpacity(it) },
                onValueChangeFinished = { viewModel.commitWidgetBgOpacity() },
                valueRange = 0f..1f
            )
        }

        Spacer(modifier = Modifier.height(8.dp))
        HorizontalDivider(thickness = 0.5.dp, color = palette.separator)
        Spacer(modifier = Modifier.height(8.dp))
        IosNavigationRow(
            icon = IosIcons.Photo,
            title = "从相册选择小组件壁纸",
            subtitle = if (state.hasCustomWidgetBg) "已启用离屏模糊玻璃背景（点击更换）" else "支持三分线裁剪与旋转，自动叠加液态玻璃材质",
            onClick = onPickWidgetBg
        )

        if (state.hasCustomWidgetBg) {
            Spacer(modifier = Modifier.height(8.dp))
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.SpaceBetween
            ) {
                Text(
                    text = "背景遮罩浓度（${(state.widgetBgDimAlpha * 100).toInt()}%）",
                    fontSize = 12.sp,
                    color = palette.textSecondary
                )
                TextButton(
                    onClick = { viewModel.clearWidgetBackground() },
                    contentPadding = PaddingValues(horizontal = 6.dp, vertical = 0.dp)
                ) {
                    Text("恢复默认", color = palette.danger, fontSize = 12.sp)
                }
            }
            Slider(
                value = state.widgetBgDimAlpha,
                onValueChange = { viewModel.setWidgetBgDimAlpha(it) },
                onValueChangeFinished = { viewModel.commitWidgetBgDimAlpha() },
                valueRange = 0f..0.75f
            )
        }

        Spacer(modifier = Modifier.height(10.dp))
        HorizontalDivider(thickness = 0.5.dp, color = palette.separator)
        Spacer(modifier = Modifier.height(10.dp))

        Row(
            modifier = Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.SpaceBetween
        ) {
            Column(modifier = Modifier.weight(1f)) {
                Text(text = "刷新全部桌面小组件", fontSize = 15.sp, color = palette.textPrimary)
                Text(text = "立即重绘 2×2、4×2、4×4 与宿舍水电卡片", fontSize = 12.sp, color = palette.textSecondary)
            }
            FilledTonalButton(onClick = { viewModel.refreshWidgetManually() }) {
                Icon(IosIcons.ArrowClockwise, contentDescription = null, modifier = Modifier.size(16.dp))
                Spacer(modifier = Modifier.width(4.dp))
                Text("刷新")
            }
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun AboutSettingsContent(
    state: ScheduleUiState,
    viewModel: ScheduleViewModel,
    onOpenFeedback: () -> Unit,
    onOpenDisclaimer: () -> Unit
) {
    val palette = LocalGlassPalette.current
    val context = LocalContext.current
    var showCoffeeSheet by remember { mutableStateOf(false) }

    IosGroupedCard {
        IosSettingsBadgeRow(
            icon = IosIcons.ArrowDownCircle,
            badgeColor = Color(0xFF007AFF),
            title = if (state.isCheckingUpdate) "正在检查更新…" else "检查更新",
            value = "v${BuildConfig.VERSION_NAME}",
            badgeCount = if (state.availableUpdate != null) 1 else 0,
            onClick = { viewModel.checkForUpdate(silent = false) }
        )
        IosInsetDivider()
        IosSettingsBadgeRow(
            icon = IosIcons.Paperplane,
            badgeColor = Color(0xFF34C759),
            title = "问题反馈",
            onClick = onOpenFeedback
        )
        IosInsetDivider()
        IosSettingsBadgeRow(
            icon = IosIcons.CupAndSaucer,
            badgeColor = Color(0xFFFF9500),
            title = "请一杯咖啡",
            onClick = { showCoffeeSheet = true }
        )
        IosInsetDivider()
        IosSettingsBadgeRow(
            icon = IosIcons.Link,
            badgeColor = Color(0xFF5856D6),
            title = "开源地址",
            value = "GitHub",
            onClick = {
                runCatching {
                    val intent = Intent(Intent.ACTION_VIEW, Uri.parse("https://github.com/Starship30/Drift-mobile")).apply {
                        addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    }
                    context.startActivity(intent)
                }
            }
        )
        IosInsetDivider()
        IosSettingsBadgeRow(
            icon = IosIcons.DocText,
            badgeColor = Color(0xFF8E8E93),
            title = "免责声明",
            onClick = onOpenDisclaimer
        )
    }

    if (showCoffeeSheet) {
        SponsorCoffeeBottomSheet(
            onDismiss = { showCoffeeSheet = false }
        )
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun SponsorCoffeeBottomSheet(
    onDismiss: () -> Unit
) {
    val palette = LocalGlassPalette.current
    val context = LocalContext.current
    val sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)
    var channel by remember { mutableIntStateOf(0) } // 0 = WeChat, 1 = Alipay

    ModalBottomSheet(
        onDismissRequest = onDismiss,
        sheetState = sheetState,
        containerColor = palette.solidCard
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .navigationBarsPadding()
                .padding(horizontal = 24.dp)
                .padding(bottom = 28.dp),
            horizontalAlignment = Alignment.CenterHorizontally
        ) {
            Text(
                text = "请一杯咖啡",
                fontSize = 18.sp,
                fontWeight = FontWeight.Bold,
                color = palette.textPrimary
            )
            Spacer(modifier = Modifier.height(6.dp))
            Text(
                text = "感谢喜欢 Drift，如果它帮到了你，欢迎请作者喝一杯咖啡。",
                fontSize = 13.sp,
                color = palette.textSecondary,
                textAlign = TextAlign.Center
            )
            Spacer(modifier = Modifier.height(14.dp))

            // WeChat / Alipay switcher
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(10.dp))
                    .background(if (palette.isDark) Color(0x1EFFFFFF) else Color(0x0F000000))
                    .padding(3.dp)
            ) {
                listOf("微信赞赏", "支付宝").forEachIndexed { idx, label ->
                    val active = channel == idx
                    Box(
                        modifier = Modifier
                            .weight(1f)
                            .clip(RoundedCornerShape(8.dp))
                            .background(if (active) palette.solidCard else Color.Transparent)
                            .clickable { channel = idx }
                            .padding(vertical = 7.dp),
                        contentAlignment = Alignment.Center
                    ) {
                        Text(
                            text = label,
                            fontSize = 13.sp,
                            fontWeight = if (active) FontWeight.SemiBold else FontWeight.Medium,
                            color = if (active) palette.textPrimary else palette.textSecondary
                        )
                    }
                }
            }

            Spacer(modifier = Modifier.height(16.dp))

            val qrRes = if (channel == 0) R.drawable.ic_sponsor_wechat else R.drawable.ic_sponsor_alipay
            Image(
                painter = painterResource(id = qrRes),
                contentDescription = if (channel == 0) "微信赞赏码" else "支付宝赞赏码",
                contentScale = ContentScale.Fit,
                modifier = Modifier
                    .size(240.dp)
                    .clip(RoundedCornerShape(16.dp))
            )

            Spacer(modifier = Modifier.height(16.dp))

            Button(
                onClick = {
                    val saved = saveDrawableToGallery(
                        context = context,
                        drawableRes = qrRes,
                        displayName = if (channel == 0) "Drift_WeChat_Sponsor.jpg" else "Drift_Alipay_Sponsor.jpg"
                    )
                    Toast.makeText(
                        context,
                        if (saved) "已保存到相册，打开微信/支付宝扫一扫相册即可" else "保存失败，请直接截图保存",
                        Toast.LENGTH_LONG
                    ).show()
                },
                modifier = Modifier
                    .fillMaxWidth()
                    .height(46.dp),
                shape = RoundedCornerShape(12.dp)
            ) {
                Text("保存赞赏码到相册", fontSize = 15.sp, fontWeight = FontWeight.SemiBold)
            }
        }
    }
}

private fun saveDrawableToGallery(context: Context, drawableRes: Int, displayName: String): Boolean {
    return runCatching {
        val bmp = BitmapFactory.decodeResource(context.resources, drawableRes) ?: return false
        val resolver = context.contentResolver
        val values = ContentValues().apply {
            put(MediaStore.Images.Media.DISPLAY_NAME, displayName)
            put(MediaStore.Images.Media.MIME_TYPE, "image/jpeg")
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                put(MediaStore.Images.Media.RELATIVE_PATH, Environment.DIRECTORY_PICTURES + "/Drift")
                put(MediaStore.Images.Media.IS_PENDING, 1)
            }
        }
        val uri = resolver.insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, values) ?: return false
        resolver.openOutputStream(uri)?.use { out ->
            bmp.compress(Bitmap.CompressFormat.JPEG, 95, out)
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            values.clear()
            values.put(MediaStore.Images.Media.IS_PENDING, 0)
            resolver.update(uri, values, null, null)
        }
        true
    }.getOrDefault(false)
}

@Composable
private fun FeedbackSettingsContent() {
    val palette = LocalGlassPalette.current
    val context = LocalContext.current
    val clipboard = LocalClipboardManager.current
    val diagSummary = remember { buildDeviceDiagnostics() }

    val categories = listOf("Bug 反馈", "功能建议", "课表适配")
    var selectedCategory by remember { mutableIntStateOf(0) }
    var feedbackDesc by remember { mutableStateOf("") }
    var includeDiagnostics by remember { mutableStateOf(true) }
    var mailFallbackVisible by remember { mutableStateOf(false) }

    fun buildFullReportText(): String = buildString {
        appendLine("【反馈类型】${categories[selectedCategory]}")
        appendLine("【问题描述】")
        appendLine(feedbackDesc.trim().ifBlank { "（请在此补充问题描述）" })
        if (includeDiagnostics) {
            appendLine()
            appendLine("【设备与版本信息（已脱敏）】")
            appendLine(diagSummary)
            val recentLogs = SyncDiagnosticLog.exportText()
                .lineSequence()
                .toList()
                .takeLast(20)
                .joinToString("\n")
            if (recentLogs.isNotBlank()) {
                appendLine()
                appendLine("【最近同步诊断日志】")
                append(recentLogs)
            }
        }
    }

    IosSettingsSection(title = "反馈分类") {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(10.dp))
                .background(if (palette.isDark) Color(0x1EFFFFFF) else Color(0x0F000000))
                .padding(3.dp)
        ) {
            categories.forEachIndexed { idx, label ->
                val active = selectedCategory == idx
                Box(
                    modifier = Modifier
                        .weight(1f)
                        .clip(RoundedCornerShape(8.dp))
                        .background(if (active) palette.solidCard else Color.Transparent)
                        .clickable { selectedCategory = idx }
                        .padding(vertical = 7.dp),
                    contentAlignment = Alignment.Center
                ) {
                    Text(
                        text = label,
                        fontSize = 13.sp,
                        fontWeight = if (active) FontWeight.SemiBold else FontWeight.Medium,
                        color = if (active) palette.textPrimary else palette.textSecondary
                    )
                }
            }
        }
    }

    IosSettingsSection(title = "问题描述") {
        IosPillTextField(
            value = feedbackDesc,
            onValueChange = { feedbackDesc = it },
            placeholder = "请描述你遇到的问题、复现步骤或功能建议…",
            singleLine = false,
            minLines = 4
        )
        Spacer(modifier = Modifier.height(12.dp))
        Row(
            modifier = Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically
        ) {
            Column(modifier = Modifier.weight(1f)) {
                Text(
                    text = "附带脱敏诊断信息",
                    fontSize = 14.sp,
                    color = palette.textPrimary
                )
                Text(
                    text = "包含版本号、Android 版本与机型，绝不含学号/密码/Token",
                    fontSize = 11.sp,
                    color = palette.textSecondary
                )
            }
            Spacer(modifier = Modifier.width(8.dp))
            IosSwitch(
                checked = includeDiagnostics,
                onCheckedChange = { includeDiagnostics = it }
            )
        }
        Spacer(modifier = Modifier.height(14.dp))
        Button(
            onClick = {
                val subject = "[${categories[selectedCategory]}] Drift v${BuildConfig.VERSION_NAME} 反馈"
                val body = buildFullReportText()
                val sent = openEmailFeedbackCustom(context, subject, body)
                if (!sent) {
                    mailFallbackVisible = true
                }
            },
            modifier = Modifier
                .fillMaxWidth()
                .height(46.dp),
            shape = RoundedCornerShape(12.dp)
        ) {
            Icon(IosIcons.Paperplane, contentDescription = null, modifier = Modifier.size(16.dp))
            Spacer(modifier = Modifier.width(6.dp))
            Text("通过邮件发送反馈", fontSize = 15.sp, fontWeight = FontWeight.SemiBold)
        }
        Spacer(modifier = Modifier.height(8.dp))
        OutlinedButton(
            onClick = {
                clipboard.setText(AnnotatedString(buildFullReportText()))
                Toast.makeText(context, "已复制完整反馈与诊断日志", Toast.LENGTH_SHORT).show()
            },
            modifier = Modifier
                .fillMaxWidth()
                .height(44.dp),
            shape = RoundedCornerShape(12.dp)
        ) {
            Icon(IosIcons.DocOnDoc, contentDescription = null, modifier = Modifier.size(16.dp))
            Spacer(modifier = Modifier.width(6.dp))
            Text("一键复制完整反馈与诊断日志", fontSize = 14.sp)
        }

        if (mailFallbackVisible) {
            Spacer(modifier = Modifier.height(12.dp))
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(12.dp))
                    .background(if (palette.isDark) Color(0x1EFFFFFF) else Color(0x0D000000))
                    .padding(12.dp),
                verticalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                Text(
                    text = "未检测到可用的邮箱客户端，可一键复制反馈内容与邮箱地址后自行发送至 $FEEDBACK_EMAIL。",
                    fontSize = 12.sp,
                    color = palette.textSecondary
                )
                FilledTonalButton(
                    onClick = {
                        val combined = "收件箱：$FEEDBACK_EMAIL\n\n${buildFullReportText()}"
                        clipboard.setText(AnnotatedString(combined))
                        Toast.makeText(context, "已复制反馈内容与邮箱地址", Toast.LENGTH_SHORT).show()
                    },
                    modifier = Modifier.fillMaxWidth()
                ) {
                    Icon(IosIcons.DocOnDoc, contentDescription = null, modifier = Modifier.size(16.dp))
                    Spacer(modifier = Modifier.width(6.dp))
                    Text("一键复制反馈内容与邮箱地址")
                }
            }
        }
    }
}

private fun buildFeedbackMailtoUri(email: String, subject: String, bodyText: String): Uri {
    // Full URL encoding via Uri.encode; also replace '&' and '=' in the URI body so Android OEM mail
    // clients (Xiaomi Mail / MailTo.parse) that decode schemeSpecificPart before splitting '&'/'='
    // never truncate diagnostic logs after '[ZHNY] ... vpn=true'.
    val uriSafeBody = bodyText.replace("&", "＆").replace("=", "：")
    val encodedSubject = Uri.encode(subject)
    val encodedBody = Uri.encode(uriSafeBody)
    return Uri.parse("mailto:$email?subject=$encodedSubject&body=$encodedBody")
}

private fun openEmailFeedbackCustom(context: Context, subject: String, bodyText: String): Boolean {
    val mailtoUri = buildFeedbackMailtoUri(FEEDBACK_EMAIL, subject, bodyText)
    val intent = Intent(Intent.ACTION_SENDTO, mailtoUri).apply {
        putExtra(Intent.EXTRA_EMAIL, arrayOf(FEEDBACK_EMAIL))
        putExtra(Intent.EXTRA_SUBJECT, subject)
        putExtra(Intent.EXTRA_TEXT, bodyText)
        addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
    }
    if (intent.resolveActivity(context.packageManager) == null) return false
    return runCatching {
        context.startActivity(intent)
        true
    }.getOrDefault(false)
}

@Composable
private fun DisclaimerSettingsContent() {
    val palette = LocalGlassPalette.current
    IosSettingsSection(title = "免责声明与隐私说明") {
        Text(
            text = "1. 非官方第三方工具\n" +
                "Drift 为在校学生独立开发的非盈利个人辅助工具，与韩山师范学院官方及教务处、后勤集团、现代教育技术中心无任何隶属、授权或合作关系。\n\n" +
                "2. 数据准确性与提醒免责\n" +
                "课表、考试安排、成绩、宿舍水电余额及校园网状态均实时拉取自学校公开服务接口，受校园网/WebVPN 波动、系统维护、临时调课或接口变更影响，数据及提醒可能存在延迟或偏差。所有信息仅供参考，请务必以学校官方教务系统、学院通知及现场公告为准；开发者不对因数据误差、提醒未送达或延迟导致的迟到、漏课、漏考、断水断电等任何直接或间接后果承担责任。\n\n" +
                "3. 隐私与本地安全\n" +
                "本应用不设第三方账号数据库，不上传、不收集、不共享任何个人身份、课表、成绩或消费信息。登录凭证（Token）仅使用 Android Keystore 本地加密存储，绝不保存明文密码；除主动使用双人课表共享功能外，所有网络请求仅直接与学校官方服务器通信。\n\n" +
                "4. 合理使用与合规配合\n" +
                "本工具仅供个人日常学习与生活查询使用，请勿高频恶意请求或进行任何影响学校服务器正常运行的违规操作。如学校官方或相关管理部门提出异议，开发者将第一时间配合整改或停止维护。",
            fontSize = 13.sp,
            lineHeight = 20.sp,
            color = palette.textSecondary
        )
    }
}

private fun buildDeviceDiagnostics(): String {
    val device = "${Build.MANUFACTURER} ${Build.MODEL}".trim()
    return "App 版本：Drift v${BuildConfig.VERSION_NAME} (${BuildConfig.VERSION_CODE})\n" +
        "Android 版本：Android ${Build.VERSION.RELEASE} (API ${Build.VERSION.SDK_INT})\n" +
        "设备型号：$device"
}

private fun openEmailFeedback(context: Context, description: String, diagnostics: String): Boolean {
    val subject = "Drift v${BuildConfig.VERSION_NAME} 问题反馈"
    val recentLogs = SyncDiagnosticLog.exportText()
        .lineSequence()
        .toList()
        .takeLast(25)
        .joinToString("\n")
    val bodyText = buildString {
        appendLine("【问题描述】")
        appendLine(description.ifBlank { "（请在此补充问题描述）" })
        appendLine()
        appendLine("【设备与版本信息】")
        appendLine(diagnostics)
        appendLine()
        appendLine("【最近同步诊断日志】")
        append(recentLogs)
    }
    val mailtoUri = buildFeedbackMailtoUri(FEEDBACK_EMAIL, subject, bodyText)
    val intent = Intent(Intent.ACTION_SENDTO, mailtoUri).apply {
        putExtra(Intent.EXTRA_EMAIL, arrayOf(FEEDBACK_EMAIL))
        putExtra(Intent.EXTRA_SUBJECT, subject)
        putExtra(Intent.EXTRA_TEXT, bodyText)
        addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
    }
    return runCatching {
        context.startActivity(intent)
        true
    }.getOrDefault(false)
}

@Composable
private fun CustomPeriodsEditorDialog(
    currentPeriods: Map<Int, com.drift.schedule.data.PeriodTime>,
    onDismiss: () -> Unit,
    onResetDefault: () -> Unit,
    onSave: (Map<Int, com.drift.schedule.data.PeriodTime>) -> Unit
) {
    val palette = LocalGlassPalette.current
    val context = LocalContext.current
    val editable = remember(currentPeriods) {
        mutableStateMapOf<Int, com.drift.schedule.data.PeriodTime>().apply {
            for (n in 1..12) {
                val base = currentPeriods[n]?.takeIf { it.startMinutes >= 0 && it.endMinutes > it.startMinutes }
                    ?: com.drift.schedule.data.DEFAULT_COLLEGE_PERIODS[n]
                    ?: com.drift.schedule.data.PeriodTime(n, 8 * 60 + (n - 1) * 55, 8 * 60 + (n - 1) * 55 + 45)
                this[n] = base
            }
        }
    }

    AlertDialog(
        onDismissRequest = onDismiss,
        containerColor = palette.solidCard,
        title = {
            Text(
                text = "节数自定义时间",
                fontSize = 17.sp,
                fontWeight = FontWeight.SemiBold,
                color = palette.textPrimary
            )
        },
        text = {
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .heightIn(max = 380.dp)
                    .verticalScroll(rememberScrollState()),
                verticalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                for (n in 1..12) {
                    val pt = editable[n] ?: continue
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.SpaceBetween
                    ) {
                        Text(
                            text = "第 $n 节",
                            fontSize = 14.sp,
                            fontWeight = FontWeight.Medium,
                            color = palette.textPrimary,
                            modifier = Modifier.width(56.dp)
                        )
                        Row(
                            horizontalArrangement = Arrangement.spacedBy(6.dp),
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            FilledTonalButton(
                                onClick = {
                                    android.app.TimePickerDialog(
                                        context,
                                        { _, h, m ->
                                            val newStart = h * 60 + m
                                            val cur = editable[n] ?: pt
                                            val newEnd = if (cur.endMinutes <= newStart) (newStart + 45).coerceAtMost(23 * 60 + 59) else cur.endMinutes
                                            editable[n] = cur.copy(startMinutes = newStart, endMinutes = newEnd)
                                        },
                                        pt.startMinutes / 60,
                                        pt.startMinutes % 60,
                                        true
                                    ).show()
                                },
                                contentPadding = PaddingValues(horizontal = 10.dp, vertical = 4.dp)
                            ) {
                                Text(com.drift.schedule.data.formatMinutes(pt.startMinutes), fontSize = 13.sp)
                            }
                            Text("–", color = palette.textSecondary)
                            FilledTonalButton(
                                onClick = {
                                    android.app.TimePickerDialog(
                                        context,
                                        { _, h, m ->
                                            val newEnd = h * 60 + m
                                            val cur = editable[n] ?: pt
                                            if (newEnd > cur.startMinutes) {
                                                editable[n] = cur.copy(endMinutes = newEnd)
                                            } else {
                                                Toast.makeText(context, "下课时间须晚于上课时间", Toast.LENGTH_SHORT).show()
                                            }
                                        },
                                        pt.endMinutes / 60,
                                        pt.endMinutes % 60,
                                        true
                                    ).show()
                                },
                                contentPadding = PaddingValues(horizontal = 10.dp, vertical = 4.dp)
                            ) {
                                Text(com.drift.schedule.data.formatMinutes(pt.endMinutes), fontSize = 13.sp)
                            }
                        }
                    }
                }
            }
        },
        dismissButton = {
            Row(horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                TextButton(onClick = onResetDefault) {
                    Text("恢复默认", color = palette.danger)
                }
                TextButton(onClick = onDismiss) {
                    Text("取消", color = palette.textSecondary)
                }
            }
        },
        confirmButton = {
            TextButton(onClick = { onSave(editable.toMap()) }) {
                Text("保存", fontWeight = FontWeight.SemiBold, color = palette.accent)
            }
        }
    )
}

@Composable
private fun IosGroupedCard(content: @Composable ColumnScope.() -> Unit) {
    val palette = LocalGlassPalette.current
    val shape = RoundedCornerShape(16.dp)
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .clip(shape)
            .background(palette.solidCard),
        content = content
    )
}

@Composable
private fun IosSettingsBadgeRow(
    icon: ImageVector,
    badgeColor: Color,
    title: String,
    value: String = "",
    valueColor: Color = LocalGlassPalette.current.textSecondary,
    badgeCount: Int = 0,
    onClick: () -> Unit
) {
    val palette = LocalGlassPalette.current
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clickable(onClick = onClick)
            .padding(horizontal = 16.dp, vertical = 12.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Box(
            modifier = Modifier
                .size(29.dp)
                .clip(RoundedCornerShape(8.dp))
                .background(badgeColor),
            contentAlignment = Alignment.Center
        ) {
            Icon(
                imageVector = icon,
                contentDescription = null,
                tint = Color.White,
                modifier = Modifier.size(17.dp)
            )
        }
        Spacer(modifier = Modifier.width(14.dp))
        Text(
            text = title,
            fontSize = 16.sp,
            fontWeight = FontWeight.Normal,
            color = palette.textPrimary,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier.weight(1f)
        )
        if (badgeCount > 0) {
            Spacer(modifier = Modifier.width(8.dp))
            Box(
                modifier = Modifier
                    .size(22.dp)
                    .clip(CircleShape)
                    .background(palette.danger),
                contentAlignment = Alignment.Center
            ) {
                Text(
                    text = badgeCount.coerceAtMost(9).toString(),
                    color = Color.White,
                    fontSize = 12.sp,
                    fontWeight = FontWeight.SemiBold
                )
            }
        } else if (value.isNotBlank()) {
            Spacer(modifier = Modifier.width(8.dp))
            Text(
                text = value,
                fontSize = 14.sp,
                color = valueColor,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis
            )
        }
        Spacer(modifier = Modifier.width(4.dp))
        Icon(
            imageVector = IosIcons.ChevronRight,
            contentDescription = null,
            tint = palette.textTertiary,
            modifier = Modifier.size(18.dp)
        )
    }
}

@Composable
private fun IosInsetDivider() {
    val palette = LocalGlassPalette.current
    HorizontalDivider(
        modifier = Modifier.padding(start = 59.dp),
        thickness = 0.5.dp,
        color = palette.separator
    )
}

@Composable
private fun IosNavigationRow(
    icon: ImageVector,
    title: String,
    subtitle: String = "",
    onClick: () -> Unit
) {
    val palette = LocalGlassPalette.current
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(12.dp))
            .clickable(onClick = onClick)
            .padding(vertical = 8.dp, horizontal = 2.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Box(
            modifier = Modifier
                .size(32.dp)
                .clip(RoundedCornerShape(8.dp))
                .background(palette.accentSoft),
            contentAlignment = Alignment.Center
        ) {
            Icon(
                imageVector = icon,
                contentDescription = null,
                tint = palette.accent,
                modifier = Modifier.size(18.dp)
            )
        }
        Spacer(modifier = Modifier.width(12.dp))
        Column(modifier = Modifier.weight(1f)) {
            Text(
                text = title,
                fontSize = 15.sp,
                fontWeight = FontWeight.Medium,
                color = palette.textPrimary
            )
            if (subtitle.isNotBlank()) {
                Text(
                    text = subtitle,
                    fontSize = 12.sp,
                    color = palette.textSecondary
                )
            }
        }
        Icon(
            imageVector = IosIcons.ChevronRight,
            contentDescription = null,
            tint = palette.textTertiary,
            modifier = Modifier.size(20.dp)
        )
    }
}

@Composable
private fun WidgetSourceToggleRow(
    label: String,
    currentSource: String,
    onSelect: (String) -> Unit
) {
    val palette = LocalGlassPalette.current
    Row(
        modifier = Modifier.fillMaxWidth(),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.SpaceBetween
    ) {
        Text(
            text = label,
            fontSize = 13.sp,
            color = palette.textSecondary
        )
        Row(
            modifier = Modifier
                .clip(RoundedCornerShape(8.dp))
                .background(if (palette.isDark) Color(0x1CFFFFFF) else Color(0x0F000000))
                .padding(2.dp)
        ) {
            listOf(
                ScheduleRepository.SOURCE_FLIP to "双人翻面",
                ScheduleRepository.SOURCE_SELF to "仅自己",
                ScheduleRepository.SOURCE_PARTNER to "仅搭子"
            ).forEach { (sourceKey, title) ->
                val active = currentSource == sourceKey
                Box(
                    modifier = Modifier
                        .clip(RoundedCornerShape(6.dp))
                        .background(if (active) palette.solidCard else Color.Transparent)
                        .clickable { onSelect(sourceKey) }
                        .padding(horizontal = 10.dp, vertical = 4.dp)
                ) {
                    Text(
                        text = title,
                        fontSize = 11.sp,
                        fontWeight = if (active) FontWeight.SemiBold else FontWeight.Normal,
                        color = if (active) palette.textPrimary else palette.textSecondary
                    )
                }
            }
        }
    }
}

@Composable
private fun IosSettingsSection(
    title: String,
    content: @Composable ColumnScope.() -> Unit
) {
    val palette = LocalGlassPalette.current
    val shape = RoundedCornerShape(16.dp)
    Column(modifier = Modifier.fillMaxWidth()) {
        Text(
            text = title,
            fontSize = 12.sp,
            fontWeight = FontWeight.Medium,
            color = palette.textSecondary,
            modifier = Modifier.padding(start = 14.dp, bottom = 6.dp)
        )
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .clip(shape)
                .background(palette.solidCard)
                .padding(16.dp),
            content = content
        )
    }
}
