package com.drift.schedule.ui

import android.app.Application
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.net.Uri
import android.widget.Toast
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import com.drift.schedule.MainActivity
import com.drift.schedule.automation.ClassAutomationManager
import com.drift.schedule.automation.FloatingNotificationOverlay
import com.drift.schedule.data.AccountCredentials
import com.drift.schedule.data.AppPreferences
import com.drift.schedule.data.AppUpdater
import com.drift.schedule.data.CachedSchedule
import com.drift.schedule.data.UpdateManifest
import com.drift.schedule.data.CourseEvent
import com.drift.schedule.data.CourseNoteRepository
import com.drift.schedule.data.CourseNotesSnapshot
import com.drift.schedule.data.CredentialStore
import com.drift.schedule.data.ExamItem
import com.drift.schedule.data.ExamRepository
import com.drift.schedule.data.ExamSnapshot
import com.drift.schedule.data.GradeRepository
import com.drift.schedule.data.GradeSnapshot
import com.drift.schedule.data.NoteScope
import com.drift.schedule.data.ParsedSchedule
import com.drift.schedule.data.PartnerSyncFetchResult
import com.drift.schedule.data.ScheduleOverride
import com.drift.schedule.data.ScheduleOverrideRepository
import com.drift.schedule.data.ScheduleParser
import com.drift.schedule.data.ScheduleRepository
import com.drift.schedule.data.ScheduleShareClient
import com.drift.schedule.data.SchoolSyncClient
import com.drift.schedule.data.ShareCodeResult
import com.drift.schedule.data.SyncDiagnosticLog
import com.drift.schedule.data.SyncResult
import com.drift.schedule.data.UtilityRepository
import com.drift.schedule.data.UtilitySnapshot
import com.drift.schedule.data.UtilitySyncClient
import com.drift.schedule.data.WidgetBackgroundStore
import com.drift.schedule.ui.theme.CourseColorTheme
import com.drift.schedule.widget.WidgetRefreshScheduler
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.io.File
import java.io.FileOutputStream
import java.time.LocalDate
import java.time.format.DateTimeFormatter

data class ScheduleUiState(
    val cached: CachedSchedule,
    val notes: CourseNotesSnapshot = CourseNotesSnapshot(),
    val utility: UtilitySnapshot = UtilitySnapshot(),
    val exams: ExamSnapshot = ExamSnapshot(),
    val grades: GradeSnapshot = GradeSnapshot(),
    val isSyncingAcademic: Boolean = false,
    val examReminderEnabled: Boolean = true,
    val classReminderEnabled: Boolean = true,
    val classReminderLeadMinutes: Int = 15,
    val floatingNotificationEnabled: Boolean = false,
    val disclaimerAccepted: Boolean = false,
    val gradeAlertEnabled: Boolean = true,
    val gradeHideScores: Boolean = false,
    val themeMode: String = "system",
    val isRefreshingUtility: Boolean = false,
    val utilityLowAlertEnabled: Boolean = true,
    val utilityLowThreshold: Float = 10f,
    val utilityWaterLowThreshold: Float = 3.0f,
    val overrides: List<ScheduleOverride> = emptyList(),
    val hasMainBg: Boolean = false,
    val mainBgDimAlpha: Float = 0.25f,
    val mainBgBlurRadius: Float = 0f,
    val mainBgVersion: Long = 0L,
    val customDormLabel: String = "",
    val selectedDormRoomId: String = "",
    val selectedDate: LocalDate = LocalDate.now(),
    val credentials: AccountCredentials,
    val remoteJsonUrl: String = "",
    val shareApiBaseUrl: String = "",
    val autoShareMyScheduleEnabled: Boolean = false,
    val myShareSyncId: String = "",
    val partnerSyncId: String = "",
    val partnerPairStatus: String = "",
    val partnerShareStopped: Boolean = false,
    val generatedShareValue: String = "",
    val generatedShareIsShortCode: Boolean = false,
    val isSharingBusy: Boolean = false,
    val liquidGlassEnabled: Boolean = true,
    val autoMuteEnabled: Boolean = false,
    val ongoingStatusNotificationEnabled: Boolean = false,
    val courseColorTheme: CourseColorTheme = CourseColorTheme.CLASSIC,
    val isWeekGridView: Boolean = false,
    val hasPartnerSchedule: Boolean = false,
    val partnerSchedule: ParsedSchedule? = null,
    val partnerNickname: String = "搭",
    val partnerBidirectionalShare: Boolean = true,
    val scheduleViewMode: String = "self", // "self" | "overlay" | "partner"
    val widget2x2Source: String = ScheduleRepository.SOURCE_SELF,
    val widget4x2Source: String = ScheduleRepository.SOURCE_SELF,
    val widget4x4Source: String = ScheduleRepository.SOURCE_SELF,
    val hasCustomWidgetBg: Boolean = false,
    val widgetBgDimAlpha: Float = 0.28f,
    val widgetTransparentEnabled: Boolean = true,
    val widgetBgOpacity: Float = 0.62f,
    val accountAvatarVersion: Long = 0L,
    val hasManualSemesterStartOverride: Boolean = false,
    val hasCustomPeriods: Boolean = false,
    val isOfflineMode: Boolean = false,
    val isSyncing: Boolean = false,
    val syncProgress: String = "",
    val isSendingSms: Boolean = false,
    val smsCooldownSeconds: Int = 0,
    val availableUpdate: UpdateManifest? = null,
    val showUpdateDialog: Boolean = false,
    val isCheckingUpdate: Boolean = false,
    val isDownloadingUpdate: Boolean = false,
    val updateDownloadProgress: Int = 0,
    val downloadedUpdateApkPath: String? = null,
    val updateError: String? = null,
    val snackbarMessage: String? = null
)

class ScheduleViewModel(application: Application) : AndroidViewModel(application) {

    private val repository = ScheduleRepository(application)
    private val overrideRepository = ScheduleOverrideRepository(application)
    private val noteRepository = CourseNoteRepository(application)
    private val utilityRepository = UtilityRepository(application)
    private val examRepository = ExamRepository(application)
    private val gradeRepository = GradeRepository(application)
    private val credentialStore = CredentialStore(application)
    private val appPreferences = AppPreferences(application)
    private val syncClient = SchoolSyncClient(credentialStore, repository)
    private val utilityClient = UtilitySyncClient(credentialStore, utilityRepository, syncClient)
    private var smsNonce: String = ""
    private var smsCountdownJob: Job? = null

    private val _uiState = MutableStateFlow(
        ScheduleUiState(
            // Immediately hydrate from local JSON cache without waiting for any network I/O
            cached = repository.loadSchedule(),
            notes = noteRepository.loadAll(),
            utility = utilityRepository.load(),
            exams = examRepository.load(),
            grades = gradeRepository.load(),
            examReminderEnabled = appPreferences.examReminderEnabled,
            classReminderEnabled = appPreferences.classReminderEnabled,
            classReminderLeadMinutes = appPreferences.classReminderLeadMinutes,
            floatingNotificationEnabled = appPreferences.floatingNotificationEnabled,
            disclaimerAccepted = appPreferences.disclaimerAccepted,
            gradeAlertEnabled = appPreferences.gradeAlertEnabled,
            gradeHideScores = appPreferences.gradeHideScores,
            themeMode = appPreferences.themeMode,
            utilityLowAlertEnabled = appPreferences.utilityLowAlertEnabled,
            utilityLowThreshold = appPreferences.utilityLowThreshold,
            utilityWaterLowThreshold = appPreferences.utilityWaterLowThreshold,
            overrides = overrideRepository.load(),
            hasMainBg = WidgetBackgroundStore.hasMainBackground(application),
            mainBgDimAlpha = appPreferences.mainBgDimAlpha,
            mainBgBlurRadius = appPreferences.mainBgBlurRadius,
            mainBgVersion = if (WidgetBackgroundStore.hasMainBackground(application)) {
                WidgetBackgroundStore.mainBackgroundFile(application).lastModified()
            } else 0L,
            customDormLabel = appPreferences.customDormLabel,
            selectedDormRoomId = appPreferences.selectedDormRoomId,
            selectedDate = LocalDate.now(),
            credentials = credentialStore.getCredentials(),
            remoteJsonUrl = appPreferences.remoteJsonUrl,
            shareApiBaseUrl = appPreferences.shareApiBaseUrl,
            autoShareMyScheduleEnabled = appPreferences.autoShareMyScheduleEnabled,
            myShareSyncId = credentialStore.myShareSyncId,
            partnerSyncId = appPreferences.partnerSyncId,
            partnerPairStatus = appPreferences.partnerPairStatus,
            partnerShareStopped = appPreferences.partnerShareStopped,
            liquidGlassEnabled = appPreferences.liquidGlassEnabled,
            autoMuteEnabled = appPreferences.autoMuteEnabled,
            ongoingStatusNotificationEnabled = appPreferences.ongoingStatusNotificationEnabled,
            courseColorTheme = CourseColorTheme.fromKey(appPreferences.courseColorThemeKey),
            hasPartnerSchedule = repository.hasPartnerSchedule(),
            partnerSchedule = repository.loadPartnerScheduleOrNull(),
            partnerNickname = appPreferences.partnerNickname,
            partnerBidirectionalShare = appPreferences.partnerBidirectionalShare,
            scheduleViewMode = if (repository.hasPartnerSchedule()) appPreferences.scheduleViewMode else "self",
            hasCustomWidgetBg = WidgetBackgroundStore.hasCustomBackground(application),
            widgetBgDimAlpha = appPreferences.widgetBgDimAlpha,
            widgetTransparentEnabled = appPreferences.widgetTransparentEnabled,
            widgetBgOpacity = appPreferences.widgetBgOpacity,
            accountAvatarVersion = File(application.filesDir, ACCOUNT_AVATAR_FILE).takeIf { it.exists() }?.lastModified() ?: 0L,
            hasManualSemesterStartOverride = repository.hasSemesterStartOverride() ||
                appPreferences.manualSemesterStartOverride != null,
            hasCustomPeriods = repository.hasCustomPeriods()
        )
    )
    val uiState: StateFlow<ScheduleUiState> = _uiState.asStateFlow()

    fun selectDate(date: LocalDate) {
        _uiState.update { it.copy(selectedDate = date) }
    }

    fun jumpToToday() {
        _uiState.update { it.copy(selectedDate = LocalDate.now()) }
    }

    fun shiftWeek(deltaWeeks: Long) {
        _uiState.update { it.copy(selectedDate = it.selectedDate.plusWeeks(deltaWeeks)) }
    }

    fun jumpToWeek(targetWeek: Int) {
        val clamped = targetWeek.coerceIn(1, 30)
        _uiState.update { state ->
            val startMonday = state.cached.schedule.semesterStart
            val dayOffset = (state.selectedDate.dayOfWeek.value - 1).toLong()
            val targetDate = startMonday.plusWeeks((clamped - 1).toLong()).plusDays(dayOffset)
            state.copy(selectedDate = targetDate)
        }
    }

    fun saveAccountAvatarBitmap(bitmap: Bitmap) {
        viewModelScope.launch {
            val savedTs = withContext(Dispatchers.IO) {
                runCatching {
                    val outFile = File(getApplication<Application>().filesDir, ACCOUNT_AVATAR_FILE)
                    FileOutputStream(outFile).use { out ->
                        bitmap.compress(Bitmap.CompressFormat.JPEG, 92, out)
                    }
                    bitmap.recycle()
                    System.currentTimeMillis()
                }
            }
            savedTs.onSuccess { ts ->
                _uiState.update {
                    it.copy(
                        accountAvatarVersion = ts,
                        snackbarMessage = "已更新校园账号头像"
                    )
                }
            }.onFailure { err ->
                _uiState.update {
                    it.copy(snackbarMessage = "保存头像失败：${err.message ?: "请重试"}")
                }
            }
        }
    }

    suspend fun fetchDormAreas(): Result<List<Pair<String, String>>> = utilityClient.fetchPayAreas()
    suspend fun fetchDormBuildings(areaId: String): Result<List<Pair<String, String>>> = utilityClient.fetchPayBuildings(areaId)
    suspend fun fetchDormFloors(buildingId: String): Result<List<Pair<String, String>>> = utilityClient.fetchPayFloors(buildingId)
    suspend fun fetchDormRooms(buildingId: String, floor: String): Result<List<Pair<String, String>>> = utilityClient.fetchPayRooms(buildingId, floor)

    fun saveDormSelection(label: String, roomId: String = "") {
        val cleanLabel = label.trim()
        val cleanRoomId = roomId.trim()
        appPreferences.customDormLabel = cleanLabel
        appPreferences.selectedDormRoomId = cleanRoomId
        val clearedUtility = utilityRepository.clearMetersAndHistory()
        _uiState.update {
            it.copy(
                utility = clearedUtility,
                customDormLabel = cleanLabel,
                selectedDormRoomId = cleanRoomId,
                snackbarMessage = if (cleanLabel.isNotBlank()) "已切换宿舍：$cleanLabel，正在查询余额…" else "已更新宿舍设置"
            )
        }
        refreshUtilityBalances(silent = false)
    }

    fun clearDormSelection() {
        appPreferences.customDormLabel = ""
        appPreferences.selectedDormRoomId = ""
        val clearedUtility = utilityRepository.clearMetersAndHistory()
        _uiState.update {
            it.copy(
                utility = clearedUtility,
                customDormLabel = "",
                selectedDormRoomId = "",
                snackbarMessage = "已恢复自动识别宿舍，正在刷新…"
            )
        }
        refreshUtilityBalances(silent = false)
    }

    fun initStartupUpdateCheck() {
        val app = getApplication<Application>()
        viewModelScope.launch(Dispatchers.IO) {
            AppUpdater.cleanupOldUpdates(app)
        }
        checkForUpdate(silent = true)
    }

    fun checkForUpdate(silent: Boolean = false) {
        if (_uiState.value.isCheckingUpdate) return
        viewModelScope.launch {
            if (!silent) {
                _uiState.update { it.copy(isCheckingUpdate = true, updateError = null) }
            }
            val result = AppUpdater.checkForUpdate()
            result.onSuccess { manifest ->
                if (manifest != null) {
                    val ignored = !manifest.isForced && appPreferences.ignoredUpdateVersionCode == manifest.versionCode
                    _uiState.update {
                        it.copy(
                            isCheckingUpdate = false,
                            availableUpdate = manifest,
                            showUpdateDialog = if (silent) !ignored else true,
                            updateError = null
                        )
                    }
                } else {
                    _uiState.update {
                        it.copy(
                            isCheckingUpdate = false,
                            availableUpdate = null,
                            showUpdateDialog = false,
                            snackbarMessage = if (silent) it.snackbarMessage else "当前已是最新版本"
                        )
                    }
                }
            }.onFailure { err ->
                _uiState.update {
                    it.copy(
                        isCheckingUpdate = false,
                        snackbarMessage = if (silent) it.snackbarMessage else (err.message ?: "检查更新失败，请稍后重试")
                    )
                }
            }
        }
    }

    fun downloadUpdate() {
        val manifest = _uiState.value.availableUpdate ?: return
        if (_uiState.value.isDownloadingUpdate) return
        val app = getApplication<Application>()
        viewModelScope.launch {
            _uiState.update {
                it.copy(
                    isDownloadingUpdate = true,
                    updateDownloadProgress = 0,
                    updateError = null,
                    downloadedUpdateApkPath = null
                )
            }
            val result = AppUpdater.downloadAndVerify(app, manifest) { pct ->
                _uiState.update { it.copy(updateDownloadProgress = pct) }
            }
            result.onSuccess { apkFile ->
                _uiState.update {
                    it.copy(
                        isDownloadingUpdate = false,
                        updateDownloadProgress = 100,
                        downloadedUpdateApkPath = apkFile.absolutePath,
                        updateError = null
                    )
                }
                if (AppUpdater.canRequestPackageInstalls(app)) {
                    AppUpdater.installApk(app, apkFile)
                } else {
                    AppUpdater.openInstallPermissionSettings(app)
                }
            }.onFailure { err ->
                _uiState.update {
                    it.copy(
                        isDownloadingUpdate = false,
                        updateError = err.message ?: "下载或校验失败"
                    )
                }
            }
        }
    }

    fun installDownloadedUpdate() {
        val path = _uiState.value.downloadedUpdateApkPath ?: return
        val apkFile = File(path)
        if (!apkFile.exists()) {
            _uiState.update { it.copy(downloadedUpdateApkPath = null, updateError = "安装包已失效，请重新下载") }
            return
        }
        val app = getApplication<Application>()
        if (AppUpdater.canRequestPackageInstalls(app)) {
            AppUpdater.installApk(app, apkFile)
        } else {
            AppUpdater.openInstallPermissionSettings(app)
        }
    }

    fun dismissUpdateDialog() {
        _uiState.update { it.copy(showUpdateDialog = false) }
    }

    fun ignoreCurrentUpdate() {
        val manifest = _uiState.value.availableUpdate ?: return
        if (manifest.isForced) return
        appPreferences.ignoredUpdateVersionCode = manifest.versionCode
        _uiState.update { it.copy(showUpdateDialog = false) }
    }

    fun clearAccountAvatar() {
        viewModelScope.launch(Dispatchers.IO) {
            File(getApplication<Application>().filesDir, ACCOUNT_AVATAR_FILE).delete()
            _uiState.update {
                it.copy(
                    accountAvatarVersion = 0L,
                    snackbarMessage = "已恢复默认头像"
                )
            }
        }
    }

    fun consumeMessage() {
        _uiState.update { it.copy(snackbarMessage = null) }
    }

    fun postToast(message: String) {
        _uiState.update { it.copy(snackbarMessage = message) }
    }

    fun setLiquidGlassEnabled(enabled: Boolean) {
        appPreferences.liquidGlassEnabled = enabled
        _uiState.update { it.copy(liquidGlassEnabled = enabled) }
        viewModelScope.launch {
            WidgetRefreshScheduler.refreshNowAndScheduleNext(getApplication())
        }
    }

    fun toggleWeekGridView() {
        _uiState.update { it.copy(isWeekGridView = !it.isWeekGridView) }
    }

    fun setCourseColorTheme(theme: CourseColorTheme) {
        appPreferences.courseColorThemeKey = theme.key
        _uiState.update { it.copy(courseColorTheme = theme) }
    }

    fun setAutoMuteEnabled(enabled: Boolean) {
        appPreferences.autoMuteEnabled = enabled
        _uiState.update { it.copy(autoMuteEnabled = enabled) }
        if (!enabled) {
            ClassAutomationManager.restoreIfMuted(getApplication())
        }
        ClassAutomationManager.evaluateAndSchedule(getApplication())
    }

    fun setOngoingStatusNotificationEnabled(enabled: Boolean) {
        appPreferences.ongoingStatusNotificationEnabled = enabled
        _uiState.update { it.copy(ongoingStatusNotificationEnabled = enabled) }
        if (!enabled) {
            ClassAutomationManager.cancelOngoingNotification(getApplication())
        }
        ClassAutomationManager.evaluateAndSchedule(getApplication())
    }

    fun saveShareApiBaseUrl(url: String) {
        val trimmed = url.trim().trimEnd('/')
        if (trimmed.isNotEmpty() && !trimmed.startsWith("https://")) {
            _uiState.update { it.copy(snackbarMessage = "中转服务器地址必须以 https:// 开头。") }
            return
        }
        val normalized = ScheduleShareClient.resolveBaseUrl(trimmed)
        appPreferences.shareApiBaseUrl = normalized
        _uiState.update {
            it.copy(
                shareApiBaseUrl = normalized,
                snackbarMessage = if (trimmed.isEmpty()) "已恢复默认中转服务器地址。" else "已保存中转服务器地址。"
            )
        }
    }

    fun saveCustomPeriods(periods: Map<Int, com.drift.schedule.data.PeriodTime>) {
        viewModelScope.launch {
            withContext(Dispatchers.IO) { repository.saveCustomPeriods(periods) }
            val reloaded = withContext(Dispatchers.IO) { repository.loadSchedule() }
            val reloadedPartner = withContext(Dispatchers.IO) { repository.loadPartnerScheduleOrNull() }
            _uiState.update {
                it.copy(
                    cached = reloaded,
                    partnerSchedule = reloadedPartner,
                    hasCustomPeriods = true,
                    snackbarMessage = "已保存自定义节次时间"
                )
            }
            ClassAutomationManager.evaluateAndSchedule(getApplication())
            WidgetRefreshScheduler.refreshNowAndScheduleNext(getApplication())
        }
    }

    fun resetCustomPeriods() {
        viewModelScope.launch {
            withContext(Dispatchers.IO) { repository.clearCustomPeriods() }
            val reloaded = withContext(Dispatchers.IO) { repository.loadSchedule() }
            val reloadedPartner = withContext(Dispatchers.IO) { repository.loadPartnerScheduleOrNull() }
            _uiState.update {
                it.copy(
                    cached = reloaded,
                    partnerSchedule = reloadedPartner,
                    hasCustomPeriods = false,
                    snackbarMessage = "已恢复学校默认作息时间"
                )
            }
            ClassAutomationManager.evaluateAndSchedule(getApplication())
            WidgetRefreshScheduler.refreshNowAndScheduleNext(getApplication())
        }
    }

    fun generateMyShareCode() {
        if (_uiState.value.isSharingBusy) return
        viewModelScope.launch {
            _uiState.update { it.copy(isSharingBusy = true) }
            val rawJson = _uiState.value.cached.rawJson
            val deviceId = appPreferences.getOrCreateDeviceId()
            val result = ScheduleShareClient.createShareCode(rawJson, appPreferences.shareApiBaseUrl, deviceId)
            when (result) {
                is ShareCodeResult.ShortCode -> {
                    val boundSyncCode = result.syncCode
                    if (boundSyncCode.isNotBlank()) {
                        credentialStore.myShareSyncId = boundSyncCode
                        appPreferences.partnerSyncId = boundSyncCode
                        appPreferences.partnerPairStatus = result.status.ifBlank { "pending" }
                        appPreferences.autoShareMyScheduleEnabled = true
                        appPreferences.partnerShareStopped = false
                    }
                    _uiState.update {
                        it.copy(
                            isSharingBusy = false,
                            generatedShareValue = result.code,
                            generatedShareIsShortCode = true,
                            myShareSyncId = if (boundSyncCode.isNotBlank()) boundSyncCode else it.myShareSyncId,
                            partnerSyncId = if (boundSyncCode.isNotBlank()) boundSyncCode else it.partnerSyncId,
                            partnerPairStatus = if (boundSyncCode.isNotBlank()) result.status.ifBlank { "pending" } else it.partnerPairStatus,
                            autoShareMyScheduleEnabled = if (boundSyncCode.isNotBlank()) true else it.autoShareMyScheduleEnabled,
                            partnerShareStopped = false,
                            snackbarMessage = if (boundSyncCode.isNotBlank()) {
                                "已生成 6 位邀请码 ${result.code}（已绑定长期同步码 $boundSyncCode，等待对方配对）。"
                            } else {
                                "已生成 6 位邀请码 ${result.code}（24 小时内有效）。"
                            }
                        )
                    }
                }
                is ShareCodeResult.OfflineToken -> {
                    _uiState.update {
                        it.copy(
                            isSharingBusy = false,
                            generatedShareValue = result.token,
                            generatedShareIsShortCode = false,
                            snackbarMessage = result.reason
                        )
                    }
                }
            }
        }
    }

    /**
     * Lightweight poll called every 3s while Partner share screen is open (waiting for joiner B),
     * and on schedule foreground refresh when a paired sync_code is bound.
     */
    suspend fun pollPairedSyncStatusOnce(): Boolean {
        val syncId = appPreferences.partnerSyncId.ifBlank { credentialStore.myShareSyncId }
        if (syncId.isBlank()) return false
        val deviceId = appPreferences.getOrCreateDeviceId()
        return when (val res = ScheduleShareClient.fetchSyncSchedule(
            syncId = syncId,
            since = appPreferences.partnerUpdatedAt,
            configuredBaseUrl = appPreferences.shareApiBaseUrl,
            deviceId = deviceId
        )) {
            is PartnerSyncFetchResult.Updated -> {
                val saved = withContext(Dispatchers.IO) { repository.savePartnerJson(res.rawJson) }
                saved.onSuccess { cachedPartner ->
                    val wasPending = appPreferences.partnerPairStatus == "pending" || !_uiState.value.hasPartnerSchedule
                    appPreferences.partnerSyncId = syncId
                    appPreferences.partnerUpdatedAt = res.updatedAt
                    appPreferences.partnerPairStatus = "paired"
                    appPreferences.partnerShareStopped = false
                    _uiState.update {
                        it.copy(
                            hasPartnerSchedule = true,
                            partnerSchedule = cachedPartner.schedule,
                            partnerSyncId = syncId,
                            partnerPairStatus = "paired",
                            partnerShareStopped = false,
                            snackbarMessage = if (wasPending) {
                                "双向配对成功！已同步搭子课表（${cachedPartner.schedule.courses.size} 组课程）。"
                            } else it.snackbarMessage
                        )
                    }
                    WidgetRefreshScheduler.refreshNowAndScheduleNext(getApplication())
                }
                true
            }
            is PartnerSyncFetchResult.Pending -> {
                if (appPreferences.partnerPairStatus != "pending") {
                    appPreferences.partnerPairStatus = "pending"
                    _uiState.update { it.copy(partnerPairStatus = "pending") }
                }
                false
            }
            is PartnerSyncFetchResult.NotModified -> {
                if (appPreferences.partnerPairStatus != "paired" && _uiState.value.hasPartnerSchedule) {
                    appPreferences.partnerPairStatus = "paired"
                    _uiState.update { it.copy(partnerPairStatus = "paired") }
                }
                true
            }
            is PartnerSyncFetchResult.Stopped -> {
                appPreferences.partnerShareStopped = true
                _uiState.update { it.copy(partnerShareStopped = true) }
                true
            }
            is PartnerSyncFetchResult.Error -> false
        }
    }

    fun setAutoShareMySchedule(enabled: Boolean) {
        if (_uiState.value.isSharingBusy) return
        if (!enabled) {
            stopAutoShareMySchedule()
            return
        }
        viewModelScope.launch {
            _uiState.update { it.copy(isSharingBusy = true) }
            val syncId = credentialStore.myShareSyncId.ifBlank {
                ScheduleShareClient.generateSyncId().also { credentialStore.myShareSyncId = it }
            }
            val writeToken = credentialStore.myShareWriteToken.ifBlank {
                ScheduleShareClient.generateWriteToken().also { credentialStore.myShareWriteToken = it }
            }
            val rawJson = _uiState.value.cached.rawJson
            val pushResult = ScheduleShareClient.pushSyncSchedule(
                syncId = syncId,
                writeToken = writeToken,
                rawJson = rawJson,
                configuredBaseUrl = appPreferences.shareApiBaseUrl,
                deviceId = appPreferences.getOrCreateDeviceId()
            )
            pushResult.onSuccess {
                appPreferences.autoShareMyScheduleEnabled = true
                if (appPreferences.partnerSyncId.isBlank()) {
                    appPreferences.partnerSyncId = syncId
                    appPreferences.partnerPairStatus = "pending"
                }
                _uiState.update {
                    it.copy(
                        isSharingBusy = false,
                        autoShareMyScheduleEnabled = true,
                        myShareSyncId = syncId,
                        partnerSyncId = it.partnerSyncId.ifBlank { syncId },
                        partnerPairStatus = it.partnerPairStatus.ifBlank { "pending" },
                        snackbarMessage = "已开启自动共享，8 位同步码：$syncId"
                    )
                }
            }.onFailure { err ->
                _uiState.update {
                    it.copy(
                        isSharingBusy = false,
                        autoShareMyScheduleEnabled = false,
                        snackbarMessage = "开启自动共享失败：${err.message}"
                    )
                }
            }
        }
    }

    fun resetMyShareSyncCode() {
        if (_uiState.value.isSharingBusy) return
        viewModelScope.launch {
            _uiState.update { it.copy(isSharingBusy = true) }
            val oldId = credentialStore.myShareSyncId
            val oldToken = credentialStore.myShareWriteToken
            if (oldId.isNotBlank()) {
                ScheduleShareClient.deleteSyncSchedule(
                    oldId,
                    oldToken,
                    appPreferences.shareApiBaseUrl,
                    appPreferences.getOrCreateDeviceId()
                )
            }
            val newId = ScheduleShareClient.generateSyncId()
            val newToken = ScheduleShareClient.generateWriteToken()
            val pushResult = ScheduleShareClient.pushSyncSchedule(
                syncId = newId,
                writeToken = newToken,
                rawJson = _uiState.value.cached.rawJson,
                configuredBaseUrl = appPreferences.shareApiBaseUrl,
                deviceId = appPreferences.getOrCreateDeviceId()
            )
            pushResult.onSuccess {
                credentialStore.myShareSyncId = newId
                credentialStore.myShareWriteToken = newToken
                appPreferences.autoShareMyScheduleEnabled = true
                _uiState.update {
                    it.copy(
                        isSharingBusy = false,
                        autoShareMyScheduleEnabled = true,
                        myShareSyncId = newId,
                        snackbarMessage = "已重置同步码为 $newId（旧同步码已销毁）。"
                    )
                }
            }.onFailure { err ->
                _uiState.update {
                    it.copy(
                        isSharingBusy = false,
                        snackbarMessage = "重置同步码失败：${err.message}"
                    )
                }
            }
        }
    }

    fun stopAutoShareMySchedule() {
        if (_uiState.value.isSharingBusy) return
        viewModelScope.launch {
            _uiState.update { it.copy(isSharingBusy = true) }
            val oldId = credentialStore.myShareSyncId
            val oldToken = credentialStore.myShareWriteToken
            if (oldId.isNotBlank()) {
                ScheduleShareClient.deleteSyncSchedule(
                    oldId,
                    oldToken,
                    appPreferences.shareApiBaseUrl,
                    appPreferences.getOrCreateDeviceId()
                )
            }
            appPreferences.autoShareMyScheduleEnabled = false
            if (appPreferences.partnerSyncId == oldId) {
                appPreferences.partnerPairStatus = ""
            }
            credentialStore.clearMyShareSyncCredentials()
            _uiState.update {
                it.copy(
                    isSharingBusy = false,
                    autoShareMyScheduleEnabled = false,
                    myShareSyncId = "",
                    snackbarMessage = "已停止共享并销毁云端同步码。"
                )
            }
        }
    }

    private fun pushMyScheduleSilentlyIfEnabled(rawJson: String) {
        val syncId = credentialStore.myShareSyncId.ifBlank { appPreferences.partnerSyncId }
        if (syncId.isBlank()) return
        if (!appPreferences.autoShareMyScheduleEnabled && !appPreferences.partnerBidirectionalShare) return
        val writeToken = credentialStore.myShareWriteToken
        val deviceId = appPreferences.getOrCreateDeviceId()
        viewModelScope.launch {
            ScheduleShareClient.pushSyncSchedule(
                syncId = syncId,
                writeToken = writeToken,
                rawJson = rawJson,
                configuredBaseUrl = appPreferences.shareApiBaseUrl,
                deviceId = deviceId
            )
        }
    }

    private fun pullPartnerSyncSilentlyIfSubscribed() {
        val syncId = appPreferences.partnerSyncId.ifBlank { credentialStore.myShareSyncId }
        if (syncId.isBlank()) return
        viewModelScope.launch {
            pollPairedSyncStatusOnce()
        }
    }

    /**
     * Smart partner import:
     * - 8-char syncId -> GET /sync/:syncId + subscribe for long-term auto-sync
     * - 6-char short code -> one-time GET /share/:code from Cloudflare Worker
     * - DRIFT1:... compressed token -> local Gunzip + Base64 decode
     * - Raw JSON -> direct local parse & save to partner_schedule.json
     */
    fun importPartnerSmartInput(input: String, onSuccess: () -> Unit = {}) {
        val trimmed = input.trim()
        if (trimmed.isEmpty()) {
            _uiState.update { it.copy(snackbarMessage = "请输入 8 位同步码 / 6 位短码，或粘贴口令 / JSON。") }
            return
        }
        if (_uiState.value.isSharingBusy) return

        viewModelScope.launch {
            _uiState.update { it.copy(isSharingBusy = true) }

            val deviceId = appPreferences.getOrCreateDeviceId()

            if (ScheduleShareClient.isSyncId(trimmed)) {
                val cleanId = trimmed.uppercase()
                when (val res = ScheduleShareClient.fetchSyncSchedule(
                    syncId = cleanId,
                    since = 0L,
                    configuredBaseUrl = appPreferences.shareApiBaseUrl,
                    deviceId = deviceId
                )) {
                    is PartnerSyncFetchResult.Updated -> {
                        val savedResult = withContext(Dispatchers.IO) { repository.savePartnerJson(res.rawJson) }
                        savedResult.onSuccess { saved ->
                            appPreferences.partnerSyncId = cleanId
                            appPreferences.partnerUpdatedAt = res.updatedAt
                            appPreferences.partnerPairStatus = "paired"
                            appPreferences.partnerShareStopped = false
                            if (appPreferences.partnerBidirectionalShare) {
                                credentialStore.myShareSyncId = cleanId
                                appPreferences.autoShareMyScheduleEnabled = true
                                ScheduleShareClient.pushSyncSchedule(
                                    syncId = cleanId,
                                    writeToken = credentialStore.myShareWriteToken,
                                    rawJson = _uiState.value.cached.rawJson,
                                    configuredBaseUrl = appPreferences.shareApiBaseUrl,
                                    deviceId = deviceId
                                )
                            }
                            _uiState.update {
                                it.copy(
                                    isSharingBusy = false,
                                    hasPartnerSchedule = true,
                                    partnerSchedule = saved.schedule,
                                    partnerSyncId = cleanId,
                                    myShareSyncId = if (appPreferences.partnerBidirectionalShare) cleanId else it.myShareSyncId,
                                    autoShareMyScheduleEnabled = if (appPreferences.partnerBidirectionalShare) true else it.autoShareMyScheduleEnabled,
                                    partnerPairStatus = "paired",
                                    partnerShareStopped = false,
                                    snackbarMessage = "已双向绑定搭子课表（${saved.schedule.courses.size} 组课程），后续将自动同步。"
                                )
                            }
                            WidgetRefreshScheduler.refreshNowAndScheduleNext(getApplication())
                            onSuccess()
                        }.onFailure { err ->
                            _uiState.update {
                                it.copy(isSharingBusy = false, snackbarMessage = "解析 TA 的课表失败：${err.message}")
                            }
                        }
                    }
                    is PartnerSyncFetchResult.Pending -> {
                        _uiState.update {
                            it.copy(isSharingBusy = false, snackbarMessage = "该同步码尚未收到对方课表，请稍后重试。")
                        }
                    }
                    is PartnerSyncFetchResult.Stopped -> {
                        _uiState.update {
                            it.copy(isSharingBusy = false, snackbarMessage = "该 8 位同步码不存在或对方已停止共享。")
                        }
                    }
                    is PartnerSyncFetchResult.NotModified -> {
                        _uiState.update {
                            it.copy(isSharingBusy = false, snackbarMessage = "TA 的课表已是最新。")
                        }
                    }
                    is PartnerSyncFetchResult.Error -> {
                        _uiState.update {
                            it.copy(isSharingBusy = false, snackbarMessage = "订阅失败：${res.message}")
                        }
                    }
                }
                return@launch
            }

            if (ScheduleShareClient.isShortCode(trimmed)) {
                val myRawJson = if (appPreferences.partnerBidirectionalShare) _uiState.value.cached.rawJson else ""
                val redeemRes = ScheduleShareClient.redeemShareCode(
                    code = trimmed,
                    myRawJson = myRawJson,
                    deviceId = deviceId,
                    configuredBaseUrl = appPreferences.shareApiBaseUrl
                )
                redeemRes.onSuccess { redeemed ->
                    val savedResult = withContext(Dispatchers.IO) { repository.savePartnerJson(redeemed.partnerScheduleJson) }
                    savedResult.onSuccess { saved ->
                        val syncCode = redeemed.syncCode
                        if (syncCode.isNotBlank()) {
                            appPreferences.partnerSyncId = syncCode
                            appPreferences.partnerUpdatedAt = redeemed.partnerUpdatedAt
                            appPreferences.partnerPairStatus = "paired"
                            appPreferences.partnerShareStopped = false
                            if (appPreferences.partnerBidirectionalShare) {
                                credentialStore.myShareSyncId = syncCode
                                appPreferences.autoShareMyScheduleEnabled = true
                                // Ensure B's latest schedule is always pushed into B's slot
                                ScheduleShareClient.pushSyncSchedule(
                                    syncId = syncCode,
                                    writeToken = credentialStore.myShareWriteToken,
                                    rawJson = _uiState.value.cached.rawJson,
                                    configuredBaseUrl = appPreferences.shareApiBaseUrl,
                                    deviceId = deviceId
                                )
                            }
                        } else {
                            appPreferences.clearPartnerSubscription()
                        }
                        _uiState.update {
                            it.copy(
                                isSharingBusy = false,
                                hasPartnerSchedule = true,
                                partnerSchedule = saved.schedule,
                                partnerSyncId = syncCode,
                                myShareSyncId = if (syncCode.isNotBlank() && appPreferences.partnerBidirectionalShare) syncCode else it.myShareSyncId,
                                autoShareMyScheduleEnabled = if (syncCode.isNotBlank() && appPreferences.partnerBidirectionalShare) true else it.autoShareMyScheduleEnabled,
                                partnerPairStatus = if (syncCode.isNotBlank()) "paired" else "",
                                partnerShareStopped = false,
                                snackbarMessage = if (syncCode.isNotBlank()) {
                                    "双向配对成功！已导入搭子课表（${saved.schedule.courses.size} 组课程），同步码 $syncCode。"
                                } else {
                                    "已导入搭子课表（${saved.schedule.courses.size} 组课程），可在课表顶栏或小组件中切换。"
                                }
                            )
                        }
                        WidgetRefreshScheduler.refreshNowAndScheduleNext(getApplication())
                        onSuccess()
                    }.onFailure { err ->
                        _uiState.update {
                            it.copy(isSharingBusy = false, snackbarMessage = "解析 TA 的课表失败：${err.message}")
                        }
                    }
                }.onFailure { err ->
                    _uiState.update {
                        it.copy(isSharingBusy = false, snackbarMessage = "拉取失败：${err.message}")
                    }
                }
                return@launch
            }

            val rawJsonResult: Result<String> = when {
                ScheduleShareClient.isOfflineToken(trimmed) -> {
                    withContext(Dispatchers.IO) { ScheduleShareClient.decodeLocalToken(trimmed) }
                }
                else -> Result.success(trimmed)
            }

            rawJsonResult.onSuccess { jsonText ->
                val savedResult = withContext(Dispatchers.IO) { repository.savePartnerJson(jsonText) }
                savedResult.onSuccess { saved ->
                    appPreferences.clearPartnerSubscription()
                    _uiState.update {
                        it.copy(
                            isSharingBusy = false,
                            hasPartnerSchedule = true,
                            partnerSchedule = saved.schedule,
                            partnerSyncId = "",
                            partnerShareStopped = false,
                            snackbarMessage = "已导入搭子课表（${saved.schedule.courses.size} 组课程），可在课表顶栏或小组件中切换。"
                        )
                    }
                    WidgetRefreshScheduler.refreshNowAndScheduleNext(getApplication())
                    onSuccess()
                }.onFailure { err ->
                    _uiState.update {
                        it.copy(
                            isSharingBusy = false,
                            snackbarMessage = "解析 TA 的课表失败：${err.message}"
                        )
                    }
                }
            }.onFailure { err ->
                _uiState.update {
                    it.copy(
                        isSharingBusy = false,
                        snackbarMessage = "拉取失败：${err.message}"
                    )
                }
            }
        }
    }

    fun importPartnerJsonText(jsonText: String, onSuccess: () -> Unit = {}) {
        viewModelScope.launch {
            val trimmed = jsonText.trim()
            if (trimmed.isEmpty()) {
                _uiState.update { it.copy(snackbarMessage = "TA 的课表 JSON 内容为空。") }
                return@launch
            }
            val result = withContext(Dispatchers.IO) { repository.savePartnerJson(trimmed) }
            result.onSuccess { saved ->
                _uiState.update {
                    it.copy(
                        hasPartnerSchedule = true,
                        partnerSchedule = saved.schedule,
                        snackbarMessage = "已导入搭子课表（${saved.schedule.courses.size} 组课程）。"
                    )
                }
                WidgetRefreshScheduler.refreshNowAndScheduleNext(getApplication())
                onSuccess()
            }.onFailure { err ->
                _uiState.update { it.copy(snackbarMessage = "导入 TA 课表失败：${err.message}") }
            }
        }
    }

    fun importPartnerJsonUri(uri: Uri, onSuccess: () -> Unit = {}) {
        viewModelScope.launch {
            val textResult = withContext(Dispatchers.IO) {
                runCatching {
                    getApplication<Application>().contentResolver.openInputStream(uri)
                        ?.bufferedReader(Charsets.UTF_8)
                        ?.use { it.readText() }
                        ?: throw IllegalStateException("无法打开所选文件")
                }
            }
            textResult.onSuccess { content -> importPartnerJsonText(content, onSuccess) }
                .onFailure { err -> _uiState.update { it.copy(snackbarMessage = "读取文件失败：${err.message}") } }
        }
    }

    fun clearPartnerSchedule() {
        viewModelScope.launch {
            withContext(Dispatchers.IO) { repository.clearPartnerSchedule() }
            appPreferences.clearPartnerSubscription()
            appPreferences.scheduleViewMode = "self"
            WidgetRefreshScheduler.setWidgetScheduleSource(getApplication(), "2x2", ScheduleRepository.SOURCE_SELF)
            WidgetRefreshScheduler.setWidgetScheduleSource(getApplication(), "4x2", ScheduleRepository.SOURCE_SELF)
            WidgetRefreshScheduler.setWidgetScheduleSource(getApplication(), "4x4", ScheduleRepository.SOURCE_SELF)
            _uiState.update {
                it.copy(
                    hasPartnerSchedule = false,
                    partnerSchedule = null,
                    scheduleViewMode = "self",
                    partnerSyncId = "",
                    partnerShareStopped = false,
                    widget2x2Source = ScheduleRepository.SOURCE_SELF,
                    widget4x2Source = ScheduleRepository.SOURCE_SELF,
                    widget4x4Source = ScheduleRepository.SOURCE_SELF,
                    snackbarMessage = "已清除搭子课表并取消订阅，已切回本人课表。"
                )
            }
        }
    }

    fun setWidgetScheduleSource(widgetType: String, source: String) {
        viewModelScope.launch {
            WidgetRefreshScheduler.setWidgetScheduleSource(getApplication(), widgetType, source)
            _uiState.update {
                when (widgetType) {
                    "2x2" -> it.copy(widget2x2Source = source)
                    "4x2" -> it.copy(widget4x2Source = source)
                    "4x4" -> it.copy(widget4x4Source = source)
                    else -> it
                }.copy(snackbarMessage = "已切换 $widgetType 小组件为「${if (source == ScheduleRepository.SOURCE_PARTNER) "TA 的课表" else "我的课表"}」。")
            }
        }
    }

    fun setWidgetBackgroundUri(uri: Uri) {
        viewModelScope.launch {
            val result = withContext(Dispatchers.IO) {
                WidgetBackgroundStore.saveFromUri(getApplication(), uri)
            }
            result.onSuccess {
                _uiState.update {
                    it.copy(
                        hasCustomWidgetBg = true,
                        snackbarMessage = "已设置小组件自定义背景图，全部小组件已重绘。"
                    )
                }
                WidgetRefreshScheduler.refreshNowAndScheduleNext(getApplication())
            }.onFailure { err ->
                val detail = err.localizedMessage ?: err.javaClass.simpleName
                Toast.makeText(
                    getApplication(),
                    "设置小组件背景图失败：$detail",
                    Toast.LENGTH_LONG
                ).show()
                _uiState.update { it.copy(snackbarMessage = "设置背景图失败：$detail") }
            }
        }
    }

    fun clearWidgetBackground() {
        viewModelScope.launch {
            withContext(Dispatchers.IO) {
                WidgetBackgroundStore.clearCustomBackground(getApplication())
            }
            _uiState.update {
                it.copy(
                    hasCustomWidgetBg = false,
                    snackbarMessage = "已恢复默认小组件背景，全部小组件已重绘。"
                )
            }
            WidgetRefreshScheduler.refreshNowAndScheduleNext(getApplication())
        }
    }

    fun setWidgetBgDimAlpha(alpha: Float) {
        val clamped = alpha.coerceIn(0f, 0.78f)
        appPreferences.widgetBgDimAlpha = clamped
        _uiState.update { it.copy(widgetBgDimAlpha = clamped) }
    }

    fun commitWidgetBgDimAlpha() {
        viewModelScope.launch {
            WidgetRefreshScheduler.refreshNowAndScheduleNext(getApplication())
        }
    }

    fun setWidgetTransparentEnabled(enabled: Boolean) {
        appPreferences.widgetTransparentEnabled = enabled
        _uiState.update { it.copy(widgetTransparentEnabled = enabled) }
        viewModelScope.launch {
            WidgetRefreshScheduler.refreshNowAndScheduleNext(getApplication())
        }
    }

    fun setWidgetBgOpacity(opacity: Float) {
        val clamped = opacity.coerceIn(0f, 1f)
        appPreferences.widgetBgOpacity = clamped
        _uiState.update { it.copy(widgetBgOpacity = clamped) }
    }

    fun commitWidgetBgOpacity() {
        viewModelScope.launch {
            WidgetRefreshScheduler.refreshNowAndScheduleNext(getApplication())
        }
    }

    fun saveCourseNote(event: CourseEvent, scope: NoteScope, text: String) {
        viewModelScope.launch {
            val updatedNotes = withContext(Dispatchers.IO) {
                noteRepository.saveNote(event, scope, text)
            }
            _uiState.update {
                it.copy(
                    notes = updatedNotes,
                    snackbarMessage = if (text.isBlank()) "已删除课程备注。" else "已保存课程备注。"
                )
            }
            WidgetRefreshScheduler.refreshNowAndScheduleNext(getApplication())
        }
    }

    fun deleteCourseNote(event: CourseEvent, scope: NoteScope) {
        saveCourseNote(event, scope, "")
    }

    fun saveNoteByKey(scope: NoteScope, key: String, text: String) {
        viewModelScope.launch {
            val updatedNotes = withContext(Dispatchers.IO) {
                noteRepository.saveNoteByKey(scope, key, text)
            }
            _uiState.update {
                it.copy(
                    notes = updatedNotes,
                    snackbarMessage = if (text.isBlank()) "已删除备注。" else "已更新备注。"
                )
            }
            WidgetRefreshScheduler.refreshNowAndScheduleNext(getApplication())
        }
    }

    fun saveRemoteJsonUrl(url: String, syncImmediately: Boolean = false) {
        val trimmed = url.trim()
        if (trimmed.isNotEmpty() && !trimmed.startsWith("https://")) {
            _uiState.update { it.copy(snackbarMessage = "远程订阅链接须以 https:// 开头。") }
            return
        }
        appPreferences.remoteJsonUrl = trimmed
        _uiState.update {
            it.copy(
                remoteJsonUrl = trimmed,
                snackbarMessage = if (syncImmediately) null else if (trimmed.isEmpty()) "已清除远程订阅链接。" else "已保存远程订阅链接。"
            )
        }
        if (syncImmediately && trimmed.isNotEmpty()) {
            syncFromRemoteUrl(trimmed)
        }
    }

    fun syncFromRemoteUrl(url: String = appPreferences.remoteJsonUrl) {
        if (_uiState.value.isSyncing) return
        val trimmed = url.trim()
        if (trimmed.isEmpty()) {
            _uiState.update { it.copy(snackbarMessage = "请先填写远程 JSON 订阅链接。") }
            return
        }
        viewModelScope.launch {
            _uiState.update { it.copy(isSyncing = true, syncProgress = "正在拉取远程课表…") }
            val result = syncClient.fetchRemoteJson(trimmed)
            when (result) {
                is SyncResult.Success -> {
                    appPreferences.lastAutoSyncMillis = System.currentTimeMillis()
                    _uiState.update {
                        it.copy(
                            cached = result.schedule,
                            hasManualSemesterStartOverride = repository.hasSemesterStartOverride(),
                            isOfflineMode = false,
                            isSyncing = false,
                            syncProgress = "",
                            snackbarMessage = result.note ?: "远程订阅同步成功。"
                        )
                    }
                    WidgetRefreshScheduler.refreshNowAndScheduleNext(getApplication())
                }
                is SyncResult.Failure -> {
                    _uiState.update {
                        it.copy(
                            isOfflineMode = result.code in NETWORK_FAILURE_CODES,
                            isSyncing = false,
                            syncProgress = "",
                            snackbarMessage = "远程同步失败：${result.message}"
                        )
                    }
                }
            }
        }
    }

    fun setManualSemesterStartOverride(dateInput: String) {
        val trimmed = dateInput.trim()
        val alignedDate = runCatching { ScheduleParser.parseAndAlignMonday(trimmed) }
            .getOrElse {
                _uiState.update { it.copy(snackbarMessage = "日期格式无效，请输入有效的 YYYY-MM-DD。") }
                return
            }
        val alignedStr = alignedDate.format(DateTimeFormatter.ISO_LOCAL_DATE)
        viewModelScope.launch {
            val updated = withContext(Dispatchers.IO) {
                appPreferences.manualSemesterStartOverride = alignedStr
                credentialStore.semesterStartDate = alignedStr
                repository.updateSemesterStartDate(alignedStr)
            }
            updated.onSuccess { saved ->
                _uiState.update {
                    it.copy(
                        cached = saved,
                        credentials = credentialStore.getCredentials(),
                        hasManualSemesterStartOverride = true,
                        snackbarMessage = "已手动覆写首周周一为 $alignedStr。"
                    )
                }
                pushMyScheduleSilentlyIfEnabled(saved.rawJson)
                WidgetRefreshScheduler.refreshNowAndScheduleNext(getApplication())
            }.onFailure { err ->
                _uiState.update { it.copy(snackbarMessage = "保存失败：${err.message}") }
            }
        }
    }

    fun clearManualSemesterStartOverride() {
        viewModelScope.launch {
            val restored = withContext(Dispatchers.IO) {
                appPreferences.manualSemesterStartOverride = null
                credentialStore.semesterStartDate = ""
                if (repository.hasUserCache()) {
                    repository.clearSemesterStartOverride()
                } else {
                    Result.success(repository.loadSchedule())
                }
            }
            restored.onSuccess { saved ->
                _uiState.update {
                    it.copy(
                        cached = saved,
                        credentials = credentialStore.getCredentials(),
                        hasManualSemesterStartOverride = false,
                        snackbarMessage = "已恢复自动识别首周周一（当前：${saved.schedule.semesterStart}）。"
                    )
                }
                pushMyScheduleSilentlyIfEnabled(saved.rawJson)
                WidgetRefreshScheduler.refreshNowAndScheduleNext(getApplication())
            }.onFailure { err ->
                _uiState.update { it.copy(snackbarMessage = "恢复自动识别失败：${err.message}") }
            }
        }
    }

    fun importJsonText(jsonText: String, onSuccess: () -> Unit = {}) {
        viewModelScope.launch {
            val trimmed = jsonText.trim()
            if (trimmed.isEmpty()) {
                _uiState.update { it.copy(snackbarMessage = "JSON 内容为空，请先粘贴有效课表数据。") }
                return@launch
            }
            val result = withContext(Dispatchers.IO) { repository.saveJson(trimmed) }
            result.onSuccess { saved ->
                _uiState.update {
                    it.copy(
                        cached = saved,
                        hasManualSemesterStartOverride = repository.hasSemesterStartOverride(),
                        snackbarMessage = "导入成功：共 ${saved.schedule.courses.size} 组课程，已刷新全部小组件。"
                    )
                }
                pushMyScheduleSilentlyIfEnabled(saved.rawJson)
                WidgetRefreshScheduler.refreshNowAndScheduleNext(getApplication())
                onSuccess()
            }.onFailure { err ->
                _uiState.update {
                    it.copy(snackbarMessage = "导入失败：${err.message ?: "JSON 格式不符合课表规范"}")
                }
            }
        }
    }

    fun importJsonUri(uri: Uri, onSuccess: () -> Unit = {}) {
        viewModelScope.launch {
            val textResult = withContext(Dispatchers.IO) {
                runCatching {
                    getApplication<Application>().contentResolver.openInputStream(uri)
                        ?.bufferedReader(Charsets.UTF_8)
                        ?.use { it.readText() }
                        ?: throw IllegalStateException("无法打开所选文件")
                }
            }
            textResult.onSuccess { content ->
                importJsonText(content, onSuccess)
            }.onFailure { err ->
                _uiState.update { it.copy(snackbarMessage = "读取文件失败：${err.message}") }
            }
        }
    }

    fun clearScheduleCache() {
        viewModelScope.launch {
            val empty = withContext(Dispatchers.IO) {
                repository.clearUserCache()
                appPreferences.manualSemesterStartOverride = null
                repository.loadEmptySchedule()
            }
            _uiState.update {
                it.copy(
                    cached = empty,
                    hasManualSemesterStartOverride = false,
                    snackbarMessage = "已清空本地课表缓存，小组件已同步刷新。"
                )
            }
            ClassAutomationManager.evaluateAndSchedule(getApplication())
            WidgetRefreshScheduler.refreshNowAndScheduleNext(getApplication())
        }
    }

    fun setThemeMode(mode: String) {
        val clean = if (mode in setOf("system", "light", "dark")) mode else "system"
        appPreferences.themeMode = clean
        _uiState.update { it.copy(themeMode = clean) }
    }

    fun setExamReminderEnabled(enabled: Boolean) {
        appPreferences.examReminderEnabled = enabled
        _uiState.update { it.copy(examReminderEnabled = enabled) }
        ClassAutomationManager.scheduleNextExamReminder(getApplication())
    }

    fun setClassReminderEnabled(enabled: Boolean) {
        appPreferences.classReminderEnabled = enabled
        _uiState.update { it.copy(classReminderEnabled = enabled) }
        ClassAutomationManager.scheduleNextClassReminder(getApplication())
    }

    fun setClassReminderLeadMinutes(minutes: Int) {
        val clean = minutes.coerceIn(5, 60)
        appPreferences.classReminderLeadMinutes = clean
        _uiState.update { it.copy(classReminderLeadMinutes = clean) }
        ClassAutomationManager.scheduleNextClassReminder(getApplication())
    }

    fun setFloatingNotificationEnabled(enabled: Boolean) {
        appPreferences.floatingNotificationEnabled = enabled
        _uiState.update { it.copy(floatingNotificationEnabled = enabled) }
    }

    fun previewFloatingNotification() {
        val app = getApplication<Application>()
        FloatingNotificationOverlay.show(
            context = app,
            title = "上课提醒 · 高等数学（示例）",
            body = "08:00 开课（15 分钟后）· 理科楼 A302（点击跳转课表，上滑关闭）",
            accentColor = android.graphics.Color.parseColor("#007AFF"),
            targetTab = MainActivity.TAB_SCHEDULE
        )
    }

    fun setUtilityWaterLowThreshold(value: Float) {
        val clean = value.coerceIn(0.5f, 20f)
        appPreferences.utilityWaterLowThreshold = clean
        _uiState.update { it.copy(utilityWaterLowThreshold = clean) }
    }

    fun addOrUpdateOverride(override: ScheduleOverride, toast: String? = "已保存本地课表调整") {
        viewModelScope.launch {
            val (updatedOverrides, reloaded) = withContext(Dispatchers.IO) {
                val list = overrideRepository.addOrUpdate(override)
                list to repository.loadSchedule()
            }
            _uiState.update {
                it.copy(
                    cached = reloaded,
                    overrides = updatedOverrides,
                    snackbarMessage = toast
                )
            }
            WidgetRefreshScheduler.refreshNowAndScheduleNext(getApplication())
            ClassAutomationManager.evaluateAndSchedule(getApplication())
        }
    }

    fun removeOverride(id: String) {
        viewModelScope.launch {
            val (updatedOverrides, reloaded) = withContext(Dispatchers.IO) {
                val list = overrideRepository.removeById(id)
                list to repository.loadSchedule()
            }
            _uiState.update {
                it.copy(
                    cached = reloaded,
                    overrides = updatedOverrides,
                    snackbarMessage = "已还原该条调整"
                )
            }
            WidgetRefreshScheduler.refreshNowAndScheduleNext(getApplication())
            ClassAutomationManager.evaluateAndSchedule(getApplication())
        }
    }

    fun resetCourseToDefault(courseKey: String) {
        viewModelScope.launch {
            val (updatedOverrides, reloaded) = withContext(Dispatchers.IO) {
                val list = overrideRepository.removeForCourseKey(courseKey)
                list to repository.loadSchedule()
            }
            _uiState.update {
                it.copy(
                    cached = reloaded,
                    overrides = updatedOverrides,
                    snackbarMessage = "已恢复该课程教务默认安排"
                )
            }
            WidgetRefreshScheduler.refreshNowAndScheduleNext(getApplication())
            ClassAutomationManager.evaluateAndSchedule(getApplication())
        }
    }

    fun clearAllOverrides() {
        viewModelScope.launch {
            val (updatedOverrides, reloaded) = withContext(Dispatchers.IO) {
                val list = overrideRepository.clearAll()
                list to repository.loadSchedule()
            }
            _uiState.update {
                it.copy(
                    cached = reloaded,
                    overrides = updatedOverrides,
                    snackbarMessage = "已清空全部本地课表调整"
                )
            }
            WidgetRefreshScheduler.refreshNowAndScheduleNext(getApplication())
            ClassAutomationManager.evaluateAndSchedule(getApplication())
        }
    }

    fun exportMergedScheduleJson(): String = repository.exportMergedJson()

    fun saveMainBackgroundBitmap(bitmap: Bitmap) {
        viewModelScope.launch {
            val result = withContext(Dispatchers.IO) {
                WidgetBackgroundStore.saveMainBitmap(getApplication(), bitmap)
            }
            result.onSuccess {
                _uiState.update {
                    it.copy(
                        hasMainBg = true,
                        mainBgVersion = System.currentTimeMillis(),
                        snackbarMessage = "已设置主页面课表壁纸"
                    )
                }
            }.onFailure { err ->
                _uiState.update {
                    it.copy(snackbarMessage = "保存主课表壁纸失败：${err.message ?: "请重试"}")
                }
            }
        }
    }

    fun setMainBgDimAlpha(alpha: Float) {
        val clean = alpha.coerceIn(0f, 0.78f)
        appPreferences.mainBgDimAlpha = clean
        _uiState.update { it.copy(mainBgDimAlpha = clean) }
    }

    fun setMainBgBlurRadius(blur: Float) {
        val clean = blur.coerceIn(0f, 25f)
        appPreferences.mainBgBlurRadius = clean
        _uiState.update { it.copy(mainBgBlurRadius = clean) }
    }

    fun clearMainBackground() {
        viewModelScope.launch {
            withContext(Dispatchers.IO) {
                WidgetBackgroundStore.clearMainBackground(getApplication())
            }
            _uiState.update {
                it.copy(
                    hasMainBg = false,
                    mainBgVersion = System.currentTimeMillis(),
                    snackbarMessage = "已恢复默认纯色课表背景"
                )
            }
        }
    }

    fun rescheduleAllNotifications() {
        ClassAutomationManager.evaluateAndSchedule(getApplication())
        _uiState.update { it.copy(snackbarMessage = "已重新排程未来 7 天课前与考试本地通知") }
    }

    fun syncFullSemesterNow() {
        if (_uiState.value.isSyncing) return
        viewModelScope.launch {
            _uiState.update { it.copy(isSyncing = true, syncProgress = "正在全量同步整学期课表…") }
            val result = syncClient.synchronize(manual = true, fullSync = true) { stage ->
                _uiState.update { it.copy(syncProgress = stage) }
            }
            when (result) {
                is SyncResult.Success -> {
                    val fresh = withContext(Dispatchers.IO) { repository.loadSchedule() }
                    _uiState.update {
                        it.copy(
                            cached = fresh,
                            isSyncing = false,
                            syncProgress = "",
                            isOfflineMode = false,
                            snackbarMessage = result.note ?: "整学期课表全量同步完成"
                        )
                    }
                    WidgetRefreshScheduler.refreshNowAndScheduleNext(getApplication())
                    ClassAutomationManager.evaluateAndSchedule(getApplication())
                }
                is SyncResult.Failure -> {
                    _uiState.update {
                        it.copy(
                            isSyncing = false,
                            syncProgress = "",
                            snackbarMessage = result.message
                        )
                    }
                }
            }
        }
    }

    fun setScheduleViewMode(mode: String) {
        val clean = if (mode in setOf("self", "overlay", "partner")) mode else "self"
        val effective = if (clean != "self" && !_uiState.value.hasPartnerSchedule) "self" else clean
        appPreferences.scheduleViewMode = effective
        _uiState.update { it.copy(scheduleViewMode = effective) }
    }

    fun setPartnerNickname(name: String) {
        val clean = name.trim().take(6).ifBlank { "搭" }
        appPreferences.partnerNickname = clean
        _uiState.update { it.copy(partnerNickname = clean) }
    }

    fun setPartnerBidirectionalShare(bidirectional: Boolean) {
        appPreferences.partnerBidirectionalShare = bidirectional
        _uiState.update { it.copy(partnerBidirectionalShare = bidirectional) }
        if (bidirectional && !_uiState.value.autoShareMyScheduleEnabled) {
            setAutoShareMySchedule(true)
        } else if (!bidirectional && _uiState.value.autoShareMyScheduleEnabled && _uiState.value.hasPartnerSchedule) {
            setAutoShareMySchedule(false)
        }
    }

    fun acceptDisclaimer() {
        appPreferences.disclaimerAccepted = true
        _uiState.update { it.copy(disclaimerAccepted = true) }
    }

    fun setGradeAlertEnabled(enabled: Boolean) {
        appPreferences.gradeAlertEnabled = enabled
        _uiState.update { it.copy(gradeAlertEnabled = enabled) }
    }

    fun toggleGradeHideScores() {
        val next = !_uiState.value.gradeHideScores
        appPreferences.gradeHideScores = next
        _uiState.update { it.copy(gradeHideScores = next) }
    }

    fun saveWidgetBackgroundBitmap(bitmap: Bitmap) {
        viewModelScope.launch {
            val result = withContext(Dispatchers.IO) {
                WidgetBackgroundStore.saveBitmap(getApplication(), bitmap)
            }
            result.onSuccess {
                _uiState.update {
                    it.copy(
                        hasCustomWidgetBg = true,
                        snackbarMessage = "已设置小组件自定义背景图，全部小组件已重绘。"
                    )
                }
                WidgetRefreshScheduler.refreshNowAndScheduleNext(getApplication())
            }.onFailure { err ->
                _uiState.update {
                    it.copy(snackbarMessage = "保存小组件背景失败：${err.message ?: "请重试"}")
                }
            }
        }
    }

    fun refreshAcademic(silent: Boolean = false) {
        if (_uiState.value.isSyncingAcademic) return
        if (!credentialStore.getCredentials().isConfigured) {
            if (!silent) {
                _uiState.update { it.copy(snackbarMessage = "请先在「设置 → 校园账号」中登录。") }
            }
            return
        }
        viewModelScope.launch {
            _uiState.update { it.copy(isSyncingAcademic = true) }
            val result = syncClient.synchronizeAcademic(
                examRepository = examRepository,
                gradeRepository = gradeRepository,
                manual = !silent
            )
            result.onSuccess { output ->
                _uiState.update {
                    it.copy(
                        exams = output.exams,
                        grades = output.gradeResult.snapshot,
                        isSyncingAcademic = false,
                        snackbarMessage = if (silent) it.snackbarMessage else "考试安排与成绩已更新。"
                    )
                }
                ClassAutomationManager.scheduleNextExamReminder(getApplication())
                if (output.gradeResult.hadPreviousCache && output.gradeResult.newlyPublished.isNotEmpty()) {
                    ClassAutomationManager.notifyNewGrades(getApplication(), output.gradeResult.newlyPublished)
                }
                WidgetRefreshScheduler.refreshNowAndScheduleNext(getApplication())
            }.onFailure { err ->
                _uiState.update {
                    it.copy(
                        isSyncingAcademic = false,
                        snackbarMessage = if (silent) it.snackbarMessage else (err.message ?: "同步考试与成绩失败。")
                    )
                }
            }
        }
    }

    fun saveManualExam(exam: ExamItem) {
        viewModelScope.launch {
            val updated = withContext(Dispatchers.IO) { examRepository.upsertManualExam(exam) }
            _uiState.update {
                it.copy(
                    exams = updated,
                    snackbarMessage = "已添加考试：${exam.courseName}"
                )
            }
            ClassAutomationManager.scheduleNextExamReminder(getApplication())
            WidgetRefreshScheduler.refreshNowAndScheduleNext(getApplication())
        }
    }

    fun updateExamLocalMeta(examId: String, seatNo: String, remark: String) {
        viewModelScope.launch {
            val updated = withContext(Dispatchers.IO) { examRepository.updateLocalMeta(examId, seatNo, remark) }
            _uiState.update {
                it.copy(
                    exams = updated,
                    snackbarMessage = "已保存考场座位与备注"
                )
            }
            ClassAutomationManager.scheduleNextExamReminder(getApplication())
        }
    }

    fun deleteManualExam(examId: String) {
        viewModelScope.launch {
            val updated = withContext(Dispatchers.IO) { examRepository.deleteExam(examId) }
            _uiState.update {
                it.copy(
                    exams = updated,
                    snackbarMessage = "已删除该手动考试"
                )
            }
            ClassAutomationManager.scheduleNextExamReminder(getApplication())
            WidgetRefreshScheduler.refreshNowAndScheduleNext(getApplication())
        }
    }

    private fun wipeAccountDataInMemoryAndDisk(preserveCasCookies: Boolean = false) {
        if (preserveCasCookies) {
            syncClient.clearNonCasSession()
        } else {
            syncClient.clearInMemorySession()
        }
        utilityClient.clearInMemorySession()
        credentialStore.clearWebVpnSession()
        utilityRepository.clear()
        examRepository.clear()
        gradeRepository.clear()
        appPreferences.customDormLabel = ""
        appPreferences.selectedDormRoomId = ""
        SyncDiagnosticLog.clear()
    }

    fun saveAccountAndSync(username: String, password: String) {
        val cleanUser = username.trim()
        val existing = credentialStore.getCredentials()

        if (cleanUser.isEmpty()) {
            _uiState.update { it.copy(snackbarMessage = "请填写学号。") }
            return
        }
        if (password.isEmpty()) {
            if (cleanUser == existing.username && existing.hasActiveToken) {
                syncNow()
            } else {
                _uiState.update { it.copy(snackbarMessage = "请输入密码以换取登录凭证（本机不会保存密码）。") }
            }
            return
        }

        val isSwitchingAccount = existing.username.isNotBlank() && cleanUser != existing.username
        if (isSwitchingAccount) {
            wipeAccountDataInMemoryAndDisk()
        } else {
            syncClient.clearInMemorySession()
            utilityClient.clearInMemorySession()
        }

        viewModelScope.launch {
            _uiState.update {
                it.copy(
                    isSyncing = true,
                    syncProgress = "正在换取登录凭证…",
                    utility = if (isSwitchingAccount) UtilitySnapshot() else it.utility,
                    exams = if (isSwitchingAccount) ExamSnapshot() else it.exams,
                    grades = if (isSwitchingAccount) GradeSnapshot() else it.grades,
                    customDormLabel = if (isSwitchingAccount) "" else it.customDormLabel,
                    selectedDormRoomId = if (isSwitchingAccount) "" else it.selectedDormRoomId
                )
            }
            val result = syncClient.loginWithPasswordAndSync(cleanUser, password) { progress ->
                _uiState.update { it.copy(syncProgress = progress) }
            }
            when (result) {
                is SyncResult.Success -> {
                    appPreferences.lastAutoSyncMillis = System.currentTimeMillis()
                    _uiState.update {
                        it.copy(
                            cached = result.schedule,
                            credentials = credentialStore.getCredentials(),
                            isSyncing = false,
                            syncProgress = "",
                            isOfflineMode = false,
                            hasManualSemesterStartOverride = repository.hasSemesterStartOverride(),
                            snackbarMessage = result.note ?: "已保存登录凭证并同步课表（${result.schedule.schedule.courses.size} 组课程）。"
                        )
                    }
                    pushMyScheduleSilentlyIfEnabled(result.schedule.rawJson)
                    refreshUtilityBalances(silent = true)
                    refreshAcademic(silent = true)
                    WidgetRefreshScheduler.refreshNowAndScheduleNext(getApplication())
                }
                is SyncResult.Failure -> {
                    _uiState.update {
                        it.copy(
                            credentials = credentialStore.getCredentials(),
                            isSyncing = false,
                            syncProgress = "",
                            snackbarMessage = result.message
                        )
                    }
                }
            }
        }
    }

    fun sendSmsCode(mobile: String) {
        val cleanMobile = mobile.trim()
        if (cleanMobile.length != 11 || !cleanMobile.all { it.isDigit() }) {
            _uiState.update { it.copy(snackbarMessage = "请输入有效的 11 位手机号。") }
            return
        }
        if (_uiState.value.isSendingSms || _uiState.value.smsCooldownSeconds > 0) return

        viewModelScope.launch {
            _uiState.update { it.copy(isSendingSms = true) }
            val result = syncClient.requestSmsCode(cleanMobile)
            result.onSuccess { nonce ->
                smsNonce = nonce
                _uiState.update {
                    it.copy(
                        isSendingSms = false,
                        snackbarMessage = "短信验证码已发送，请注意查收。"
                    )
                }
                startSmsCountdown()
            }.onFailure { err ->
                _uiState.update {
                    it.copy(
                        isSendingSms = false,
                        snackbarMessage = "发送验证码失败：${err.message ?: "请检查网络"}"
                    )
                }
            }
        }
    }

    private fun startSmsCountdown() {
        smsCountdownJob?.cancel()
        smsCountdownJob = viewModelScope.launch {
            for (sec in 60 downTo 1) {
                _uiState.update { it.copy(smsCooldownSeconds = sec) }
                delay(1000L)
            }
            _uiState.update { it.copy(smsCooldownSeconds = 0) }
        }
    }

    fun loginWithSmsAndSync(mobile: String, smsCode: String) {
        if (_uiState.value.isSyncing) return
        val cleanMobile = mobile.trim()
        val cleanCode = smsCode.trim()
        if (cleanMobile.length != 11) {
            _uiState.update { it.copy(snackbarMessage = "请输入有效的 11 位手机号。") }
            return
        }
        if (cleanCode.isBlank() || smsNonce.isBlank()) {
            _uiState.update { it.copy(snackbarMessage = "请先获取验证码并输入收到的短信验证码。") }
            return
        }
        val existingMobile = credentialStore.getCredentials().mobile
        val isSwitchingMobile = existingMobile.isNotBlank() && cleanMobile != existingMobile
        if (isSwitchingMobile) {
            wipeAccountDataInMemoryAndDisk(preserveCasCookies = true)
        } else {
            // Preserve CAS (hscas.hstc.edu.cn) cookies obtained during smsInit -> smsSend!
            syncClient.clearNonCasSession()
            utilityClient.clearInMemorySession()
        }

        viewModelScope.launch {
            _uiState.update {
                it.copy(
                    isSyncing = true,
                    syncProgress = "正在校验验证码…",
                    utility = if (isSwitchingMobile) UtilitySnapshot() else it.utility,
                    exams = if (isSwitchingMobile) ExamSnapshot() else it.exams,
                    grades = if (isSwitchingMobile) GradeSnapshot() else it.grades
                )
            }
            val result = syncClient.loginWithSmsCode(cleanMobile, cleanCode, smsNonce) { stage ->
                _uiState.update { it.copy(syncProgress = stage) }
            }
            when (result) {
                is SyncResult.Success -> {
                    smsNonce = ""
                    appPreferences.lastAutoSyncMillis = System.currentTimeMillis()
                    val msg = result.note
                        ?: "登录并同步成功：已缓存 ${result.schedule.schedule.courses.size} 组课程。"
                    _uiState.update {
                        it.copy(
                            cached = result.schedule,
                            credentials = credentialStore.getCredentials(),
                            hasManualSemesterStartOverride = repository.hasSemesterStartOverride(),
                            isOfflineMode = false,
                            isSyncing = false,
                            syncProgress = "",
                            snackbarMessage = msg
                        )
                    }
                    WidgetRefreshScheduler.refreshNowAndScheduleNext(getApplication())
                }
                is SyncResult.Failure -> {
                    if (result.code == "session_reset") {
                        smsNonce = ""
                        smsCountdownJob?.cancel()
                    }
                    _uiState.update {
                        it.copy(
                            isOfflineMode = result.code in NETWORK_FAILURE_CODES,
                            isSyncing = false,
                            syncProgress = "",
                            smsCooldownSeconds = if (result.code == "session_reset") 0 else it.smsCooldownSeconds,
                            snackbarMessage = "登录未完成：${result.message}"
                        )
                    }
                }
            }
        }
    }

    /**
     * Silent foreground startup sync (>20 min cooldown):
     * - Never blocks local cache UI.
     * - On external network failure, silently switches status indicator to "离线模式" with NO popup/snackbar.
     * - Automatically falls back to remoteJsonUrl if configured.
     */
    /** Awaits bidirectional sync (push own slot + pull partner slot) before unified widget redraw. */
    private suspend fun pullPartnerSyncAwait() {
        val syncId = appPreferences.partnerSyncId.ifBlank { credentialStore.myShareSyncId }
        if (syncId.isBlank()) return
        val deviceId = appPreferences.getOrCreateDeviceId()
        if (appPreferences.autoShareMyScheduleEnabled || appPreferences.partnerBidirectionalShare) {
            ScheduleShareClient.pushSyncSchedule(
                syncId = syncId,
                writeToken = credentialStore.myShareWriteToken,
                rawJson = _uiState.value.cached.rawJson,
                configuredBaseUrl = appPreferences.shareApiBaseUrl,
                deviceId = deviceId
            )
        }
        pollPairedSyncStatusOnce()
    }

    fun triggerSilentStartupSyncIfNeeded() {
        if (_uiState.value.isSyncing) return
        val hasCampus = credentialStore.getCredentials().isConfigured && !credentialStore.authBlocked
        val remoteUrl = appPreferences.remoteJsonUrl
        val hasPartnerSync = appPreferences.partnerSyncId.isNotBlank() || credentialStore.myShareSyncId.isNotBlank()
        if (!hasCampus && remoteUrl.isBlank()) {
            if (hasPartnerSync) {
                viewModelScope.launch {
                    pullPartnerSyncAwait()
                    WidgetRefreshScheduler.refreshNowAndScheduleNext(getApplication())
                }
            }
            return
        }

        val lastSync = maxOf(
            appPreferences.lastAutoSyncMillis,
            _uiState.value.cached.schedule.lastSyncTimeMillis
        )
        val elapsed = System.currentTimeMillis() - lastSync
        if (lastSync > 0L && elapsed < SILENT_SYNC_COOLDOWN_MS) {
            if (hasPartnerSync) {
                viewModelScope.launch {
                    pullPartnerSyncAwait()
                    WidgetRefreshScheduler.refreshNowAndScheduleNext(getApplication())
                }
            }
            return
        }

        viewModelScope.launch {
            var result: SyncResult = if (hasCampus) {
                syncClient.synchronize(manual = false)
            } else {
                syncClient.fetchRemoteJson(remoteUrl)
            }

            if (result is SyncResult.Failure && hasCampus && remoteUrl.isNotBlank() && result.code in NETWORK_FAILURE_CODES) {
                result = syncClient.fetchRemoteJson(remoteUrl)
            }

            when (result) {
                is SyncResult.Success -> {
                    appPreferences.lastAutoSyncMillis = System.currentTimeMillis()
                    _uiState.update {
                        it.copy(
                            cached = result.schedule,
                            hasManualSemesterStartOverride = repository.hasSemesterStartOverride(),
                            isOfflineMode = false
                        )
                    }
                    pushMyScheduleSilentlyIfEnabled(result.schedule.rawJson)
                    pullPartnerSyncAwait()
                    refreshUtilityBalances(silent = true)
                    refreshAcademic(silent = true)
                    WidgetRefreshScheduler.refreshNowAndScheduleNext(getApplication())
                }
                is SyncResult.Failure -> {
                    pullPartnerSyncAwait()
                    if (result.code in NETWORK_FAILURE_CODES) {
                        _uiState.update { it.copy(isOfflineMode = true) }
                    }
                    WidgetRefreshScheduler.refreshNowAndScheduleNext(getApplication())
                }
            }
        }
    }

    fun syncNow() {
        if (_uiState.value.isSyncing) return
        val hasCampus = credentialStore.getCredentials().isConfigured
        val remoteUrl = appPreferences.remoteJsonUrl
        if (!hasCampus && remoteUrl.isBlank()) {
            _uiState.update { it.copy(snackbarMessage = "请先在「设置」中配置校内账号或远程 JSON 订阅链接。") }
            return
        }
        viewModelScope.launch {
            _uiState.update { it.copy(isSyncing = true, syncProgress = "正在同步课表…") }
            var result: SyncResult = if (hasCampus) {
                syncClient.synchronize(manual = true) { stage ->
                    _uiState.update { it.copy(syncProgress = stage) }
                }
            } else {
                syncClient.fetchRemoteJson(remoteUrl)
            }

            if (result is SyncResult.Failure && hasCampus && remoteUrl.isNotBlank() && result.code in NETWORK_FAILURE_CODES) {
                _uiState.update { it.copy(syncProgress = "校内接口不可达，尝试远程订阅…") }
                result = syncClient.fetchRemoteJson(remoteUrl)
            }

            when (result) {
                is SyncResult.Success -> {
                    appPreferences.lastAutoSyncMillis = System.currentTimeMillis()
                    val msg = result.note
                        ?: "同步完成：已缓存 ${result.schedule.schedule.courses.size} 组课程（首周周一 ${result.schedule.schedule.semesterStart}）。"
                    _uiState.update {
                        it.copy(
                            cached = result.schedule,
                            hasManualSemesterStartOverride = repository.hasSemesterStartOverride(),
                            isOfflineMode = false,
                            isSyncing = false,
                            syncProgress = "",
                            snackbarMessage = msg
                        )
                    }
                    pushMyScheduleSilentlyIfEnabled(result.schedule.rawJson)
                    pullPartnerSyncAwait()
                    refreshUtilityBalances(silent = true)
                    refreshAcademic(silent = true)
                    WidgetRefreshScheduler.refreshNowAndScheduleNext(getApplication())
                }
                is SyncResult.Failure -> {
                    val isOffline = result.code in NETWORK_FAILURE_CODES
                    _uiState.update {
                        it.copy(
                            isOfflineMode = isOffline,
                            isSyncing = false,
                            syncProgress = "",
                            snackbarMessage = if (isOffline) {
                                "当前处于离线模式，已保留本地课表缓存。"
                            } else {
                                "同步未完成：${result.message}"
                            }
                        )
                    }
                }
            }
        }
    }

    fun clearCredentialsAndCache() {
        viewModelScope.launch {
            val empty = withContext(Dispatchers.IO) {
                wipeAccountDataInMemoryAndDisk()
                credentialStore.clearAll()
                appPreferences.clearSyncOverride()
                repository.clearUserCache()
                repository.loadEmptySchedule()
            }
            _uiState.update {
                it.copy(
                    cached = empty,
                    utility = UtilitySnapshot(),
                    exams = ExamSnapshot(),
                    grades = GradeSnapshot(),
                    customDormLabel = "",
                    selectedDormRoomId = "",
                    credentials = credentialStore.getCredentials(),
                    hasManualSemesterStartOverride = false,
                    isOfflineMode = false,
                    snackbarMessage = "已清除加密凭证与本地缓存（课程备注已独立保留）。"
                )
            }
            ClassAutomationManager.scheduleNextExamReminder(getApplication())
            WidgetRefreshScheduler.refreshNowAndScheduleNext(getApplication())
        }
    }

    fun setUtilityLowAlertEnabled(enabled: Boolean) {
        appPreferences.utilityLowAlertEnabled = enabled
        _uiState.update { it.copy(utilityLowAlertEnabled = enabled) }
        if (enabled) {
            ClassAutomationManager.checkAndNotifyLowUtilityBalance(getApplication(), _uiState.value.utility)
        }
    }

    fun setUtilityLowThreshold(threshold: Float) {
        appPreferences.utilityLowThreshold = threshold
        appPreferences.lastUtilityAlertMillis = 0L
        _uiState.update { it.copy(utilityLowThreshold = threshold) }
        ClassAutomationManager.checkAndNotifyLowUtilityBalance(getApplication(), _uiState.value.utility)
    }

    fun refreshUtilityBalances(silent: Boolean = false) {
        if (_uiState.value.isRefreshingUtility) return
        if (!credentialStore.getCredentials().isConfigured) {
            if (!silent) {
                _uiState.update { it.copy(snackbarMessage = "请先在「设置 → 校园账号」中登录。") }
            }
            return
        }
        viewModelScope.launch {
            _uiState.update { it.copy(isRefreshingUtility = true) }
            val result = utilityClient.fetchAndCache()
            result.onSuccess { snapshot ->
                _uiState.update {
                    it.copy(
                        utility = snapshot,
                        isRefreshingUtility = false,
                        snackbarMessage = if (silent) it.snackbarMessage else "宿舍水电与网费已更新。"
                    )
                }
                ClassAutomationManager.checkAndNotifyLowUtilityBalance(getApplication(), snapshot)
                WidgetRefreshScheduler.updateAllWidgets(getApplication())
            }.onFailure { err ->
                _uiState.update {
                    it.copy(
                        isRefreshingUtility = false,
                        snackbarMessage = if (silent) it.snackbarMessage else (err.message ?: "刷新宿舍水电失败。")
                    )
                }
            }
        }
    }

    fun refreshWidgetManually() {
        viewModelScope.launch {
            WidgetRefreshScheduler.refreshNowAndScheduleNext(getApplication())
            _uiState.update { it.copy(snackbarMessage = "已触发全部桌面小组件离线重绘。") }
        }
    }

    companion object {
        const val ACCOUNT_AVATAR_FILE = "account_avatar.jpg"
        private const val SILENT_SYNC_COOLDOWN_MS = 20 * 60 * 1000L
        private val NETWORK_FAILURE_CODES = setOf("offline", "timeout", "dns", "tls", "redirect", "gateway")
    }
}
