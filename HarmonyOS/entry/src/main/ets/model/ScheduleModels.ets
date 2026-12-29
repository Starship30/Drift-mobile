/**
 * Drift 校园课表核心数据模型（严格遵循 ArkTS 静态类型规范）
 * 字段与韩山师范学院教务 HAR 抓包（get-course-tables / get-exam-tasks / get-grades）
 * 及 Android / iOS 端标准 JSON 协议完全对齐。
 */

export interface SectionTime {
  section: number;
  startTime: string;
  endTime: string;
}

export interface SectionTimeRange {
  startSection: number;
  endSection: number;
  startTime: string;
  endTime: string;
}

export interface CourseItem {
  id: string;
  name: string;
  teacher: string;
  location: string;
  /** 星期几：1 = 周一 ... 7 = 周日 */
  dayOfWeek: number;
  /** 开始节次（1-based） */
  startSection: number;
  /** 结束节次（含） */
  endSection: number;
  /** 教务详细界面直接返回的精确上课时间，如 "09:50" */
  startTime?: string;
  /** 教务详细界面直接返回的精确下课时间，如 "11:30" */
  endTime?: string;
  /** 上课周次列表 */
  weeks: number[];
  /** 原始周次描述，如 "1-12,14-17" */
  weekState?: string;
  /** 卡片主题强调色 Hex，如 #38BDF8 */
  colorHex: string;
  /** 课程代码，如 "152g10005" */
  courseCode?: string;
  /** 课程序号，如 "152g10005.48" */
  lessonNo?: string;
  /** 详细教室地址，如 "南（一）区 文科楼 文科楼104" */
  roomAddress?: string;
  /** 教学班人数 */
  studentCount?: number;
  credit?: number;
  note?: string;
  isCustom?: boolean;
}

export interface CourseNoteEntry {
  key: string;
  note: string;
}

export interface ScheduleOverride {
  id: string;
  /** 'skip' | 'custom' | 'modify' */
  type: string;
  /** 课程名|原星期|原起始节 */
  courseKey: string;
  /** 'singleWeek' | 'fromWeek' | 'allWeeks' */
  scope: string;
  targetWeek: number;
  name?: string;
  location?: string;
  teacher?: string;
  dayOfWeek?: number;
  startSection?: number;
  endSection?: number;
  weeks?: number[];
  colorHex?: string;
}

export interface ExamItem {
  id: string;
  courseCode?: string;
  courseName: string;
  /** 考试日期 YYYY-MM-DD */
  date: string;
  timeRange: string;
  location: string;
  seatNumber?: string;
  examType?: string;
  remark?: string;
  finished?: boolean;
  isCustom?: boolean;
}

export interface GradeItem {
  id: string;
  courseCode?: string;
  courseName: string;
  term: string;
  credit: number;
  score: string;
  gpa?: number;
  passed?: boolean;
  courseType?: string;
}

export interface GpaSummary {
  weightedGpa: number;
  totalCredits: number;
  courseCount: number;
  averageScore: number;
}

export interface DormCascadeItem {
  id: string;
  name: string;
}

export interface DormUtilityInfo {
  dormName: string;
  lightRemainKwh: number;
  lightDailyAvg: number;
  lightEstimatedDays: number;
  acRemainKwh: number;
  acDailyAvg: number;
  acEstimatedDays: number;
  waterRemainTon: number;
  waterDailyAvg: number;
  waterEstimatedDays: number;
  hasLightMeter?: boolean;
  hasAcMeter?: boolean;
  hasWaterMeter?: boolean;
  lowBalanceWarning: boolean;
  updatedAt: string;
}

export interface CampusNetworkInfo {
  isOnline: boolean;
  account: string;
  planName: string;
  expireDate: string;
  usedGb: number;
  usedFlowText?: string;
  planLimitGb: number;
  balance: number;
  onlineDevices: number;
  maxOnlineDevices: number;
  updatedAt: string;
}

export interface LifeOverviewData {
  utility: DormUtilityInfo;
  network: CampusNetworkInfo;
  isMock?: boolean;
}

export interface SemesterConfig {
  semesterId?: string;
  semesterCode?: string;
  semesterName: string;
  /** 学期第一周周一日期，格式 YYYY-MM-DD */
  startDate: string;
  endDate?: string;
  totalWeeks: number;
  sectionsPerDay: number;
  sectionTimes: SectionTime[];
  sectionTimeRanges?: SectionTimeRange[];
}

export interface ScheduleData {
  version: number;
  /** 最后更新时间（毫秒时间戳） */
  updatedAt: number;
  semester: SemesterConfig;
  courses: CourseItem[];
  exams: ExamItem[];
  grades: GradeItem[];
  isMock?: boolean;
}

export interface DriftAppConfig {
  pairCode: string;
  deviceId: string;
  lastSyncAt: number;
  autoSync: boolean;
  showWeekend: boolean;
  liquidGlassEnabled: boolean;
  customBackgroundUri: string;
  /** 背景遮罩不透明度 0.0 ~ 0.85 */
  backgroundOverlayOpacity: number;
  backgroundBlurRadius: number;
  widgetOverlayOpacity: number;
  widgetBlurRadius: number;
  widgetTransparentEnabled?: boolean;
  widgetBgOpacity?: number;
  courseColorTheme: string;
  appearanceMode: string;
  classReminderEnabled: boolean;
  reminderMinutesBefore: number;
  examReminderEnabled: boolean;
  utilityLowBalanceAlert: boolean;
  elecAlertThreshold: number;
  waterAlertThreshold: number;
  partnerPairCode: string;
  partnerName: string;
  customRelayUrl: string;
  studentAccount: string;
  studentName: string;
  schoolName: string;
}

export interface DriftSyncResult {
  success: boolean;
  message: string;
  data?: ScheduleData;
  serverTime?: number;
  inviteCode?: string;
  syncCode?: string;
}

export interface WeekDayHeader {
  dayOfWeek: number;
  shortLabel: string;
  dateLabel: string;
  isToday: boolean;
}

/**
 * 韩山师范学院官方 1–12 节作息时间表（与 HAR 抓包及 Android/iOS 完全一致）
 */
export const DEFAULT_SECTION_TIMES: SectionTime[] = [
  { section: 1, startTime: '07:50', endTime: '08:35' },
  { section: 2, startTime: '08:45', endTime: '09:30' },
  { section: 3, startTime: '09:50', endTime: '10:35' },
  { section: 4, startTime: '10:45', endTime: '11:30' },
  { section: 5, startTime: '11:40', endTime: '12:25' },
  { section: 6, startTime: '14:00', endTime: '14:45' },
  { section: 7, startTime: '14:55', endTime: '15:40' },
  { section: 8, startTime: '16:00', endTime: '16:45' },
  { section: 9, startTime: '16:55', endTime: '17:40' },
  { section: 10, startTime: '19:15', endTime: '20:00' },
  { section: 11, startTime: '20:10', endTime: '20:55' },
  { section: 12, startTime: '21:05', endTime: '21:50' }
];

/**
 * 从 HAR 抓包 get-course-tables 提取的标准连堂时间段映射
 */
export const DEFAULT_SECTION_TIME_RANGES: SectionTimeRange[] = [
  { startSection: 1, endSection: 2, startTime: '07:50', endTime: '09:30' },
  { startSection: 3, endSection: 4, startTime: '09:50', endTime: '11:30' },
  { startSection: 6, endSection: 7, startTime: '14:00', endTime: '15:40' },
  { startSection: 6, endSection: 8, startTime: '14:00', endTime: '16:45' },
  { startSection: 8, endSection: 9, startTime: '16:00', endTime: '17:40' },
  { startSection: 10, endSection: 11, startTime: '19:15', endTime: '20:55' }
];

export const COURSE_PALETTE_HEX: string[] = [
  '#007AFF',
  '#34C759',
  '#FF9500',
  '#AF52DE',
  '#FF2D55',
  '#32ADE6',
  '#5856D6',
  '#00C7BE'
];

const WEEK_DAY_LABELS: string[] = ['周一', '周二', '周三', '周四', '周五', '周六', '周日'];

export function pickCourseColor(courseName: string): string {
  let hash: number = 0;
  for (let i = 0; i < courseName.length; i++) {
    hash = ((hash << 5) - hash + courseName.charCodeAt(i)) | 0;
  }
  const idx: number = Math.abs(hash) % COURSE_PALETTE_HEX.length;
  return COURSE_PALETTE_HEX[idx];
}

function getCurrentWeekMondayIso(): string {
  const now: Date = new Date();
  const jsDay: number = now.getDay();
  const diffToMonday: number = jsDay === 0 ? -6 : 1 - jsDay;
  const monday: Date = new Date(now.getFullYear(), now.getMonth(), now.getDate() + diffToMonday);
  const year: string = `${monday.getFullYear()}`;
  const month: string = `${monday.getMonth() + 1}`.padStart(2, '0');
  const day: string = `${monday.getDate()}`.padStart(2, '0');
  return `${year}-${month}-${day}`;
}

export function createEmptyScheduleData(): ScheduleData {
  const mondayIso: string = getCurrentWeekMondayIso();
  const emptySemester: SemesterConfig = {
    semesterId: '',
    semesterCode: '',
    semesterName: '',
    startDate: mondayIso,
    endDate: mondayIso,
    totalWeeks: 20,
    sectionsPerDay: 12,
    sectionTimes: DEFAULT_SECTION_TIMES,
    sectionTimeRanges: DEFAULT_SECTION_TIME_RANGES
  };
  const emptyData: ScheduleData = {
    version: 2,
    updatedAt: 0,
    semester: emptySemester,
    courses: [],
    exams: [],
    grades: [],
    isMock: false
  };
  return emptyData;
}

export function createEmptyPartnerScheduleData(): ScheduleData {
  return createEmptyScheduleData();
}

export function createEmptyLifeData(): LifeOverviewData {
  const utility: DormUtilityInfo = {
    dormName: '',
    lightRemainKwh: 0,
    lightDailyAvg: 0,
    lightEstimatedDays: 0,
    acRemainKwh: 0,
    acDailyAvg: 0,
    acEstimatedDays: 0,
    waterRemainTon: 0,
    waterDailyAvg: 0,
    waterEstimatedDays: 0,
    hasLightMeter: false,
    hasAcMeter: false,
    hasWaterMeter: false,
    lowBalanceWarning: false,
    updatedAt: ''
  };
  const network: CampusNetworkInfo = {
    isOnline: false,
    account: '',
    planName: '未开通套餐',
    expireDate: '--',
    usedGb: 0,
    usedFlowText: '0 GB',
    planLimitGb: 0,
    balance: 0,
    onlineDevices: 0,
    maxOnlineDevices: 0,
    updatedAt: ''
  };
  const overview: LifeOverviewData = {
    utility: utility,
    network: network,
    isMock: false
  };
  return overview;
}

export function parseYmdDate(dateStr: string): Date {
  const clean: string = dateStr.trim().substring(0, 10);
  const parts: string[] = clean.split('-');
  if (parts.length !== 3) {
    return new Date(2026, 8, 7);
  }
  const year: number = Number(parts[0]);
  const month: number = Number(parts[1]);
  const day: number = Number(parts[2]);
  if (Number.isNaN(year) || Number.isNaN(month) || Number.isNaN(day)) {
    return new Date(2026, 8, 7);
  }
  return new Date(year, month - 1, day);
}

export function formatDateYmd(d: Date): string {
  const year: string = `${d.getFullYear()}`;
  const month: string = `${d.getMonth() + 1}`.padStart(2, '0');
  const day: string = `${d.getDate()}`.padStart(2, '0');
  return `${year}-${month}-${day}`;
}

export function alignToMonday(d: Date): Date {
  const jsDay: number = d.getDay(); // 0=Sun..6=Sat
  const offsetToMonday: number = jsDay === 0 ? -6 : 1 - jsDay;
  return new Date(d.getFullYear(), d.getMonth(), d.getDate() + offsetToMonday);
}

export function hasValidExamDate(dateStr: string): boolean {
  const clean: string = dateStr.trim().substring(0, 10);
  const parts: string[] = clean.split('-');
  if (parts.length !== 3) {
    return false;
  }
  const year: number = Number(parts[0]);
  const month: number = Number(parts[1]);
  const day: number = Number(parts[2]);
  if (Number.isNaN(year) || Number.isNaN(month) || Number.isNaN(day)) {
    return false;
  }
  return year >= 2000 && month >= 1 && month <= 12 && day >= 1 && day <= 31;
}

export function getExamDaysRemaining(dateStr: string): number {
  if (!hasValidExamDate(dateStr)) {
    return 9999;
  }
  const examDate: Date = parseYmdDate(dateStr);
  const now: Date = new Date();
  const todayMidnight: Date = new Date(now.getFullYear(), now.getMonth(), now.getDate());
  const diffMs: number = examDate.getTime() - todayMidnight.getTime();
  return Math.ceil(diffMs / 86400000);
}

export function calculateGpaSummary(grades: GradeItem[]): GpaSummary {
  let totalCredits: number = 0;
  let weightedGpaSum: number = 0;
  let scoreSum: number = 0;
  let validScoreCount: number = 0;

  for (let i = 0; i < grades.length; i++) {
    const item: GradeItem = grades[i];
    totalCredits += item.credit;
    if (item.gpa !== undefined) {
      weightedGpaSum += item.gpa * item.credit;
    }
    const numericScore: number = Number(item.score);
    if (!Number.isNaN(numericScore)) {
      scoreSum += numericScore;
      validScoreCount += 1;
    }
  }

  const summary: GpaSummary = {
    weightedGpa: totalCredits > 0 ? weightedGpaSum / totalCredits : 0,
    totalCredits: totalCredits,
    courseCount: grades.length,
    averageScore: validScoreCount > 0 ? scoreSum / validScoreCount : 0
  };
  return summary;
}

export function getCurrentWeekNumber(semester: SemesterConfig): number {
  const startDate: Date = parseYmdDate(semester.startDate);
  const now: Date = new Date();
  const todayMidnight: Date = new Date(now.getFullYear(), now.getMonth(), now.getDate());
  const diffMs: number = todayMidnight.getTime() - startDate.getTime();
  const diffDays: number = Math.floor(diffMs / 86400000);
  const rawWeek: number = Math.floor(diffDays / 7) + 1;

  if (rawWeek < 1) {
    return 1;
  }
  if (rawWeek > semester.totalWeeks) {
    return semester.totalWeeks;
  }
  return rawWeek;
}

export function getWeekDayHeaders(semesterStartDate: string, weekNumber: number): WeekDayHeader[] {
  const baseDate: Date = parseYmdDate(semesterStartDate);
  const now: Date = new Date();
  const todayYear: number = now.getFullYear();
  const todayMonth: number = now.getMonth();
  const todayDate: number = now.getDate();

  const headers: WeekDayHeader[] = [];
  const weekOffsetDays: number = (weekNumber - 1) * 7;

  for (let i = 0; i < 7; i++) {
    const cellDate: Date = new Date(
      baseDate.getFullYear(),
      baseDate.getMonth(),
      baseDate.getDate() + weekOffsetDays + i
    );
    const monthStr: string = `${cellDate.getMonth() + 1}`;
    const dayStr: string = `${cellDate.getDate()}`;
    const isToday: boolean =
      cellDate.getFullYear() === todayYear &&
      cellDate.getMonth() === todayMonth &&
      cellDate.getDate() === todayDate;

    const header: WeekDayHeader = {
      dayOfWeek: i + 1,
      shortLabel: WEEK_DAY_LABELS[i],
      dateLabel: `${monthStr}/${dayStr}`,
      isToday: isToday
    };
    headers.push(header);
  }
  return headers;
}

export function formatWeeksRange(weeks: number[]): string {
  if (weeks.length === 0) {
    return '未安排周次';
  }
  const sorted: number[] = [...weeks].sort((a: number, b: number) => a - b);
  if (sorted.length === 1) {
    return `第 ${sorted[0]} 周`;
  }

  let isContinuous = true;
  let isStepTwo = true;
  for (let i = 1; i < sorted.length; i++) {
    const diff: number = sorted[i] - sorted[i - 1];
    if (diff !== 1) {
      isContinuous = false;
    }
    if (diff !== 2) {
      isStepTwo = false;
    }
  }

  const first: number = sorted[0];
  const last: number = sorted[sorted.length - 1];
  if (isContinuous) {
    return `${first}-${last} 周`;
  }
  if (isStepTwo) {
    const parity: string = first % 2 === 1 ? '单周' : '双周';
    return `${first}-${last} ${parity}`;
  }
  return `${sorted.join(', ')} 周`;
}

/**
 * 优先使用课程本身从教务详细接口提取的精确 startTime / endTime，
 * 其次匹配连堂 sectionTimeRanges，最后回退到单节 sectionTimes。
 */
export function getCourseTimeRange(
  course: CourseItem,
  sectionTimes: SectionTime[],
  sectionTimeRanges?: SectionTimeRange[]
): string {
  if (
    course.startTime !== undefined &&
    course.startTime.length > 0 &&
    course.endTime !== undefined &&
    course.endTime.length > 0
  ) {
    return `${course.startTime}–${course.endTime}`;
  }

  const ranges: SectionTimeRange[] =
    sectionTimeRanges !== undefined && sectionTimeRanges.length > 0
      ? sectionTimeRanges
      : DEFAULT_SECTION_TIME_RANGES;

  for (let i = 0; i < ranges.length; i++) {
    const r: SectionTimeRange = ranges[i];
    if (r.startSection === course.startSection && r.endSection === course.endSection) {
      return `${r.startTime}–${r.endTime}`;
    }
  }

  let startStr: string = `第${course.startSection}节`;
  let endStr: string = `第${course.endSection}节`;
  for (let i = 0; i < sectionTimes.length; i++) {
    const item: SectionTime = sectionTimes[i];
    if (item.section === course.startSection) {
      startStr = item.startTime;
    }
    if (item.section === course.endSection) {
      endStr = item.endTime;
    }
  }
  return `${startStr}–${endStr}`;
}

export function buildCourseKey(course: CourseItem): string {
  return `${course.name}|${course.dayOfWeek}|${course.startSection}`;
}

export function getCourseNote(notes: CourseNoteEntry[], courseKey: string): string {
  for (let i = 0; i < notes.length; i++) {
    if (notes[i].key === courseKey) {
      return notes[i].note;
    }
  }
  return '';
}

export function applyOverridesAndNotesForWeek(
  baseCourses: CourseItem[],
  overrides: ScheduleOverride[],
  notes: CourseNoteEntry[],
  weekNum: number
): CourseItem[] {
  const result: CourseItem[] = [];
  for (let i = 0; i < baseCourses.length; i++) {
    const c: CourseItem = baseCourses[i];
    if (!c.weeks.includes(weekNum)) {
      continue;
    }
    const cKey: string = buildCourseKey(c);
    let skipped: boolean = false;
    for (let j = 0; j < overrides.length; j++) {
      const ov: ScheduleOverride = overrides[j];
      if (ov.type === 'skip' && ov.courseKey === cKey) {
        if (
          ov.scope === 'allWeeks' ||
          (ov.scope === 'fromWeek' && weekNum >= ov.targetWeek) ||
          (ov.scope === 'singleWeek' && ov.targetWeek === weekNum)
        ) {
          skipped = true;
          break;
        }
      }
    }
    if (skipped) {
      continue;
    }
    const savedNote: string = getCourseNote(notes, cKey);
    const effectiveNote: string | undefined = savedNote.length > 0 ? savedNote : c.note;
    const item: CourseItem = {
      id: c.id,
      name: c.name,
      teacher: c.teacher,
      location: c.location,
      dayOfWeek: c.dayOfWeek,
      startSection: c.startSection,
      endSection: c.endSection,
      startTime: c.startTime,
      endTime: c.endTime,
      weeks: c.weeks,
      weekState: c.weekState,
      colorHex: c.colorHex,
      credit: c.credit,
      courseCode: c.courseCode,
      lessonNo: c.lessonNo,
      roomAddress: c.roomAddress,
      studentCount: c.studentCount,
      note: effectiveNote,
      isCustom: c.isCustom
    };
    result.push(item);
  }

  for (let i = 0; i < overrides.length; i++) {
    const ov: ScheduleOverride = overrides[i];
    if (ov.type !== 'custom') {
      continue;
    }
    const activeInWeek: boolean = ov.scope === 'allWeeks'
      ? (ov.weeks !== undefined && ov.weeks.length > 0 ? ov.weeks.includes(weekNum) : true)
      : ov.targetWeek === weekNum;
    if (!activeInWeek) {
      continue;
    }
    const customName: string = (ov.name ?? '自定义日程').trim();
    const customDay: number = ov.dayOfWeek !== undefined ? ov.dayOfWeek : 1;
    const customStart: number = ov.startSection !== undefined ? ov.startSection : 1;
    const customEnd: number = ov.endSection !== undefined ? ov.endSection : customStart;
    const customCourse: CourseItem = {
      id: ov.id,
      name: customName,
      teacher: (ov.teacher ?? '').trim(),
      location: (ov.location ?? '').trim(),
      dayOfWeek: customDay,
      startSection: customStart,
      endSection: customEnd,
      weeks: ov.weeks !== undefined && ov.weeks.length > 0 ? ov.weeks : [ov.targetWeek],
      colorHex: ov.colorHex !== undefined && ov.colorHex.length > 0 ? ov.colorHex : pickCourseColor(customName),
      note: getCourseNote(notes, `${customName}|${customDay}|${customStart}`),
      isCustom: true
    };
    result.push(customCourse);
  }

  return result;
}

export function getDayOfWeekLabel(dayOfWeek: number): string {
  if (dayOfWeek >= 1 && dayOfWeek <= 7) {
    return WEEK_DAY_LABELS[dayOfWeek - 1];
  }
  return '未知';
}

export function resolveCourseThemeColor(baseColor: string, theme: string, seedText: string): string {
  if (theme === 'classic' || theme === 'blue') {
    const blues: string[] = ['#007AFF', '#0A84FF', '#32ADE6', '#2563EB', '#3B82F6', '#0284C7'];
    let h: number = 0;
    for (let i = 0; i < seedText.length; i++) {
      h = (h * 31 + seedText.charCodeAt(i)) % 997;
    }
    return blues[Math.abs(h) % blues.length];
  }
  if (theme === 'morandi') {
    const morandi: string[] = ['#7C90A0', '#9E8279', '#8C9B84', '#A68A9E', '#B59B7D', '#7E8F91'];
    let h: number = 0;
    for (let i = 0; i < seedText.length; i++) {
      h = (h * 31 + seedText.charCodeAt(i)) % 997;
    }
    return morandi[Math.abs(h) % morandi.length];
  }
  if (theme === 'monochrome' || theme === 'mono') {
    const monos: string[] = ['#475569', '#64748B', '#334155', '#52525B', '#71717A'];
    let h: number = 0;
    for (let i = 0; i < seedText.length; i++) {
      h = (h * 31 + seedText.charCodeAt(i)) % 997;
    }
    return monos[Math.abs(h) % monos.length];
  }
  return baseColor;
}

export function createDefaultAppConfig(deviceId: string = 'preview-device'): DriftAppConfig {
  const cfg: DriftAppConfig = {
    pairCode: '',
    deviceId: deviceId,
    lastSyncAt: 0,
    autoSync: true,
    showWeekend: true,
    liquidGlassEnabled: true,
    customBackgroundUri: '',
    backgroundOverlayOpacity: 0.25,
    backgroundBlurRadius: 0,
    widgetOverlayOpacity: 0.30,
    widgetBlurRadius: 0,
    widgetTransparentEnabled: true,
    widgetBgOpacity: 0.62,
    courseColorTheme: 'apple',
    appearanceMode: 'system',
    classReminderEnabled: true,
    reminderMinutesBefore: 15,
    examReminderEnabled: true,
    utilityLowBalanceAlert: true,
    elecAlertThreshold: 18,
    waterAlertThreshold: 5.0,
    partnerPairCode: '',
    partnerName: '星',
    customRelayUrl: '',
    studentAccount: '',
    studentName: '',
    schoolName: '韩山师范学院'
  };
  return cfg;
}
