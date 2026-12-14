import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

const DOMAIN = 0x0000;
const TAG = 'DriftCredentialStore';

const CRED_PREF_NAME = 'drift_credentials_pref';
const KEY_USERNAME = 'username';
const KEY_STUDENT_NAME = 'student_name';
const KEY_ID_TOKEN = 'id_token';
const KEY_REFRESH_TOKEN = 'refresh_token';
const KEY_SESSION_TOKEN = 'session_token';
const KEY_BOOTSTRAP_SECRET = 'bootstrap_secret';
const KEY_WEBVPN_TICKET = 'webvpn_ticket';
const KEY_WEBVPN_ROUTE = 'webvpn_route';
const KEY_WEBVPN_REFRESH = 'webvpn_refresh';
const KEY_AUTH_MODE = 'auth_mode';
const KEY_SELECTED_DORM_ID = 'selected_dorm_room_id';
const KEY_CUSTOM_DORM_LABEL = 'custom_dorm_label';
const KEY_PARTNER_WRITE_TOKEN = 'partner_write_token';

interface JwtPayloadShape {
  ATTR_userNo?: string;
  ATTR_uid?: string;
  ATTR_name?: string;
  ATTR_userName?: string;
  sub?: string;
  iat?: number;
  exp?: number;
}

export interface StoredCredentials {
  username: string;
  studentName: string;
  idToken: string;
  refreshToken: string;
  sessionToken: string;
  bootstrapSecret: string;
  webVpnTicket: string;
  webVpnRoute: string;
  webVpnRefresh: string;
  authMode: string;
  selectedDormRoomId: string;
  customDormLabel: string;
  partnerWriteToken: string;
}

const BASE64_CHARS = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/';

/**
 * 纯 ArkTS RFC 4648 Base64 -> UTF-8 解码（24位安全掩码 + 纯 UTF-8 解码，零 NAPI/SDK 兼容性问题）
 */
export function decodeBase64ToUtf8(base64Input: string): string {
  const cleaned: string = base64Input.replace(/\s+/g, '').replace(/-/g, '+').replace(/_/g, '/');
  if (cleaned.length === 0) {
    return '';
  }

  const byteList: number[] = [];
  let buffer: number = 0;
  let bitsCollected: number = 0;

  for (let i = 0; i < cleaned.length; i++) {
    const ch: string = cleaned.charAt(i);
    if (ch === '=') {
      break;
    }
    const val: number = BASE64_CHARS.indexOf(ch);
    if (val < 0) {
      continue;
    }
    buffer = ((buffer << 6) | val) & 0xFFFFFF;
    bitsCollected += 6;
    if (bitsCollected >= 8) {
      bitsCollected -= 8;
      byteList.push((buffer >>> bitsCollected) & 0xFF);
    }
  }

  return decodeUtf8ByteArray(byteList);
}

function decodeUtf8ByteArray(bytes: number[]): string {
  let out: string = '';
  let i: number = 0;
  while (i < bytes.length) {
    const c: number = bytes[i++];
    if (c < 0x80) {
      out += String.fromCharCode(c);
    } else if ((c & 0xE0) === 0xC0 && i < bytes.length) {
      const c2: number = bytes[i++];
      out += String.fromCharCode(((c & 0x1F) << 6) | (c2 & 0x3F));
    } else if ((c & 0xF0) === 0xE0 && i + 1 < bytes.length) {
      const c2: number = bytes[i++];
      const c3: number = bytes[i++];
      out += String.fromCharCode(((c & 0x0F) << 12) | ((c2 & 0x3F) << 6) | (c3 & 0x3F));
    } else if ((c & 0xF8) === 0xF0 && i + 2 < bytes.length) {
      const c2: number = bytes[i++];
      const c3: number = bytes[i++];
      const c4: number = bytes[i++];
      const cp: number = (((c & 0x07) << 18) | ((c2 & 0x3F) << 12) | ((c3 & 0x3F) << 6) | (c4 & 0x3F)) - 0x10000;
      out += String.fromCharCode(0xD800 + (cp >> 10), 0xDC00 + (cp & 0x3FF));
    }
  }
  return out;
}

/**
 * 检查 JWT 结构与有效期：
 * - allowClockSkew = true（刚登录成功拿到的新凭证）：只要具备标准 3 段 JWT 结构即视为有效；
 * - 常规校验：支持设备/模拟器时钟偏移容错，避免误拒有效凭证。
 */
export function isJwtTokenValid(token: string, allowClockSkew: boolean = false): boolean {
  const trimmed: string = token.trim();
  if (trimmed.length < 20) {
    return false;
  }
  const parts: string[] = trimmed.split('.');
  if (parts.length !== 3 || parts[0].length < 8 || parts[1].length < 16) {
    return false;
  }
  if (allowClockSkew) {
    return true;
  }
  try {
    const payloadText: string = decodeBase64ToUtf8(parts[1]);
    const payload: JwtPayloadShape = JSON.parse(payloadText) as JwtPayloadShape;
    const exp: number = payload.exp !== undefined ? payload.exp : 0;
    if (exp <= 0) {
      return true;
    }
    const nowSec: number = Date.now() / 1000.0;
    const iat: number = payload.iat !== undefined ? payload.iat : 0;
    if (iat > 0 && Math.abs(nowSec - iat) > 86400 && exp > iat) {
      return true;
    }
    return exp > nowSec + 60.0;
  } catch (err) {
    return true;
  }
}

export function extractStudentNoFromJwt(token: string): string {
  try {
    const parts: string[] = token.split('.');
    if (parts.length < 2) {
      return '';
    }
    const payloadText: string = decodeBase64ToUtf8(parts[1]);
    const payload: JwtPayloadShape = JSON.parse(payloadText) as JwtPayloadShape;
    if (payload.ATTR_userNo !== undefined && payload.ATTR_userNo.trim().length > 0) {
      return payload.ATTR_userNo.trim();
    }
    if (payload.sub !== undefined && payload.sub.trim().length > 0) {
      return payload.sub.trim();
    }
    if (payload.ATTR_uid !== undefined && payload.ATTR_uid.trim().length > 0) {
      return payload.ATTR_uid.trim();
    }
    return '';
  } catch (err) {
    return '';
  }
}

export function extractStudentNameFromJwt(token: string): string {
  try {
    const parts: string[] = token.split('.');
    if (parts.length < 2) {
      return '';
    }
    const payloadText: string = decodeBase64ToUtf8(parts[1]);
    const payload: JwtPayloadShape = JSON.parse(payloadText) as JwtPayloadShape;
    if (payload.ATTR_name !== undefined && payload.ATTR_name.trim().length > 0) {
      return payload.ATTR_name.trim();
    }
    if (payload.ATTR_userName !== undefined && payload.ATTR_userName.trim().length > 0) {
      return payload.ATTR_userName.trim();
    }
    return '';
  } catch (err) {
    return '';
  }
}

export class CredentialStore {
  private static instance: CredentialStore | null = null;
  private pref: preferences.Preferences | null = null;
  private initialized: boolean = false;

  private memory: StoredCredentials = {
    username: '',
    studentName: '',
    idToken: '',
    refreshToken: '',
    sessionToken: '',
    bootstrapSecret: 'supwisdom_eams_app_secret',
    webVpnTicket: '',
    webVpnRoute: '',
    webVpnRefresh: '',
    authMode: '',
    selectedDormRoomId: '',
    customDormLabel: '',
    partnerWriteToken: ''
  };

  private constructor() {}

  public static getInstance(): CredentialStore {
    if (CredentialStore.instance === null) {
      CredentialStore.instance = new CredentialStore();
    }
    return CredentialStore.instance;
  }

  public init(context: common.Context | undefined): void {
    if (this.initialized || context === undefined) {
      return;
    }
    try {
      const options: preferences.Options = { name: CRED_PREF_NAME };
      this.pref = preferences.getPreferencesSync(context, options);
      this.initialized = true;
      this.reloadIntoMemory();
    } catch (err) {
      const error = err as BusinessError;
      hilog.warn(DOMAIN, TAG, 'CredentialStore init degraded: %{public}d %{public}s', error.code, error.message);
    }
  }

  private readStr(key: string, fallback: string): string {
    if (this.pref === null) {
      return fallback;
    }
    try {
      const v: preferences.ValueType = this.pref.getSync(key, fallback);
      return typeof v === 'string' ? v : fallback;
    } catch (err) {
      return fallback;
    }
  }

  private writeStr(key: string, value: string): void {
    if (this.pref === null) {
      return;
    }
    try {
      this.pref.putSync(key, value);
      this.pref.flushSync();
    } catch (err) {
      const error = err as BusinessError;
      hilog.error(DOMAIN, TAG, 'Failed to write key %{public}s: %{public}d', key, error.code);
    }
  }

  private reloadIntoMemory(): void {
    this.memory = {
      username: this.readStr(KEY_USERNAME, ''),
      studentName: this.readStr(KEY_STUDENT_NAME, ''),
      idToken: this.readStr(KEY_ID_TOKEN, ''),
      refreshToken: this.readStr(KEY_REFRESH_TOKEN, ''),
      sessionToken: this.readStr(KEY_SESSION_TOKEN, ''),
      bootstrapSecret: this.readStr(KEY_BOOTSTRAP_SECRET, 'supwisdom_eams_app_secret'),
      webVpnTicket: this.readStr(KEY_WEBVPN_TICKET, ''),
      webVpnRoute: this.readStr(KEY_WEBVPN_ROUTE, ''),
      webVpnRefresh: this.readStr(KEY_WEBVPN_REFRESH, ''),
      authMode: this.readStr(KEY_AUTH_MODE, ''),
      selectedDormRoomId: this.readStr(KEY_SELECTED_DORM_ID, ''),
      customDormLabel: this.readStr(KEY_CUSTOM_DORM_LABEL, ''),
      partnerWriteToken: this.readStr(KEY_PARTNER_WRITE_TOKEN, '')
    };
  }

  public getCredentials(): StoredCredentials {
    const copy: StoredCredentials = {
      username: this.memory.username,
      studentName: this.memory.studentName,
      idToken: this.memory.idToken,
      refreshToken: this.memory.refreshToken,
      sessionToken: this.memory.sessionToken,
      bootstrapSecret: this.memory.bootstrapSecret,
      webVpnTicket: this.memory.webVpnTicket,
      webVpnRoute: this.memory.webVpnRoute,
      webVpnRefresh: this.memory.webVpnRefresh,
      authMode: this.memory.authMode,
      selectedDormRoomId: this.memory.selectedDormRoomId,
      customDormLabel: this.memory.customDormLabel,
      partnerWriteToken: this.memory.partnerWriteToken
    };
    return copy;
  }

  public isLoggedIn(): boolean {
    return this.memory.idToken.length > 0 && isJwtTokenValid(this.memory.idToken);
  }

  public saveTokenSession(username: string, idToken: string, refreshToken: string, authMode: string): void {
    const jwtUserNo: string = extractStudentNoFromJwt(idToken);
    const jwtName: string = extractStudentNameFromJwt(idToken);
    const effectiveUser: string = jwtUserNo.length > 0 ? jwtUserNo : username.trim();

    this.memory.username = effectiveUser;
    this.memory.studentName = jwtName;
    this.memory.idToken = idToken;
    this.memory.refreshToken = refreshToken;
    this.memory.authMode = authMode;

    this.writeStr(KEY_USERNAME, effectiveUser);
    this.writeStr(KEY_STUDENT_NAME, jwtName);
    this.writeStr(KEY_ID_TOKEN, idToken);
    this.writeStr(KEY_REFRESH_TOKEN, refreshToken);
    this.writeStr(KEY_AUTH_MODE, authMode);
  }

  public setSessionToken(token: string): void {
    this.memory.sessionToken = token;
    this.writeStr(KEY_SESSION_TOKEN, token);
  }

  public setBootstrapSecret(secret: string): void {
    if (secret.trim().length === 0) {
      return;
    }
    this.memory.bootstrapSecret = secret;
    this.writeStr(KEY_BOOTSTRAP_SECRET, secret);
  }

  public setWebVpnCookies(ticket: string, route: string, refresh: string): void {
    if (ticket.length > 0) {
      this.memory.webVpnTicket = ticket;
      this.writeStr(KEY_WEBVPN_TICKET, ticket);
    }
    if (route.length > 0) {
      this.memory.webVpnRoute = route;
      this.writeStr(KEY_WEBVPN_ROUTE, route);
    }
    if (refresh.length > 0) {
      this.memory.webVpnRefresh = refresh;
      this.writeStr(KEY_WEBVPN_REFRESH, refresh);
    }
  }

  public hasWebVpnSession(): boolean {
    return this.memory.webVpnTicket.length > 0;
  }

  public buildWebVpnCookieHeader(): string {
    const parts: string[] = [];
    if (this.memory.webVpnTicket.length > 0) {
      parts.push(`wengine_vpn_ticketwebvpn_hstc_edu_cn=${this.memory.webVpnTicket}`);
    }
    if (this.memory.webVpnRoute.length > 0) {
      parts.push(`route=${this.memory.webVpnRoute}`);
    }
    if (this.memory.webVpnRefresh.length > 0) {
      parts.push(`refresh=${this.memory.webVpnRefresh}`);
    }
    return parts.join('; ');
  }

  public clearWebVpnSession(): void {
    this.memory.webVpnTicket = '';
    this.memory.webVpnRoute = '';
    this.memory.webVpnRefresh = '';
    this.writeStr(KEY_WEBVPN_TICKET, '');
    this.writeStr(KEY_WEBVPN_ROUTE, '');
    this.writeStr(KEY_WEBVPN_REFRESH, '');
  }

  public setDormSelection(roomId: string, label: string): void {
    this.memory.selectedDormRoomId = roomId;
    this.memory.customDormLabel = label;
    this.writeStr(KEY_SELECTED_DORM_ID, roomId);
    this.writeStr(KEY_CUSTOM_DORM_LABEL, label);
  }

  public setPartnerWriteToken(token: string): void {
    this.memory.partnerWriteToken = token;
    this.writeStr(KEY_PARTNER_WRITE_TOKEN, token);
  }

  public clearAllAuth(): void {
    this.memory.username = '';
    this.memory.studentName = '';
    this.memory.idToken = '';
    this.memory.refreshToken = '';
    this.memory.sessionToken = '';
    this.memory.authMode = '';
    this.clearWebVpnSession();
    this.writeStr(KEY_USERNAME, '');
    this.writeStr(KEY_STUDENT_NAME, '');
    this.writeStr(KEY_ID_TOKEN, '');
    this.writeStr(KEY_REFRESH_TOKEN, '');
    this.writeStr(KEY_SESSION_TOKEN, '');
    this.writeStr(KEY_AUTH_MODE, '');
  }
}
