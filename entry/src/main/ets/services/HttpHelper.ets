import { http } from '@kit.NetworkKit';
import { getShuUserAgent } from './ShuSessionJar';

export interface HttpTextResult {
  ok: boolean;
  statusCode: number;
  body: string;
}

/**
 * 轻量级 @kit.NetworkKit HTTP 工具封装：
 * - 统一 8s 超时控制与请求销毁（finally destroy）
 * - 供开放校园 API（公告、课评、空教室、本科生院校历）复用
 */
export class HttpHelper {
  static async getText(
    url: string,
    accept: string = 'application/json, text/plain, */*',
    timeoutMs: number = 8000,
    noCache: boolean = false
  ): Promise<HttpTextResult> {
    const client: http.HttpRequest = http.createHttp();
    try {
      const headers: Record<string, string> = {
        'accept': accept,
        'user-agent': getShuUserAgent()
      };
      if (noCache) {
        headers['cache-control'] = 'no-cache';
      }
      const resp: http.HttpResponse = await client.request(url, {
        method: http.RequestMethod.GET,
        connectTimeout: timeoutMs,
        readTimeout: timeoutMs,
        expectDataType: http.HttpDataType.STRING,
        header: headers
      });
      const code: number = resp.responseCode;
      const body: string = typeof resp.result === 'string' ? resp.result : '';
      return { ok: code >= 200 && code < 300, statusCode: code, body: body };
    } catch (_err) {
      return { ok: false, statusCode: 0, body: '' };
    } finally {
      client.destroy();
    }
  }

  static async postForm(
    url: string,
    referer: string,
    formBody: string = '',
    timeoutMs: number = 8000
  ): Promise<HttpTextResult> {
    const client: http.HttpRequest = http.createHttp();
    try {
      const resp: http.HttpResponse = await client.request(url, {
        method: http.RequestMethod.POST,
        connectTimeout: timeoutMs,
        readTimeout: timeoutMs,
        expectDataType: http.HttpDataType.STRING,
        extraData: formBody,
        header: {
          'accept': 'application/json, text/javascript, */*; q=0.01',
          'content-type': 'application/x-www-form-urlencoded;charset=UTF-8',
          'x-requested-with': 'XMLHttpRequest',
          'referer': referer,
          'user-agent': getShuUserAgent()
        }
      });
      const code: number = resp.responseCode;
      const body: string = typeof resp.result === 'string' ? resp.result : '';
      return { ok: code >= 200 && code < 300, statusCode: code, body: body };
    } catch (_err) {
      return { ok: false, statusCode: 0, body: '' };
    } finally {
      client.destroy();
    }
  }

  static parseJsonObject(text: string): Record<string, Object> | undefined {
    if (text.trim().length === 0) {
      return undefined;
    }
    try {
      const parsed: Object = JSON.parse(text) as Object;
      if (parsed !== null && typeof parsed === 'object' && !Array.isArray(parsed)) {
        return parsed as Record<string, Object>;
      }
    } catch (_e) {
      // ignore invalid json
    }
    return undefined;
  }

  static strField(obj: Record<string, Object> | undefined, key: string, fallback: string = ''): string {
    if (obj === undefined) {
      return fallback;
    }
    const val: Object | undefined = obj[key];
    if (typeof val === 'string') {
      return val;
    }
    if (typeof val === 'number' || typeof val === 'boolean') {
      return String(val);
    }
    return fallback;
  }

  static numField(obj: Record<string, Object> | undefined, key: string, fallback: number = 0): number {
    if (obj === undefined) {
      return fallback;
    }
    const val: Object | undefined = obj[key];
    if (typeof val === 'number' && !isNaN(val)) {
      return val;
    }
    if (typeof val === 'string') {
      const n: number = Number(val);
      return isNaN(n) ? fallback : n;
    }
    return fallback;
  }

  static decodeHtmlEntities(input: string): string {
    return input
      .replace(/&nbsp;/gi, ' ')
      .replace(/&amp;/gi, '&')
      .replace(/&lt;/gi, '<')
      .replace(/&gt;/gi, '>')
      .replace(/&quot;/gi, '"')
      .replace(/&#39;/gi, "'")
      .replace(/&#x([0-9a-f]+);/gi, (_m: string, hex: string) => {
        const code: number = parseInt(hex, 16);
        return isNaN(code) ? '' : String.fromCharCode(code);
      })
      .replace(/&#(\d+);/g, (_m: string, dec: string) => {
        const code: number = parseInt(dec, 10);
        return isNaN(code) ? '' : String.fromCharCode(code);
      });
  }
}
