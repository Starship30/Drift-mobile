import { http } from '@kit.NetworkKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import {
  CampusNetworkInfo,
  DormCascadeItem,
  DormUtilityInfo,
  LifeOverviewData
} from '../model/ScheduleModels';
import {
  CredentialStore,
  extractStudentNoFromJwt,
  isJwtTokenValid
} from '../store/CredentialStore';
import { ScheduleStore } from '../store/ScheduleStore';
import { SchoolSyncClient } from './SchoolSyncClient';

const DOMAIN = 0x0000;
const TAG = 'DriftUtilitySync';

const CAS_HOST = 'https://hscas.hstc.edu.cn';
const ZHNY_HOST = 'https://zhny.hstc.edu.cn';
const DRCOM_HOST = 'https://drcom.hstc.edu.cn';
const WEBVPN_HOST = 'https://webvpn.hstc.edu.cn';
const WEBVPN_ZHNY_PREFIX =
  `${WEBVPN_HOST}/https/77726476706e69737468656265737421eaff4f8569387b447d468ca88d1b203b`;
const WEBVPN_DRCOM_PREFIX =
  `${WEBVPN_HOST}/https/77726476706e69737468656265737421f4e54293327e6f5c6b1bc7a99c406d3607`;
const ZHNY_SSO_SERVICE =
  'https://zhny.hstc.edu.cn/hssfcas/sso/mlogin.jsp?targetUrl={base64}aHR0cHM6Ly96aG55LmhzdGMuZWR1LmNuL2hzc2ZjYXMvc3NvL2luZGV4LmpzcA==';
const WEBVPN_ZHNY_SSO_SERVICE =
  `${WEBVPN_ZHNY_PREFIX}/hssfcas/sso/mlogin.jsp?targetUrl={base64}aHR0cHM6Ly96aG55LmhzdGMuZWR1LmNuL2hzc2ZjYXMvc3NvL2luZGV4LmpzcA==`;
const MOBILE_UA =
  'Mozilla/5.0 (Linux; HarmonyOS 5.0) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36';

export interface UtilitySyncOutcome {
  success: boolean;
  message: string;
  data?: LifeOverviewData;
}

interface HttpHopResult {
  status: number;
  body: string;
  location: string;
  setCookies: string[];
  rawCookies: string;
}

interface ScaSession {
  scaToken: string;
  useWebVpn: boolean;
}

interface ZhnyRoomRequest {
  user_number: string;
  isHaveAir: boolean;
}

interface ZhnyBalanceRequest {
  roomId: string;
  state: number;
}

interface ZhnyRoomIdRequest {
  roomId: string;
}

interface ZhnyStatQueryRequest {
  pageNo: number;
  pageSize: number;
  sort: string;
  direction: string;
  searchJson: string;
}

interface ZhnyRoomItem {
  room_id?: string | number;
  roomId?: string | number;
  area_name?: string;
  areaName?: string;
  building_name?: string;
  room_name?: string;
  roomName?: string;
  dorm_name?: string;
}

interface ZhnyRoomResponse {
  errcode?: number;
  errmsg?: string;
  data?: ZhnyRoomItem[];
}

interface ZhnyMeterItem {
  area_name?: string;
  room_id?: string | number;
  category_id?: string;
  category_name?: string;
  eqpt_name?: string;
  surplus_data?: string | number;
}

interface ZhnyBalanceResponse {
  errcode?: number;
  errmsg?: string;
  data?: ZhnyMeterItem[];
}

interface ZhnyTokenJson {
  token?: string;
  data?: ZhnyTokenJson;
}

interface ZhnyRoomMetaItem {
  area_id?: string | number;
  building_id?: string | number;
  room_name?: string;
  roomName?: string;
}

interface ZhnyRoomMetaResponse {
  errcode?: number;
  data?: ZhnyRoomMetaItem[];
}

interface ZhnyStatRow {
  room_id?: string | number;
  building_id?: string | number;
  area_id?: string | number;
  room_name?: string;
  eqpt_name?: string;
  category_name?: string;
  category_id?: string;
}

interface ZhnyStatResponse {
  rows?: ZhnyStatRow[];
}

interface ZhnyTreeNode {
  id?: string | number;
  room_id?: string | number;
  roomId?: string | number;
  pId?: string | number;
  name?: string;
  children?: ZhnyTreeNode[];
}

interface ZhnyTreeResponse {
  value?: ZhnyTreeNode[];
  data?: ZhnyTreeNode[];
}

interface FlattenedTreeItem {
  rawId: string;
  pId: string;
  name: string;
  numId: string;
}

interface ZhnyPayRoomResponse {
  errcode?: number;
  errmsg?: string;
  value?: ZhnyRoomItem[];
  data?: ZhnyRoomItem[];
}

interface ZhnyCascadeItemRaw {
  area_id?: string | number;
  area_name?: string;
  building_id?: string | number;
  building_name?: string;
  floor?: string | number;
  floor_name?: string;
}

interface ZhnyCascadeResponse {
  errcode?: number;
  errmsg?: string;
  value?: ZhnyCascadeItemRaw[];
}

interface ZhnyAreaReq {
  area_id: string;
}

interface ZhnyFloorReq {
  b_area: string;
  building_id: string;
}

interface ZhnyRoomsCascadeReq {
  b_area: string;
  building_id: string;
  floor: string;
  isHaveAir: boolean;
}

function getLocHeader(headerObj: Object): string {
  const rec: Record<string, Object> = headerObj as Record<string, Object>;
  const l1: Object | undefined = rec['location'];
  if (typeof l1 === 'string' && l1.length > 0) {
    return l1.trim();
  }
  const l2: Object | undefined = rec['Location'];
  if (typeof l2 === 'string' && l2.length > 0) {
    return l2.trim();
  }
  return '';
}

function getSetCookieArray(headerObj: Object, cookiesStr: string): string[] {
  const list: string[] = [];
  const rec: Record<string, Object> = headerObj as Record<string, Object>;
  const raw: Object | undefined = rec['set-cookie'] !== undefined ? rec['set-cookie'] : rec['Set-Cookie'];
  if (typeof raw === 'string' && raw.length > 0) {
    const parts: string[] = raw.split(/\r?\n/);
    for (let i = 0; i < parts.length; i++) {
      const p: string = parts[i].trim();
      if (p.length > 0) {
        list.push(p);
      }
    }
  } else if (Array.isArray(raw)) {
    const arr: string[] = raw as string[];
    for (let i = 0; i < arr.length; i++) {
      if (typeof arr[i] === 'string' && arr[i].length > 0) {
        list.push(arr[i]);
      }
    }
  }
  if (cookiesStr.length > 0) {
    const lines: string[] = cookiesStr.split(/\r?\n/);
    for (let i = 0; i < lines.length; i++) {
      const line: string = lines[i].trim();
      if (line.length === 0) {
        continue;
      }
      if (line.includes('\t')) {
        const cols: string[] = line.split('\t');
        if (cols.length >= 7) {
          const cName: string = cols[5].trim();
          const cVal: string = cols[6].trim();
          if (cName.length > 0 && cVal.length > 0) {
            list.push(`${cName}=${cVal}`);
          }
        }
      } else if (!line.startsWith('#') && line.includes('=')) {
        list.push(line);
      }
    }
  }
  return list;
}

function extractCookie(setCookies: string[], name: string): string {
  const lowerPrefix: string = `${name.toLowerCase()}=`;
  for (let i = 0; i < setCookies.length; i++) {
    const pair: string = setCookies[i].split(';')[0].trim();
    if (pair.toLowerCase().startsWith(lowerPrefix)) {
      const val: string = pair.substring(lowerPrefix.length).trim();
      if (val.length > 0) {
        return val;
      }
    }
  }
  return '';
}

function extractScaTokenFromBody(body: string): string {
  if (body.length === 0) {
    return '';
  }
  const normalized: string = body
    .replace(/&quot;/g, '"')
    .replace(/&#34;/g, '"')
    .replace(/&apos;/g, '\'');
  const trimmed: string = normalized.trim();
  if (trimmed.startsWith('{')) {
    try {
      const obj: ZhnyTokenJson = JSON.parse(trimmed) as ZhnyTokenJson;
      const direct: string = (obj.token ?? obj.data?.token ?? '').trim();
      if (direct.length >= 12) {
        return direct;
      }
    } catch (err) {
      // ignore non-JSON
    }
  }
  const cookieMatch: RegExpMatchArray | null = normalized.match(/sca\.token['"\s:=]+([A-Za-z0-9._\-]{12,})/);
  if (cookieMatch !== null && cookieMatch[1].length >= 12) {
    return cookieMatch[1];
  }
  const tokenMatch: RegExpMatchArray | null = normalized.match(/["']token["']\s*[:=]\s*["']([A-Za-z0-9._\-]{16,})["']/);
  if (tokenMatch !== null && tokenMatch[1].length >= 16) {
    return tokenMatch[1];
  }
  return '';
}

function extractHtmlOrJsRedirect(body: string): string {
  if (body.length === 0) {
    return '';
  }
  const metaMatch: RegExpMatchArray | null = body.match(
    /<meta[^>]*http-equiv=["']?refresh["']?[^>]*content=["'][^"']*url=([^"'\s>]+)/i
  );
  if (metaMatch !== null && metaMatch[1].trim().length > 0) {
    return metaMatch[1].trim();
  }
  const jsMatch: RegExpMatchArray | null = body.match(
    /(?:window\.|top\.|self\.)?location(?:\.href)?\s*=\s*["']([^"']+)["']/i
  );
  if (jsMatch !== null && jsMatch[1].trim().length > 0) {
    return jsMatch[1].trim();
  }
  const replaceMatch: RegExpMatchArray | null = body.match(/location\.replace\(\s*["']([^"']+)["']\s*\)/i);
  if (replaceMatch !== null && replaceMatch[1].trim().length > 0) {
    return replaceMatch[1].trim();
  }
  return '';
}

function isDrcomDashboardHtml(body: string): boolean {
  return body.includes('"leftMoney"') || body.includes('"useFlow"') || body.includes('"defaultName"');
}

function resolveUrl(base: string, loc: string): string {
  if (loc.startsWith('http://') || loc.startsWith('https://')) {
    return loc;
  }
  if (loc.startsWith('//')) {
    return `https:${loc}`;
  }
  const match: RegExpMatchArray | null = base.match(/^(https?:\/\/[^/]+)/);
  const origin: string = match !== null ? match[1] : ZHNY_HOST;
  if (loc.startsWith('/')) {
    return `${origin}${loc}`;
  }
  const cleanBase: string = base.split('?')[0];
  const idx: number = cleanBase.lastIndexOf('/');
  return idx > 8 ? `${cleanBase.substring(0, idx + 1)}${loc}` : `${origin}/${loc}`;
}

export class UtilitySyncClient {
  private static instance: UtilitySyncClient | null = null;
  private credStore: CredentialStore = CredentialStore.getInstance();
  private scheduleStore: ScheduleStore = ScheduleStore.getInstance();
  private schoolClient: SchoolSyncClient = SchoolSyncClient.getInstance();
  private cachedScaToken: string = '';
  private cachedUseWebVpn: boolean = false;

  private constructor() {}

  public static getInstance(): UtilitySyncClient {
    if (UtilitySyncClient.instance === null) {
      UtilitySyncClient.instance = new UtilitySyncClient();
    }
    return UtilitySyncClient.instance;
  }

  public clearInMemorySession(): void {
    this.cachedScaToken = '';
    this.cachedUseWebVpn = false;
  }

  private async ensureZhnySession(forceRefresh: boolean = false): Promise<ScaSession> {
    if (!forceRefresh && this.cachedScaToken.length > 0) {
      return { scaToken: this.cachedScaToken, useWebVpn: this.cachedUseWebVpn };
    }
    if (forceRefresh) {
      this.clearInMemorySession();
    }
    const creds = this.credStore.getCredentials();
    if (!isJwtTokenValid(creds.idToken)) {
      throw new Error('请先登录校园账号。');
    }
    const session: ScaSession = await this.exchangeScaToken(creds.idToken, forceRefresh);
    this.cachedScaToken = session.scaToken;
    this.cachedUseWebVpn = session.useWebVpn;
    return session;
  }

  private isSessionRetryableError(err: Error): boolean {
    const msg: string = err.message ?? '';
    return (
      msg.includes('HTTP 302') ||
      msg.includes('HTTP 401') ||
      msg.includes('HTTP 403') ||
      msg.includes('非 JSON') ||
      msg.includes('timeout') ||
      msg.includes('Timeout') ||
      msg.includes('Couldn\'t connect') ||
      msg.includes('Could not resolve')
    );
  }

  private async postZhnyJsonWithRetry(path: string, jsonBody: string): Promise<string> {
    const session: ScaSession = await this.ensureZhnySession(false);
    try {
      const raw: string = await this.postZhny(path, jsonBody, session.scaToken, session.useWebVpn);
      if (!raw.trim().startsWith('{')) {
        throw new Error('智慧能源接口返回非 JSON 响应（可能会话已过期）');
      }
      return raw;
    } catch (err) {
      const e: Error = err as Error;
      if (!this.isSessionRetryableError(e)) {
        throw e;
      }
      hilog.warn(DOMAIN, TAG, 'ZHNY retry once path=%{public}s reason=%{public}s', path, e.message);
      const fresh: ScaSession = await this.ensureZhnySession(true);
      return await this.postZhny(path, jsonBody, fresh.scaToken, fresh.useWebVpn);
    }
  }

  public async fetchPayAreas(): Promise<DormCascadeItem[]> {
    const raw: string = await this.postZhnyJsonWithRetry('/se/baseInfo/getAllPayAreaInfo', '{}');
    const json: ZhnyCascadeResponse = JSON.parse(raw) as ZhnyCascadeResponse;
    if (json.errcode !== 1) {
      throw new Error(json.errmsg ?? '获取区域失败');
    }
    const arr: ZhnyCascadeItemRaw[] = json.value ?? [];
    const items: DormCascadeItem[] = [];
    for (let i = 0; i < arr.length; i++) {
      const o: ZhnyCascadeItemRaw = arr[i];
      const id: string = o.area_id !== undefined ? `${o.area_id}`.trim() : '';
      const name: string = (o.area_name ?? '').trim();
      if (id.length > 0 && name.length > 0) {
        items.push({ id: id, name: name });
      }
    }
    return items;
  }

  public async fetchPayBuildings(areaId: string): Promise<DormCascadeItem[]> {
    const payload: ZhnyAreaReq = { area_id: areaId };
    const raw: string = await this.postZhnyJsonWithRetry(
      '/se/baseInfo/getAllPayBuildingInfoByAreaId',
      JSON.stringify(payload)
    );
    const json: ZhnyCascadeResponse = JSON.parse(raw) as ZhnyCascadeResponse;
    if (json.errcode !== 1) {
      throw new Error(json.errmsg ?? '获取楼栋失败');
    }
    const arr: ZhnyCascadeItemRaw[] = json.value ?? [];
    const items: DormCascadeItem[] = [];
    for (let i = 0; i < arr.length; i++) {
      const o: ZhnyCascadeItemRaw = arr[i];
      const id: string = o.building_id !== undefined ? `${o.building_id}`.trim() : '';
      const name: string = (o.building_name ?? '').trim();
      if (id.length > 0 && name.length > 0) {
        items.push({ id: id, name: name });
      }
    }
    return items;
  }

  public async fetchPayFloors(buildingId: string): Promise<DormCascadeItem[]> {
    const payload: ZhnyFloorReq = { b_area: '', building_id: buildingId };
    const raw: string = await this.postZhnyJsonWithRetry(
      '/se/baseInfo/getAllFloorInfoByBuildingIdAndBArea',
      JSON.stringify(payload)
    );
    const json: ZhnyCascadeResponse = JSON.parse(raw) as ZhnyCascadeResponse;
    if (json.errcode !== 1) {
      throw new Error(json.errmsg ?? '获取楼层失败');
    }
    const arr: ZhnyCascadeItemRaw[] = json.value ?? [];
    const items: DormCascadeItem[] = [];
    for (let i = 0; i < arr.length; i++) {
      const o: ZhnyCascadeItemRaw = arr[i];
      const id: string = o.floor !== undefined ? `${o.floor}`.trim() : '';
      const rawName: string = (o.floor_name ?? '').trim();
      const name: string = rawName.length > 0 ? rawName : `${id}层`;
      if (id.length > 0) {
        items.push({ id: id, name: name });
      }
    }
    return items;
  }

  public async fetchPayRooms(buildingId: string, floor: string): Promise<DormCascadeItem[]> {
    const payload: ZhnyRoomsCascadeReq = {
      b_area: '',
      building_id: buildingId,
      floor: floor,
      isHaveAir: true
    };
    const body: string = JSON.stringify(payload);
    // 先查 roomTransferApply（稳定返回房间列表），再补充查询 getAllPayRoomInfo（若前者已证明会话有效，后者 302 不清空会话）
    const endpoints: string[] = [
      '/cpp/roomTransferApply/getAllRoomInfoByBuildingIdAndBAreaAndFloor',
      '/se/baseInfo/getAllPayRoomInfoByBuildingIdAndBAreaAndFloor'
    ];
    const merged: Map<string, string> = new Map<string, string>();
    const orderedIds: string[] = [];
    let lastError: string = '';

    for (let e = 0; e < endpoints.length; e++) {
      try {
        let raw: string;
        if (e > 0 && orderedIds.length > 0 && this.cachedScaToken.length > 0) {
          raw = await this.postZhny(endpoints[e], body, this.cachedScaToken, this.cachedUseWebVpn);
        } else {
          raw = await this.postZhnyJsonWithRetry(endpoints[e], body);
        }
        if (!raw.trim().startsWith('{')) {
          continue;
        }
        const json: ZhnyPayRoomResponse = JSON.parse(raw) as ZhnyPayRoomResponse;
        if (json.errcode === 1) {
          const arr: ZhnyRoomItem[] = json.value ?? json.data ?? [];
          for (let i = 0; i < arr.length; i++) {
            const o: ZhnyRoomItem = arr[i];
            const id: string = o.room_id !== undefined
              ? `${o.room_id}`.trim()
              : (o.roomId !== undefined ? `${o.roomId}`.trim() : '');
            const name: string = (o.room_name ?? o.roomName ?? '').trim();
            if (id.length > 0 && id !== 'null' && name.length > 0) {
              if (!merged.has(id)) {
                orderedIds.push(id);
              }
              merged.set(id, name);
            }
          }
        } else if (json.errmsg !== undefined && json.errmsg.length > 0) {
          lastError = json.errmsg;
        }
      } catch (err) {
        const errObj: Error = err as Error;
        if (errObj.message.length > 0) {
          lastError = errObj.message;
        }
      }
    }

    if (orderedIds.length === 0) {
      throw new Error(lastError.length > 0 ? lastError : '获取宿舍失败');
    }
    const items: DormCascadeItem[] = [];
    for (let i = 0; i < orderedIds.length; i++) {
      const id: string = orderedIds[i];
      const name: string = merged.get(id) ?? '';
      if (name.length > 0) {
        items.push({ id: id, name: name });
      }
    }
    return items;
  }

  public async fetchAndCache(strictUtility: boolean = false): Promise<UtilitySyncOutcome> {
    const creds = this.credStore.getCredentials();
    if (!isJwtTokenValid(creds.idToken)) {
      return { success: false, message: '请先在设置中登录校园账号后再刷新水电与校园网' };
    }

    const existing: LifeOverviewData = this.scheduleStore.loadUtilityCache();
    const userNo: string = creds.username.length > 0 ? creds.username : extractStudentNoFromJwt(creds.idToken);

    let updatedUtility: DormUtilityInfo | null = null;
    let updatedNetwork: CampusNetworkInfo | null = null;
    let zhnyErr: string = '';
    let drcomErr: string = '';

    try {
      updatedUtility = await this.fetchZhnyUtility(creds.idToken, userNo);
    } catch (err) {
      const e = err as Error;
      zhnyErr = e.message;
      hilog.warn(DOMAIN, TAG, 'ZHNY fetch failed: %{public}s', e.message);
    }

    try {
      updatedNetwork = await this.fetchDrcomNetwork(creds.idToken, userNo);
    } catch (err) {
      const e = err as Error;
      drcomErr = e.message;
      hilog.warn(DOMAIN, TAG, 'DrCOM fetch failed: %{public}s', e.message);
    }

    if (strictUtility && updatedUtility === null) {
      return {
        success: false,
        message: zhnyErr.length > 0 ? `新宿舍水电查询失败：${zhnyErr}` : '新宿舍水电查询失败，请点击右上角重试'
      };
    }

    if (updatedUtility === null && updatedNetwork === null) {
      const combinedErr: string = zhnyErr.length > 0 && drcomErr.length > 0
        ? `水电：${zhnyErr}；校园网：${drcomErr}`
        : (zhnyErr.length > 0 ? zhnyErr : (drcomErr.length > 0 ? drcomErr : '获取水电与校园网状态失败'));
      return {
        success: false,
        message: combinedErr
      };
    }

    const merged: LifeOverviewData = {
      utility: updatedUtility !== null ? updatedUtility : existing.utility,
      network: updatedNetwork !== null ? updatedNetwork : existing.network,
      isMock: false
    };
    this.scheduleStore.saveUtilityCache(merged);

    let statusMsg: string = '水电余额与校园网状态已刷新';
    if (updatedUtility !== null && updatedNetwork === null) {
      statusMsg = `宿舍水电已更新（校园网：${drcomErr.length > 0 ? drcomErr : '暂不可达'}）`;
    } else if (updatedUtility === null && updatedNetwork !== null) {
      statusMsg = `校园网已更新（水电：${zhnyErr.length > 0 ? zhnyErr : '暂不可达'}）`;
    }

    return {
      success: true,
      message: statusMsg,
      data: merged
    };
  }

  private async fetchZhnyUtility(idToken: string, userNo: string): Promise<DormUtilityInfo> {
    let sca: ScaSession = await this.ensureZhnySession(false);
    const creds = this.credStore.getCredentials();

    const discoveredNames: Map<string, string> = new Map<string, string>();
    const discoveredOrder: string[] = [];
    let autoDormLabel: string = '';

    // 与 Android 对齐：先读取学号已绑定房间（既作为默认兜底，也用于切回本人宿舍时秒配空调 room_id）
    if (userNo.length > 0) {
      const roomPayload: ZhnyRoomRequest = {
        user_number: userNo,
        isHaveAir: true
      };
      try {
        const roomsRaw: string = await this.postZhnyJsonWithRetry(
          '/cpp/payRecordStudentMobile/getRoomAndStudentDatas',
          JSON.stringify(roomPayload)
        );
        sca = { scaToken: this.cachedScaToken, useWebVpn: this.cachedUseWebVpn };
        const roomsJson: ZhnyRoomResponse = JSON.parse(roomsRaw) as ZhnyRoomResponse;
        if (roomsJson.errcode === 1 && roomsJson.data !== undefined) {
          for (let i = 0; i < roomsJson.data.length; i++) {
            const item: ZhnyRoomItem = roomsJson.data[i];
            const rid: string = item.room_id !== undefined
              ? `${item.room_id}`.trim()
              : (item.roomId !== undefined ? `${item.roomId}`.trim() : '');
            const area: string = (item.area_name ?? item.areaName ?? item.building_name ?? '').trim();
            const rname: string = (item.room_name ?? item.roomName ?? item.dorm_name ?? '').trim();
            if (rid.length > 0 && rid !== 'null') {
              if (!discoveredNames.has(rid)) {
                discoveredOrder.push(rid);
              }
              discoveredNames.set(rid, rname);
            }
            if (autoDormLabel.length === 0) {
              if (area.length > 0 && rname.length > 0) {
                autoDormLabel = `${area} · ${rname}`;
              } else if (rname.length > 0) {
                autoDormLabel = rname;
              }
            }
          }
        }
      } catch (boundErr) {
        hilog.warn(DOMAIN, TAG, 'getRoomAndStudentDatas skipped: %{public}s', (boundErr as Error).message);
      }
    }

    // 用户手动选择的宿舍始终优先于学号默认绑定宿舍（对齐 Android / iOS）
    let roomIds: string[] = [];
    let dormLabel: string = creds.customDormLabel.trim();
    if (creds.selectedDormRoomId.trim().length > 0) {
      const parts: string[] = creds.selectedDormRoomId.split(',');
      for (let i = 0; i < parts.length; i++) {
        const id: string = parts[i].trim();
        if (id.length > 0 && !roomIds.includes(id)) {
          roomIds.push(id);
        }
      }
      // 若手动选中了本人绑定房间中的单个 roomId，自动补齐本人已绑定的空调 roomId
      if (roomIds.length === 1) {
        const singleId: string = roomIds[0];
        const singleName: string = discoveredNames.get(singleId) ?? '';
        if (singleName.length > 0) {
          const baseName: string = singleName.replace(/空调$/g, '').trim();
          for (let i = 0; i < discoveredOrder.length; i++) {
            const candId: string = discoveredOrder[i];
            const candName: string = discoveredNames.get(candId) ?? '';
            if (candId !== singleId && (candName === `${baseName}空调` || candName === baseName)) {
              roomIds.push(candId);
              this.credStore.setDormSelection(roomIds.join(','), creds.customDormLabel);
              break;
            }
          }
        }
      }
    } else {
      for (let i = 0; i < discoveredOrder.length; i++) {
        roomIds.push(discoveredOrder[i]);
      }
      if (dormLabel.length === 0) {
        dormLabel = autoDormLabel;
      }
    }

    if (roomIds.length === 0) {
      throw new Error('未查询到绑定的宿舍水电表，请点击左上角选择宿舍');
    }

    const balPayload: ZhnyBalanceRequest = {
      roomId: roomIds.join(','),
      state: 1
    };
    const balRaw: string = await this.postZhnyJsonWithRetry(
      '/cpp/payRecordMobile/getWaterUserInfoByOpenIdDatas',
      JSON.stringify(balPayload)
    );
    sca = { scaToken: this.cachedScaToken, useWebVpn: this.cachedUseWebVpn };
    let balJson: ZhnyBalanceResponse = JSON.parse(balRaw) as ZhnyBalanceResponse;
    if (balJson.errcode !== 1 || balJson.data === undefined) {
      throw new Error(balJson.errmsg ?? '获取水电余额失败');
    }
    let meterItems: ZhnyMeterItem[] = balJson.data;
    hilog.info(DOMAIN, TAG, 'ZHNY query roomIds=%{public}s meters=%{public}d', roomIds.join(','), meterItems.length);

    // Auto-resolve separate AC room_id when user manually switched to another dorm (single roomId without AC meter)
    let foundAcInitial: boolean = false;
    for (let i = 0; i < meterItems.length; i++) {
      const m: ZhnyMeterItem = meterItems[i];
      const cat: string = (m.category_name ?? '').trim();
      const eqpt: string = (m.eqpt_name ?? '').trim();
      const catId: string = (m.category_id ?? '').trim();
      if (cat.includes('空调') || eqpt.includes('空调') || eqpt.includes('末端') || catId === '00100BB02') {
        foundAcInitial = true;
        break;
      }
    }
    if (!foundAcInitial && roomIds.length === 1) {
      const singleId: string = roomIds[0];
      const acId: string = await this.resolveAcPartnerRoomId(singleId, dormLabel, sca.scaToken, sca.useWebVpn);
      if (acId.length > 0 && acId !== singleId) {
        const combined: string[] = [singleId, acId];
        const retryPayload: ZhnyBalanceRequest = {
          roomId: combined.join(','),
          state: 1
        };
        try {
          const retryRaw: string = await this.postZhny(
            '/cpp/payRecordMobile/getWaterUserInfoByOpenIdDatas',
            JSON.stringify(retryPayload),
            sca.scaToken,
            sca.useWebVpn
          );
          const retryJson: ZhnyBalanceResponse = JSON.parse(retryRaw) as ZhnyBalanceResponse;
          const retryData: ZhnyMeterItem[] | undefined = retryJson.data;
          if (retryJson.errcode === 1 && retryData !== undefined && retryData.length > meterItems.length) {
            balJson = retryJson;
            meterItems = retryData;
            if (creds.selectedDormRoomId.trim().length > 0) {
              this.credStore.setDormSelection(combined.join(','), creds.customDormLabel);
            }
          }
        } catch (err) {
          hilog.warn(DOMAIN, TAG, 'AC partner refetch failed');
        }
      }
    }

    let lightKwh: number = 0;
    let acKwh: number = 0;
    let waterTon: number = 0;
    let hasLight: boolean = false;
    let hasAc: boolean = false;
    let hasWater: boolean = false;

    for (let i = 0; i < meterItems.length; i++) {
      const m: ZhnyMeterItem = meterItems[i];
      const cat: string = (m.category_name ?? '').trim();
      const eqpt: string = (m.eqpt_name ?? '').trim();
      const catId: string = (m.category_id ?? '').trim();
      const val: number = Number(m.surplus_data ?? 0);
      const safeVal: number = Number.isNaN(val) ? 0 : val;

      if (dormLabel.length === 0 && m.area_name !== undefined && m.area_name.trim().length > 0) {
        dormLabel = m.area_name.trim();
      }

      const isWater: boolean = cat.includes('水') || catId.startsWith('002') || eqpt.includes('水表');
      if (isWater) {
        waterTon = safeVal;
        hasWater = true;
      } else if (cat.includes('空调') || eqpt.includes('空调') || eqpt.includes('末端') || catId === '00100BB02' || cat.includes('冷')) {
        acKwh = safeVal;
        hasAc = true;
      } else if (!hasLight) {
        lightKwh = safeVal;
        hasLight = true;
      } else if (!hasAc) {
        acKwh = safeVal;
        hasAc = true;
      }
    }

    const now: Date = new Date();
    const timeStr: string = `${`${now.getHours()}`.padStart(2, '0')}:${`${now.getMinutes()}`.padStart(2, '0')}`;
    const info: DormUtilityInfo = {
      dormName: dormLabel.length > 0 ? dormLabel : '宿舍水电',
      lightRemainKwh: lightKwh,
      lightDailyAvg: 2.5,
      lightEstimatedDays: Math.max(0, Math.round(lightKwh / 2.5)),
      acRemainKwh: acKwh,
      acDailyAvg: 4.0,
      acEstimatedDays: Math.max(0, Math.round(acKwh / 4.0)),
      waterRemainTon: waterTon,
      waterDailyAvg: 0.3,
      waterEstimatedDays: Math.max(0, Math.round(waterTon / 0.3)),
      hasLightMeter: hasLight,
      hasAcMeter: hasAc,
      hasWaterMeter: hasWater,
      lowBalanceWarning: (hasLight && lightKwh < 15) || (hasAc && acKwh < 15) || (hasWater && waterTon < 3),
      updatedAt: `更新于 ${timeStr}`
    };
    return info;
  }

  /**
   * 兼容 HarmonyOS @kit.NetworkKit 自动跟随 302 重定向特性：
   * 直接检测最终响应体是否已到达 Dr.COM dashboard HTML，并支持 WebVPN 通道回落。
   */
  private async fetchDrcomNetwork(idToken: string, userNo: string): Promise<CampusNetworkInfo> {
    let jsessionId: string = '';

    try {
      const initResp: HttpHopResult = await this.doHop(
        `${DRCOM_HOST}/Self/sso_login`,
        http.RequestMethod.GET,
        { 'User-Agent': MOBILE_UA },
        undefined
      );
      const firstJsid: string = extractCookie(initResp.setCookies, 'JSESSIONID');
      if (firstJsid.length > 0) {
        jsessionId = firstJsid;
      }
      if (initResp.status === 200 && isDrcomDashboardHtml(initResp.body)) {
        return this.parseDrcomDashboardHtml(initResp.body, userNo);
      }
    } catch (initErr) {
      hilog.warn(DOMAIN, TAG, 'Direct DrCOM touch failed, trying CAS/WebVPN SSO.');
    }

    const serviceEnc: string = encodeURIComponent(`${DRCOM_HOST}/Self/sso_login`);
    let currentUrl: string = `${CAS_HOST}/cas/login?idToken=${encodeURIComponent(idToken)}&service=${serviceEnc}`;
    let dashboardHtml: string = '';
    let triedWebVpn: boolean = false;

    for (let hop = 0; hop < 8; hop++) {
      if (currentUrl.startsWith(WEBVPN_HOST) && !this.credStore.hasWebVpnSession()) {
        await this.schoolClient.ensureWebVpnCookie(idToken, false);
      }
      const headers: Record<string, string> = {
        'Accept': 'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
        'User-Agent': MOBILE_UA,
        'x-id-token': idToken
      };
      const cookieParts: string[] = [];
      const vpnCookie: string = this.credStore.buildWebVpnCookieHeader();
      if (vpnCookie.length > 0) {
        cookieParts.push(vpnCookie);
      }
      if (jsessionId.length > 0) {
        cookieParts.push(`JSESSIONID=${jsessionId}`);
      }
      if (cookieParts.length > 0) {
        headers['Cookie'] = cookieParts.join('; ');
      }

      let resp: HttpHopResult;
      try {
        resp = await this.doHop(currentUrl, http.RequestMethod.GET, headers, undefined);
      } catch (hopErr) {
        if (!triedWebVpn) {
          triedWebVpn = true;
          await this.schoolClient.ensureWebVpnCookie(idToken, false);
          const vpnServiceEnc: string = encodeURIComponent(`${WEBVPN_DRCOM_PREFIX}/Self/sso_login`);
          currentUrl = `${CAS_HOST}/cas/login?idToken=${encodeURIComponent(idToken)}&service=${vpnServiceEnc}`;
          continue;
        }
        break;
      }
      const newJsid: string = extractCookie(resp.setCookies, 'JSESSIONID');
      if (newJsid.length > 0) {
        jsessionId = newJsid;
      }

      // HarmonyOS http 自动跟随 302：若响应体已经是 Dr.COM 面板 HTML，直接解析！
      if (resp.status === 200 && isDrcomDashboardHtml(resp.body)) {
        dashboardHtml = resp.body;
        break;
      }

      if (resp.status >= 300 && resp.status < 400 && resp.location.length > 0) {
        let nextUrl: string = resolveUrl(currentUrl, resp.location);
        if (nextUrl.startsWith('http://drcom.hstc.edu.cn')) {
          nextUrl = nextUrl.replace('http://', 'https://');
        }
        currentUrl = nextUrl;
      } else {
        const jsNext: string = extractHtmlOrJsRedirect(resp.body);
        if (jsNext.length > 0) {
          const resolved: string = resolveUrl(currentUrl, jsNext);
          if (resolved !== currentUrl) {
            currentUrl = resolved;
            continue;
          }
        }
        // 若首次拿到了新 JSESSIONID 但未直达 dashboard，主动请求一次 /Self/dashboard
        if (jsessionId.length > 0 && !currentUrl.includes('/Self/dashboard')) {
          currentUrl = triedWebVpn ? `${WEBVPN_DRCOM_PREFIX}/Self/dashboard` : `${DRCOM_HOST}/Self/dashboard`;
          continue;
        }
        if (!triedWebVpn) {
          triedWebVpn = true;
          await this.schoolClient.ensureWebVpnCookie(idToken, false);
          const vpnServiceEnc: string = encodeURIComponent(`${WEBVPN_DRCOM_PREFIX}/Self/sso_login`);
          currentUrl = `${CAS_HOST}/cas/login?idToken=${encodeURIComponent(idToken)}&service=${vpnServiceEnc}`;
          continue;
        }
        break;
      }
    }

    if (dashboardHtml.length === 0) {
      throw new Error('校园网自助面板暂不可达');
    }
    return this.parseDrcomDashboardHtml(dashboardHtml, userNo);
  }

  private parseDrcomDashboardHtml(dashboardHtml: string, userNo: string): CampusNetworkInfo {
    const leftMoneyMatch: RegExpMatchArray | null = dashboardHtml.match(/"leftMoney"\s*:\s*([0-9]+(?:\.[0-9]+)?)/);
    const useFlowMatch: RegExpMatchArray | null = dashboardHtml.match(/"useFlow"\s*:\s*([0-9]+(?:\.[0-9]+)?)/);
    const planMatch: RegExpMatchArray | null = dashboardHtml.match(/"defaultName"\s*:\s*"([^"]+)"/);
    const ipCountMatch: RegExpMatchArray | null = dashboardHtml.match(/"ipCount"\s*:\s*(\d+)/);
    const ipMaxMatch: RegExpMatchArray | null = dashboardHtml.match(/"ipMaxCount"\s*:\s*(\d+)/);
    const expireMatch: RegExpMatchArray | null = dashboardHtml.match(
      /(\d{4}-\d{2}-\d{2})\s*<\/span>\s*至\s*<span[^>]*>\s*(\d{4}-\d{2}-\d{2})/
    );
    const stopDateMatch: RegExpMatchArray | null = dashboardHtml.match(/"stopDate"\s*:\s*(\d{13})/);

    const balance: number = leftMoneyMatch !== null ? Number(leftMoneyMatch[1]) : 0;
    const useFlowMb: number = useFlowMatch !== null ? Number(useFlowMatch[1]) : 0;
    const planName: string = planMatch !== null ? planMatch[1].trim() : '校园宽带';
    const onlineCount: number = ipCountMatch !== null ? Number(ipCountMatch[1]) : 0;
    const maxCount: number = ipMaxMatch !== null ? Number(ipMaxMatch[1]) : 3;

    let rawExpire: string = expireMatch !== null ? expireMatch[2].trim() : '';
    if (rawExpire.length === 0 && stopDateMatch !== null) {
      const stopMs: number = Number(stopDateMatch[1]);
      if (!Number.isNaN(stopMs) && stopMs > 0) {
        const d: Date = new Date(stopMs);
        const nextMonth: Date = new Date(d.getFullYear(), d.getMonth() + 1, d.getDate());
        rawExpire = `${nextMonth.getFullYear()}-${`${nextMonth.getMonth() + 1}`.padStart(2, '0')}-${`${nextMonth.getDate()}`.padStart(2, '0')}`;
      }
    }

    const isUnpaid: boolean = planName.toLowerCase() === 'students' || (planName.length === 0 && balance <= 0);
    const shortExpire: string = isUnpaid
      ? `¥${balance.toFixed(0)}`
      : (rawExpire.length >= 10 ? rawExpire.substring(5, 10) : `¥${balance.toFixed(0)}`);

    const usedGb: number = useFlowMb / 1024.0;
    const now: Date = new Date();
    const timeStr: string = `${`${now.getHours()}`.padStart(2, '0')}:${`${now.getMinutes()}`.padStart(2, '0')}`;

    const netInfo: CampusNetworkInfo = {
      isOnline: onlineCount > 0,
      account: userNo,
      planName: isUnpaid ? '未开通套餐' : planName,
      expireDate: shortExpire,
      usedGb: Number(usedGb.toFixed(1)),
      usedFlowText: usedGb >= 1.0 ? `${usedGb.toFixed(1)} GB` : `${Math.round(useFlowMb)} MB`,
      planLimitGb: 100.0,
      balance: balance,
      onlineDevices: onlineCount,
      maxOnlineDevices: maxCount > 0 ? maxCount : 3,
      updatedAt: `更新于 ${timeStr}`
    };
    return netInfo;
  }

  /**
   * 换取智慧能源 sca.token（兼容 HarmonyOS http 自动跟随 302、HTML/JS 跳转与公网 WebVPN 通道，最多自动重试 1 次）
   */
  private async exchangeScaToken(idToken: string, forceWebVpnRefresh: boolean = false): Promise<ScaSession> {
    const serviceEnc: string = encodeURIComponent(ZHNY_SSO_SERVICE);
    const casEntryUrl: string = `${CAS_HOST}/cas/login?idToken=${encodeURIComponent(idToken)}&service=${serviceEnc}`;
    const vpnServiceEnc: string = encodeURIComponent(WEBVPN_ZHNY_SSO_SERVICE);
    const vpnCasEntryUrl: string = `${CAS_HOST}/cas/login?idToken=${encodeURIComponent(idToken)}&service=${vpnServiceEnc}`;
    let currentUrl: string = casEntryUrl;
    let scaToken: string = '';
    let jsessionId: string = '';
    let useWebVpn: boolean = false;
    let retriedWebVpn: boolean = false;
    let pendingForceVpnRefresh: boolean = forceWebVpnRefresh;

    for (let hop = 0; hop < 8; hop++) {
      if (currentUrl.startsWith(WEBVPN_HOST)) {
        useWebVpn = true;
        if (pendingForceVpnRefresh || !this.credStore.hasWebVpnSession()) {
          await this.schoolClient.ensureWebVpnCookie(idToken, pendingForceVpnRefresh);
          pendingForceVpnRefresh = false;
        }
      }
      const headers: Record<string, string> = {
        'Accept': 'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
        'User-Agent': MOBILE_UA,
        'x-id-token': idToken
      };
      const cookieParts: string[] = [];
      const vpnCookie: string = this.credStore.buildWebVpnCookieHeader();
      if (vpnCookie.length > 0) {
        cookieParts.push(vpnCookie);
      }
      if (jsessionId.length > 0) {
        cookieParts.push(`JSESSIONID=${jsessionId}`);
      }
      if (cookieParts.length > 0) {
        headers['Cookie'] = cookieParts.join('; ');
      }

      let resp: HttpHopResult;
      try {
        resp = await this.doHop(currentUrl, http.RequestMethod.GET, headers, undefined);
      } catch (hopErr) {
        if (!retriedWebVpn) {
          retriedWebVpn = true;
          useWebVpn = true;
          pendingForceVpnRefresh = false;
          hilog.warn(DOMAIN, TAG, 'ZHNY direct hop failed, fallback WebVPN once with forceRefresh=true');
          await this.schoolClient.ensureWebVpnCookie(idToken, true);
          currentUrl = vpnCasEntryUrl;
          continue;
        }
        break;
      }

      // 检查是否被自动跳转至 WebVPN 域
      if (
        resp.rawCookies.includes('wengine_vpn_ticketwebvpn_hstc_edu_cn') ||
        resp.body.includes('webvpn.hstc.edu.cn')
      ) {
        useWebVpn = true;
      }

      const foundSca: string = extractCookie(resp.setCookies, 'sca.token');
      if (foundSca.length > 0) {
        scaToken = foundSca;
        break;
      }
      const bodySca: string = extractScaTokenFromBody(resp.body);
      if (bodySca.length > 0) {
        scaToken = bodySca;
        break;
      }

      const foundJsid: string = extractCookie(resp.setCookies, 'JSESSIONID');
      if (foundJsid.length > 0) {
        jsessionId = foundJsid;
      }

      if (resp.status >= 300 && resp.status < 400 && resp.location.length > 0) {
        const nextUrl: string = resolveUrl(currentUrl, resp.location);
        if (nextUrl.startsWith(`${WEBVPN_HOST}/login`) && !retriedWebVpn) {
          retriedWebVpn = true;
          useWebVpn = true;
          pendingForceVpnRefresh = false;
          await this.schoolClient.ensureWebVpnCookie(idToken, true);
          currentUrl = vpnCasEntryUrl;
        } else {
          currentUrl = nextUrl;
        }
      } else {
        const jsRedirect: string = extractHtmlOrJsRedirect(resp.body);
        if (jsRedirect.length > 0) {
          const nextUrl: string = resolveUrl(currentUrl, jsRedirect);
          if (nextUrl !== currentUrl) {
            currentUrl = nextUrl;
            continue;
          }
        }
        // 若公网环境 CAS 被拦在 WebVPN 登录页，强制刷新 WebVPN Cookie 后重试（最多 1 次）
        if (!retriedWebVpn) {
          retriedWebVpn = true;
          pendingForceVpnRefresh = false;
          const vpnOk: boolean = await this.schoolClient.ensureWebVpnCookie(idToken, true);
          if (vpnOk) {
            useWebVpn = true;
            currentUrl = vpnCasEntryUrl;
            continue;
          }
        }
        break;
      }
    }

    if (scaToken.length === 0) {
      throw new Error('智慧能源单点换票失败，请确认校园网络或重新登录');
    }
    return { scaToken: scaToken, useWebVpn: useWebVpn };
  }

  private normRoomBase(raw: string): string {
    return raw
      .replace(/空调末端/g, '')
      .replace(/空调/g, '')
      .replace(/[（）()\-\s]/g, '')
      .trim();
  }

  private digitsOnly(raw: string): string {
    const matches: RegExpMatchArray | null = raw.match(/\d+/g);
    return matches !== null ? matches.join('') : '';
  }

  private extractNumericId(raw: string): string {
    const trimmed: string = raw.trim();
    if (trimmed.length === 0) {
      return '';
    }
    const hashParts: string[] = trimmed.split('#');
    const afterHash: string = hashParts[hashParts.length - 1];
    const underParts: string[] = afterHash.split('_');
    const candidate: string = underParts[underParts.length - 1].trim();
    return /^\d+$/.test(candidate) ? candidate : '';
  }

  private matchesRoomToken(text: string, targetBase: string, targetDigits: string): boolean {
    if (text.length === 0) {
      return false;
    }
    const candBase: string = this.normRoomBase(text);
    if (targetBase.length > 0 && candBase.toLowerCase() === targetBase.toLowerCase()) {
      return true;
    }
    if (targetDigits.length > 0) {
      // Digit-boundary match without lookbehind (compatible with all ArkTS JS engines):
      // matches "1栋302空调" / "南二C栋206空调末端电表" for "302"/"206", never matches "1302" for "302".
      let idx: number = text.indexOf(targetDigits);
      while (idx >= 0) {
        const beforeOk: boolean = idx === 0 || !/\d/.test(text.charAt(idx - 1));
        const afterIdx: number = idx + targetDigits.length;
        const afterOk: boolean = afterIdx >= text.length || !/\d/.test(text.charAt(afterIdx));
        if (beforeOk && afterOk) {
          return true;
        }
        idx = text.indexOf(targetDigits, idx + 1);
      }
    }
    return false;
  }

  private matchesAcRoom(
    baseRoomId: string,
    candidateId: string,
    candidateName: string,
    targetBase: string,
    targetDigits: string,
    extraHint: string = ''
  ): boolean {
    if (candidateId.length === 0 || candidateId === baseRoomId) {
      return false;
    }
    const combined: string = `${candidateName} ${extraHint}`;
    if (!combined.includes('空调') && !combined.includes('末端') && !combined.includes('冷') && !combined.includes('00100BB02')) {
      return false;
    }
    return this.matchesRoomToken(candidateName, targetBase, targetDigits) ||
      this.matchesRoomToken(extraHint, targetBase, targetDigits);
  }

  private collectTreeNodes(nodes: ZhnyTreeNode[], inheritedPid: string, out: FlattenedTreeItem[]): void {
    for (let i = 0; i < nodes.length; i++) {
      const o: ZhnyTreeNode = nodes[i];
      const rawId: string = o.room_id !== undefined
        ? `${o.room_id}`.trim()
        : (o.roomId !== undefined ? `${o.roomId}`.trim() : (o.id !== undefined ? `${o.id}`.trim() : ''));
      const rawPid: string = o.pId !== undefined ? `${o.pId}`.trim() : '';
      const pId: string = rawPid.length > 0 ? rawPid : inheritedPid;
      const name: string = (o.name ?? '').trim();
      out.push({
        rawId: rawId,
        pId: pId,
        name: name,
        numId: this.extractNumericId(rawId)
      });
      if (o.children !== undefined && o.children.length > 0) {
        this.collectTreeNodes(o.children, rawId, out);
      }
    }
  }

  private async resolveAcPartnerRoomId(
    baseRoomId: string,
    dormLabel: string,
    scaToken: string,
    useWebVpn: boolean
  ): Promise<string> {
    let areaId: string = '';
    let buildingId: string = '';
    let roomName: string = '';
    try {
      const metaReq: ZhnyRoomIdRequest = { roomId: baseRoomId };
      const metaRaw: string = await this.postZhny(
        '/cpp/roomTransferApply/getRoomDatasById',
        JSON.stringify(metaReq),
        scaToken,
        useWebVpn
      );
      const metaJson: ZhnyRoomMetaResponse = JSON.parse(metaRaw) as ZhnyRoomMetaResponse;
      if (metaJson.errcode === 1 && metaJson.data !== undefined && metaJson.data.length > 0) {
        const first: ZhnyRoomMetaItem = metaJson.data[0];
        areaId = first.area_id !== undefined ? `${first.area_id}`.trim() : '';
        buildingId = first.building_id !== undefined ? `${first.building_id}`.trim() : '';
        roomName = (first.room_name ?? first.roomName ?? '').trim();
      }
    } catch (err) {
      // ignore metadata lookup failure
    }
    if (roomName.length === 0 && dormLabel.includes('·')) {
      const segs: string[] = dormLabel.split('·');
      roomName = segs[segs.length - 1].trim();
    }
    const targetBase: string = this.normRoomBase(roomName);
    const targetDigits: string = this.digitsOnly(targetBase);
    if (targetBase.length === 0 && targetDigits.length === 0) {
      return '';
    }
    const compositeBldg: string = (areaId.length > 0 && buildingId.length > 0) ? `${areaId}#${buildingId}` : buildingId;

    // Step 2: Single fast call to /se/commonTree/getAreaBuildingRoomEqptTree (treeType=6, categoryIds=001)
    try {
      const qArea: string = areaId.length > 0 ? areaId : '01';
      const form: string =
        `isLinkUser=0&categoryIds=001&areaId=${encodeURIComponent(qArea)}&treeType=6&orgIds=&isSystemSign=true`;
      const raw: string = await this.postZhnyForm(
        '/se/commonTree/getAreaBuildingRoomEqptTree',
        form,
        scaToken,
        useWebVpn
      );
      const treeJson: ZhnyTreeResponse = JSON.parse(raw) as ZhnyTreeResponse;
      const rootNodes: ZhnyTreeNode[] = treeJson.value ?? treeJson.data ?? [];
      if (rootNodes.length > 0) {
        const allNodes: FlattenedTreeItem[] = [];
        this.collectTreeNodes(rootNodes, '', allNodes);

        const parentById: Map<string, string> = new Map<string, string>();
        const nodeById: Map<string, FlattenedTreeItem> = new Map<string, FlattenedTreeItem>();
        let selfNode: FlattenedTreeItem | null = null;
        for (let i = 0; i < allNodes.length; i++) {
          const item: FlattenedTreeItem = allNodes[i];
          if (item.rawId.length > 0) {
            nodeById.set(item.rawId, item);
            if (item.pId.length > 0) {
              parentById.set(item.rawId, item.pId);
            }
          }
          if (selfNode === null && item.numId === baseRoomId && !item.rawId.toLowerCase().startsWith('eqpt')) {
            selfNode = item;
          }
        }

        let effectiveBldg: string = compositeBldg;
        if (selfNode !== null) {
          let cur: string = selfNode.pId;
          for (let d = 0; d < 5 && cur.length > 0; d++) {
            const hashes: number = cur.split('#').length - 1;
            if (hashes === 1) {
              effectiveBldg = cur;
              break;
            }
            cur = parentById.get(cur) ?? '';
          }
        }

        const isUnderTargetBuilding = (item: FlattenedTreeItem): boolean => {
          if (effectiveBldg.length === 0 && buildingId.length === 0) {
            return true;
          }
          let cur: string = item.pId;
          for (let d = 0; d < 6 && cur.length > 0; d++) {
            if (cur === effectiveBldg || cur === compositeBldg || cur === buildingId ||
              (buildingId.length > 0 && cur.endsWith(`#${buildingId}`))) {
              return true;
            }
            cur = parentById.get(cur) ?? '';
          }
          return false;
        };

        let bestDirectRoom: string = '';
        let bestParentOfAcEqpt: string = '';
        let sameAreaFallback: string = '';

        for (let i = 0; i < allNodes.length; i++) {
          const item: FlattenedTreeItem = allNodes[i];
          const inBldg: boolean = isUnderTargetBuilding(item);
          const isEqpt: boolean = item.rawId.toLowerCase().startsWith('eqpt') ||
            item.name.includes('电表') || item.name.includes('水表');
          if (!isEqpt && item.numId.length > 0 && item.numId !== baseRoomId) {
            if (this.matchesAcRoom(baseRoomId, item.numId, item.name, targetBase, targetDigits)) {
              if (inBldg && bestDirectRoom.length === 0) {
                bestDirectRoom = item.numId;
              } else if (sameAreaFallback.length === 0) {
                sameAreaFallback = item.numId;
              }
            }
          } else if (isEqpt && (item.name.includes('空调') || item.name.includes('末端'))) {
            const parentRoom: FlattenedTreeItem | undefined = nodeById.get(item.pId);
            const parentRoomId: string = (parentRoom !== undefined && parentRoom.numId.length > 0)
              ? parentRoom.numId
              : this.extractNumericId(item.pId);
            if (parentRoomId.length > 0 && parentRoomId !== baseRoomId) {
              const matchName: boolean = this.matchesRoomToken(item.name, targetBase, targetDigits) ||
                (parentRoom !== undefined && this.matchesRoomToken(parentRoom.name, targetBase, targetDigits));
              if (matchName) {
                if (inBldg && bestParentOfAcEqpt.length === 0) {
                  bestParentOfAcEqpt = parentRoomId;
                } else if (sameAreaFallback.length === 0) {
                  sameAreaFallback = parentRoomId;
                }
              }
            }
          }
        }

        if (bestDirectRoom.length > 0) {
          return bestDirectRoom;
        }
        if (bestParentOfAcEqpt.length > 0) {
          return bestParentOfAcEqpt;
        }
        if (sameAreaFallback.length > 0) {
          return sameAreaFallback;
        }
      }
    } catch (err) {
      // fallback to synthesizeStatement
    }

    // Step 3: /se/synthesizeStatement/getsynthesizeStatementDatas fallback
    const year: number = new Date().getFullYear();
    const statTargets: string[] = [`${targetBase}空调`];
    if (targetDigits.length > 0 && targetDigits !== targetBase) {
      statTargets.push(`${targetDigits}空调`);
    }
    for (let s = 0; s < statTargets.length; s++) {
      try {
        const searchJson: string =
          `{'areaType':'01','queryType':4,'queryValue':'${statTargets[s]}','categoryIds':'001','dateType':'year','startDate':'${year}','endDate':'','quarter':'0','fuzzySearch':'1'}`;
        const statQueryReq: ZhnyStatQueryRequest = {
          pageNo: 1,
          pageSize: 500,
          sort: '',
          direction: 'desc',
          searchJson: searchJson
        };
        const queryDataInfo: string = JSON.stringify(statQueryReq);
        const raw: string = await this.postZhnyForm(
          '/se/synthesizeStatement/getsynthesizeStatementDatas',
          `queryDataInfo=${encodeURIComponent(queryDataInfo)}`,
          scaToken,
          useWebVpn
        );
        const statJson: ZhnyStatResponse = JSON.parse(raw) as ZhnyStatResponse;
        if (statJson.rows !== undefined) {
          let fallbackSameArea: string = '';
          for (let i = 0; i < statJson.rows.length; i++) {
            const row: ZhnyStatRow = statJson.rows[i];
            const rid: string = this.extractNumericId(row.room_id !== undefined ? `${row.room_id}` : '');
            if (rid.length === 0 || rid === baseRoomId) {
              continue;
            }
            const rowBldg: string = row.building_id !== undefined ? `${row.building_id}`.trim() : '';
            const rowArea: string = row.area_id !== undefined ? `${row.area_id}`.trim() : '';
            const rname: string = (row.room_name ?? '').trim();
            const eqptName: string = (row.eqpt_name ?? '').trim();
            const catHint: string = `${row.category_name ?? ''} ${row.category_id ?? ''} ${eqptName}`;
            if (!this.matchesAcRoom(baseRoomId, rid, rname.length > 0 ? rname : eqptName, targetBase, targetDigits, catHint)) {
              continue;
            }
            if (buildingId.length === 0 || rowBldg === buildingId || rowBldg === compositeBldg) {
              return rid;
            }
            if (fallbackSameArea.length === 0 && (areaId.length === 0 || rowArea === areaId)) {
              fallbackSameArea = rid;
            }
          }
          if (fallbackSameArea.length > 0) {
            return fallbackSameArea;
          }
        }
      } catch (err) {
        // ignore
      }
    }

    hilog.warn(
      DOMAIN,
      TAG,
      'ZHNY-AC no AC room found baseId=%{public}s area=%{public}s bldg=%{public}s room=%{public}s vpn=%{public}s',
      baseRoomId,
      areaId,
      buildingId,
      roomName,
      `${useWebVpn}`
    );
    return '';
  }

  private async postZhnyForm(path: string, formBody: string, scaToken: string, useWebVpn: boolean): Promise<string> {
    const url: string = useWebVpn ? `${WEBVPN_ZHNY_PREFIX}${path}` : `${ZHNY_HOST}${path}`;
    const origin: string = useWebVpn ? WEBVPN_HOST : ZHNY_HOST;
    const referer: string = useWebVpn
      ? `${WEBVPN_ZHNY_PREFIX}/cpp/payRecordStudentMobile/payRecordStudentMobile.html`
      : `${ZHNY_HOST}/cpp/payRecordStudentMobile/payRecordStudentMobile.html`;

    const cookieParts: string[] = [];
    if (useWebVpn) {
      const vpnCookie: string = this.credStore.buildWebVpnCookieHeader();
      if (vpnCookie.length > 0) {
        cookieParts.push(vpnCookie);
      }
    }
    cookieParts.push(`sca.token=${scaToken}`);
    cookieParts.push('systemSign=');

    const headers: Record<string, string> = {
      'Accept': 'application/json, text/javascript, */*; q=0.01',
      'Content-Type': 'application/x-www-form-urlencoded; charset=UTF-8',
      'X-Requested-With': 'XMLHttpRequest',
      'token': scaToken,
      'Origin': origin,
      'Referer': referer,
      'Cookie': cookieParts.join('; '),
      'User-Agent': MOBILE_UA
    };

    const resp: HttpHopResult = await this.doHop(url, http.RequestMethod.POST, headers, formBody, false);
    if (resp.status < 200 || resp.status >= 300) {
      throw new Error(`智慧能源接口异常 (HTTP ${resp.status})`);
    }
    return resp.body;
  }

  private async postZhny(path: string, jsonBody: string, scaToken: string, useWebVpn: boolean): Promise<string> {
    const url: string = useWebVpn ? `${WEBVPN_ZHNY_PREFIX}${path}` : `${ZHNY_HOST}${path}`;
    const origin: string = useWebVpn ? WEBVPN_HOST : ZHNY_HOST;
    const referer: string = useWebVpn
      ? `${WEBVPN_ZHNY_PREFIX}/cpp/payRecordStudentMobile/payRecordStudentMobile.html`
      : `${ZHNY_HOST}/cpp/payRecordStudentMobile/payRecordStudentMobile.html`;

    const cookieParts: string[] = [];
    if (useWebVpn) {
      const vpnCookie: string = this.credStore.buildWebVpnCookieHeader();
      if (vpnCookie.length > 0) {
        cookieParts.push(vpnCookie);
      }
    }
    cookieParts.push(`sca.token=${scaToken}`);
    cookieParts.push('systemSign=');

    const headers: Record<string, string> = {
      'Accept': '*/*',
      'Content-Type': 'application/json;charset=UTF-8',
      'X-Requested-With': 'XMLHttpRequest',
      'token': scaToken,
      'Origin': origin,
      'Referer': referer,
      'Cookie': cookieParts.join('; '),
      'User-Agent': MOBILE_UA
    };

    const resp: HttpHopResult = await this.doHop(url, http.RequestMethod.POST, headers, jsonBody, false);
    if (resp.status < 200 || resp.status >= 300) {
      throw new Error(`智慧能源接口异常 (HTTP ${resp.status})`);
    }
    return resp.body;
  }

  private async doHop(
    url: string,
    method: http.RequestMethod,
    headers: Record<string, string>,
    body: string | undefined,
    allowRedirects: boolean = true
  ): Promise<HttpHopResult> {
    const req: http.HttpRequest = http.createHttp();
    try {
      const opts: http.HttpRequestOptions = {
        method: method,
        header: headers,
        extraData: body,
        connectTimeout: 8000,
        readTimeout: 14000,
        usingProtocol: http.HttpProtocol.HTTP1_1,
        maxRedirects: allowRedirects ? 10 : 0,
        expectDataType: http.HttpDataType.STRING
      };
      const resp: http.HttpResponse = await req.request(url, opts);
      return {
        status: resp.responseCode,
        body: typeof resp.result === 'string' ? resp.result : '',
        location: getLocHeader(resp.header),
        setCookies: getSetCookieArray(resp.header, resp.cookies),
        rawCookies: resp.cookies
      };
    } catch (err) {
      const error = err as BusinessError;
      if (error.code === 2300047 && !allowRedirects) {
        throw new Error('智慧能源接口发生重定向 (HTTP 302)');
      }
      const msg: string = error.message !== undefined && error.message.length > 0
        ? error.message
        : `网络请求失败 (code: ${error.code ?? -1})`;
      hilog.warn(DOMAIN, TAG, 'HTTP hop failed: %{public}s', msg);
      throw new Error(msg);
    } finally {
      try {
        req.destroy();
      } catch (_destroyErr) {
        // ignore destroy error
      }
    }
  }
}
