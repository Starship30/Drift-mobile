import { curves } from '@kit.ArkUI';
import { common, ConfigurationConstant } from '@kit.AbilityKit';
import { pasteboard } from '@kit.BasicServicesKit';
import {
  buildCourseKey,
  CourseItem,
  CourseNoteEntry,
  createDefaultAppConfig,
  createEmptyLifeData,
  createEmptyPartnerScheduleData,
  createEmptyScheduleData,
  DEFAULT_SECTION_TIMES,
  DriftAppConfig,
  DriftSyncResult,
  ExamItem,
  LifeOverviewData,
  ScheduleData,
  ScheduleOverride,
  SectionTime,
  SemesterConfig
} from '../model/ScheduleModels';
import { ScheduleStore } from '../store/ScheduleStore';
import { CredentialStore } from '../store/CredentialStore';
import {
  DriftApiService,
  generateSyncCode8,
  generateWriteTokenHex
} from '../service/DriftApiService';
import {
  AcademicSyncOutcome,
  SchoolSyncClient,
  SchoolSyncOutcome
} from '../service/SchoolSyncClient';
import {
  UtilitySyncClient,
  UtilitySyncOutcome
} from '../service/UtilitySyncClient';
import { LiquidGlassModifier, LiquidGlassVariant } from '../components/LiquidGlassModifier';
import { CampusLoginSheet } from '../components/CampusLoginSheet';
import { DormPickerSheet } from '../components/DormPickerSheet';
import { AddExamSheet } from '../components/AddExamSheet';
import { AddCustomCourseSheet } from '../components/AddCustomCourseSheet';
import { ScheduleView } from '../views/ScheduleView';
import { LifeView } from '../views/LifeView';
import { ExamsView } from '../views/ExamsView';
import { SettingsView } from '../views/SettingsView';

interface BottomTabItem {
  index: number;
  label: string;
  icon: Resource;
}

const BOTTOM_TABS: BottomTabItem[] = [
  { index: 0, label: '课表', icon: $r('sys.symbol.calendar') },
  { index: 1, label: '生活', icon: $r('sys.symbol.bolt_fill') },
  { index: 2, label: '学业', icon: $r('sys.symbol.book') },
  { index: 3, label: '设置', icon: $r('sys.symbol.gearshape') }
];

@Entry
@Component
struct Index {
  @StorageProp('topSafeHeight') topSafeHeight: number = 0;
  @StorageProp('bottomSafeHeight') bottomSafeHeight: number = 0;

  @State currentTabIndex: number = 0;
  @State mySchedule: ScheduleData = createEmptyScheduleData();
  @State partnerSchedule: ScheduleData = createEmptyPartnerScheduleData();
  @State lifeData: LifeOverviewData = createEmptyLifeData();
  @State appConfig: DriftAppConfig = createDefaultAppConfig();

  @State isLoggedIn: boolean = false;
  @State showLoginSheet: boolean = false;
  @State showDormPickerSheet: boolean = false;
  @State showAddExamSheet: boolean = false;
  @State showAddCustomCourseSheet: boolean = false;
  @State customCourseTargetWeek: number = 1;
  @State hasCustomDorm: boolean = false;
  @State scheduleOverrides: ScheduleOverride[] = [];
  @State courseNotes: CourseNoteEntry[] = [];
  @State customSectionTimes: SectionTime[] = DEFAULT_SECTION_TIMES;
  @State isSyncingSchedule: boolean = false;
  @State isSyncingAcademic: boolean = false;
  @State isSyncingUtility: boolean = false;
  @State isSyncingPartner: boolean = false;

  @State scheduleBannerText: string = '';
  @State academicStatusText: string = '';
  @State utilityStatusText: string = '';
  @State settingsStatusText: string = '';

  // 底部胶囊滑动遮罩与弹簧手势状态
  @State tabItemWidth: number = 78;
  @State isDraggingTab: boolean = false;
  @State isPressingTab: boolean = false;
  @State tabDragStartX: number = 0;
  @State tabDragCurrentX: number = 0;
  @State hoveredTabIndex: number = 0;

  private tabsController: TabsController = new TabsController();
  private store: ScheduleStore = ScheduleStore.getInstance();
  private credStore: CredentialStore = CredentialStore.getInstance();
  private apiService: DriftApiService = DriftApiService.getInstance();
  private schoolClient: SchoolSyncClient = SchoolSyncClient.getInstance();
  private utilityClient: UtilitySyncClient = UtilitySyncClient.getInstance();

  aboutToAppear(): void {
    try {
      const hostContext = this.getUIContext().getHostContext();
      this.store.init(hostContext);
      this.credStore.init(hostContext);
    } catch (err) {
      // Previewer 环境下静默降级为内存与内置 Mock 数据
    }

    const loadedConfig: DriftAppConfig = this.store.getConfig();
    const creds = this.credStore.getCredentials();
    this.isLoggedIn = this.credStore.isLoggedIn();

    if (this.isLoggedIn && creds.username.length > 0) {
      loadedConfig.studentAccount = creds.username;
      loadedConfig.studentName = creds.studentName;
    }

    this.appConfig = loadedConfig;
    this.hasCustomDorm = creds.selectedDormRoomId.trim().length > 0;
    this.applyAppearanceMode(loadedConfig.appearanceMode);
    this.mySchedule = this.store.loadCachedSchedule();
    this.partnerSchedule = this.store.loadPartnerSchedule();
    this.lifeData = this.store.loadUtilityCache();
    this.scheduleOverrides = this.store.loadOverrides();
    this.courseNotes = this.store.loadCourseNotes();
    this.customSectionTimes = this.store.loadCustomSectionTimes();
  }

  private getBottomContentInset(): number {
    return this.bottomSafeHeight + 104;
  }

  private getTabPillTranslateX(): number {
    if (this.isDraggingTab) {
      return this.tabDragCurrentX;
    }
    return this.currentTabIndex * this.tabItemWidth;
  }

  private getTabSpringAnim(): AnimateParam {
    if (this.isDraggingTab) {
      const immediate: AnimateParam = { duration: 0 };
      return immediate;
    }
    const springParam: AnimateParam = {
      curve: curves.springMotion(0.32, 0.82)
    };
    return springParam;
  }

  private cloneAppConfig(): DriftAppConfig {
    const copy: DriftAppConfig = {
      pairCode: this.appConfig.pairCode,
      deviceId: this.appConfig.deviceId,
      lastSyncAt: this.appConfig.lastSyncAt,
      autoSync: this.appConfig.autoSync,
      showWeekend: this.appConfig.showWeekend,
      liquidGlassEnabled: this.appConfig.liquidGlassEnabled,
      customBackgroundUri: this.appConfig.customBackgroundUri,
      backgroundOverlayOpacity: this.appConfig.backgroundOverlayOpacity,
      backgroundBlurRadius: this.appConfig.backgroundBlurRadius,
      widgetOverlayOpacity: this.appConfig.widgetOverlayOpacity,
      widgetBlurRadius: this.appConfig.widgetBlurRadius,
      widgetTransparentEnabled: this.appConfig.widgetTransparentEnabled ?? true,
      widgetBgOpacity: this.appConfig.widgetBgOpacity ?? 0.62,
      courseColorTheme: this.appConfig.courseColorTheme,
      appearanceMode: this.appConfig.appearanceMode,
      classReminderEnabled: this.appConfig.classReminderEnabled,
      reminderMinutesBefore: this.appConfig.reminderMinutesBefore,
      examReminderEnabled: this.appConfig.examReminderEnabled,
      utilityLowBalanceAlert: this.appConfig.utilityLowBalanceAlert,
      elecAlertThreshold: this.appConfig.elecAlertThreshold,
      waterAlertThreshold: this.appConfig.waterAlertThreshold,
      partnerPairCode: this.appConfig.partnerPairCode,
      partnerName: this.appConfig.partnerName,
      customRelayUrl: this.appConfig.customRelayUrl,
      studentAccount: this.appConfig.studentAccount,
      studentName: this.appConfig.studentName,
      schoolName: this.appConfig.schoolName
    };
    return copy;
  }

  private applyAppearanceMode(mode: string): void {
    try {
      const hostContext = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const appCtx = hostContext.getApplicationContext();
      if (mode === 'dark') {
        appCtx.setColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_DARK);
      } else if (mode === 'light') {
        appCtx.setColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT);
      } else {
        appCtx.setColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET);
      }
    } catch (_err) {
      // Previewer 环境下静默忽略
    }
  }

  private async handleSaveConfig(updated: DriftAppConfig): Promise<void> {
    const modeChanged: boolean = updated.appearanceMode !== this.appConfig.appearanceMode;
    this.appConfig = updated;
    await this.store.saveConfig(updated);
    if (modeChanged) {
      this.applyAppearanceMode(updated.appearanceMode);
    }
  }

  private handleUpdateSemesterStart(newDate: string): void {
    const oldSem: SemesterConfig = this.mySchedule.semester;
    const nextSem: SemesterConfig = {
      semesterId: oldSem.semesterId,
      semesterCode: oldSem.semesterCode,
      semesterName: oldSem.semesterName,
      startDate: newDate,
      endDate: oldSem.endDate,
      totalWeeks: oldSem.totalWeeks,
      sectionsPerDay: oldSem.sectionsPerDay,
      sectionTimes: oldSem.sectionTimes,
      sectionTimeRanges: oldSem.sectionTimeRanges
    };
    const nextSchedule: ScheduleData = {
      version: this.mySchedule.version,
      updatedAt: Date.now(),
      semester: nextSem,
      courses: this.mySchedule.courses,
      exams: this.mySchedule.exams,
      grades: this.mySchedule.grades,
      isMock: this.mySchedule.isMock
    };
    this.mySchedule = nextSchedule;
    this.store.saveScheduleCache(nextSchedule);
  }

  /**
   * 校园账号登录成功后：立即更新课表、刷新用户信息，并在后台同步考试/成绩与宿舍水电
   */
  private async handleCampusLoginSuccess(syncedSchedule: ScheduleData): Promise<void> {
    this.mySchedule = syncedSchedule;
    this.isLoggedIn = true;
    this.showLoginSheet = false;

    const creds = this.credStore.getCredentials();
    const nextCfg: DriftAppConfig = this.cloneAppConfig();
    nextCfg.studentAccount = creds.username;
    nextCfg.studentName = creds.studentName;
    nextCfg.lastSyncAt = Date.now();
    await this.handleSaveConfig(nextCfg);

    this.scheduleBannerText = `已同步 ${syncedSchedule.courses.length} 组课程`;
    this.settingsStatusText = `登录成功：${creds.studentName.length > 0 ? creds.studentName : creds.username}`;
    setTimeout(() => {
      this.scheduleBannerText = '';
    }, 3000);

    // 登录后顺序补齐考试、成绩与宿舍水电网费，避免共享 WebVPN/路由会话并发冲突
    await this.syncAcademicAndUtilitySequentially();
  }

  private async syncAcademicAndUtilitySequentially(): Promise<void> {
    await this.handleRefreshAcademic();
    await this.handleRefreshUtility();
  }

  private async handleFullSyncSchool(): Promise<void> {
    await this.handleRefreshSchedule();
    if (this.credStore.isLoggedIn()) {
      await this.syncAcademicAndUtilitySequentially();
    }
  }

  private handleTabSelected(targetIndex: number): void {
    if (this.currentTabIndex !== targetIndex) {
      this.currentTabIndex = targetIndex;
      this.hoveredTabIndex = targetIndex;
      this.tabsController.changeIndex(targetIndex);
    }
    if (!this.isLoggedIn) {
      return;
    }
    // 切换到生活页或学业页时，若仍为演示数据则自动触发真实同步
    if (targetIndex === 1 && this.lifeData.isMock === true && !this.isSyncingUtility) {
      this.handleRefreshUtility();
    } else if (
      targetIndex === 2 &&
      (this.mySchedule.isMock === true ||
        (this.mySchedule.exams.length === 0 && this.mySchedule.grades.length === 0 && this.academicStatusText.length === 0)) &&
      !this.isSyncingAcademic
    ) {
      this.handleRefreshAcademic();
    }
  }

  private async handleLogoutCampus(): Promise<void> {
    this.credStore.clearAllAuth();
    this.schoolClient.clearSession();
    this.isLoggedIn = false;

    const nextCfg: DriftAppConfig = this.cloneAppConfig();
    nextCfg.studentAccount = '';
    nextCfg.studentName = '';
    await this.handleSaveConfig(nextCfg);
    this.settingsStatusText = '已退出校园账号';
  }

  /**
   * 刷新真实课表（未登录时弹出校园统一认证登录面板）
   */
  private async handleRefreshSchedule(): Promise<void> {
    if (!this.credStore.isLoggedIn()) {
      this.showLoginSheet = true;
      return;
    }
    if (this.isSyncingSchedule) {
      return;
    }

    this.isSyncingSchedule = true;
    this.scheduleBannerText = '正在同步最新课表...';
    this.settingsStatusText = '正在同步整学期课表...';

    const outcome: SchoolSyncOutcome = await this.schoolClient.synchronizeSchedule((stage: string) => {
      this.scheduleBannerText = stage;
      this.settingsStatusText = stage;
    });

    this.isSyncingSchedule = false;
    if (outcome.success && outcome.schedule !== undefined) {
      this.mySchedule = outcome.schedule;
      const nextCfg: DriftAppConfig = this.cloneAppConfig();
      nextCfg.lastSyncAt = Date.now();
      await this.handleSaveConfig(nextCfg);
      this.scheduleBannerText = outcome.message;
      this.settingsStatusText = outcome.message;
      setTimeout(() => {
        this.scheduleBannerText = '';
      }, 3000);
    } else {
      this.scheduleBannerText = outcome.message;
      this.settingsStatusText = outcome.message;
    }

    // 若已绑定搭子同步码，同时静默拉取搭子课表
    if (this.appConfig.partnerPairCode.trim().length === 8) {
      this.handleBindPartnerCode(this.appConfig.partnerPairCode);
    }
  }

  /**
   * 刷新真实考试倒计时与成绩单
   */
  private async handleRefreshAcademic(): Promise<void> {
    if (!this.credStore.isLoggedIn()) {
      this.showLoginSheet = true;
      return;
    }
    if (this.isSyncingAcademic) {
      return;
    }

    this.isSyncingAcademic = true;
    this.academicStatusText = '正在同步考试安排与成绩单...';

    const outcome: AcademicSyncOutcome = await this.schoolClient.synchronizeAcademic((stage: string) => {
      this.academicStatusText = stage;
    });

    this.isSyncingAcademic = false;
    if (outcome.success && outcome.exams !== undefined && outcome.grades !== undefined) {
      const updated: ScheduleData = {
        version: this.mySchedule.version,
        updatedAt: Date.now(),
        semester: this.mySchedule.semester,
        courses: this.mySchedule.courses,
        exams: outcome.exams,
        grades: outcome.grades,
        isMock: false
      };
      this.mySchedule = updated;
      this.academicStatusText = outcome.message;
    } else {
      this.academicStatusText = outcome.message;
    }
  }

  /**
   * 刷新真实智慧能源宿舍水电与 Dr.COM 校园网状态
   */
  private async handleRefreshUtility(forceAfterDormSwitch: boolean = false): Promise<void> {
    if (!this.credStore.isLoggedIn()) {
      this.showLoginSheet = true;
      return;
    }
    if (this.isSyncingUtility && !forceAfterDormSwitch) {
      return;
    }

    this.isSyncingUtility = true;
    if (!forceAfterDormSwitch) {
      this.utilityStatusText = '正在连接智慧能源与校园网...';
      this.settingsStatusText = '正在刷新宿舍水电与校园网...';
    }

    const outcome: UtilitySyncOutcome = await this.utilityClient.fetchAndCache(forceAfterDormSwitch);
    this.isSyncingUtility = false;

    if (outcome.success && outcome.data !== undefined) {
      this.lifeData = outcome.data;
      this.utilityStatusText = outcome.message;
      this.settingsStatusText = outcome.message;
    } else {
      this.utilityStatusText = outcome.message;
      this.settingsStatusText = outcome.message;
    }
  }

  /**
   * 双人课表：生成 6 位分享短码（POST /share）
   */
  private async handleCreateShareCode(): Promise<void> {
    if (this.isSyncingPartner) {
      return;
    }
    this.isSyncingPartner = true;
    this.settingsStatusText = '正在生成 6 位分享短码...';

    const res: DriftSyncResult = await this.apiService.createShareCode(
      this.mySchedule,
      this.appConfig.deviceId,
      this.appConfig.customRelayUrl
    );
    this.isSyncingPartner = false;
    this.settingsStatusText = res.message;

    if (res.success && res.syncCode !== undefined && res.syncCode.length === 8) {
      const nextCfg: DriftAppConfig = this.cloneAppConfig();
      nextCfg.partnerPairCode = res.syncCode;
      await this.handleSaveConfig(nextCfg);
    }
  }

  /**
   * 双人课表：创建并推送 8 位持久同步码（PUT /sync/:syncId）
   */
  private async handlePushPartnerSync(): Promise<void> {
    if (this.isSyncingPartner) {
      return;
    }
    this.isSyncingPartner = true;
    this.settingsStatusText = '正在推送课表至 8 位持久同步通道...';

    const creds = this.credStore.getCredentials();
    let writeToken: string = creds.partnerWriteToken;
    if (writeToken.length < 16) {
      writeToken = generateWriteTokenHex();
      this.credStore.setPartnerWriteToken(writeToken);
    }
    const targetSyncId: string = this.appConfig.partnerPairCode.trim().length === 8
      ? this.appConfig.partnerPairCode.trim().toUpperCase()
      : generateSyncCode8();

    const res: DriftSyncResult = await this.apiService.pushSyncSchedule(
      targetSyncId,
      writeToken,
      this.mySchedule,
      this.appConfig.deviceId,
      this.appConfig.customRelayUrl
    );
    this.isSyncingPartner = false;
    this.settingsStatusText = res.message;

    if (res.success && res.syncCode !== undefined) {
      const nextCfg: DriftAppConfig = this.cloneAppConfig();
      nextCfg.partnerPairCode = res.syncCode;
      nextCfg.lastSyncAt = Date.now();
      await this.handleSaveConfig(nextCfg);
    }
  }

  /**
   * 双人课表：兑换 6 位短码或拉取 8 位同步码导入对方课表
   */
  private async handleBindPartnerCode(code: string): Promise<void> {
    if (this.isSyncingPartner) {
      return;
    }
    const clean: string = code.trim().toUpperCase();
    if (clean.length === 0) {
      const nextCfg: DriftAppConfig = this.cloneAppConfig();
      nextCfg.partnerPairCode = '';
      await this.handleSaveConfig(nextCfg);
      this.settingsStatusText = '已清除搭子同步码';
      return;
    }

    this.isSyncingPartner = true;
    this.settingsStatusText = `正在连接中转服务器同步 ${clean}...`;

    const res: DriftSyncResult = await this.apiService.bindOrPullPartner(
      clean,
      this.mySchedule,
      this.appConfig.deviceId,
      this.appConfig.customRelayUrl
    );
    this.isSyncingPartner = false;
    this.settingsStatusText = res.message;

    if (res.success) {
      if (res.data !== undefined) {
        this.partnerSchedule = res.data;
        this.store.savePartnerScheduleCache(res.data);
      }
      const nextCfg: DriftAppConfig = this.cloneAppConfig();
      nextCfg.partnerPairCode = res.syncCode !== undefined && res.syncCode.length > 0 ? res.syncCode : clean;
      nextCfg.lastSyncAt = Date.now();
      await this.handleSaveConfig(nextCfg);
    }
  }

  @Builder
  private buildLoginSheet() {
    CampusLoginSheet({
      liquidGlassEnabled: this.appConfig.liquidGlassEnabled,
      bottomSafeHeight: Math.max(this.bottomSafeHeight, 20),
      onLoginSuccess: (schedule: ScheduleData) => {
        this.handleCampusLoginSuccess(schedule);
      },
      onClose: () => {
        this.showLoginSheet = false;
      }
    })
  }

  private handleOpenDormPicker(): void {
    if (!this.credStore.isLoggedIn()) {
      this.showLoginSheet = true;
      return;
    }
    this.showDormPickerSheet = true;
  }

  private handleSelectDorm(roomId: string, label: string): void {
    const cleanRoomId: string = roomId.trim();
    const cleanLabel: string = label.trim();
    this.credStore.setDormSelection(cleanRoomId, cleanLabel);
    this.hasCustomDorm = cleanRoomId.length > 0;

    // 对齐 Android saveDormSelection：切换宿舍后立即清空旧表具余额并更新宿舍名，避免旧宿舍数据残留
    const clearedUtility: LifeOverviewData = {
      utility: {
        dormName: cleanLabel.length > 0 ? cleanLabel : '宿舍水电',
        lightRemainKwh: 0,
        lightDailyAvg: 2.5,
        lightEstimatedDays: 0,
        acRemainKwh: 0,
        acDailyAvg: 4.0,
        acEstimatedDays: 0,
        waterRemainTon: 0,
        waterDailyAvg: 0.3,
        waterEstimatedDays: 0,
        hasLightMeter: false,
        hasAcMeter: false,
        hasWaterMeter: false,
        lowBalanceWarning: false,
        updatedAt: '正在查询...'
      },
      network: this.lifeData.network,
      isMock: false
    };
    this.lifeData = clearedUtility;
    this.store.saveUtilityCache(clearedUtility);
    this.utilityStatusText = `已切换至 ${cleanLabel}，正在查询水电与空调余额...`;
    this.settingsStatusText = this.utilityStatusText;
    this.handleRefreshUtility(true);
  }

  private handleResetDormSelection(): void {
    this.credStore.setDormSelection('', '');
    this.hasCustomDorm = false;
    this.utilityStatusText = '已恢复自动识别本人绑定宿舍，正在刷新...';
    this.settingsStatusText = this.utilityStatusText;
    this.handleRefreshUtility(true);
  }

  private handleAddCustomExam(exam: ExamItem): void {
    const nextExams: ExamItem[] = [];
    for (let i = 0; i < this.mySchedule.exams.length; i++) {
      nextExams.push(this.mySchedule.exams[i]);
    }
    nextExams.push(exam);
    const updated: ScheduleData = {
      version: this.mySchedule.version,
      updatedAt: Date.now(),
      semester: this.mySchedule.semester,
      courses: this.mySchedule.courses,
      exams: nextExams,
      grades: this.mySchedule.grades,
      isMock: false
    };
    this.mySchedule = updated;
    this.store.saveScheduleCache(updated);
    this.academicStatusText = `已添加考试：${exam.courseName}`;
  }

  private handleDeleteCustomExam(examId: string): void {
    const nextExams: ExamItem[] = [];
    for (let i = 0; i < this.mySchedule.exams.length; i++) {
      if (this.mySchedule.exams[i].id !== examId) {
        nextExams.push(this.mySchedule.exams[i]);
      }
    }
    const updated: ScheduleData = {
      version: this.mySchedule.version,
      updatedAt: Date.now(),
      semester: this.mySchedule.semester,
      courses: this.mySchedule.courses,
      exams: nextExams,
      grades: this.mySchedule.grades,
      isMock: this.mySchedule.isMock
    };
    this.mySchedule = updated;
    this.store.saveScheduleCache(updated);
    this.academicStatusText = '已删除自定义考试';
  }

  private handleExportScheduleJson(): void {
    try {
      const jsonStr: string = JSON.stringify(this.mySchedule);
      const data: pasteboard.PasteData = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, jsonStr);
      pasteboard.getSystemPasteboard().setDataSync(data);
    } catch (_err) {
      // Previewer 环境下静默降级
    }
  }

  private handleImportScheduleJson(rawJson: string): boolean {
    const trimmed: string = rawJson.trim();
    if (!trimmed.startsWith('{')) {
      return false;
    }
    try {
      const parsed: ScheduleData = JSON.parse(trimmed) as ScheduleData;
      if (parsed.courses === undefined || !Array.isArray(parsed.courses)) {
        return false;
      }
      const imported: ScheduleData = {
        version: parsed.version !== undefined ? parsed.version : 1,
        updatedAt: Date.now(),
        semester: parsed.semester !== undefined ? parsed.semester : this.mySchedule.semester,
        courses: parsed.courses,
        exams: parsed.exams !== undefined && Array.isArray(parsed.exams) ? parsed.exams : this.mySchedule.exams,
        grades: parsed.grades !== undefined && Array.isArray(parsed.grades) ? parsed.grades : this.mySchedule.grades,
        isMock: false
      };
      this.mySchedule = imported;
      this.store.saveScheduleCache(imported);
      return true;
    } catch (_err) {
      return false;
    }
  }

  private handleSaveCourseNote(course: CourseItem, noteText: string): void {
    const key: string = buildCourseKey(course);
    const nextNotes: CourseNoteEntry[] = [];
    for (let i = 0; i < this.courseNotes.length; i++) {
      if (this.courseNotes[i].key !== key) {
        nextNotes.push(this.courseNotes[i]);
      }
    }
    if (noteText.trim().length > 0) {
      nextNotes.push({ key: key, note: noteText.trim() });
    }
    this.courseNotes = nextNotes;
    this.store.saveCourseNotes(nextNotes);
  }

  private handleSkipCourse(course: CourseItem, weekNum: number, scope: string): void {
    const isCustom: boolean = course.isCustom === true || course.id.startsWith('custom_');
    const nextOverrides: ScheduleOverride[] = [];
    if (isCustom) {
      let updated: boolean = false;
      for (let i = 0; i < this.scheduleOverrides.length; i++) {
        const existing: ScheduleOverride = this.scheduleOverrides[i];
        if (existing.id === course.id) {
          const baseWeeks: number[] = existing.weeks !== undefined && existing.weeks.length > 0
            ? existing.weeks
            : course.weeks;
          const remaining: number[] = [];
          for (let wIdx = 0; wIdx < baseWeeks.length; wIdx++) {
            const w: number = baseWeeks[wIdx];
            if (scope === 'singleWeek' && w !== weekNum) {
              remaining.push(w);
            } else if (scope === 'fromWeek' && w < weekNum) {
              remaining.push(w);
            }
          }
          if (remaining.length > 0 && scope !== 'allWeeks') {
            nextOverrides.push({
              id: existing.id,
              type: existing.type,
              courseKey: existing.courseKey,
              scope: remaining.length === 1 ? 'singleWeek' : 'allWeeks',
              targetWeek: remaining.length === 1 ? remaining[0] : existing.targetWeek,
              name: existing.name,
              location: existing.location,
              teacher: existing.teacher,
              dayOfWeek: existing.dayOfWeek,
              startSection: existing.startSection,
              endSection: existing.endSection,
              weeks: remaining,
              colorHex: existing.colorHex
            });
            updated = true;
          }
        } else {
          nextOverrides.push(existing);
        }
      }
      this.scheduleOverrides = nextOverrides;
      this.store.saveOverrides(nextOverrides);
      this.scheduleBannerText = updated
        ? (scope === 'fromWeek' ? `已删除「${course.name}」第 ${weekNum} 周及后续日程` : `已删除「${course.name}」第 ${weekNum} 周日程`)
        : `已删除自定义日程「${course.name}」`;
      setTimeout(() => {
        this.scheduleBannerText = '';
      }, 2500);
      return;
    }

    const key: string = buildCourseKey(course);
    for (let i = 0; i < this.scheduleOverrides.length; i++) {
      nextOverrides.push(this.scheduleOverrides[i]);
    }
    const skipOv: ScheduleOverride = {
      id: `skip_${Date.now()}`,
      type: 'skip',
      courseKey: key,
      scope: scope,
      targetWeek: weekNum
    };
    nextOverrides.push(skipOv);
    this.scheduleOverrides = nextOverrides;
    this.store.saveOverrides(nextOverrides);
    if (scope === 'allWeeks') {
      this.scheduleBannerText = `已隐藏整门课程「${course.name}」`;
    } else if (scope === 'fromWeek') {
      this.scheduleBannerText = `已隐藏「${course.name}」第 ${weekNum} 周及后续周次`;
    } else {
      this.scheduleBannerText = `已将「${course.name}」设为第 ${weekNum} 周停课`;
    }
    setTimeout(() => {
      this.scheduleBannerText = '';
    }, 2500);
  }

  private handleAddCustomCourseOverride(override: ScheduleOverride): void {
    const nextOverrides: ScheduleOverride[] = [];
    for (let i = 0; i < this.scheduleOverrides.length; i++) {
      nextOverrides.push(this.scheduleOverrides[i]);
    }
    nextOverrides.push(override);
    this.scheduleOverrides = nextOverrides;
    this.store.saveOverrides(nextOverrides);
    this.scheduleBannerText = `已添加自定义日程：${override.name ?? ''}`;
    setTimeout(() => {
      this.scheduleBannerText = '';
    }, 2500);
  }

  private handleRemoveOverride(overrideId: string): void {
    const nextOverrides: ScheduleOverride[] = [];
    for (let i = 0; i < this.scheduleOverrides.length; i++) {
      if (this.scheduleOverrides[i].id !== overrideId) {
        nextOverrides.push(this.scheduleOverrides[i]);
      }
    }
    this.scheduleOverrides = nextOverrides;
    this.store.saveOverrides(nextOverrides);
  }

  private handleClearAllOverrides(): void {
    this.scheduleOverrides = [];
    this.store.saveOverrides([]);
  }

  private handleUpdateSectionTime(section: number, startTime: string, endTime: string): void {
    const next: SectionTime[] = [];
    for (let i = 0; i < this.customSectionTimes.length; i++) {
      const s: SectionTime = this.customSectionTimes[i];
      if (s.section === section) {
        next.push({ section: s.section, startTime: startTime, endTime: endTime });
      } else {
        next.push({ section: s.section, startTime: s.startTime, endTime: s.endTime });
      }
    }
    this.customSectionTimes = next;
    this.store.saveCustomSectionTimes(next);
  }

  private handleResetSectionTimes(): void {
    this.customSectionTimes = this.store.resetCustomSectionTimes();
  }

  @Builder
  private buildAddCustomCourseSheet() {
    AddCustomCourseSheet({
      currentWeek: this.customCourseTargetWeek,
      liquidGlassEnabled: this.appConfig.liquidGlassEnabled,
      bottomSafeHeight: Math.max(this.bottomSafeHeight, 20),
      onConfirm: (ov: ScheduleOverride) => {
        this.handleAddCustomCourseOverride(ov);
      },
      onClose: () => {
        this.showAddCustomCourseSheet = false;
      }
    })
  }

  @Builder
  private buildAddExamSheet() {
    AddExamSheet({
      liquidGlassEnabled: this.appConfig.liquidGlassEnabled,
      bottomSafeHeight: Math.max(this.bottomSafeHeight, 20),
      onConfirm: (exam: ExamItem) => {
        this.handleAddCustomExam(exam);
      },
      onClose: () => {
        this.showAddExamSheet = false;
      }
    })
  }

  @Builder
  private buildDormPickerSheet() {
    DormPickerSheet({
      bottomSafeHeight: Math.max(this.bottomSafeHeight, 20),
      currentDormLabel: this.lifeData.utility.dormName,
      onSelectDorm: (roomId: string, label: string) => {
        this.handleSelectDorm(roomId, label);
      },
      onClose: () => {
        this.showDormPickerSheet = false;
      }
    })
  }

  @Builder
  private buildFloatingCapsuleBar() {
    Row() {
      Row() {
        Stack({ alignContent: Alignment.Start }) {
          // 1. 底层：滑动液态玻璃透镜滑块背景
          Column()
            .width(this.tabItemWidth)
            .height('100%')
            .borderRadius(999)
            .backgroundColor($r('app.color.drift_liquid_pill_bg'))
            .border({
              width: 1,
              color: $r('app.color.drift_liquid_pill_border')
            })
            .shadow({
              radius: 10,
              color: $r('app.color.drift_liquid_pill_shadow'),
              offsetX: 0,
              offsetY: 2
            })
            .translate({ x: this.getTabPillTranslateX() })
            .scale({
              x: this.isPressingTab || this.isDraggingTab ? 0.96 : 1.0,
              y: this.isPressingTab || this.isDraggingTab ? 0.94 : 1.0
            })
            .animation(this.getTabSpringAnim())

          // 2. 中层：未选中态灰色图标与文字（全宽常驻）
          Row({ space: 0 }) {
            ForEach(BOTTOM_TABS, (item: BottomTabItem) => {
              Column({ space: 3 }) {
                SymbolGlyph(item.icon)
                  .fontSize(21)
                  .fontColor([$r('app.color.drift_text_secondary')])
                  .renderingStrategy(SymbolRenderingStrategy.SINGLE)

                Text(item.label)
                  .fontSize(10.5)
                  .fontWeight(FontWeight.Medium)
                  .fontColor($r('app.color.drift_text_secondary'))
              }
              .justifyContent(FlexAlign.Center)
              .alignItems(HorizontalAlign.Center)
              .layoutWeight(1)
              .height('100%')
            }, (item: BottomTabItem) => `tab-base-${item.index}`)
          }
          .width('100%')
          .height('100%')
          .hitTestBehavior(HitTestMode.None)

          // 3. 遮罩高亮层：随滑块裁剪窗口移动，内部反向偏移，让被滑块碰到的图标与文字部分实时变蓝
          Stack({ alignContent: Alignment.Start }) {
            Row({ space: 0 }) {
              ForEach(BOTTOM_TABS, (item: BottomTabItem) => {
                Column({ space: 3 }) {
                  SymbolGlyph(item.icon)
                    .fontSize(21)
                    .fontColor([$r('app.color.drift_accent')])
                    .renderingStrategy(SymbolRenderingStrategy.SINGLE)

                  Text(item.label)
                    .fontSize(10.5)
                    .fontWeight(FontWeight.Medium)
                    .fontColor($r('app.color.drift_accent'))
                }
                .justifyContent(FlexAlign.Center)
                .alignItems(HorizontalAlign.Center)
                .width(this.tabItemWidth)
                .height('100%')
              }, (item: BottomTabItem) => `tab-mask-${item.index}`)
            }
            .width(this.tabItemWidth * 4)
            .height('100%')
            .translate({ x: -this.getTabPillTranslateX() })
            .animation(this.getTabSpringAnim())
          }
          .width(this.tabItemWidth)
          .height('100%')
          .borderRadius(999)
          .clip(true)
          .translate({ x: this.getTabPillTranslateX() })
          .animation(this.getTabSpringAnim())
          .hitTestBehavior(HitTestMode.None)

          // 4. 顶层：透明交互层（处理点击与按压反馈）
          Row({ space: 0 }) {
            ForEach(BOTTOM_TABS, (item: BottomTabItem) => {
              Column()
                .layoutWeight(1)
                .height('100%')
                .backgroundColor(Color.Transparent)
                .onTouch((event: TouchEvent) => {
                  if (event.type === TouchType.Down) {
                    this.isPressingTab = true;
                  } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
                    this.isPressingTab = false;
                  }
                })
                .onClick(() => {
                  this.handleTabSelected(item.index);
                })
            }, (item: BottomTabItem) => `tab-hit-${item.index}`)
          }
          .width('100%')
          .height('100%')
          .backgroundColor(Color.Transparent)
        }
        .width('100%')
        .height('100%')
        .onAreaChange((_oldVal: Area, newVal: Area) => {
          const w: number = Number(newVal.width);
          if (!Number.isNaN(w) && w > 0) {
            this.tabItemWidth = w / 4;
          }
        })
        .gesture(
          PanGesture({ direction: PanDirection.Horizontal, distance: 3 })
            .onActionStart(() => {
              this.tabDragStartX = this.currentTabIndex * this.tabItemWidth;
              this.tabDragCurrentX = this.tabDragStartX;
              this.hoveredTabIndex = this.currentTabIndex;
              this.isDraggingTab = true;
            })
            .onActionUpdate((event: GestureEvent) => {
              const maxOffset: number = this.tabItemWidth * 3;
              let nextX: number = this.tabDragStartX + event.offsetX;
              if (nextX < 0) {
                nextX = 0;
              }
              if (nextX > maxOffset) {
                nextX = maxOffset;
              }
              this.tabDragCurrentX = nextX;
              const targetIdx: number = Math.max(0, Math.min(3, Math.round(nextX / this.tabItemWidth)));
              if (targetIdx !== this.hoveredTabIndex) {
                this.hoveredTabIndex = targetIdx;
              }
            })
            .onActionEnd(() => {
              const target: number = this.hoveredTabIndex;
              this.isDraggingTab = false;
              this.isPressingTab = false;
              this.handleTabSelected(target);
            })
            .onActionCancel(() => {
              this.isDraggingTab = false;
              this.isPressingTab = false;
            })
        )
      }
      .width('92%')
      .height(58)
      .padding({ left: 5, right: 5, top: 4, bottom: 4 })
      .attributeModifier(
        new LiquidGlassModifier(this.appConfig.liquidGlassEnabled, LiquidGlassVariant.CAPSULE, 999)
      )
    }
    .justifyContent(FlexAlign.Center)
    .width('100%')
    .padding({ bottom: this.bottomSafeHeight + 10 })
    .hitTestBehavior(HitTestMode.Transparent)
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      // 1. 纯白（浅色）/ 纯黑（深色）全屏沉浸式背景层
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor($r('app.color.drift_page_bg'))
        .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])

      // 2. 预留自定义壁纸与遮罩透明度层
      if (this.appConfig.customBackgroundUri.length > 0) {
        if (this.appConfig.customBackgroundUri !== 'preset_tint') {
          Image(this.appConfig.customBackgroundUri)
            .width('100%')
            .height('100%')
            .objectFit(ImageFit.Cover)
            .blur(this.appConfig.backgroundBlurRadius)
            .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
        }

        Column()
          .width('100%')
          .height('100%')
          .backgroundColor('#000000')
          .opacity(this.appConfig.backgroundOverlayOpacity)
          .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
      }

      // 3. 多 Tab 主内容容器
      Tabs({
        barPosition: BarPosition.End,
        index: this.currentTabIndex,
        controller: this.tabsController
      }) {
        TabContent() {
          ScheduleView({
            mySchedule: this.mySchedule,
            partnerSchedule: this.partnerSchedule,
            appConfig: this.appConfig,
            overrides: this.scheduleOverrides,
            courseNotes: this.courseNotes,
            customSectionTimes: this.customSectionTimes,
            topSafeHeight: this.topSafeHeight,
            bottomInsetHeight: this.getBottomContentInset(),
            syncBannerText: this.scheduleBannerText,
            onRefreshRequest: () => {
              this.handleRefreshSchedule();
            },
            onOpenAddCustomCourse: (currentWeek: number) => {
              this.customCourseTargetWeek = currentWeek;
              this.showAddCustomCourseSheet = true;
            },
            onSaveCourseNote: (course: CourseItem, noteText: string) => {
              this.handleSaveCourseNote(course, noteText);
            },
            onSkipCourse: (course: CourseItem, weekNum: number, scope: string) => {
              this.handleSkipCourse(course, weekNum, scope);
            },
            onDeleteCustomCourse: (courseId: string) => {
              this.handleRemoveOverride(courseId);
            }
          })
        }

        TabContent() {
          LifeView({
            lifeData: this.lifeData,
            topSafeHeight: this.topSafeHeight,
            bottomInsetHeight: this.getBottomContentInset(),
            liquidGlassEnabled: this.appConfig.liquidGlassEnabled,
            isRefreshing: this.isSyncingUtility,
            statusTip: this.utilityStatusText,
            elecAlertThreshold: this.appConfig.elecAlertThreshold,
            waterAlertThreshold: this.appConfig.waterAlertThreshold,
            onRefreshRequest: () => {
              this.handleRefreshUtility();
            },
            onOpenDormPicker: () => {
              this.handleOpenDormPicker();
            }
          })
        }

        TabContent() {
          ExamsView({
            exams: this.mySchedule.exams,
            grades: this.mySchedule.grades,
            topSafeHeight: this.topSafeHeight,
            bottomInsetHeight: this.getBottomContentInset(),
            liquidGlassEnabled: this.appConfig.liquidGlassEnabled,
            isSyncing: this.isSyncingAcademic,
            syncTip: this.academicStatusText,
            isMockData: this.mySchedule.isMock === true,
            onRefreshRequest: () => {
              this.handleRefreshAcademic();
            },
            onOpenAddExam: () => {
              this.showAddExamSheet = true;
            },
            onDeleteExam: (examId: string) => {
              this.handleDeleteCustomExam(examId);
            }
          })
        }

        TabContent() {
          SettingsView({
            config: this.appConfig,
            isLoggedIn: this.isLoggedIn,
            semesterCode: this.mySchedule.semester.semesterCode,
            semesterStartDate: this.mySchedule.semester.startDate,
            courseCount: this.mySchedule.courses.length,
            overrides: this.scheduleOverrides,
            sectionTimes: this.customSectionTimes,
            dormName: this.lifeData.utility.dormName,
            hasCustomDorm: this.hasCustomDorm,
            isSyncing: this.isSyncingSchedule || this.isSyncingPartner || this.isSyncingUtility,
            syncStatusText: this.settingsStatusText,
            topSafeHeight: this.topSafeHeight,
            bottomInsetHeight: this.getBottomContentInset(),
            onOpenCampusLogin: () => {
              this.showLoginSheet = true;
            },
            onFullSyncSchool: () => {
              this.handleFullSyncSchool();
            },
            onLogoutCampus: () => {
              this.handleLogoutCampus();
            },
            onCreateShareCode: () => {
              this.handleCreateShareCode();
            },
            onPushPartnerSync: () => {
              this.handlePushPartnerSync();
            },
            onBindPartnerCode: (code: string) => {
              this.handleBindPartnerCode(code);
            },
            onRefreshUtility: () => {
              this.handleRefreshUtility();
            },
            onOpenDormPicker: () => {
              this.handleOpenDormPicker();
            },
            onResetDormSelection: () => {
              this.handleResetDormSelection();
            },
            onExportScheduleJson: () => {
              this.handleExportScheduleJson();
            },
            onImportScheduleJson: (rawJson: string): boolean => {
              return this.handleImportScheduleJson(rawJson);
            },
            onUpdateSectionTime: (section: number, startTime: string, endTime: string) => {
              this.handleUpdateSectionTime(section, startTime, endTime);
            },
            onResetSectionTimes: () => {
              this.handleResetSectionTimes();
            },
            onRemoveOverride: (overrideId: string) => {
              this.handleRemoveOverride(overrideId);
            },
            onClearAllOverrides: () => {
              this.handleClearAllOverrides();
            },
            onUpdateConfig: (updated: DriftAppConfig) => {
              this.handleSaveConfig(updated);
            },
            onUpdateSemesterStart: (newDate: string) => {
              this.handleUpdateSemesterStart(newDate);
            },
            onClearScheduleCache: () => {
              const empty: ScheduleData = createEmptyScheduleData();
              this.mySchedule = empty;
              this.store.saveScheduleCache(empty);
              this.settingsStatusText = '已清空本地课表缓存';
            }
          })
        }
      }
      .barHeight(0)
      .scrollable(false)
      .width('100%')
      .height('100%')
      .onChange((index: number) => {
        this.currentTabIndex = index;
        this.hoveredTabIndex = index;
        if (this.isLoggedIn) {
          if (index === 1 && this.lifeData.isMock === true && !this.isSyncingUtility) {
            this.handleRefreshUtility();
          } else if (
            index === 2 &&
            (this.mySchedule.isMock === true ||
              (this.mySchedule.exams.length === 0 && this.mySchedule.grades.length === 0 && this.academicStatusText.length === 0)) &&
            !this.isSyncingAcademic
          ) {
            this.handleRefreshAcademic();
          }
        }
      })

      // 4. 底部居中悬浮真·液态玻璃胶囊导航栏
      this.buildFloatingCapsuleBar()

      // 5. 独立半模态锚点：避免在同一组件节点链式挂载两个 bindSheet 导致前者被覆盖
      Column()
        .width(0)
        .height(0)
        .hitTestBehavior(HitTestMode.None)
        .bindSheet($$this.showDormPickerSheet, this.buildDormPickerSheet(), {
          height: SheetSize.FIT_CONTENT,
          dragBar: true,
          showClose: false,
          backgroundColor: Color.Transparent,
          blurStyle: BlurStyle.Regular,
          onDisappear: () => {
            this.showDormPickerSheet = false;
          }
        })

      Column()
        .width(0)
        .height(0)
        .hitTestBehavior(HitTestMode.None)
        .bindSheet($$this.showAddExamSheet, this.buildAddExamSheet(), {
          height: SheetSize.FIT_CONTENT,
          dragBar: true,
          showClose: false,
          backgroundColor: Color.Transparent,
          blurStyle: BlurStyle.Regular,
          onDisappear: () => {
            this.showAddExamSheet = false;
          }
        })

      Column()
        .width(0)
        .height(0)
        .hitTestBehavior(HitTestMode.None)
        .bindSheet($$this.showAddCustomCourseSheet, this.buildAddCustomCourseSheet(), {
          height: SheetSize.FIT_CONTENT,
          dragBar: true,
          showClose: false,
          backgroundColor: Color.Transparent,
          blurStyle: BlurStyle.Regular,
          onDisappear: () => {
            this.showAddCustomCourseSheet = false;
          }
        })
    }
    .width('100%')
    .height('100%')
    .bindSheet($$this.showLoginSheet, this.buildLoginSheet(), {
      height: SheetSize.FIT_CONTENT,
      dragBar: true,
      showClose: false,
      backgroundColor: Color.Transparent,
      blurStyle: BlurStyle.Regular,
      onDisappear: () => {
        this.showLoginSheet = false;
      }
    })
  }
}
