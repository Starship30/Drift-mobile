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

function buildRange(start: number, end: number, step: number = 1): number[] {
  const result: number[] = [];
  for (let w = start; w <= end; w += step) {
    result.push(w);
  }
  return result;
}

function formatOffsetDate(offsetDays: number): string {
  const now: Date = new Date();
  const target: Date = new Date(now.getFullYear(), now.getMonth(), now.getDate() + offsetDays);
  const year: string = `${target.getFullYear()}`;
  const month: string = `${target.getMonth() + 1}`.padStart(2, '0');
  const day: string = `${target.getDate()}`.padStart(2, '0');
  return `${year}-${month}-${day}`;
}

export function createMockExams(): ExamItem[] {
  const exams: ExamItem[] = [
    {
      id: 'exam-os-01',
      courseCode: 'CS215',
      courseName: '操作系统原理与实验',
      date: formatOffsetDate(6),
      timeRange: '09:00–11:00',
      location: '理科楼 A105',
      seatNumber: '座位 24',
      examType: '期末考试',
      remark: '允许携带无编程功能计算器',
      finished: false
    },
    {
      id: 'exam-net-02',
      courseCode: 'CS208',
      courseName: '计算机网络与协议',
      date: formatOffsetDate(9),
      timeRange: '14:30–16:30',
      location: '东区教学楼 B204',
      seatNumber: '座位 12',
      examType: '期末考试',
      finished: false
    },
    {
      id: 'exam-prob-03',
      courseCode: 'MATH204',
      courseName: '概率论与数理统计',
      date: formatOffsetDate(14),
      timeRange: '09:00–11:00',
      location: '中区阶梯教室 102',
      seatNumber: '座位 38',
      examType: '期末考试',
      finished: false
    },
    {
      id: 'exam-eng-05',
      courseCode: 'ENG102',
      courseName: '学术英语写作',
      date: formatOffsetDate(-4),
      timeRange: '10:00–11:30',
      location: '外语楼 206',
      seatNumber: '座位 12',
      examType: '已结束',
      finished: true
    }
  ];
  return exams;
}

export function createMockGrades(): GradeItem[] {
  const grades: GradeItem[] = [
    {
      id: 'grade-01',
      courseCode: 'CS201',
      courseName: '数据结构与算法',
      term: '2025-2026-2',
      credit: 4.0,
      score: '95',
      gpa: 4.0,
      passed: true,
      courseType: '专业必修'
    },
    {
      id: 'grade-02',
      courseCode: 'MATH201',
      courseName: '离散数学',
      term: '2025-2026-2',
      credit: 3.5,
      score: '91',
      gpa: 3.9,
      passed: true,
      courseType: '专业必修'
    },
    {
      id: 'grade-03',
      courseCode: 'MATH102',
      courseName: '高等数学 (下)',
      term: '2025-2026-2',
      credit: 5.0,
      score: '88',
      gpa: 3.7,
      passed: true,
      courseType: '公共基础'
    },
    {
      id: 'grade-04',
      courseCode: 'CS104',
      courseName: '数字逻辑与电路',
      term: '2025-2026-1',
      credit: 3.0,
      score: '92',
      gpa: 3.9,
      passed: true,
      courseType: '专业必修'
    },
    {
      id: 'grade-05',
      courseCode: 'PHY101',
      courseName: '大学物理 (上)',
      term: '2025-2026-1',
      credit: 3.5,
      score: '84',
      gpa: 3.4,
      passed: true,
      courseType: '公共基础'
    },
    {
      id: 'grade-06',
      courseCode: 'ART102',
      courseName: '现代视觉传达导论',
      term: '2025-2026-1',
      credit: 2.0,
      score: '96',
      gpa: 4.0,
      passed: true,
      courseType: '通识选修'
    }
  ];
  return grades;
}

/**
 * 内置示例课表数据（按 HAR 真实抓包作息时间与字段对齐）
 */
export function createMockScheduleData(): ScheduleData {
  const mockCourses: CourseItem[] = [
    {
      id: '200912-1-3',
      name: '物理化学',
      teacher: '谢焯州',
      location: '文科楼608',
      roomAddress: '南（一）区 文科楼 文科楼608',
      dayOfWeek: 1,
      startSection: 3,
      endSection: 4,
      startTime: '09:50',
      endTime: '11:30',
      weeks: [1, 2, 3, 4, 5, 7, 8, 9, 10, 11, 12, 14, 15, 16, 17],
      weekState: '1-5,7-12,14-17',
      colorHex: '#007AFF',
      courseCode: '022x10033',
      lessonNo: '022x10033.01',
      studentCount: 128,
      credit: 3.5
    },
    {
      id: '208076-2-3',
      name: '大学体育3',
      teacher: '魏泽军',
      location: '山顶操场',
      roomAddress: '中区 体育场地 山顶操场',
      dayOfWeek: 2,
      startSection: 3,
      endSection: 4,
      startTime: '09:50',
      endTime: '11:30',
      weeks: [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 14, 15, 16, 17],
      weekState: '1-12,14-17',
      colorHex: '#34C759',
      courseCode: '122g10003',
      lessonNo: '122g10003.77',
      studentCount: 46,
      credit: 1.0
    },
    {
      id: '207007-2-6',
      name: '习近平新时代中国特色社会主义思想概论',
      teacher: '邱淑云',
      location: '文科楼408',
      roomAddress: '南（一）区 文科楼 文科楼408',
      dayOfWeek: 2,
      startSection: 6,
      endSection: 7,
      startTime: '14:00',
      endTime: '15:40',
      weeks: buildRange(1, 17),
      weekState: '1-17',
      colorHex: '#FF9500',
      courseCode: '072g10042',
      lessonNo: '072g10042.02',
      studentCount: 94,
      credit: 3.0
    },
    {
      id: '200912-2-8',
      name: '物理化学',
      teacher: '谢焯州',
      location: '南（三）区教学楼405',
      roomAddress: '南（三）区教学楼405',
      dayOfWeek: 2,
      startSection: 8,
      endSection: 9,
      startTime: '16:00',
      endTime: '17:40',
      weeks: [2, 4, 8, 10, 12, 14],
      weekState: '2-4双,8-14双',
      colorHex: '#007AFF',
      courseCode: '022x10033',
      lessonNo: '022x10033.01',
      studentCount: 128,
      credit: 3.5
    },
    {
      id: '200910-2-10',
      name: '大学物理II',
      teacher: '唐剑炬',
      location: '文科楼608',
      roomAddress: '南（一）区 文科楼 文科楼608',
      dayOfWeek: 2,
      startSection: 10,
      endSection: 11,
      startTime: '19:15',
      endTime: '20:55',
      weeks: buildRange(1, 16),
      weekState: '1-16',
      colorHex: '#5856D6',
      courseCode: '012x10005',
      lessonNo: '012x10005.01',
      studentCount: 98,
      credit: 3.0
    },
    {
      id: '207296-3-3',
      name: '大学英语A3',
      teacher: '许美娟',
      location: '文科楼104',
      roomAddress: '南（一）区 文科楼 文科楼104',
      dayOfWeek: 3,
      startSection: 3,
      endSection: 4,
      startTime: '09:50',
      endTime: '11:30',
      weeks: buildRange(1, 17),
      weekState: '1-17',
      colorHex: '#32ADE6',
      courseCode: '152g10005',
      lessonNo: '152g10005.48',
      studentCount: 46,
      credit: 2.0
    },
    {
      id: '200914-3-8',
      name: '环境地质学',
      teacher: '蓝小龙',
      location: '文科楼605',
      roomAddress: '南（一）区 文科楼 文科楼605',
      dayOfWeek: 3,
      startSection: 8,
      endSection: 9,
      startTime: '16:00',
      endTime: '17:40',
      weeks: buildRange(1, 16),
      weekState: '1-16',
      colorHex: '#00C7BE',
      courseCode: '022x10036',
      lessonNo: '022x10036.01',
      studentCount: 44,
      credit: 2.5
    },
    {
      id: 'eco-4-1',
      name: '生态学',
      teacher: '陈教授',
      location: '理科楼204',
      roomAddress: '中区 理科楼 理科楼204',
      dayOfWeek: 4,
      startSection: 1,
      endSection: 2,
      startTime: '07:50',
      endTime: '09:30',
      weeks: [2, 4, 6, 8, 10, 12, 14],
      weekState: '2-14双',
      colorHex: '#34C759',
      courseCode: '022x10040',
      studentCount: 52,
      credit: 2.0
    },
    {
      id: 'env-4-3',
      name: '环境学',
      teacher: '林教授',
      location: '文科楼302',
      roomAddress: '南（一）区 文科楼 文科楼302',
      dayOfWeek: 4,
      startSection: 3,
      endSection: 4,
      startTime: '09:50',
      endTime: '11:30',
      weeks: buildRange(1, 16),
      weekState: '1-16',
      colorHex: '#AF52DE',
      courseCode: '022x10041',
      studentCount: 64,
      credit: 2.5
    },
    {
      id: 'astro-4-6',
      name: '天文之旅：从太阳系到星空',
      teacher: '赵老师',
      location: '文科楼501',
      roomAddress: '南（一）区 文科楼 文科楼501',
      dayOfWeek: 4,
      startSection: 6,
      endSection: 7,
      startTime: '14:00',
      endTime: '15:40',
      weeks: [11, 13, 14, 16],
      weekState: '11-13单,14-16双',
      colorHex: '#5856D6',
      courseCode: 'GEN108',
      studentCount: 110,
      credit: 1.5
    },
    {
      id: 'health-4-8',
      name: '大学生性健康教育',
      teacher: '周老师',
      location: '文科楼208',
      roomAddress: '南（一）区 文科楼 文科楼208',
      dayOfWeek: 4,
      startSection: 8,
      endSection: 9,
      startTime: '16:00',
      endTime: '17:40',
      weeks: buildRange(10, 17),
      weekState: '10-17',
      colorHex: '#FF2D55',
      courseCode: 'GEN115',
      studentCount: 90,
      credit: 1.0
    },
    {
      id: '202789-5-6',
      name: '大学物理实验Ⅰ',
      teacher: '陆明慧 / 张平 / 李卓凡',
      location: '大学物理实验室',
      roomAddress: '中区 理科楼 大学物理实验室',
      dayOfWeek: 5,
      startSection: 6,
      endSection: 8,
      startTime: '14:00',
      endTime: '16:45',
      weeks: [14],
      weekState: '14',
      colorHex: '#FF9500',
      courseCode: '162x10021',
      lessonNo: '162x10021.02',
      studentCount: 100,
      credit: 1.5,
      note: '实验需提前 10 分钟签到'
    }
  ];

  const mockSemester: SemesterConfig = {
    semesterId: '261',
    semesterCode: '2026-2027-1',
    semesterName: '2026-2027-1',
    startDate: '2026-09-07',
    endDate: '2027-01-24',
    totalWeeks: 20,
    sectionsPerDay: 12,
    sectionTimes: DEFAULT_SECTION_TIMES,
    sectionTimeRanges: DEFAULT_SECTION_TIME_RANGES
  };

  const mockData: ScheduleData = {
    version: 2,
    updatedAt: Date.now(),
    semester: mockSemester,
    courses: mockCourses,
    exams: createMockExams(),
    grades: createMockGrades(),
    isMock: true
  };

  return mockData;
}

/**
 * 内置搭子课表 Mock 数据
 */
export function createMockPartnerScheduleData(): ScheduleData {
  const partnerCourses: CourseItem[] = [
    {
      id: 'partner-01',
      name: '宏观经济学',
      teacher: '沈怀远',
      location: '经管楼 203',
      dayOfWeek: 1,
      startSection: 3,
      endSection: 4,
      startTime: '09:50',
      endTime: '11:30',
      weeks: buildRange(1, 20),
      colorHex: '#FF9500',
      credit: 3.0,
      note: '搭子课表'
    },
    {
      id: 'partner-02',
      name: '金融工程导论',
      teacher: '梁若水',
      location: '经管楼 401',
      dayOfWeek: 2,
      startSection: 3,
      endSection: 4,
      startTime: '09:50',
      endTime: '11:30',
      weeks: buildRange(1, 20),
      colorHex: '#FF2D55',
      credit: 3.0,
      note: '搭子课表'
    },
    {
      id: 'partner-03',
      name: '现代交互与视觉设计',
      teacher: '许然',
      location: '艺术楼 203',
      dayOfWeek: 4,
      startSection: 3,
      endSection: 4,
      startTime: '09:50',
      endTime: '11:30',
      weeks: buildRange(1, 18),
      colorHex: '#AF52DE',
      credit: 2.0,
      note: '同节有课'
    },
    {
      id: 'partner-04',
      name: '计量经济学',
      teacher: '方维扬',
      location: '东教 B305',
      dayOfWeek: 5,
      startSection: 6,
      endSection: 7,
      startTime: '14:00',
      endTime: '15:40',
      weeks: buildRange(1, 20),
      colorHex: '#34C759',
      credit: 3.5,
      note: '搭子课表'
    }
  ];

  const semester: SemesterConfig = {
    semesterId: '261',
    semesterCode: '2026-2027-1',
    semesterName: '2026-2027-1',
    startDate: '2026-09-07',
    endDate: '2027-01-24',
    totalWeeks: 20,
    sectionsPerDay: 12,
    sectionTimes: DEFAULT_SECTION_TIMES,
    sectionTimeRanges: DEFAULT_SECTION_TIME_RANGES
  };

  const data: ScheduleData = {
    version: 2,
    updatedAt: Date.now(),
    semester: semester,
    courses: partnerCourses,
    exams: [],
    grades: [],
    isMock: true
  };
  return data;
}

export function createMockLifeData(): LifeOverviewData {
  const now: Date = new Date();
  const timeStr: string = `${`${now.getHours()}`.padStart(2, '0')}:${`${now.getMinutes()}`.padStart(2, '0')}`;

  const utility: DormUtilityInfo = {
    dormName: '清风苑 3 栋 · 512',
    lightRemainKwh: 84.6,
    lightDailyAvg: 3.2,
    lightEstimatedDays: 26,
    acRemainKwh: 126.4,
    acDailyAvg: 4.8,
    acEstimatedDays: 26,
    waterRemainTon: 4.2,
    waterDailyAvg: 0.4,
    waterEstimatedDays: 10,
    lowBalanceWarning: true,
    updatedAt: `更新于 ${timeStr}`
  };

  const network: CampusNetworkInfo = {
    isOnline: true,
    account: '2024011892',
    planName: '学生包月 300M',
    expireDate: '12-30',
    usedGb: 68.4,
    usedFlowText: '68.4 GB',
    planLimitGb: 100.0,
    balance: 45.00,
    onlineDevices: 2,
    maxOnlineDevices: 3,
    updatedAt: `更新于 ${timeStr}`
  };

  const overview: LifeOverviewData = {
    utility: utility,
    network: network,
    isMock: true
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
