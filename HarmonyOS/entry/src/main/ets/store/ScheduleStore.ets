import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { fileIo } from '@kit.CoreFileKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import {
  CourseNoteEntry,
  createDefaultAppConfig,
  createEmptyLifeData,
  createEmptyPartnerScheduleData,
  createEmptyScheduleData,
  DEFAULT_SECTION_TIMES,
  DriftAppConfig,
  LifeOverviewData,
  ScheduleData,
  ScheduleOverride,
  SectionTime
} from '../model/ScheduleModels';

const DOMAIN = 0x0000;
const TAG = 'DriftScheduleStore';

const PREF_NAME = 'drift_app_preferences';
const KEY_PAIR_CODE = 'pair_code';
const KEY_DEVICE_ID = 'device_id';
const KEY_LAST_SYNC_AT = 'last_sync_at';
const KEY_AUTO_SYNC = 'auto_sync';
const KEY_SHOW_WEEKEND = 'show_weekend';
const KEY_LIQUID_GLASS = 'liquid_glass_enabled';
const KEY_CUSTOM_BG_URI = 'custom_bg_uri';
const KEY_BG_OVERLAY_OPACITY = 'bg_overlay_opacity';
const KEY_CLASS_REMINDER = 'class_reminder_enabled';
const KEY_PARTNER_PAIR_CODE = 'partner_pair_code';
const KEY_PARTNER_NAME = 'partner_name';
const KEY_BG_BLUR_RADIUS = 'bg_blur_radius';
const KEY_WIDGET_OVERLAY = 'widget_overlay_opacity';
const KEY_WIDGET_BLUR = 'widget_blur_radius';
const KEY_WIDGET_TRANSPARENT = 'widget_transparent_enabled';
const KEY_WIDGET_BG_OPACITY = 'widget_bg_opacity';
const KEY_COLOR_THEME = 'course_color_theme';
const KEY_APPEARANCE_MODE = 'appearance_mode';
const KEY_REMINDER_MINS = 'reminder_minutes_before';
const KEY_EXAM_REMINDER = 'exam_reminder_enabled';
const KEY_UTILITY_ALERT = 'utility_low_balance_alert';
const KEY_ELEC_THRESHOLD = 'elec_alert_threshold';
const KEY_WATER_THRESHOLD = 'water_alert_threshold';
const KEY_RELAY_URL = 'custom_relay_url';
const KEY_STUDENT_ACCOUNT = 'student_account';
const KEY_STUDENT_NAME = 'student_name';
const KEY_SCHOOL_NAME = 'school_name';

const SCHEDULE_CACHE_FILENAME = 'drift_schedule_cache.json';
const PARTNER_CACHE_FILENAME = 'drift_partner_schedule_cache.json';
const UTILITY_CACHE_FILENAME = 'drift_utility_cache.json';
const NOTES_CACHE_FILENAME = 'drift_course_notes.json';
const OVERRIDES_CACHE_FILENAME = 'drift_overrides.json';
const CUSTOM_PERIODS_FILENAME = 'custom_periods.json';

function generateDefaultDeviceId(): string {
  const randomPart: string = Math.floor(Math.random() * 1000000).toString(16);
  const timePart: string = Date.now().toString(16);
  return `hm-${timePart}-${randomPart}`;
}

export class ScheduleStore {
  private static instance: ScheduleStore | null = null;
  private pref: preferences.Preferences | null = null;
  private cacheFilePath: string = '';
  private partnerCacheFilePath: string = '';
  private utilityCacheFilePath: string = '';
  private notesCacheFilePath: string = '';
  private overridesCacheFilePath: string = '';
  private customPeriodsFilePath: string = '';
  private initialized: boolean = false;

  private memoryNotes: CourseNoteEntry[] = [];
  private memoryOverrides: ScheduleOverride[] = [];
  private memorySectionTimes: SectionTime[] = DEFAULT_SECTION_TIMES;

  private memoryConfig: DriftAppConfig = createDefaultAppConfig(generateDefaultDeviceId());

  private constructor() {}

  public static getInstance(): ScheduleStore {
    if (ScheduleStore.instance === null) {
      ScheduleStore.instance = new ScheduleStore();
    }
    return ScheduleStore.instance;
  }

  /**
   * 初始化 Preferences 与沙箱缓存路径（Previewer 环境无 Context 时自动降级为内存模式）
   */
  public init(context: common.Context | undefined): void {
    if (this.initialized || context === undefined) {
      return;
    }

    try {
      const options: preferences.Options = { name: PREF_NAME };
      this.pref = preferences.getPreferencesSync(context, options);
      this.cacheFilePath = `${context.filesDir}/${SCHEDULE_CACHE_FILENAME}`;
      this.partnerCacheFilePath = `${context.filesDir}/${PARTNER_CACHE_FILENAME}`;
      this.utilityCacheFilePath = `${context.filesDir}/${UTILITY_CACHE_FILENAME}`;
      this.notesCacheFilePath = `${context.filesDir}/${NOTES_CACHE_FILENAME}`;
      this.overridesCacheFilePath = `${context.filesDir}/${OVERRIDES_CACHE_FILENAME}`;
      this.customPeriodsFilePath = `${context.filesDir}/${CUSTOM_PERIODS_FILENAME}`;
      this.initialized = true;

      // 确保持久化一个稳定的 deviceId
      const existingDeviceId: string = this.readString(KEY_DEVICE_ID, '');
      if (existingDeviceId.length === 0) {
        const generated: string = generateDefaultDeviceId();
        this.memoryConfig.deviceId = generated;
        this.pref.putSync(KEY_DEVICE_ID, generated);
        this.pref.flushSync();
      } else {
        this.memoryConfig.deviceId = existingDeviceId;
      }

      hilog.info(DOMAIN, TAG, 'ScheduleStore initialized. Cache path: %{public}s', this.cacheFilePath);
    } catch (err) {
      const error = err as BusinessError;
      hilog.warn(DOMAIN, TAG, 'ScheduleStore init degraded to memory mode. Code: %{public}d, Msg: %{public}s',
        error.code, error.message);
    }
  }

  private readString(key: string, defaultValue: string): string {
    if (this.pref === null) {
      return defaultValue;
    }
    try {
      const raw: preferences.ValueType = this.pref.getSync(key, defaultValue);
      return typeof raw === 'string' ? raw : defaultValue;
    } catch (err) {
      return defaultValue;
    }
  }

  private readNumber(key: string, defaultValue: number): number {
    if (this.pref === null) {
      return defaultValue;
    }
    try {
      const raw: preferences.ValueType = this.pref.getSync(key, defaultValue);
      return typeof raw === 'number' ? raw : defaultValue;
    } catch (err) {
      return defaultValue;
    }
  }

  private readBoolean(key: string, defaultValue: boolean): boolean {
    if (this.pref === null) {
      return defaultValue;
    }
    try {
      const raw: preferences.ValueType = this.pref.getSync(key, defaultValue);
      return typeof raw === 'boolean' ? raw : defaultValue;
    } catch (err) {
      return defaultValue;
    }
  }

  public getConfig(): DriftAppConfig {
    if (this.pref === null) {
      const copy: DriftAppConfig = {
        pairCode: this.memoryConfig.pairCode,
        deviceId: this.memoryConfig.deviceId,
        lastSyncAt: this.memoryConfig.lastSyncAt,
        autoSync: this.memoryConfig.autoSync,
        showWeekend: this.memoryConfig.showWeekend,
        liquidGlassEnabled: this.memoryConfig.liquidGlassEnabled,
        customBackgroundUri: this.memoryConfig.customBackgroundUri,
        backgroundOverlayOpacity: this.memoryConfig.backgroundOverlayOpacity,
        backgroundBlurRadius: this.memoryConfig.backgroundBlurRadius,
        widgetOverlayOpacity: this.memoryConfig.widgetOverlayOpacity,
        widgetBlurRadius: this.memoryConfig.widgetBlurRadius,
        widgetTransparentEnabled: this.memoryConfig.widgetTransparentEnabled ?? true,
        widgetBgOpacity: this.memoryConfig.widgetBgOpacity ?? 0.62,
        courseColorTheme: this.memoryConfig.courseColorTheme,
        appearanceMode: this.memoryConfig.appearanceMode,
        classReminderEnabled: this.memoryConfig.classReminderEnabled,
        reminderMinutesBefore: this.memoryConfig.reminderMinutesBefore,
        examReminderEnabled: this.memoryConfig.examReminderEnabled,
        utilityLowBalanceAlert: this.memoryConfig.utilityLowBalanceAlert,
        elecAlertThreshold: this.memoryConfig.elecAlertThreshold,
        waterAlertThreshold: this.memoryConfig.waterAlertThreshold,
        partnerPairCode: this.memoryConfig.partnerPairCode,
        partnerName: this.memoryConfig.partnerName,
        customRelayUrl: this.memoryConfig.customRelayUrl,
        studentAccount: this.memoryConfig.studentAccount,
        studentName: this.memoryConfig.studentName,
        schoolName: this.memoryConfig.schoolName
      };
      return copy;
    }

    const config: DriftAppConfig = {
      pairCode: this.readString(KEY_PAIR_CODE, this.memoryConfig.pairCode),
      deviceId: this.readString(KEY_DEVICE_ID, this.memoryConfig.deviceId),
      lastSyncAt: this.readNumber(KEY_LAST_SYNC_AT, this.memoryConfig.lastSyncAt),
      autoSync: this.readBoolean(KEY_AUTO_SYNC, this.memoryConfig.autoSync),
      showWeekend: this.readBoolean(KEY_SHOW_WEEKEND, this.memoryConfig.showWeekend),
      liquidGlassEnabled: this.readBoolean(KEY_LIQUID_GLASS, this.memoryConfig.liquidGlassEnabled),
      customBackgroundUri: this.readString(KEY_CUSTOM_BG_URI, this.memoryConfig.customBackgroundUri),
      backgroundOverlayOpacity: this.readNumber(KEY_BG_OVERLAY_OPACITY, this.memoryConfig.backgroundOverlayOpacity),
      backgroundBlurRadius: this.readNumber(KEY_BG_BLUR_RADIUS, this.memoryConfig.backgroundBlurRadius),
      widgetOverlayOpacity: this.readNumber(KEY_WIDGET_OVERLAY, this.memoryConfig.widgetOverlayOpacity),
      widgetBlurRadius: this.readNumber(KEY_WIDGET_BLUR, this.memoryConfig.widgetBlurRadius),
      widgetTransparentEnabled: this.readBoolean(KEY_WIDGET_TRANSPARENT, this.memoryConfig.widgetTransparentEnabled ?? true),
      widgetBgOpacity: this.readNumber(KEY_WIDGET_BG_OPACITY, this.memoryConfig.widgetBgOpacity ?? 0.62),
      courseColorTheme: this.readString(KEY_COLOR_THEME, this.memoryConfig.courseColorTheme),
      appearanceMode: this.readString(KEY_APPEARANCE_MODE, this.memoryConfig.appearanceMode),
      classReminderEnabled: this.readBoolean(KEY_CLASS_REMINDER, this.memoryConfig.classReminderEnabled),
      reminderMinutesBefore: this.readNumber(KEY_REMINDER_MINS, this.memoryConfig.reminderMinutesBefore),
      examReminderEnabled: this.readBoolean(KEY_EXAM_REMINDER, this.memoryConfig.examReminderEnabled),
      utilityLowBalanceAlert: this.readBoolean(KEY_UTILITY_ALERT, this.memoryConfig.utilityLowBalanceAlert),
      elecAlertThreshold: this.readNumber(KEY_ELEC_THRESHOLD, this.memoryConfig.elecAlertThreshold),
      waterAlertThreshold: this.readNumber(KEY_WATER_THRESHOLD, this.memoryConfig.waterAlertThreshold),
      partnerPairCode: this.readString(KEY_PARTNER_PAIR_CODE, this.memoryConfig.partnerPairCode),
      partnerName: this.readString(KEY_PARTNER_NAME, this.memoryConfig.partnerName),
      customRelayUrl: this.readString(KEY_RELAY_URL, this.memoryConfig.customRelayUrl),
      studentAccount: this.readString(KEY_STUDENT_ACCOUNT, this.memoryConfig.studentAccount),
      studentName: this.readString(KEY_STUDENT_NAME, this.memoryConfig.studentName),
      schoolName: this.readString(KEY_SCHOOL_NAME, this.memoryConfig.schoolName)
    };
    return config;
  }

  public async saveConfig(config: DriftAppConfig): Promise<void> {
    this.memoryConfig = {
      pairCode: config.pairCode,
      deviceId: config.deviceId,
      lastSyncAt: config.lastSyncAt,
      autoSync: config.autoSync,
      showWeekend: config.showWeekend,
      liquidGlassEnabled: config.liquidGlassEnabled,
      customBackgroundUri: config.customBackgroundUri,
      backgroundOverlayOpacity: config.backgroundOverlayOpacity,
      backgroundBlurRadius: config.backgroundBlurRadius,
      widgetOverlayOpacity: config.widgetOverlayOpacity,
      widgetBlurRadius: config.widgetBlurRadius,
      widgetTransparentEnabled: config.widgetTransparentEnabled ?? true,
      widgetBgOpacity: config.widgetBgOpacity ?? 0.62,
      courseColorTheme: config.courseColorTheme,
      appearanceMode: config.appearanceMode,
      classReminderEnabled: config.classReminderEnabled,
      reminderMinutesBefore: config.reminderMinutesBefore,
      examReminderEnabled: config.examReminderEnabled,
      utilityLowBalanceAlert: config.utilityLowBalanceAlert,
      elecAlertThreshold: config.elecAlertThreshold,
      waterAlertThreshold: config.waterAlertThreshold,
      partnerPairCode: config.partnerPairCode,
      partnerName: config.partnerName,
      customRelayUrl: config.customRelayUrl,
      studentAccount: config.studentAccount,
      studentName: config.studentName,
      schoolName: config.schoolName
    };

    if (this.pref === null) {
      return;
    }

    try {
      this.pref.putSync(KEY_PAIR_CODE, config.pairCode);
      this.pref.putSync(KEY_DEVICE_ID, config.deviceId);
      this.pref.putSync(KEY_LAST_SYNC_AT, config.lastSyncAt);
      this.pref.putSync(KEY_AUTO_SYNC, config.autoSync);
      this.pref.putSync(KEY_SHOW_WEEKEND, config.showWeekend);
      this.pref.putSync(KEY_LIQUID_GLASS, config.liquidGlassEnabled);
      this.pref.putSync(KEY_CUSTOM_BG_URI, config.customBackgroundUri);
      this.pref.putSync(KEY_BG_OVERLAY_OPACITY, config.backgroundOverlayOpacity);
      this.pref.putSync(KEY_BG_BLUR_RADIUS, config.backgroundBlurRadius);
      this.pref.putSync(KEY_WIDGET_OVERLAY, config.widgetOverlayOpacity);
      this.pref.putSync(KEY_WIDGET_BLUR, config.widgetBlurRadius);
      this.pref.putSync(KEY_WIDGET_TRANSPARENT, config.widgetTransparentEnabled ?? true);
      this.pref.putSync(KEY_WIDGET_BG_OPACITY, config.widgetBgOpacity ?? 0.62);
      this.pref.putSync(KEY_COLOR_THEME, config.courseColorTheme);
      this.pref.putSync(KEY_APPEARANCE_MODE, config.appearanceMode);
      this.pref.putSync(KEY_CLASS_REMINDER, config.classReminderEnabled);
      this.pref.putSync(KEY_REMINDER_MINS, config.reminderMinutesBefore);
      this.pref.putSync(KEY_EXAM_REMINDER, config.examReminderEnabled);
      this.pref.putSync(KEY_UTILITY_ALERT, config.utilityLowBalanceAlert);
      this.pref.putSync(KEY_ELEC_THRESHOLD, config.elecAlertThreshold);
      this.pref.putSync(KEY_WATER_THRESHOLD, config.waterAlertThreshold);
      this.pref.putSync(KEY_PARTNER_PAIR_CODE, config.partnerPairCode);
      this.pref.putSync(KEY_PARTNER_NAME, config.partnerName);
      this.pref.putSync(KEY_RELAY_URL, config.customRelayUrl);
      this.pref.putSync(KEY_STUDENT_ACCOUNT, config.studentAccount);
      this.pref.putSync(KEY_STUDENT_NAME, config.studentName);
      this.pref.putSync(KEY_SCHOOL_NAME, config.schoolName);
      await this.pref.flush();
    } catch (err) {
      const error = err as BusinessError;
      hilog.error(DOMAIN, TAG, 'Failed to save config. Code: %{public}d, Msg: %{public}s',
        error.code, error.message);
    }
  }

  /**
   * 从沙箱文件读取缓存课表 JSON；若无缓存或读取失败则返回空课表
   */
  public loadCachedSchedule(): ScheduleData {
    if (this.cacheFilePath.length === 0) {
      return createEmptyScheduleData();
    }

    try {
      const exists: boolean = fileIo.accessSync(this.cacheFilePath);
      if (!exists) {
        return createEmptyScheduleData();
      }
      const rawJson: string = fileIo.readTextSync(this.cacheFilePath);
      if (rawJson.trim().length === 0) {
        return createEmptyScheduleData();
      }
      const parsed: ScheduleData = JSON.parse(rawJson) as ScheduleData;
      if (parsed && parsed.semester && Array.isArray(parsed.courses)) {
        return parsed;
      }
    } catch (err) {
      const error = err as BusinessError;
      hilog.error(DOMAIN, TAG, 'Failed to read cached schedule. Code: %{public}d, Msg: %{public}s',
        error.code, error.message);
    }

    return createEmptyScheduleData();
  }

  /**
   * 将课表 JSON 持久化写入沙箱缓存文件
   */
  public saveScheduleCache(data: ScheduleData): boolean {
    return this.writeJsonFile(this.cacheFilePath, JSON.stringify(data));
  }

  public loadPartnerSchedule(): ScheduleData {
    const raw: string = this.readJsonFile(this.partnerCacheFilePath);
    if (raw.length > 0) {
      try {
        const parsed: ScheduleData = JSON.parse(raw) as ScheduleData;
        if (parsed && parsed.semester && Array.isArray(parsed.courses)) {
          return parsed;
        }
      } catch (err) {
        hilog.warn(DOMAIN, TAG, 'Failed to parse partner schedule cache.');
      }
    }
    return createEmptyPartnerScheduleData();
  }

  public savePartnerScheduleCache(data: ScheduleData): boolean {
    return this.writeJsonFile(this.partnerCacheFilePath, JSON.stringify(data));
  }

  public loadUtilityCache(): LifeOverviewData {
    const raw: string = this.readJsonFile(this.utilityCacheFilePath);
    if (raw.length > 0) {
      try {
        const parsed: LifeOverviewData = JSON.parse(raw) as LifeOverviewData;
        if (parsed && parsed.utility && parsed.network) {
          return parsed;
        }
      } catch (err) {
        hilog.warn(DOMAIN, TAG, 'Failed to parse utility cache.');
      }
    }
    return createEmptyLifeData();
  }

  public saveUtilityCache(data: LifeOverviewData): boolean {
    return this.writeJsonFile(this.utilityCacheFilePath, JSON.stringify(data));
  }

  public loadCourseNotes(): CourseNoteEntry[] {
    const raw: string = this.readJsonFile(this.notesCacheFilePath);
    if (raw.length > 0) {
      try {
        const parsed: CourseNoteEntry[] = JSON.parse(raw) as CourseNoteEntry[];
        if (Array.isArray(parsed)) {
          this.memoryNotes = parsed;
          return parsed;
        }
      } catch (_err) {
        hilog.warn(DOMAIN, TAG, 'Failed to parse course notes cache.');
      }
    }
    return this.memoryNotes;
  }

  public saveCourseNotes(notes: CourseNoteEntry[]): boolean {
    this.memoryNotes = notes;
    return this.writeJsonFile(this.notesCacheFilePath, JSON.stringify(notes));
  }

  public loadOverrides(): ScheduleOverride[] {
    const raw: string = this.readJsonFile(this.overridesCacheFilePath);
    if (raw.length > 0) {
      try {
        const parsed: ScheduleOverride[] = JSON.parse(raw) as ScheduleOverride[];
        if (Array.isArray(parsed)) {
          this.memoryOverrides = parsed;
          return parsed;
        }
      } catch (_err) {
        hilog.warn(DOMAIN, TAG, 'Failed to parse overrides cache.');
      }
    }
    return this.memoryOverrides;
  }

  public saveOverrides(overrides: ScheduleOverride[]): boolean {
    this.memoryOverrides = overrides;
    return this.writeJsonFile(this.overridesCacheFilePath, JSON.stringify(overrides));
  }

  public loadCustomSectionTimes(): SectionTime[] {
    const raw: string = this.readJsonFile(this.customPeriodsFilePath);
    if (raw.length > 0) {
      try {
        const parsed: SectionTime[] = JSON.parse(raw) as SectionTime[];
        if (Array.isArray(parsed) && parsed.length > 0) {
          this.memorySectionTimes = parsed;
          return parsed;
        }
      } catch (_err) {
        hilog.warn(DOMAIN, TAG, 'Failed to parse custom periods.');
      }
    }
    return this.memorySectionTimes;
  }

  public saveCustomSectionTimes(times: SectionTime[]): boolean {
    this.memorySectionTimes = times;
    return this.writeJsonFile(this.customPeriodsFilePath, JSON.stringify(times));
  }

  public resetCustomSectionTimes(): SectionTime[] {
    const defaults: SectionTime[] = [];
    for (let i = 0; i < DEFAULT_SECTION_TIMES.length; i++) {
      const s: SectionTime = DEFAULT_SECTION_TIMES[i];
      defaults.push({ section: s.section, startTime: s.startTime, endTime: s.endTime });
    }
    this.saveCustomSectionTimes(defaults);
    return defaults;
  }

  private readJsonFile(path: string): string {
    if (path.length === 0) {
      return '';
    }
    try {
      if (!fileIo.accessSync(path)) {
        return '';
      }
      return fileIo.readTextSync(path).trim();
    } catch (err) {
      return '';
    }
  }

  private writeJsonFile(path: string, jsonContent: string): boolean {
    if (path.length === 0) {
      return false;
    }

    let file: fileIo.File | null = null;
    try {
      file = fileIo.openSync(
        path,
        fileIo.OpenMode.CREATE | fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.TRUNC
      );
      fileIo.writeSync(file.fd, jsonContent);
      return true;
    } catch (err) {
      const error = err as BusinessError;
      hilog.error(DOMAIN, TAG, 'Failed to write cache file. Code: %{public}d, Msg: %{public}s',
        error.code, error.message);
      return false;
    } finally {
      if (file !== null) {
        try {
          fileIo.closeSync(file);
        } catch (closeErr) {
          hilog.warn(DOMAIN, TAG, 'Failed to close cache file.');
        }
      }
    }
  }
}
