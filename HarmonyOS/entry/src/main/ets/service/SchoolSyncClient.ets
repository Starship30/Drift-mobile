import { http } from '@kit.NetworkKit';
import { util } from '@kit.ArkTS';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import {
  alignToMonday,
  CourseItem,
  DEFAULT_SECTION_TIME_RANGES,
  DEFAULT_SECTION_TIMES,
  ExamItem,
  formatDateYmd,
  GradeItem,
  parseYmdDate,
  pickCourseColor,
  ScheduleData,
  SectionTimeRange,
  SemesterConfig
} from '../model/ScheduleModels';
import {
  CredentialStore,
  decodeBase64ToUtf8,
  isJwtTokenValid
} from '../store/CredentialStore';
import { ScheduleStore } from '../store/ScheduleStore';

const DOMAIN = 0x0000;
const TAG = 'DriftSchoolSync';

const AUTH_HOST = 'https://hscas.hstc.edu.cn';
const JW_HOST = 'https://jwmobile.hstc.edu.cn';
const JW_API = `${JW_HOST}/app-ws/ws/app-service`;
const WEBVPN_HOST = 'https://webvpn.hstc.edu.cn';
const WEBVPN_JW_PREFIX =
  `${WEBVPN_HOST}/https/77726476706e69737468656265737421fae04c932539645530009ab89b1b26311d0d0c0e`;
const WEBVPN_API = `${WEBVPN_JW_PREFIX}/app-ws/ws/app-service`;
const WEBVPN_QUERY_FLAG = 'vpn-12-o2-jwmobile.hstc.edu.cn';
const PUBLIC_BOOTSTRAP_SECRET = 'supwisdom_eams_app_secret';
const WECHAT_REFERER = 'https://servicewechat.com/wx8512297e9286e958/25/page-frame.html';
const CAS_UA =
  'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) ' +
  'Chrome/144.0.0.0 Safari/537.36 MicroMessenger/7.0.20.1781(0x6700143B) NetType/WIFI ' +
  'MiniProgramEnv/Windows WindowsWechat/WMPF WindowsWechat(0x63090a13) ' +
  'UnifiedPCWindowsWechat(0xf2542035) XWEB/26134';
const JW_UA = `${CAS_UA} miniProgram/wx8512297e9286e958`;

const CONNECT_TIMEOUT_MS = 9000;
const READ_TIMEOUT_MS = 16000;

export interface SchoolSyncOutcome {
  success: boolean;
  message: string;
  schedule?: ScheduleData;
}

export interface AcademicSyncOutcome {
  success: boolean;
  message: string;
  exams?: ExamItem[];
  grades?: GradeItem[];
}

export interface SmsRequestOutcome {
  success: boolean;
  nonce: string;
  message: string;
}

interface KeyValuePair {
  key: string;
  value: string;
}

interface HttpRawResult {
  status: number;
  body: string;
  location: string;
  setCookies: string[];
}

interface CasTokenData {
  idToken?: string;
  refreshToken?: string;
  nonce?: string;
  success?: boolean;
  message?: string;
  msg?: string;
}

interface CasEnvelope {
  code?: number;
  message?: string;
  msg?: string;
  err_msg?: string;
  error?: string;
  error_description?: string;
  nonce?: string;
  data?: CasTokenData | string;
}

interface JwEnvelope {
  err_code?: string;
  err_msg?: string;
  business_data?: string;
}

interface JwLoginTokenData {
  cur_identity?: string;
  login_status?: string;
  token?: string;
  secret?: string;
}

interface JwBizTypeItem {
  id?: string | number;
}

interface JwSemesterItem {
  id?: string | number;
  code?: string;
  name?: string;
  year?: string;
  start_date?: string;
  startDate?: string;
  end_date?: string;
  endDate?: string;
  current?: boolean;
  is_current?: boolean;
}

interface JwSemesterResponse {
  cur_semester_id?: string | number;
  semesters?: JwSemesterItem[];
}

interface JwNamedItem {
  name?: string;
  address?: string;
  building?: string;
}

interface JwCourseRow {
  lesson_id?: string | number;
  course_code?: string;
  lesson_no?: string;
  course_name?: string;
  date?: string;
  start_unit?: number;
  end_unit?: number;
  start_time?: string;
  end_time?: string;
  weeks?: string;
  weekstate?: string;
  teachclass_std_count?: number;
  rooms?: JwNamedItem[];
  teachers?: JwNamedItem[];
}

interface JwExamRow {
  exam_task_id?: string | number;
  lesson_id?: string | number;
  course_code?: string;
  course_name?: string;
  exam_type_name?: string;
  date?: string;
  time_start?: string;
  time_end?: string;
  place_name?: string;
  seat_no?: string;
  seat_number?: string;
  remark?: string;
  finished?: boolean | number | string;
}

interface JwExamEnvelope {
  data?: JwExamRow[];
  exam_tasks?: JwExamRow[];
  list?: JwExamRow[];
}

interface JwGradeLessonRow {
  id?: string | number;
  course_code?: string;
  course_name?: string;
  course_credit?: string | number;
  course_gp?: string | number;
  score_text?: string;
  course_type?: string;
  passed?: boolean | number | string;
}

interface JwGradeSemesterRow {
  id?: string | number;
  code?: string;
  lessons?: JwGradeLessonRow[];
}

interface JwGradesResponse {
  semester_lessons?: JwGradeSemesterRow[];
}

interface JwSessionPair {
  token: string;
  secret: string;
  useWebVpn: boolean;
}

/**
 * 纯 ArkTS RFC 1321 MD5（专用于韩山师院教务 EAMS 协议 sign 参数校验）
 */
function cleanExamPlaceName(raw: string): string {
  const trimmed: string = raw.trim();
  if (trimmed.length === 0) {
    return '待公布';
  }
  const stripParens = (s: string): string => s.replace(/[（）()]/g, '');
  const districtPrefix = (norm: string): string | null => {
    const idx: number = norm.indexOf('区');
    return idx >= 1 && idx <= 5 ? norm.slice(0, idx + 1) : null;
  };
  const tokens: string[] = trimmed.split(/\s+/).filter((t: string) => t.length > 0);
  const normTokens: string[] = tokens.map(stripParens);
  const step1: string[] = [];
  for (let i = 0; i < tokens.length; i++) {
    const nt: string = normTokens[i];
    const dominated: boolean = normTokens.some((other: string, j: number) => j !== i && other.length > nt.length && other.includes(nt));
    if (!dominated && !step1.some((existing: string) => stripParens(existing).toLowerCase() === nt.toLowerCase())) {
      step1.push(tokens[i]);
    }
  }
  const step1Norm: string[] = step1.map(stripParens);
  const step2: string[] = [];
  for (let i = 0; i < step1.length; i++) {
    const nt: string = step1Norm[i];
    const hasDigit: boolean = /\d/.test(nt);
    const pref: string | null = !hasDigit ? districtPrefix(nt) : null;
    if (pref !== null && step1Norm.some((other: string, j: number) => j > i && other.startsWith(pref) && /\d/.test(other))) {
      continue;
    }
    step2.push(step1[i]);
  }
  const joined: string = (step2.length > 0 ? step2 : step1).join(' ');
  return joined.length > 0 ? joined : trimmed;
}

function leftRotate(x: number, c: number): number {
  return (x << c) | (x >>> (32 - c));
}

export function computeEamsSignatureHex(text: string): string {
  const encoder: util.TextEncoder = new util.TextEncoder();
  const src: Uint8Array = encoder.encodeInto(text);
  const bitLen: number = src.length * 8;
  const padLen: number = ((src.length + 8) >> 6) * 64 + 64;
  const buf: Uint8Array = new Uint8Array(padLen);
  for (let i = 0; i < src.length; i++) {
    buf[i] = src[i];
  }
  buf[src.length] = 0x80;
  const view: DataView = new DataView(buf.buffer);
  view.setUint32(padLen - 8, bitLen >>> 0, true);
  view.setUint32(padLen - 4, Math.floor(bitLen / 4294967296) >>> 0, true);

  const shifts: number[] = [
    7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22,
    5, 9, 14, 20, 5, 9, 14, 20, 5, 9, 14, 20, 5, 9, 14, 20,
    4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23,
    6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21
  ];
  const kTable: number[] = [];
  for (let i = 0; i < 64; i++) {
    kTable.push(Math.floor(Math.abs(Math.sin(i + 1)) * 4294967296) >>> 0);
  }

  let a0: number = 0x67452301;
  let b0: number = 0xefcdab89;
  let c0: number = 0x98badcfe;
  let d0: number = 0x10325476;

  for (let offset = 0; offset < padLen; offset += 64) {
    const m: number[] = [];
    for (let j = 0; j < 16; j++) {
      m.push(view.getUint32(offset + j * 4, true));
    }
    let a: number = a0;
    let b: number = b0;
    let c: number = c0;
    let d: number = d0;

    for (let i = 0; i < 64; i++) {
      let f: number = 0;
      let g: number = 0;
      if (i < 16) {
        f = (b & c) | ((~b) & d);
        g = i;
      } else if (i < 32) {
        f = (d & b) | ((~d) & c);
        g = (5 * i + 1) % 16;
      } else if (i < 48) {
        f = b ^ c ^ d;
        g = (3 * i + 5) % 16;
      } else {
        f = c ^ (b | (~d));
        g = (7 * i) % 16;
      }
      const temp: number = d;
      d = c;
      c = b;
      const sum: number = (a + f + kTable[i] + m[g]) | 0;
      b = (b + leftRotate(sum, shifts[i])) | 0;
      a = temp;
    }

    a0 = (a0 + a) | 0;
    b0 = (b0 + b) | 0;
    c0 = (c0 + c) | 0;
    d0 = (d0 + d) | 0;
  }

  const out: Uint8Array = new Uint8Array(16);
  const outView: DataView = new DataView(out.buffer);
  outView.setUint32(0, a0 >>> 0, true);
  outView.setUint32(4, b0 >>> 0, true);
  outView.setUint32(8, c0 >>> 0, true);
  outView.setUint32(12, d0 >>> 0, true);

  let hex: string = '';
  for (let i = 0; i < 16; i++) {
    hex += out[i].toString(16).padStart(2, '0').toUpperCase();
  }
  return hex;
}

function encodeFormComponent(s: string): string {
  return encodeURIComponent(s)
    .replace(/!/g, '%21')
    .replace(/'/g, '%27')
    .replace(/\(/g, '%28')
    .replace(/\)/g, '%29')
    .replace(/\*/g, '%2A');
}

function encodeFormPairs(pairs: KeyValuePair[]): string {
  const parts: string[] = [];
  for (let i = 0; i < pairs.length; i++) {
    parts.push(`${encodeFormComponent(pairs[i].key)}=${encodeFormComponent(pairs[i].value)}`);
  }
  return parts.join('&');
}

function signEamsParams(pairs: KeyValuePair[], signKey: string): KeyValuePair[] {
  const sorted: KeyValuePair[] = [...pairs].sort((a: KeyValuePair, b: KeyValuePair) =>
    a.key < b.key ? -1 : (a.key > b.key ? 1 : 0)
  );
  const values: string[] = [signKey];
  for (let i = 0; i < sorted.length; i++) {
    values.push(sorted[i].value);
  }
  const timestamp: string = `${Date.now()}`;
  const randomStr: string = `${Math.floor(Math.random() * 100000)}`;
  values.push(timestamp);
  values.push(randomStr);
  const signature: string = computeEamsSignatureHex(values.join('|'));

  const signed: KeyValuePair[] = [...sorted];
  signed.push({ key: 'random', value: randomStr });
  signed.push({ key: 'sign', value: signature });
  signed.push({ key: 'timestamp', value: timestamp });
  signed.sort((a: KeyValuePair, b: KeyValuePair) => (a.key < b.key ? -1 : (a.key > b.key ? 1 : 0)));
  return signed;
}

function extractLocationHeader(headerObj: Object): string {
  const rec: Record<string, Object> = headerObj as Record<string, Object>;
  const loc1: Object | undefined = rec['location'];
  if (typeof loc1 === 'string' && loc1.length > 0) {
    return loc1.trim();
  }
  const loc2: Object | undefined = rec['Location'];
  if (typeof loc2 === 'string' && loc2.length > 0) {
    return loc2.trim();
  }
  return '';
}

function extractSetCookies(headerObj: Object, responseCookies: string): string[] {
  const result: string[] = [];
  const rec: Record<string, Object> = headerObj as Record<string, Object>;
  const raw1: Object | undefined = rec['set-cookie'];
  const raw2: Object | undefined = rec['Set-Cookie'];
  const target: Object | undefined = raw1 !== undefined ? raw1 : raw2;

  if (typeof target === 'string' && target.length > 0) {
    const parts: string[] = target.split(/\r?\n/);
    for (let i = 0; i < parts.length; i++) {
      const p: string = parts[i].trim();
      if (p.length > 0) {
        result.push(p);
      }
    }
  } else if (Array.isArray(target)) {
    const arr: string[] = target as string[];
    for (let i = 0; i < arr.length; i++) {
      if (typeof arr[i] === 'string' && arr[i].length > 0) {
        result.push(arr[i]);
      }
    }
  }

  if (responseCookies.length > 0) {
    const lines: string[] = responseCookies.split(/\r?\n/);
    for (let i = 0; i < lines.length; i++) {
      const line: string = lines[i].trim();
      if (line.length === 0) {
        continue;
      }
      if (line.includes('\t')) {
        // 兼容 Netscape Cookie 格式（含 #HttpOnly_ 前缀行）
        const cols: string[] = line.split('\t');
        if (cols.length >= 7) {
          const cName: string = cols[5].trim();
          const cVal: string = cols[6].trim();
          if (cName.length > 0 && cVal.length > 0) {
            result.push(`${cName}=${cVal}`);
          }
        }
      } else if (!line.startsWith('#') && line.includes('=')) {
        result.push(line);
      }
    }
  }
  return result;
}

function extractCasServerMessage(rawBody: string, fallback: string): string {
  const trimmed: string = rawBody.trim();
  if (trimmed.length === 0) {
    return fallback;
  }
  if (trimmed.startsWith('<!DOCTYPE') || trimmed.startsWith('<html')) {
    return fallback;
  }
  try {
    const obj: CasEnvelope = JSON.parse(trimmed) as CasEnvelope;
    const dataObj: CasTokenData | undefined =
      obj.data !== undefined && obj.data !== null && typeof obj.data === 'object'
        ? (obj.data as CasTokenData)
        : undefined;
    const candidates: string[] = [
      dataObj?.message ?? '',
      dataObj?.msg ?? '',
      obj.message ?? '',
      obj.msg ?? '',
      obj.err_msg ?? '',
      obj.error_description ?? '',
      obj.error ?? ''
    ];
    for (let i = 0; i < candidates.length; i++) {
      const c: string = candidates[i].trim();
      if (c.length > 0 && c !== 'null') {
        return obj.code !== undefined ? `[code=${obj.code}] ${c}` : c;
      }
    }
    return trimmed.length > 140 ? trimmed.substring(0, 140) : trimmed;
  } catch (err) {
    return trimmed.length > 140 ? trimmed.substring(0, 140) : fallback;
  }
}

function parseExamRowsFromRaw(raw: string): JwExamRow[] {
  const trimmed: string = raw.trim();
  if (trimmed.length === 0 || trimmed === 'null' || trimmed === '""') {
    return [];
  }
  if (trimmed.startsWith('[')) {
    const arr: JwExamRow[] = JSON.parse(trimmed) as JwExamRow[];
    return Array.isArray(arr) ? arr : [];
  }
  if (trimmed.startsWith('{')) {
    const env: JwExamEnvelope = JSON.parse(trimmed) as JwExamEnvelope;
    if (env.data !== undefined && Array.isArray(env.data)) {
      return env.data;
    }
    if (env.exam_tasks !== undefined && Array.isArray(env.exam_tasks)) {
      return env.exam_tasks;
    }
    if (env.list !== undefined && Array.isArray(env.list)) {
      return env.list;
    }
  }
  return [];
}

function resolveRelativeUrl(currentUrl: string, location: string): string {
  if (location.startsWith('http://') || location.startsWith('https://')) {
    return location;
  }
  if (location.startsWith('//')) {
    return `https:${location}`;
  }
  const match: RegExpMatchArray | null = currentUrl.match(/^(https?:\/\/[^/]+)/);
  const origin: string = match !== null ? match[1] : WEBVPN_HOST;
  if (location.startsWith('/')) {
    return `${origin}${location}`;
  }
  const basePath: string = currentUrl.split('?')[0];
  const lastSlash: number = basePath.lastIndexOf('/');
  const prefix: string = lastSlash > 8 ? basePath.substring(0, lastSlash + 1) : `${origin}/`;
  return `${prefix}${location}`;
}

export class SchoolSyncClient {
  private static instance: SchoolSyncClient | null = null;
  private credStore: CredentialStore = CredentialStore.getInstance();
  private scheduleStore: ScheduleStore = ScheduleStore.getInstance();
  private casCookies: Map<string, string> = new Map<string, string>();
  private routingCookie: string = '';

  private constructor() {}

  public static getInstance(): SchoolSyncClient {
    if (SchoolSyncClient.instance === null) {
      SchoolSyncClient.instance = new SchoolSyncClient();
    }
    return SchoolSyncClient.instance;
  }

  public clearSession(): void {
    this.casCookies.clear();
    this.routingCookie = '';
  }

  private buildCasHeaders(includeCookie: boolean): Record<string, string> {
    const headers: Record<string, string> = {
      'Accept': 'application/json',
      'Accept-Language': 'zh-CN',
      'User-Agent': CAS_UA,
      'Referer': WECHAT_REFERER,
      'xweb_xhr': '1',
      'Sec-Fetch-Site': 'cross-site',
      'Sec-Fetch-Mode': 'cors',
      'Sec-Fetch-Dest': 'empty',
      'Content-Type': 'application/x-www-form-urlencoded'
    };
    if (includeCookie) {
      const cookieStr: string = this.buildCasCookieHeader();
      if (cookieStr.length > 0) {
        headers['Cookie'] = cookieStr;
      }
    }
    return headers;
  }

  /**
   * 短信验证码登录 Step 1 & 2: 初始化会话并发送短信验证码
   */
  public async requestSmsCode(mobile: string): Promise<SmsRequestOutcome> {
    const cleanMobile: string = mobile.trim();
    if (cleanMobile.length !== 11) {
      return { success: false, nonce: '', message: '请输入有效的 11 位手机号' };
    }

    this.casCookies.clear();
    try {
      const initResp: HttpRawResult = await this.doRequest(
        `${AUTH_HOST}/token/passwordless/smsInit`,
        http.RequestMethod.GET,
        this.buildCasHeaders(false),
        undefined
      );
      this.saveCasCookies(initResp.setCookies);
      if (initResp.status !== 200) {
        const detail: string = extractCasServerMessage(initResp.body, `HTTP ${initResp.status}`);
        return { success: false, nonce: '', message: `短信初始化失败：${detail}` };
      }

      const initJson: CasEnvelope = JSON.parse(initResp.body) as CasEnvelope;
      if (initJson.code !== 0) {
        return { success: false, nonce: '', message: extractCasServerMessage(initResp.body, '短信初始化失败') };
      }

      let initNonce: string = '';
      if (typeof initJson.data === 'string') {
        initNonce = initJson.data.trim();
      } else if (initJson.data !== undefined && initJson.data !== null && initJson.data.nonce !== undefined) {
        initNonce = initJson.data.nonce.trim();
      } else if (initJson.nonce !== undefined) {
        initNonce = initJson.nonce.trim();
      }
      if (initNonce.length === 0) {
        return { success: false, nonce: '', message: '未能获取短信会话校验码' };
      }

      const query: string = encodeFormPairs([
        { key: 'mobile', value: cleanMobile },
        { key: 'nonce', value: initNonce }
      ]);

      const sendResp: HttpRawResult = await this.doRequest(
        `${AUTH_HOST}/token/passwordless/smsSend?${query}`,
        http.RequestMethod.POST,
        this.buildCasHeaders(true),
        '{}'
      );
      this.saveCasCookies(sendResp.setCookies);
      if (sendResp.status !== 200) {
        const detail: string = extractCasServerMessage(sendResp.body, `HTTP ${sendResp.status}`);
        return { success: false, nonce: '', message: `发送验证码失败 (HTTP ${sendResp.status})：${detail}` };
      }

      const sendJson: CasEnvelope = JSON.parse(sendResp.body) as CasEnvelope;
      if (sendJson.code !== 0) {
        return { success: false, nonce: '', message: extractCasServerMessage(sendResp.body, '发送短信验证码失败') };
      }

      let finalNonce: string = initNonce;
      if (typeof sendJson.data === 'string' && sendJson.data.trim().length >= 8) {
        finalNonce = sendJson.data.trim();
      } else if (
        sendJson.data !== undefined &&
        sendJson.data !== null &&
        typeof sendJson.data !== 'string' &&
        sendJson.data.nonce !== undefined &&
        sendJson.data.nonce.length > 0
      ) {
        finalNonce = sendJson.data.nonce;
      } else if (sendJson.nonce !== undefined && sendJson.nonce.length > 0) {
        finalNonce = sendJson.nonce;
      }

      return { success: true, nonce: finalNonce, message: '验证码已发送，请注意查收短信' };
    } catch (err) {
      const error = err as BusinessError;
      return { success: false, nonce: '', message: `发送验证码异常：${error.message ?? '请检查网络连接'}` };
    }
  }

  private async callSmsLoginOnce(
    cleanMobile: string,
    cleanCode: string,
    nonce: string,
    codeParamName: string
  ): Promise<HttpRawResult> {
    const query: string = encodeFormPairs([
      { key: 'mobile', value: cleanMobile },
      { key: codeParamName, value: cleanCode },
      { key: 'appId', value: 'APP_ID' },
      { key: 'deviceId', value: 'DEVICE_ID' },
      { key: 'osType', value: 'OS_TYPE' },
      { key: 'geo', value: 'GEO' },
      { key: 'nonce', value: nonce }
    ]);
    return await this.doRequest(
      `${AUTH_HOST}/token/passwordless/smsLogin?${query}`,
      http.RequestMethod.POST,
      this.buildCasHeaders(true),
      '{}'
    );
  }

  /**
   * 短信验证码登录 Step 3 + 立即同步课表（兼容 smscode / smsCode 参数自动回落）
   */
  public async loginWithSmsAndSync(
    mobile: string,
    smsCode: string,
    nonce: string,
    onProgress: (msg: string) => void
  ): Promise<SchoolSyncOutcome> {
    const cleanMobile: string = mobile.trim();
    const cleanCode: string = smsCode.trim();
    if (cleanMobile.length !== 11 || cleanCode.length === 0 || nonce.length === 0) {
      return { success: false, message: '请先输入手机号并获取有效验证码' };
    }

    try {
      onProgress('校验短信验证码...');
      let resp: HttpRawResult = await this.callSmsLoginOnce(cleanMobile, cleanCode, nonce, 'smscode');
      this.saveCasCookies(resp.setCookies);

      // 若 smscode 参数被拒（如 HTTP 400 或业务码非 0），按 Android/iOS 协议自动回落尝试 smsCode
      let needRetryCamel: boolean = resp.status !== 200;
      if (!needRetryCamel) {
        try {
          const checkJson: CasEnvelope = JSON.parse(resp.body) as CasEnvelope;
          if (checkJson.code !== 0) {
            needRetryCamel = true;
          }
        } catch (parseErr) {
          needRetryCamel = true;
        }
      }
      if (needRetryCamel) {
        const retryResp: HttpRawResult = await this.callSmsLoginOnce(cleanMobile, cleanCode, nonce, 'smsCode');
        this.saveCasCookies(retryResp.setCookies);
        if (retryResp.status === 200) {
          resp = retryResp;
        }
      }

      if (resp.status !== 200) {
        const detail: string = extractCasServerMessage(resp.body, `HTTP ${resp.status}`);
        return { success: false, message: `短信登录失败 (HTTP ${resp.status})：${detail}` };
      }

      const json: CasEnvelope = JSON.parse(resp.body) as CasEnvelope;
      const dataObj: CasTokenData | undefined =
        json.data !== undefined && json.data !== null && typeof json.data === 'object'
          ? (json.data as CasTokenData)
          : undefined;
      const idToken: string = dataObj?.idToken ?? '';
      const refreshToken: string = dataObj?.refreshToken ?? '';
      if (json.code !== 0 || !isJwtTokenValid(idToken, true)) {
        const detail: string = extractCasServerMessage(resp.body, '短信验证码错误或已过期');
        return { success: false, message: detail };
      }

      this.credStore.saveTokenSession(cleanMobile, idToken, refreshToken, 'sms');
      return await this.synchronizeSchedule(onProgress);
    } catch (err) {
      const error = err as BusinessError;
      return { success: false, message: `短信登录失败：${error.message ?? '网络连接异常'}` };
    }
  }

  /**
   * 账号密码登录（内存换取 CAS Token，不落盘密码）+ 立即同步课表
   */
  public async loginWithPasswordAndSync(
    username: string,
    password: string,
    onProgress: (msg: string) => void
  ): Promise<SchoolSyncOutcome> {
    const cleanUser: string = username.trim();
    if (cleanUser.length === 0 || password.length === 0) {
      return { success: false, message: '请输入学号和密码' };
    }

    try {
      onProgress('验证校园统一认证...');
      this.casCookies.clear();
      const query: string = encodeFormPairs([
        { key: 'username', value: cleanUser },
        { key: 'password', value: password },
        { key: 'appId', value: 'APP_ID' },
        { key: 'deviceId', value: 'DEVICE_ID' },
        { key: 'osType', value: 'OS_TYPE' },
        { key: 'geo', value: 'GEO' }
      ]);

      const resp: HttpRawResult = await this.doRequest(
        `${AUTH_HOST}/token/password/passwordLogin?${query}`,
        http.RequestMethod.POST,
        this.buildCasHeaders(false),
        '{}'
      );
      this.saveCasCookies(resp.setCookies);
      if (resp.status !== 200) {
        const detail: string = extractCasServerMessage(resp.body, `HTTP ${resp.status}`);
        return { success: false, message: `认证失败 (HTTP ${resp.status})：${detail}` };
      }

      const json: CasEnvelope = JSON.parse(resp.body) as CasEnvelope;
      const dataObj: CasTokenData | undefined =
        json.data !== undefined && json.data !== null && typeof json.data === 'object'
          ? (json.data as CasTokenData)
          : undefined;
      const idToken: string = dataObj?.idToken ?? '';
      const refreshToken: string = dataObj?.refreshToken ?? '';
      if (json.code !== 0 || !isJwtTokenValid(idToken, true)) {
        const detail: string = extractCasServerMessage(resp.body, '学号或密码错误，学校拒绝了登录凭证');
        return { success: false, message: detail };
      }

      this.credStore.saveTokenSession(cleanUser, idToken, refreshToken, 'password');
      return await this.synchronizeSchedule(onProgress);
    } catch (err) {
      const error = err as BusinessError;
      return { success: false, message: `登录请求异常：${error.message ?? '请检查网络连接'}` };
    }
  }

  /**
   * 同步完整学期课表（含校内直连 + 公网 WebVPN 双通道自动回落）
   */
  public async synchronizeSchedule(onProgress: (msg: string) => void): Promise<SchoolSyncOutcome> {
    const creds = this.credStore.getCredentials();
    if (!isJwtTokenValid(creds.idToken)) {
      return { success: false, message: '校园登录态已过期，请重新登录校园账号' };
    }

    try {
      const session: JwSessionPair = await this.acquireJwSession(creds.idToken, onProgress);
      const token: string = session.token;
      const secret: string = session.secret;
      const useWebVpn: boolean = session.useWebVpn;

      onProgress(useWebVpn ? '读取教务业务类型（公网）...' : '读取教务业务类型...');
      const bizRaw: string = await this.callJwApi(
        '/common/get-biz-types',
        [
          { key: 'identity', value: '0' },
          { key: 'token', value: token }
        ],
        secret,
        useWebVpn
      );
      const bizArr: JwBizTypeItem[] = JSON.parse(bizRaw) as JwBizTypeItem[];
      if (bizArr.length === 0 || bizArr[0].id === undefined) {
        return { success: false, message: '未能读取教务业务类型' };
      }
      const bizId: string = `${bizArr[0].id}`;

      onProgress('读取当前学期信息...');
      const semRaw: string = await this.callJwApi(
        '/common/get-semester',
        [
          { key: 'biz_type_id', value: bizId },
          { key: 'token', value: token }
        ],
        secret,
        useWebVpn
      );
      const semResp: JwSemesterResponse = JSON.parse(semRaw) as JwSemesterResponse;
      const selected: JwSemesterItem | null = this.pickActiveSemester(semResp);
      if (selected === null || selected.id === undefined) {
        return { success: false, message: '未找到可用学期信息' };
      }

      const semId: string = `${selected.id}`;
      const semCode: string = selected.code !== undefined && selected.code.length > 0 ? selected.code : '2026-2027-1';
      const rawStartStr: string = selected.start_date ?? selected.startDate ?? '2026-09-07';
      const rawEndStr: string = selected.end_date ?? selected.endDate ?? '';

      const startMonday: Date = alignToMonday(parseYmdDate(rawStartStr));
      const endDate: Date = rawEndStr.length >= 10
        ? parseYmdDate(rawEndStr)
        : new Date(startMonday.getFullYear(), startMonday.getMonth(), startMonday.getDate() + 140);

      const allRows: JwCourseRow[] = [];
      let cursor: Date = new Date(startMonday.getTime());
      let weekIdx: number = 1;

      while (cursor.getTime() <= endDate.getTime() && weekIdx <= 24) {
        onProgress(`同步第 ${weekIdx} 周课表...`);
        const weekEndCandidate: Date = new Date(cursor.getFullYear(), cursor.getMonth(), cursor.getDate() + 6);
        const weekEnd: Date = weekEndCandidate.getTime() < endDate.getTime() ? weekEndCandidate : endDate;

        const weekRaw: string = await this.callJwApi(
          '/student/course/schedule/get-course-tables',
          [
            { key: 'biz_type_id', value: bizId },
            { key: 'end_date', value: formatDateYmd(weekEnd) },
            { key: 'semester_id', value: semId },
            { key: 'start_date', value: formatDateYmd(cursor) },
            { key: 'token', value: token }
          ],
          secret,
          useWebVpn
        );

        const weekRows: JwCourseRow[] = JSON.parse(weekRaw) as JwCourseRow[];
        for (let i = 0; i < weekRows.length; i++) {
          allRows.push(weekRows[i]);
        }

        cursor = new Date(cursor.getFullYear(), cursor.getMonth(), cursor.getDate() + 7);
        weekIdx += 1;
      }

      onProgress('整理课程时间与本地缓存...');
      const existing: ScheduleData = this.scheduleStore.loadCachedSchedule();
      const built: ScheduleData = this.buildScheduleFromRows(
        semId,
        semCode,
        startMonday,
        endDate,
        allRows,
        existing.exams,
        existing.grades
      );
      this.scheduleStore.saveScheduleCache(built);

      return {
        success: true,
        message: `已同步 ${semCode} 学期共 ${built.courses.length} 组课程`,
        schedule: built
      };
    } catch (err) {
      const error = err as Error;
      hilog.error(DOMAIN, TAG, 'synchronizeSchedule error: %{public}s', error.message);
      return { success: false, message: error.message.length > 0 ? error.message : '课表同步失败，请稍后重试' };
    }
  }

  /**
   * 同步真实考试安排与全学期成绩（get-exam-tasks + get-grades）
   */
  public async synchronizeAcademic(onProgress: (msg: string) => void): Promise<AcademicSyncOutcome> {
    const creds = this.credStore.getCredentials();
    if (!isJwtTokenValid(creds.idToken)) {
      return { success: false, message: '请先在设置中登录校园账号' };
    }

    try {
      const session: JwSessionPair = await this.acquireJwSession(creds.idToken, onProgress);
      const token: string = session.token;
      const secret: string = session.secret;
      const useWebVpn: boolean = session.useWebVpn;

      onProgress('读取学业考试安排...');
      const bizRaw: string = await this.callJwApi(
        '/common/get-biz-types',
        [
          { key: 'identity', value: '0' },
          { key: 'token', value: token }
        ],
        secret,
        useWebVpn
      );
      const bizArr: JwBizTypeItem[] = JSON.parse(bizRaw) as JwBizTypeItem[];
      const bizId: string = bizArr.length > 0 && bizArr[0].id !== undefined ? `${bizArr[0].id}` : '1';

      const semRaw: string = await this.callJwApi(
        '/common/get-semester',
        [
          { key: 'biz_type_id', value: bizId },
          { key: 'token', value: token }
        ],
        secret,
        useWebVpn
      );
      const semResp: JwSemesterResponse = JSON.parse(semRaw) as JwSemesterResponse;
      const selected: JwSemesterItem | null = this.pickActiveSemester(semResp);
      const semId: string = selected !== null && selected.id !== undefined ? `${selected.id}` : '';

      const cached: ScheduleData = this.scheduleStore.loadCachedSchedule();
      let exams: ExamItem[] = [];
      let grades: GradeItem[] = [];
      let examsFetched: boolean = false;
      let gradesFetched: boolean = false;
      let examErr: string = '';
      let gradeErr: string = '';

      try {
        const examsRaw: string = await this.callJwApi(
          '/student/exam/schedule/lesson/get-exam-tasks',
          [
            { key: 'biz_type_id', value: bizId },
            { key: 'semester_id', value: semId },
            { key: 'token', value: token }
          ],
          secret,
          useWebVpn
        );
        const examRows: JwExamRow[] = parseExamRowsFromRaw(examsRaw);
        for (let i = 0; i < examRows.length; i++) {
          const r: JwExamRow = examRows[i];
          const tStart: string = (r.time_start ?? '').trim();
          const tEnd: string = (r.time_end ?? '').trim();
          const rangeStr: string = tStart.length > 0 && tEnd.length > 0 ? `${tStart}–${tEnd}` : (tStart.length > 0 ? tStart : '时间待定');
          const seatRaw: string = (r.seat_no ?? r.seat_number ?? '').trim();
          const item: ExamItem = {
            id: r.exam_task_id !== undefined ? `sync_${r.exam_task_id}` : `sync_${i}_${r.date ?? ''}`,
            courseCode: (r.course_code ?? '').trim(),
            courseName: (r.course_name ?? '未命名考试').trim(),
            examType: (r.exam_type_name ?? '期末考试').trim(),
            date: (r.date ?? '').trim(),
            timeRange: rangeStr,
            location: cleanExamPlaceName(r.place_name ?? '待公布'),
            seatNumber: seatRaw.length > 0 ? (seatRaw.includes('座位') ? seatRaw : `座位 ${seatRaw}`) : '',
            remark: (r.remark ?? '').trim(),
            finished: r.finished === true || r.finished === 1 || r.finished === 'true'
          };
          exams.push(item);
        }
        examsFetched = true;
      } catch (e) {
        const ex = e as Error;
        examErr = ex.message.length > 0 ? ex.message : '考试安排接口异常';
        hilog.warn(DOMAIN, TAG, 'get-exam-tasks failed: %{public}s', examErr);
      }

      onProgress('读取全学期成绩单...');
      try {
        const gradesRaw: string = await this.callJwApi(
          '/student/exam/grade/get-grades',
          [
            { key: 'biz_type_id', value: bizId },
            { key: 'kind', value: 'all' },
            { key: 'token', value: token }
          ],
          secret,
          useWebVpn
        );
        const trimmedGrades: string = gradesRaw.trim();
        if (trimmedGrades.startsWith('{')) {
          const gradesResp: JwGradesResponse = JSON.parse(trimmedGrades) as JwGradesResponse;
          const semList: JwGradeSemesterRow[] = gradesResp.semester_lessons ?? [];
          for (let i = 0; i < semList.length; i++) {
            const semRow: JwGradeSemesterRow = semList[i];
            const termCode: string = (semRow.code ?? '').trim();
            const lessons: JwGradeLessonRow[] = semRow.lessons ?? [];
            for (let j = 0; j < lessons.length; j++) {
              const l: JwGradeLessonRow = lessons[j];
              const creditNum: number = Number(l.course_credit ?? 0);
              const gpNum: number = Number(l.course_gp ?? 0);
              const gradeItem: GradeItem = {
                id: l.id !== undefined ? `g_${l.id}_${termCode}` : `g_${i}_${j}`,
                courseCode: (l.course_code ?? '').trim(),
                courseName: (l.course_name ?? '未知课程').trim(),
                term: termCode,
                credit: Number.isNaN(creditNum) ? 0 : creditNum,
                score: (l.score_text ?? '--').trim(),
                gpa: Number.isNaN(gpNum) ? undefined : gpNum,
                passed: l.passed === true || l.passed === 1 || l.passed === 'true',
                courseType: (l.course_type ?? '').trim()
              };
              grades.push(gradeItem);
            }
          }
        }
        gradesFetched = true;
      } catch (e) {
        const ge = e as Error;
        gradeErr = ge.message.length > 0 ? ge.message : '成绩接口异常';
        hilog.warn(DOMAIN, TAG, 'get-grades failed: %{public}s', gradeErr);
      }

      if (!examsFetched && !gradesFetched) {
        return {
          success: false,
          message: `考试：${examErr}；成绩：${gradeErr}`
        };
      }

      const customExams: ExamItem[] = [];
      for (let i = 0; i < cached.exams.length; i++) {
        if (cached.exams[i].isCustom === true || cached.exams[i].id.startsWith('custom_')) {
          customExams.push(cached.exams[i]);
        }
      }
      const syncedExams: ExamItem[] = examsFetched ? exams : (cached.isMock ? [] : cached.exams);
      const finalExams: ExamItem[] = [];
      for (let i = 0; i < syncedExams.length; i++) {
        if (syncedExams[i].isCustom !== true && !syncedExams[i].id.startsWith('custom_')) {
          finalExams.push(syncedExams[i]);
        }
      }
      for (let i = 0; i < customExams.length; i++) {
        finalExams.push(customExams[i]);
      }
      const finalGrades: GradeItem[] = gradesFetched ? grades : (cached.isMock ? [] : cached.grades);

      const updatedSchedule: ScheduleData = {
        version: cached.version,
        updatedAt: Date.now(),
        semester: cached.semester,
        courses: cached.courses,
        exams: finalExams,
        grades: finalGrades,
        isMock: false
      };
      this.scheduleStore.saveScheduleCache(updatedSchedule);

      let msg: string = `已同步 ${finalExams.length} 场考试与 ${finalGrades.length} 条成绩`;
      if (!examsFetched && examErr.length > 0) {
        msg = `成绩已同步 (${finalGrades.length} 条)，考试获取失败：${examErr}`;
      } else if (!gradesFetched && gradeErr.length > 0) {
        msg = `考试已同步 (${finalExams.length} 场)，成绩获取失败：${gradeErr}`;
      }

      return {
        success: true,
        message: msg,
        exams: finalExams,
        grades: finalGrades
      };
    } catch (err) {
      const error = err as Error;
      return { success: false, message: error.message.length > 0 ? error.message : '同步考试与成绩失败' };
    }
  }

  /**
   * 供 UtilitySyncClient 复用的公网 WebVPN 换票逻辑
   */
  public async ensureWebVpnCookie(idToken: string, forceRefresh: boolean): Promise<boolean> {
    if (!forceRefresh && this.credStore.hasWebVpnSession()) {
      return true;
    }
    if (forceRefresh) {
      this.credStore.clearWebVpnSession();
    }

    // HarmonyOS @kit.NetworkKit 自动跟随 302：先直接携带 idToken 经 CAS 换取 WebVPN 票据
    const vpnCasUrl: string =
      `${AUTH_HOST}/cas/login?idToken=${encodeURIComponent(idToken)}&service=${encodeURIComponent(`${WEBVPN_HOST}/login?cas_login=true`)}`;
    const query: string = encodeFormPairs([
      { key: 'redirectURI', value: '/student/course-table' },
      { key: 'token', value: idToken }
    ]);
    let currentUrl: string = vpnCasUrl;
    let triedSuperApp: boolean = false;

    for (let hop = 0; hop < 8; hop++) {
      const headers: Record<string, string> = {
        'Accept': 'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
        'Accept-Language': 'zh-CN',
        'User-Agent': JW_UA,
        'Referer': WECHAT_REFERER,
        'x-id-token': idToken
      };
      const vpnCookie: string = this.credStore.buildWebVpnCookieHeader();
      if (vpnCookie.length > 0) {
        headers['Cookie'] = vpnCookie;
      }

      const resp: HttpRawResult = await this.doRequest(currentUrl, http.RequestMethod.GET, headers, undefined);
      this.rememberWebVpnCookies(resp.setCookies);

      const isRedirect: boolean = resp.status >= 300 && resp.status < 400 && resp.location.length > 0;
      const nextResolved: string = isRedirect ? resolveRelativeUrl(currentUrl, resp.location) : '';
      const redirectingToAuth: boolean = nextResolved.startsWith(AUTH_HOST) || nextResolved.includes('/login');

      if (
        this.credStore.hasWebVpnSession() &&
        ((resp.status === 200 && !resp.body.includes('/cas/login')) ||
          (isRedirect && !redirectingToAuth && nextResolved.startsWith(WEBVPN_HOST)))
      ) {
        return true;
      }

      if (isRedirect && nextResolved.length > 0) {
        let nextUrl: string = nextResolved;
        if (nextUrl.includes('/cas/login') && !nextUrl.includes('idToken=')) {
          const sep: string = nextUrl.includes('?') ? '&' : '?';
          nextUrl = `${nextUrl}${sep}idToken=${encodeURIComponent(idToken)}`;
        }
        currentUrl = nextUrl;
      } else if (!triedSuperApp) {
        triedSuperApp = true;
        currentUrl = `${WEBVPN_API}/super/app/index?${query}`;
      } else {
        break;
      }
    }

    return this.credStore.hasWebVpnSession();
  }

  private async acquireJwSession(idToken: string, onProgress: (msg: string) => void): Promise<JwSessionPair> {
    const bootstrapSecret: string = this.credStore.getCredentials().bootstrapSecret || PUBLIC_BOOTSTRAP_SECRET;

    try {
      onProgress('交换教务凭证（校内直连）...');
      const direct: JwLoginTokenData = await this.exchangeJwLoginToken(idToken, bootstrapSecret, false);
      if (direct.token !== undefined && direct.secret !== undefined) {
        this.credStore.setSessionToken(direct.token);
        return { token: direct.token, secret: direct.secret, useWebVpn: false };
      }
    } catch (directErr) {
      hilog.warn(DOMAIN, TAG, 'Direct JW failed, falling back to WebVPN...');
    }

    onProgress('切换公网 WebVPN 通道...');
    const vpnOk: boolean = await this.ensureWebVpnCookie(idToken, false);
    if (!vpnOk) {
      const retryOk: boolean = await this.ensureWebVpnCookie(idToken, true);
      if (!retryOk) {
        throw new Error('公网 WebVPN 通道换票失败，请确认网络正常或重新登录');
      }
    }

    const vpnData: JwLoginTokenData = await this.exchangeJwLoginToken(idToken, bootstrapSecret, true);
    if (vpnData.token === undefined || vpnData.secret === undefined) {
      throw new Error('公网教务凭证交换失败');
    }
    this.credStore.setSessionToken(vpnData.token);
    return { token: vpnData.token, secret: vpnData.secret, useWebVpn: true };
  }

  private async exchangeJwLoginToken(
    idToken: string,
    bootstrapSecret: string,
    useWebVpn: boolean
  ): Promise<JwLoginTokenData> {
    const raw: string = await this.callJwApi(
      '/super/app/login-token',
      [{ key: 'userToken', value: idToken }],
      bootstrapSecret,
      useWebVpn
    );
    const data: JwLoginTokenData = JSON.parse(raw) as JwLoginTokenData;
    if (data.login_status !== 'true' || !data.token || !data.secret) {
      throw new Error('教务系统登录态交换失败');
    }
    return data;
  }

  private async callJwApi(
    path: string,
    params: KeyValuePair[],
    signKey: string,
    useWebVpn: boolean
  ): Promise<string> {
    const signedPairs: KeyValuePair[] = signEamsParams(params, signKey);
    const formBody: string = encodeFormPairs(signedPairs);
    const url: string = useWebVpn ? `${WEBVPN_API}${path}?${WEBVPN_QUERY_FLAG}` : `${JW_API}${path}`;

    let tokenHeader: string = '';
    for (let i = 0; i < params.length; i++) {
      if (params[i].key === 'token') {
        tokenHeader = params[i].value;
      }
    }

    const headers: Record<string, string> = {
      'Accept': 'application/json, text/plain, */*',
      'Accept-Language': 'zh-CN',
      'User-Agent': JW_UA,
      'Content-Type': 'application/x-www-form-urlencoded',
      'Origin': useWebVpn ? WEBVPN_HOST : JW_HOST,
      'Referer': useWebVpn ? `${WEBVPN_JW_PREFIX}/app-web/` : `${JW_HOST}/app-web/`
    };
    if (tokenHeader.length > 0) {
      headers['token'] = tokenHeader;
    }

    const cookieParts: string[] = [];
    if (useWebVpn) {
      const vpnCookie: string = this.credStore.buildWebVpnCookieHeader();
      if (vpnCookie.length > 0) {
        cookieParts.push(vpnCookie);
      }
    }
    if (this.routingCookie.length > 0) {
      cookieParts.push(`SVRNAME=${this.routingCookie}`);
    }
    if (cookieParts.length > 0) {
      headers['Cookie'] = cookieParts.join('; ');
    }

    const resp: HttpRawResult = await this.doRequest(url, http.RequestMethod.POST, headers, formBody);
    this.rememberRoutingCookie(resp.setCookies);
    if (useWebVpn) {
      this.rememberWebVpnCookies(resp.setCookies);
    }

    if (resp.status !== 200) {
      throw new Error(`教务接口响应异常 (HTTP ${resp.status})`);
    }
    const envelope: JwEnvelope = JSON.parse(resp.body) as JwEnvelope;
    if (envelope.err_code !== '00000') {
      throw new Error(`教务业务异常：${envelope.err_msg ?? envelope.err_code ?? '未知错误'}`);
    }
    const bizData: string = envelope.business_data ?? '';
    return decodeBase64ToUtf8(bizData);
  }

  private pickActiveSemester(resp: JwSemesterResponse): JwSemesterItem | null {
    const list: JwSemesterItem[] = resp.semesters ?? [];
    if (list.length === 0) {
      return null;
    }
    const curId: string = resp.cur_semester_id !== undefined ? `${resp.cur_semester_id}` : '';
    const todayMs: number = Date.now();

    for (let i = 0; i < list.length; i++) {
      const item: JwSemesterItem = list[i];
      const sStr: string = item.start_date ?? item.startDate ?? '';
      const eStr: string = item.end_date ?? item.endDate ?? '';
      if (sStr.length >= 10 && eStr.length >= 10) {
        const sMs: number = parseYmdDate(sStr).getTime();
        const eMs: number = parseYmdDate(eStr).getTime();
        if (todayMs >= sMs && todayMs <= eMs) {
          return item;
        }
      }
    }

    for (let i = 0; i < list.length; i++) {
      const item: JwSemesterItem = list[i];
      if ((curId.length > 0 && `${item.id}` === curId) || item.current === true || item.is_current === true) {
        return item;
      }
    }
    return list[list.length - 1];
  }

  private buildScheduleFromRows(
    semesterId: string,
    semesterCode: string,
    startMonday: Date,
    endDate: Date,
    rows: JwCourseRow[],
    existingExams: ExamItem[],
    existingGrades: GradeItem[]
  ): ScheduleData {
    const courseMap: Map<string, CourseItem> = new Map<string, CourseItem>();
    const rangeMap: Map<string, SectionTimeRange> = new Map<string, SectionTimeRange>();

    for (let i = 0; i < rows.length; i++) {
      const row: JwCourseRow = rows[i];
      const dateStr: string = (row.date ?? '').trim();
      if (dateStr.length < 10) {
        continue;
      }
      const rowDate: Date = parseYmdDate(dateStr);
      const diffDays: number = Math.floor((rowDate.getTime() - startMonday.getTime()) / 86400000);
      const weekNum: number = Math.floor(diffDays / 7) + 1;
      if (weekNum < 1 || weekNum > 30) {
        continue;
      }

      const jsDay: number = rowDate.getDay();
      const dayOfWeek: number = jsDay === 0 ? 7 : jsDay;
      const startSec: number = row.start_unit ?? 1;
      const endSec: number = row.end_unit ?? startSec;
      const startTime: string = (row.start_time ?? '').trim();
      const endTime: string = (row.end_time ?? '').trim();

      if (startTime.length >= 5 && endTime.length >= 5) {
        const rangeKey: string = `${startSec}-${endSec}`;
        if (!rangeMap.has(rangeKey)) {
          rangeMap.set(rangeKey, {
            startSection: startSec,
            endSection: endSec,
            startTime: startTime,
            endTime: endTime
          });
        }
      }

      const roomNames: string[] = [];
      const roomAddrs: string[] = [];
      const rooms: JwNamedItem[] = row.rooms ?? [];
      for (let r = 0; r < rooms.length; r++) {
        const rn: string = (rooms[r].name ?? '').trim();
        const ra: string = (rooms[r].address ?? '').trim();
        if (rn.length > 0 && !roomNames.includes(rn)) {
          roomNames.push(rn);
        }
        if (ra.length > 0 && !roomAddrs.includes(ra)) {
          roomAddrs.push(ra);
        }
      }

      const teacherNames: string[] = [];
      const teachers: JwNamedItem[] = row.teachers ?? [];
      for (let t = 0; t < teachers.length; t++) {
        const tn: string = (teachers[t].name ?? '').trim();
        if (tn.length > 0 && !teacherNames.includes(tn)) {
          teacherNames.push(tn);
        }
      }

      const name: string = (row.course_name ?? '未命名课程').trim();
      const locationStr: string = roomNames.join(' / ');
      const teacherStr: string = teacherNames.join(' / ');
      const lessonIdStr: string = row.lesson_id !== undefined ? `${row.lesson_id}` : name;
      const groupKey: string = `${lessonIdStr}|${dayOfWeek}|${startSec}|${endSec}|${locationStr}`;

      const existingCourse: CourseItem | undefined = courseMap.get(groupKey);
      if (existingCourse !== undefined) {
        if (!existingCourse.weeks.includes(weekNum)) {
          existingCourse.weeks.push(weekNum);
          existingCourse.weeks.sort((a: number, b: number) => a - b);
        }
      } else {
        const newCourse: CourseItem = {
          id: `${lessonIdStr}-${dayOfWeek}-${startSec}`,
          name: name,
          teacher: teacherStr,
          location: locationStr,
          roomAddress: roomAddrs.join(' / '),
          dayOfWeek: dayOfWeek,
          startSection: startSec,
          endSection: endSec,
          startTime: startTime.length > 0 ? startTime : undefined,
          endTime: endTime.length > 0 ? endTime : undefined,
          weeks: [weekNum],
          weekState: (row.weekstate ?? '').trim(),
          colorHex: pickCourseColor(name),
          courseCode: (row.course_code ?? '').trim(),
          lessonNo: (row.lesson_no ?? '').trim(),
          studentCount: row.teachclass_std_count
        };
        courseMap.set(groupKey, newCourse);
      }
    }

    const courses: CourseItem[] = [];
    courseMap.forEach((value: CourseItem) => {
      courses.push(value);
    });

    const sectionRanges: SectionTimeRange[] = [];
    rangeMap.forEach((value: SectionTimeRange) => {
      sectionRanges.push(value);
    });
    if (sectionRanges.length === 0) {
      for (let i = 0; i < DEFAULT_SECTION_TIME_RANGES.length; i++) {
        sectionRanges.push(DEFAULT_SECTION_TIME_RANGES[i]);
      }
    }

    const totalWeeks: number = Math.max(
      18,
      Math.ceil((endDate.getTime() - startMonday.getTime()) / (7 * 86400000)) + 1
    );

    const semConfig: SemesterConfig = {
      semesterId: semesterId,
      semesterCode: semesterCode,
      semesterName: semesterCode,
      startDate: formatDateYmd(startMonday),
      endDate: formatDateYmd(endDate),
      totalWeeks: totalWeeks,
      sectionsPerDay: 12,
      sectionTimes: DEFAULT_SECTION_TIMES,
      sectionTimeRanges: sectionRanges
    };

    const schedule: ScheduleData = {
      version: 2,
      updatedAt: Date.now(),
      semester: semConfig,
      courses: courses,
      exams: existingExams,
      grades: existingGrades,
      isMock: false
    };
    return schedule;
  }

  private saveCasCookies(setCookies: string[]): void {
    for (let i = 0; i < setCookies.length; i++) {
      const pair: string = setCookies[i].split(';')[0].trim();
      const eqIdx: number = pair.indexOf('=');
      if (eqIdx > 0) {
        const name: string = pair.substring(0, eqIdx).trim();
        const val: string = pair.substring(eqIdx + 1).trim();
        if (name.length > 0 && val.length > 0) {
          this.casCookies.set(name, val);
        }
      }
    }
  }

  private buildCasCookieHeader(): string {
    const parts: string[] = [];
    this.casCookies.forEach((val: string, key: string) => {
      parts.push(`${key}=${val}`);
    });
    return parts.join('; ');
  }

  private rememberRoutingCookie(setCookies: string[]): void {
    for (let i = 0; i < setCookies.length; i++) {
      const pair: string = setCookies[i].split(';')[0].trim();
      if (pair.startsWith('SVRNAME=')) {
        const val: string = pair.substring('SVRNAME='.length).trim();
        if (val.length > 0) {
          this.routingCookie = val;
        }
      }
    }
  }

  private rememberWebVpnCookies(setCookies: string[]): void {
    let ticket: string = '';
    let route: string = '';
    let refresh: string = '';
    for (let i = 0; i < setCookies.length; i++) {
      const pair: string = setCookies[i].split(';')[0].trim();
      const eqIdx: number = pair.indexOf('=');
      if (eqIdx <= 0) {
        continue;
      }
      const name: string = pair.substring(0, eqIdx).trim();
      const val: string = pair.substring(eqIdx + 1).trim();
      if (name === 'wengine_vpn_ticketwebvpn_hstc_edu_cn') {
        ticket = val;
      } else if (name === 'route') {
        route = val;
      } else if (name === 'refresh') {
        refresh = val;
      }
    }
    if (ticket.length > 0 || route.length > 0 || refresh.length > 0) {
      this.credStore.setWebVpnCookies(ticket, route, refresh);
    }
  }

  private async doRequest(
    url: string,
    method: http.RequestMethod,
    headers: Record<string, string>,
    body: string | undefined
  ): Promise<HttpRawResult> {
    const req: http.HttpRequest = http.createHttp();
    try {
      const opts: http.HttpRequestOptions = {
        method: method,
        header: headers,
        extraData: body,
        connectTimeout: CONNECT_TIMEOUT_MS,
        readTimeout: READ_TIMEOUT_MS,
        expectDataType: http.HttpDataType.STRING
      };
      const resp: http.HttpResponse = await req.request(url, opts);
      const rawBody: string = typeof resp.result === 'string' ? resp.result : '';
      return {
        status: resp.responseCode,
        body: rawBody,
        location: extractLocationHeader(resp.header),
        setCookies: extractSetCookies(resp.header, resp.cookies)
      };
    } catch (err) {
      const error = err as BusinessError;
      const msg: string = error.message !== undefined && error.message.length > 0
        ? error.message
        : `网络请求失败 (code: ${error.code ?? -1})`;
      hilog.warn(DOMAIN, TAG, 'HTTP request failed: %{public}s', msg);
      throw new Error(msg);
    } finally {
      req.destroy();
    }
  }
}
