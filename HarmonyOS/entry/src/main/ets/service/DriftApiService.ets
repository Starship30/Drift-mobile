import { http } from '@kit.NetworkKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import {
  CourseItem,
  DEFAULT_SECTION_TIME_RANGES,
  DEFAULT_SECTION_TIMES,
  DriftSyncResult,
  pickCourseColor,
  ScheduleData,
  SectionTimeRange,
  SemesterConfig
} from '../model/ScheduleModels';

const DOMAIN = 0x0000;
const TAG = 'DriftApiService';

export const DEFAULT_SHARE_API_BASE = 'https://starbase401.top/api/drift';
const CONNECT_TIMEOUT_MS = 10000;
const READ_TIMEOUT_MS = 15000;
const ALPHABET = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';

interface NormalizedCourseJson {
  lessonId?: string | number;
  courseCode?: string;
  name: string;
  weekday: number;
  startSection: number;
  endSection: number;
  startTime?: string;
  endTime?: string;
  rooms: string[];
  teachers: string[];
  weeks: number[];
}

interface NormalizedCoverageJson {
  complete: boolean;
}

interface NormalizedScheduleJson {
  semesterId?: string;
  semesterCode?: string;
  semesterStartDate?: string;
  semester_start?: string;
  semesterEndDate?: string;
  coverage?: NormalizedCoverageJson;
  courses: NormalizedCourseJson[];
  sectionTimes?: SectionTimeRange[];
}

interface ShareCreatePayload {
  device_id: string;
  schedule: NormalizedScheduleJson;
}

interface ShareCreateResponse {
  invite_code?: string;
  code?: string;
  sync_code?: string;
  syncId?: string;
  status?: string;
  error?: string;
}

interface ShareRedeemPayload {
  device_id: string;
  schedule: NormalizedScheduleJson;
}

interface PartnerSyncEnvelope {
  status?: string;
  sync_code?: string;
  syncId?: string;
  partner_schedule?: NormalizedScheduleJson;
  partner_updated_at?: number;
  updatedAt?: number;
  error?: string;
  courses?: NormalizedCourseJson[];
  semesterStartDate?: string;
  semesterCode?: string;
  sectionTimes?: SectionTimeRange[];
}

interface PushSyncResponse {
  updatedAt?: number;
  error?: string;
}

function resolveBaseUrl(configured: string): string {
  let base: string = configured.trim().length > 0 ? configured.trim() : DEFAULT_SHARE_API_BASE;
  while (base.endsWith('/')) {
    base = base.substring(0, base.length - 1);
  }
  while (base.endsWith('/sync')) {
    base = base.substring(0, base.length - '/sync'.length);
  }
  return base;
}

export function generateSyncCode8(): string {
  let out: string = '';
  for (let i = 0; i < 8; i++) {
    const idx: number = Math.floor(Math.random() * ALPHABET.length);
    out += ALPHABET.charAt(idx);
  }
  return out;
}

export function generateWriteTokenHex(): string {
  let out: string = '';
  for (let i = 0; i < 48; i++) {
    out += Math.floor(Math.random() * 16).toString(16);
  }
  return out;
}

/**
 * 将鸿蒙版 ScheduleData 序列化为与 Android / iOS / Cloudflare Worker 完全互通的标准 JSON
 */
export function toNormalizedScheduleJson(schedule: ScheduleData): NormalizedScheduleJson {
  const courses: NormalizedCourseJson[] = [];
  for (let i = 0; i < schedule.courses.length; i++) {
    const c: CourseItem = schedule.courses[i];
    courses.push({
      lessonId: c.id,
      courseCode: c.courseCode ?? '',
      name: c.name,
      weekday: c.dayOfWeek,
      startSection: c.startSection,
      endSection: c.endSection,
      startTime: c.startTime,
      endTime: c.endTime,
      rooms: c.location.length > 0 ? c.location.split(' / ') : [],
      teachers: c.teacher.length > 0 ? c.teacher.split(' / ') : [],
      weeks: c.weeks
    });
  }

  const normalized: NormalizedScheduleJson = {
    semesterId: schedule.semester.semesterId ?? '261',
    semesterCode: schedule.semester.semesterCode ?? schedule.semester.semesterName,
    semesterStartDate: schedule.semester.startDate,
    semesterEndDate: schedule.semester.endDate ?? '2027-01-24',
    coverage: { complete: true },
    courses: courses,
    sectionTimes: schedule.semester.sectionTimeRanges ?? DEFAULT_SECTION_TIME_RANGES
  };
  return normalized;
}

/**
 * 解析 Android / iOS / Cloudflare Worker 返回的标准课表 JSON 为 ScheduleData
 */
export function fromNormalizedScheduleJson(norm: NormalizedScheduleJson): ScheduleData {
  const ranges: SectionTimeRange[] = norm.sectionTimes !== undefined && norm.sectionTimes.length > 0
    ? norm.sectionTimes
    : DEFAULT_SECTION_TIME_RANGES;

  const courses: CourseItem[] = [];
  for (let i = 0; i < norm.courses.length; i++) {
    const item: NormalizedCourseJson = norm.courses[i];
    let matchedStart: string | undefined = item.startTime;
    let matchedEnd: string | undefined = item.endTime;
    if (matchedStart === undefined || matchedEnd === undefined) {
      for (let r = 0; r < ranges.length; r++) {
        if (ranges[r].startSection === item.startSection && ranges[r].endSection === item.endSection) {
          matchedStart = ranges[r].startTime;
          matchedEnd = ranges[r].endTime;
          break;
        }
      }
    }

    courses.push({
      id: item.lessonId !== undefined ? `${item.lessonId}-${item.weekday}-${item.startSection}` : `share-${i}`,
      name: item.name,
      teacher: item.teachers !== undefined ? item.teachers.join(' / ') : '',
      location: item.rooms !== undefined ? item.rooms.join(' / ') : '',
      dayOfWeek: item.weekday,
      startSection: item.startSection,
      endSection: item.endSection,
      startTime: matchedStart,
      endTime: matchedEnd,
      weeks: item.weeks !== undefined ? item.weeks : [],
      colorHex: pickCourseColor(item.name),
      courseCode: item.courseCode
    });
  }

  const startDate: string = norm.semesterStartDate ?? norm.semester_start ?? '2026-09-07';
  const semCode: string = norm.semesterCode ?? '2026-2027-1';
  const semester: SemesterConfig = {
    semesterId: norm.semesterId ?? '',
    semesterCode: semCode,
    semesterName: semCode,
    startDate: startDate,
    endDate: norm.semesterEndDate ?? '2027-01-24',
    totalWeeks: 20,
    sectionsPerDay: 12,
    sectionTimes: DEFAULT_SECTION_TIMES,
    sectionTimeRanges: ranges
  };

  const schedule: ScheduleData = {
    version: 2,
    updatedAt: Date.now(),
    semester: semester,
    courses: courses,
    exams: [],
    grades: [],
    isMock: false
  };
  return schedule;
}

function buildJsonHeaders(deviceId: string, writeToken: string = ''): Record<string, string> {
  const headers: Record<string, string> = {
    'Content-Type': 'application/json; charset=utf-8',
    'Accept': 'application/json'
  };
  if (deviceId.trim().length > 0) {
    headers['X-Device-Id'] = deviceId.trim();
  }
  if (writeToken.length >= 16) {
    headers['X-Write-Token'] = writeToken;
  }
  return headers;
}

export class DriftApiService {
  private static instance: DriftApiService | null = null;

  private constructor() {}

  public static getInstance(): DriftApiService {
    if (DriftApiService.instance === null) {
      DriftApiService.instance = new DriftApiService();
    }
    return DriftApiService.instance;
  }

  /**
   * POST /share — 生成 6 位分享邀请短码（并可选返回 8 位双人持久同步码）
   */
  public async createShareCode(
    schedule: ScheduleData,
    deviceId: string,
    configuredBaseUrl: string = ''
  ): Promise<DriftSyncResult> {
    const baseUrl: string = resolveBaseUrl(configuredBaseUrl);
    const payload: ShareCreatePayload = {
      device_id: deviceId,
      schedule: toNormalizedScheduleJson(schedule)
    };

    const req: http.HttpRequest = http.createHttp();
    try {
      const resp: http.HttpResponse = await req.request(`${baseUrl}/share`, {
        method: http.RequestMethod.POST,
        header: buildJsonHeaders(deviceId),
        extraData: JSON.stringify(payload),
        connectTimeout: CONNECT_TIMEOUT_MS,
        readTimeout: READ_TIMEOUT_MS,
        expectDataType: http.HttpDataType.STRING
      });
      const body: string = typeof resp.result === 'string' ? resp.result : '';
      if (resp.responseCode < 200 || resp.responseCode >= 300) {
        return { success: false, message: `生成分享码失败 (HTTP ${resp.responseCode})` };
      }
      const obj: ShareCreateResponse = JSON.parse(body) as ShareCreateResponse;
      const inviteCode: string = (obj.invite_code ?? obj.code ?? '').trim().toUpperCase();
      const syncCode: string = (obj.sync_code ?? obj.syncId ?? '').trim().toUpperCase();
      if (inviteCode.length < 6) {
        return { success: false, message: obj.error ?? '服务器未返回有效邀请短码' };
      }
      return {
        success: true,
        message: syncCode.length === 8
          ? `邀请码：${inviteCode}（同步码：${syncCode}）`
          : `已生成 6 位分享短码：${inviteCode}`,
        inviteCode: inviteCode,
        syncCode: syncCode
      };
    } catch (err) {
      const error = err as BusinessError;
      hilog.error(DOMAIN, TAG, 'createShareCode failed: %{public}d %{public}s', error.code, error.message);
      return { success: false, message: `中转服务器连接失败：${error.message ?? '请检查网络'}` };
    } finally {
      req.destroy();
    }
  }

  /**
   * POST /share/:code（6位邀请码配对）或 GET /sync/:syncId（8位持久同步码拉取）
   */
  public async bindOrPullPartner(
    codeInput: string,
    mySchedule: ScheduleData,
    deviceId: string,
    configuredBaseUrl: string = ''
  ): Promise<DriftSyncResult> {
    const cleanCode: string = codeInput.trim().toUpperCase();
    if (cleanCode.length !== 6 && cleanCode.length !== 8) {
      return { success: false, message: '请输入 6 位分享短码或 8 位持久同步码' };
    }

    const baseUrl: string = resolveBaseUrl(configuredBaseUrl);
    if (cleanCode.length === 6) {
      return await this.redeemInviteCode(cleanCode, mySchedule, deviceId, baseUrl);
    }
    return await this.pullBySyncId(cleanCode, deviceId, baseUrl);
  }

  private async redeemInviteCode(
    code: string,
    mySchedule: ScheduleData,
    deviceId: string,
    baseUrl: string
  ): Promise<DriftSyncResult> {
    const req: http.HttpRequest = http.createHttp();
    try {
      const payload: ShareRedeemPayload = {
        device_id: deviceId,
        schedule: toNormalizedScheduleJson(mySchedule)
      };
      const resp: http.HttpResponse = await req.request(`${baseUrl}/share/${code}`, {
        method: http.RequestMethod.POST,
        header: buildJsonHeaders(deviceId),
        extraData: JSON.stringify(payload),
        connectTimeout: CONNECT_TIMEOUT_MS,
        readTimeout: READ_TIMEOUT_MS,
        expectDataType: http.HttpDataType.STRING
      });
      const body: string = typeof resp.result === 'string' ? resp.result : '';
      if (resp.responseCode < 200 || resp.responseCode >= 300) {
        return { success: false, message: `兑换邀请码失败 (HTTP ${resp.responseCode})` };
      }
      return this.parsePartnerEnvelope(body, code);
    } catch (err) {
      const error = err as BusinessError;
      return { success: false, message: `配对请求失败：${error.message ?? '网络连接异常'}` };
    } finally {
      req.destroy();
    }
  }

  private async pullBySyncId(syncId: string, deviceId: string, baseUrl: string): Promise<DriftSyncResult> {
    const req: http.HttpRequest = http.createHttp();
    try {
      const query: string = deviceId.length > 0 ? `?device_id=${encodeURIComponent(deviceId)}` : '';
      const resp: http.HttpResponse = await req.request(`${baseUrl}/sync/${syncId}${query}`, {
        method: http.RequestMethod.GET,
        header: buildJsonHeaders(deviceId),
        connectTimeout: CONNECT_TIMEOUT_MS,
        readTimeout: READ_TIMEOUT_MS,
        expectDataType: http.HttpDataType.STRING
      });
      if (resp.responseCode === 304) {
        return { success: true, message: '对方课表暂无更新', syncCode: syncId };
      }
      const body: string = typeof resp.result === 'string' ? resp.result : '';
      if (resp.responseCode < 200 || resp.responseCode >= 300) {
        return { success: false, message: `同步通道拉取失败 (HTTP ${resp.responseCode})` };
      }
      return this.parsePartnerEnvelope(body, syncId);
    } catch (err) {
      const error = err as BusinessError;
      return { success: false, message: `拉取对方课表失败：${error.message ?? '网络连接异常'}` };
    } finally {
      req.destroy();
    }
  }

  /**
   * PUT /sync/:syncId — 推送本地课表至 8 位持久同步通道
   */
  public async pushSyncSchedule(
    syncIdInput: string,
    writeToken: string,
    schedule: ScheduleData,
    deviceId: string,
    configuredBaseUrl: string = ''
  ): Promise<DriftSyncResult> {
    const cleanId: string = syncIdInput.trim().length === 8
      ? syncIdInput.trim().toUpperCase()
      : generateSyncCode8();
    const baseUrl: string = resolveBaseUrl(configuredBaseUrl);
    const bodyStr: string = JSON.stringify(toNormalizedScheduleJson(schedule));

    const req: http.HttpRequest = http.createHttp();
    try {
      const resp: http.HttpResponse = await req.request(`${baseUrl}/sync/${cleanId}`, {
        method: http.RequestMethod.PUT,
        header: buildJsonHeaders(deviceId, writeToken),
        extraData: bodyStr,
        connectTimeout: CONNECT_TIMEOUT_MS,
        readTimeout: READ_TIMEOUT_MS,
        expectDataType: http.HttpDataType.STRING
      });
      const raw: string = typeof resp.result === 'string' ? resp.result : '';
      if (resp.responseCode < 200 || resp.responseCode >= 300) {
        return { success: false, message: `推送同步失败 (HTTP ${resp.responseCode})` };
      }
      const obj: PushSyncResponse = JSON.parse(raw) as PushSyncResponse;
      return {
        success: true,
        message: `已推送至 8 位持久同步码：${cleanId}`,
        syncCode: cleanId,
        serverTime: obj.updatedAt ?? Date.now()
      };
    } catch (err) {
      const error = err as BusinessError;
      return { success: false, message: `推送同步失败：${error.message ?? '网络连接异常'}` };
    } finally {
      req.destroy();
    }
  }

  private parsePartnerEnvelope(rawBody: string, fallbackCode: string): DriftSyncResult {
    try {
      const env: PartnerSyncEnvelope = JSON.parse(rawBody) as PartnerSyncEnvelope;
      const syncCode: string = (env.sync_code ?? env.syncId ?? fallbackCode).trim().toUpperCase();

      if (env.partner_schedule !== undefined && Array.isArray(env.partner_schedule.courses)) {
        const parsed: ScheduleData = fromNormalizedScheduleJson(env.partner_schedule);
        return {
          success: true,
          message: `已同步对方课表（共 ${parsed.courses.length} 组课程）`,
          data: parsed,
          syncCode: syncCode,
          serverTime: env.partner_updated_at ?? env.updatedAt ?? Date.now()
        };
      }

      if (env.courses !== undefined && Array.isArray(env.courses)) {
        const legacyNorm: NormalizedScheduleJson = {
          semesterCode: env.semesterCode,
          semesterStartDate: env.semesterStartDate,
          courses: env.courses,
          sectionTimes: env.sectionTimes
        };
        const parsed: ScheduleData = fromNormalizedScheduleJson(legacyNorm);
        return {
          success: true,
          message: `已导入对方课表（共 ${parsed.courses.length} 组课程）`,
          data: parsed,
          syncCode: syncCode,
          serverTime: env.updatedAt ?? Date.now()
        };
      }

      if (env.status === 'pending') {
        return {
          success: true,
          message: `同步通道 ${syncCode} 等待对方加入中`,
          syncCode: syncCode
        };
      }

      return { success: false, message: env.error ?? '服务端未返回有效课表数据' };
    } catch (err) {
      return { success: false, message: '课表数据解析失败' };
    }
  }
}
