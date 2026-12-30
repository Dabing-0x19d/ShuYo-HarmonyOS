import { common } from '@kit.AbilityKit';
import { util } from '@kit.ArkTS';
import { preferences } from '@kit.ArkData';
import { webview } from '@kit.ArkWeb';
import { cryptoFramework } from '@kit.CryptoArchitectureKit';
import { rcp } from '@kit.RemoteCommunicationKit';

const COOKIE_PREF_NAME = 'shuyo_cookie_jar_v1';
const COOKIE_STORAGE_KEY = 'host_cookies_json';
const DEVICE_ID_KEY = 'webvpn_device_id';

const FALLBACK_IOS_USER_AGENT: string =
  'Mozilla/5.0 (iPhone; CPU iPhone OS 15_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/15.0 Mobile/15E148 Safari/604.1';

let cachedSystemUserAgent: string = '';

export function getShuUserAgent(): string {
  if (cachedSystemUserAgent.length > 0) {
    return cachedSystemUserAgent;
  }
  try {
    webview.WebviewController.initializeWebEngine();
    const ua: string = webview.WebviewController.getDefaultUserAgent().trim();
    if (ua.length > 0) {
      cachedSystemUserAgent = ua;
      return cachedSystemUserAgent;
    }
  } catch (_e) {
    // ArkWeb 不可用或异常时回退至上游 ClientUserAgent.ios
  }
  return FALLBACK_IOS_USER_AGENT;
}

export interface StoredCookieEntry {
  name: string;
  value: string;
  domain: string;
  path: string;
}

export interface RcpFetchOptions {
  headers?: Record<string, string>;
  body?: string;
  contentType?: string;
  referer?: string;
  origin?: string;
  accept?: string;
  connectMs?: number;
  transferMs?: number;
  attachWebVpnToken?: boolean;
  extraCookieHeader?: string;
  captureCookies?: boolean;
}

export interface RcpFetchResult {
  ok: boolean;
  statusCode: number;
  body: string;
  location: string;
  refreshHeader: string;
  etag: string;
  finalUrl: string;
}

/**
 * 统一持久化 Cookie 罐与底层 RCP/加密工具：
 * - 按域名隔离存储 SHU_OAUTH2、webvpn-token、教务/研究生/图书馆/OTP 业务 Cookie
 * - 持久化至应用沙箱 preferences，支持重启后免密复用 SSO 会话
 */
export class ShuSessionJar {
  private static entries: Array<StoredCookieEntry> = [];
  private static hostContext: common.Context | undefined = undefined;
  private static cachedDeviceId: string = '';

  static bindContext(ctx: common.Context | undefined): void {
    if (ctx !== undefined) {
      ShuSessionJar.hostContext = ctx;
    }
  }

  static extractHost(url: string): string {
    const m: RegExpMatchArray | null = url.match(/^https?:\/\/([^/:?#]+)/i);
    return m !== null ? m[1].toLowerCase() : '';
  }

  static extractPath(url: string): string {
    const m: RegExpMatchArray | null = url.match(/^https?:\/\/[^/?#]+(\/[^?#]*)?/i);
    if (m !== null && m[1] !== undefined && m[1].length > 0) {
      return m[1];
    }
    return '/';
  }

  static resolveLocation(baseUrl: string, location: string): string {
    const trimmed: string = location.trim();
    if (trimmed.length === 0) {
      return '';
    }
    if (trimmed.startsWith('https://') || trimmed.startsWith('http://')) {
      return trimmed.replace(/^http:\/\/([^/]*\.shu\.edu\.cn)/i, 'https://$1');
    }
    if (trimmed.startsWith('//')) {
      return `https:${trimmed}`;
    }
    const originMatch: RegExpMatchArray | null = baseUrl.match(/^(https?:\/\/[^/?#]+)/i);
    const origin: string = originMatch !== null ? originMatch[1] : 'https://newsso.shu.edu.cn';
    if (trimmed.startsWith('/')) {
      return `${origin}${trimmed}`;
    }
    const baseWithoutQuery: string = baseUrl.split('?')[0];
    const lastSlash: number = baseWithoutQuery.lastIndexOf('/');
    const dirBase: string = lastSlash > 8 ? baseWithoutQuery.substring(0, lastSlash + 1) : `${origin}/`;
    return `${dirBase}${trimmed}`;
  }

  private static hostMatches(requestHost: string, cookieDomain: string): boolean {
    const req: string = requestHost.toLowerCase();
    const dom: string = cookieDomain.replace(/^\./, '').toLowerCase();
    if (req.length === 0 || dom.length === 0) {
      return false;
    }
    return req === dom || req.endsWith(`.${dom}`);
  }

  static setCookie(domain: string, name: string, value: string, path: string = '/'): void {
    const normDomain: string = domain.replace(/^\./, '').toLowerCase().trim();
    const normName: string = name.trim();
    const normPath: string = path.length > 0 ? path : '/';
    if (normDomain.length === 0 || normName.length === 0) {
      return;
    }
    const filtered: Array<StoredCookieEntry> = ShuSessionJar.entries.filter((c: StoredCookieEntry) =>
      !(c.domain === normDomain && c.name === normName && c.path === normPath)
    );
    if (value.length > 0) {
      filtered.push({
        name: normName,
        value: value,
        domain: normDomain,
        path: normPath
      });
    }
    ShuSessionJar.entries = filtered;
  }

  static getCookieValue(host: string, name: string): string {
    const lowerHost: string = host.toLowerCase();
    for (let i = ShuSessionJar.entries.length - 1; i >= 0; i--) {
      const c: StoredCookieEntry = ShuSessionJar.entries[i];
      if (c.name === name && ShuSessionJar.hostMatches(lowerHost, c.domain)) {
        return c.value;
      }
    }
    return '';
  }

  static hasSsoSession(): boolean {
    return ShuSessionJar.getSsoCookieValue().length > 0;
  }

  static getSsoCookieValue(): string {
    const direct: string = ShuSessionJar.getCookieValue('newsso.shu.edu.cn', 'SHU_OAUTH2');
    if (direct.length > 0) {
      return direct;
    }
    return ShuSessionJar.getCookieValue('https-newsso-shu-edu-cn-443.webvpn.shu.edu.cn', 'SHU_OAUTH2');
  }

  static getWebVpnToken(): string {
    return ShuSessionJar.getCookieValue('webvpn.shu.edu.cn', 'webvpn-token');
  }

  static buildCookieHeader(url: string, attachWebVpnToken: boolean = false): string {
    const host: string = ShuSessionJar.extractHost(url);
    const reqPath: string = ShuSessionJar.extractPath(url);
    const map: Map<string, string> = new Map<string, string>();
    for (let i = 0; i < ShuSessionJar.entries.length; i++) {
      const c: StoredCookieEntry = ShuSessionJar.entries[i];
      if (ShuSessionJar.hostMatches(host, c.domain)) {
        if (c.path === '/' || reqPath.startsWith(c.path)) {
          map.set(c.name, c.value);
        }
      }
    }
    // 兼容代理域名的 SHU_OAUTH2 复用至直连 newsso
    if (host === 'newsso.shu.edu.cn' && !map.has('SHU_OAUTH2')) {
      const ssoVal: string = ShuSessionJar.getSsoCookieValue();
      if (ssoVal.length > 0) {
        map.set('SHU_OAUTH2', ssoVal);
      }
    }
    if (attachWebVpnToken || host.endsWith('.webvpn.shu.edu.cn')) {
      const token: string = ShuSessionJar.getWebVpnToken();
      if (token.length > 0) {
        map.set('webvpn-token', token);
      }
    }
    const pairs: Array<string> = [];
    map.forEach((v: string, k: string) => {
      if (k.length > 0 && v.length > 0) {
        pairs.push(`${k}=${v}`);
      }
    });
    return pairs.join('; ');
  }

  static captureCookiesFromResponse(requestUrl: string, resp: rcp.Response): void {
    const reqHost: string = ShuSessionJar.extractHost(requestUrl);
    if (reqHost.length === 0) {
      return;
    }
    const respCookies: Array<rcp.ResponseCookie> | undefined = resp.cookies;
    if (respCookies !== undefined) {
      for (let i = 0; i < respCookies.length; i++) {
        const c: rcp.ResponseCookie = respCookies[i];
        if (c.name !== undefined && c.name.length > 0) {
          const dom: string = (c.domain !== undefined && c.domain.length > 0) ? c.domain : reqHost;
          const p: string = (c.path !== undefined && c.path.length > 0) ? c.path : '/';
          ShuSessionJar.setCookie(dom, c.name, c.value ?? '', p);
        }
      }
    }
    const rawSetCookie: string | Array<string> | undefined = resp.headers['set-cookie'];
    const lines: Array<string> = typeof rawSetCookie === 'string'
      ? [rawSetCookie]
      : (Array.isArray(rawSetCookie) ? rawSetCookie : []);
    for (let i = 0; i < lines.length; i++) {
      ShuSessionJar.parseSetCookieLine(reqHost, lines[i]);
    }
  }

  private static parseSetCookieLine(defaultHost: string, line: string): void {
    const parts: Array<string> = line.split(';');
    if (parts.length === 0) {
      return;
    }
    const nv: string = parts[0].trim();
    const eq: number = nv.indexOf('=');
    if (eq <= 0) {
      return;
    }
    const name: string = nv.substring(0, eq).trim();
    const val: string = nv.substring(eq + 1).trim();
    let domain: string = defaultHost;
    let path: string = '/';
    let expired: boolean = false;
    for (let i = 1; i < parts.length; i++) {
      const seg: string = parts[i].trim();
      const sEq: number = seg.indexOf('=');
      if (sEq <= 0) {
        continue;
      }
      const attrName: string = seg.substring(0, sEq).trim().toLowerCase();
      const attrVal: string = seg.substring(sEq + 1).trim();
      if (attrName === 'domain' && attrVal.length > 0) {
        const candidate: string = attrVal.replace(/^\./, '').toLowerCase();
        if (ShuSessionJar.hostMatches(defaultHost, candidate)) {
          domain = candidate;
        }
      } else if (attrName === 'path' && attrVal.length > 0) {
        path = attrVal;
      } else if (attrName === 'max-age') {
        const age: number = Number(attrVal);
        if (!isNaN(age) && age <= 0) {
          expired = true;
        }
      }
    }
    ShuSessionJar.setCookie(domain, name, expired ? '' : val, path);
  }

  static clearHost(host: string): void {
    const lower: string = host.toLowerCase();
    ShuSessionJar.entries = ShuSessionJar.entries.filter(
      (c: StoredCookieEntry) => !ShuSessionJar.hostMatches(lower, c.domain)
    );
  }

  static async clearAll(ctx?: common.Context): Promise<void> {
    ShuSessionJar.entries = [];
    const targetCtx: common.Context | undefined = ctx ?? ShuSessionJar.hostContext;
    if (targetCtx === undefined) {
      return;
    }
    try {
      const pref: preferences.Preferences = await preferences.getPreferences(targetCtx, COOKIE_PREF_NAME);
      await pref.delete(COOKIE_STORAGE_KEY);
      await pref.flush();
    } catch (_e) {
      // ignore
    }
  }

  static async saveToPrefs(ctx?: common.Context): Promise<void> {
    const targetCtx: common.Context | undefined = ctx ?? ShuSessionJar.hostContext;
    if (targetCtx === undefined) {
      return;
    }
    try {
      const pref: preferences.Preferences = await preferences.getPreferences(targetCtx, COOKIE_PREF_NAME);
      await pref.put(COOKIE_STORAGE_KEY, JSON.stringify(ShuSessionJar.entries));
      await pref.flush();
    } catch (_err) {
      // ignore
    }
  }

  static async restoreFromPrefs(ctx?: common.Context): Promise<void> {
    const targetCtx: common.Context | undefined = ctx ?? ShuSessionJar.hostContext;
    if (targetCtx === undefined) {
      return;
    }
    ShuSessionJar.hostContext = targetCtx;
    try {
      const pref: preferences.Preferences = await preferences.getPreferences(targetCtx, COOKIE_PREF_NAME);
      const raw: string = (await pref.get(COOKIE_STORAGE_KEY, '')) as string;
      if (raw.length > 2) {
        const parsed: Object = JSON.parse(raw) as Object;
        if (Array.isArray(parsed)) {
          const list: Array<StoredCookieEntry> = [];
          for (let i = 0; i < parsed.length; i++) {
            const item: Record<string, Object> = parsed[i] as Record<string, Object>;
            const n: string = typeof item['name'] === 'string' ? item['name'] as string : '';
            const v: string = typeof item['value'] === 'string' ? item['value'] as string : '';
            const d: string = typeof item['domain'] === 'string' ? item['domain'] as string : '';
            const p: string = typeof item['path'] === 'string' ? item['path'] as string : '/';
            if (n.length > 0 && v.length > 0 && d.length > 0) {
              list.push({ name: n, value: v, domain: d, path: p });
            }
          }
          ShuSessionJar.entries = list;
        }
      }
      const savedDevId: string = (await pref.get(DEVICE_ID_KEY, '')) as string;
      if (savedDevId.length > 0) {
        ShuSessionJar.cachedDeviceId = savedDevId;
      }
    } catch (_e) {
      // ignore restore failure
    }
  }

  static async getOrCreateWebVpnDeviceId(): Promise<string> {
    if (ShuSessionJar.cachedDeviceId.length > 0) {
      return ShuSessionJar.cachedDeviceId;
    }
    const chars: string = '0123456789abcdef';
    let id: string = '';
    for (let i = 0; i < 32; i++) {
      id += chars.charAt(Math.floor(Math.random() * chars.length));
    }
    ShuSessionJar.cachedDeviceId = id;
    if (ShuSessionJar.hostContext !== undefined) {
      try {
        const pref: preferences.Preferences = await preferences.getPreferences(
          ShuSessionJar.hostContext,
          COOKIE_PREF_NAME
        );
        await pref.put(DEVICE_ID_KEY, id);
        await pref.flush();
      } catch (_e) {
        // ignore
      }
    }
    return id;
  }

  static createNoRedirectSession(connectMs: number = 10000, transferMs: number = 15000): rcp.Session {
    return rcp.createSession({
      requestConfiguration: {
        transfer: {
          autoRedirect: false,
          timeout: { connectMs: connectMs, transferMs: transferMs }
        }
      }
    });
  }

  static async fetch(
    method: 'GET' | 'POST' | 'PUT' | 'DELETE',
    url: string,
    opts?: RcpFetchOptions
  ): Promise<RcpFetchResult> {
    const session: rcp.Session = ShuSessionJar.createNoRedirectSession(
      opts?.connectMs ?? 10000,
      opts?.transferMs ?? 15000
    );
    try {
      return await ShuSessionJar.fetchWithSession(session, method, url, opts);
    } finally {
      session.close();
    }
  }

  static async fetchWithSession(
    session: rcp.Session,
    method: 'GET' | 'POST' | 'PUT' | 'DELETE',
    url: string,
    opts?: RcpFetchOptions
  ): Promise<RcpFetchResult> {
    const headers: rcp.RequestHeaders = {
      'accept': opts?.accept ?? 'application/json, text/plain, */*',
      'user-agent': getShuUserAgent()
    };
    const jarCookie: string = ShuSessionJar.buildCookieHeader(url, opts?.attachWebVpnToken ?? false);
    const mergedCookie: string = opts?.extraCookieHeader !== undefined && opts.extraCookieHeader.length > 0
      ? (jarCookie.length > 0 ? `${jarCookie}; ${opts.extraCookieHeader}` : opts.extraCookieHeader)
      : jarCookie;
    if (mergedCookie.length > 0) {
      headers['cookie'] = mergedCookie;
    }
    if (opts?.referer !== undefined && opts.referer.length > 0) {
      headers['referer'] = opts.referer;
    }
    if (opts?.origin !== undefined && opts.origin.length > 0) {
      headers['origin'] = opts.origin;
    }
    if (opts?.contentType !== undefined && opts.contentType.length > 0) {
      headers['content-type'] = opts.contentType;
    }
    if (opts?.headers !== undefined) {
      const keys: Array<string> = Object.keys(opts.headers);
      for (let i = 0; i < keys.length; i++) {
        headers[keys[i]] = opts.headers[keys[i]];
      }
    }
    const effectiveBody: string | undefined = opts?.body !== undefined
      ? opts.body
      : ((method === 'POST' || method === 'PUT') ? '' : undefined);
    if ((method === 'POST' || method === 'PUT') && (effectiveBody === undefined || effectiveBody.length === 0)) {
      headers['content-length'] = '0';
    }
    try {
      const req: rcp.Request = new rcp.Request(url, method, headers, effectiveBody);
      const resp: rcp.Response = await session.fetch(req);
      if (opts?.captureCookies !== false) {
        ShuSessionJar.captureCookiesFromResponse(url, resp);
      }
      const location: string = typeof resp.headers.location === 'string' ? resp.headers.location : '';
      const rawHeaders: Record<string, string | Array<string> | undefined> =
        resp.headers as Record<string, string | Array<string> | undefined>;
      const refreshRaw: string | Array<string> | undefined = rawHeaders['refresh'];
      const refreshHeader: string = typeof refreshRaw === 'string'
        ? refreshRaw
        : (Array.isArray(refreshRaw) && refreshRaw.length > 0 ? refreshRaw[0] : '');
      const etag: string = typeof resp.headers.etag === 'string' ? resp.headers.etag : '';
      const status: number = resp.statusCode;
      return {
        ok: status >= 200 && status < 300,
        statusCode: status,
        body: resp.toString() ?? '',
        location: location,
        refreshHeader: refreshHeader,
        etag: etag,
        finalUrl: url
      };
    } catch (_err) {
      return {
        ok: false,
        statusCode: 0,
        body: '',
        location: '',
        refreshHeader: '',
        etag: '',
        finalUrl: url
      };
    }
  }

  static async digestHex(alg: 'SHA256' | 'MD5', plainText: string): Promise<string> {
    try {
      const md: cryptoFramework.Md = cryptoFramework.createMd(alg);
      const encoder: util.TextEncoder = util.TextEncoder.create('utf-8');
      const bytes: Uint8Array = encoder.encodeInto(plainText);
      await md.update({ data: bytes });
      const blob: cryptoFramework.DataBlob = await md.digest();
      let hex: string = '';
      for (let i = 0; i < blob.data.length; i++) {
        hex += blob.data[i].toString(16).padStart(2, '0');
      }
      return hex;
    } catch (_err) {
      return '';
    }
  }

  static randomHex(length: number = 16): string {
    const chars: string = '0123456789abcdef';
    let out: string = '';
    for (let i = 0; i < length; i++) {
      out += chars.charAt(Math.floor(Math.random() * chars.length));
    }
    return out;
  }

  static buildFormBody(params: Record<string, string>): string {
    const keys: Array<string> = Object.keys(params);
    const parts: Array<string> = [];
    for (let i = 0; i < keys.length; i++) {
      const k: string = keys[i];
      parts.push(`${encodeURIComponent(k)}=${encodeURIComponent(params[k])}`);
    }
    return parts.join('&');
  }
}
