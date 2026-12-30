import { AppPrefsService } from './AppPrefsService';
import { HttpHelper, HttpTextResult } from './HttpHelper';

const CALENDAR_CURRENT_URL = 'https://bksy.shu.edu.cn/jxxl/jnxl.htm';
const CALENDAR_ARCHIVE_URL = 'https://bksy.shu.edu.cn/jxxl/wnxl.htm';
const CALENDAR_ORIGIN = 'https://bksy.shu.edu.cn';

export interface CalendarArchiveEntry {
  title: string;
  url: string;
}

export interface LiveCalendarInfo {
  title: string;
  url: string;
  imageUrls: Array<string>;
  pdfUrl: string;
}

/**
 * 上海大学本科生院官方校历开放页面（今年校历 + 往年校历归档全分页）：
 * - GET https://bksy.shu.edu.cn/jxxl/jnxl.htm
 * - GET https://bksy.shu.edu.cn/jxxl/wnxl.htm
 */
export class CalendarApiService {
  static async fetchCurrentCalendar(): Promise<LiveCalendarInfo | undefined> {
    return await CalendarApiService.fetchCalendarByUrl(CALENDAR_CURRENT_URL, AppPrefsService.str($r('app.string.svc_cal_official_title')));
  }

  static async fetchCalendarByUrl(targetUrl: string, fallbackTitle: string): Promise<LiveCalendarInfo | undefined> {
    const res: HttpTextResult = await HttpHelper.getText(
      targetUrl,
      'text/html,application/xhtml+xml',
      7000
    );
    if (!res.ok || res.body.length === 0) {
      return undefined;
    }
    const html: string = res.body;
    const titleMatch: RegExpMatchArray | null = html.match(/<h1[^>]*>([\s\S]*?)<\/h1>/i);
    const title: string = titleMatch !== null
      ? HttpHelper.decodeHtmlEntities(titleMatch[1].replace(/<[^>]+>/g, ' ')).replace(/\s+/g, ' ').trim()
      : fallbackTitle;

    const imageUrls: Array<string> = [];
    const seenImg: Set<string> = new Set<string>();
    const addImg = (rawUrl: string): void => {
      const resolved: string = CalendarApiService.resolveBksyUrl(rawUrl, targetUrl);
      if (resolved.length > 0 && !seenImg.has(resolved)) {
        seenImg.add(resolved);
        imageUrls.push(resolved);
      }
    };

    const pdfImgRegex: RegExp = /["']([^"']+\.(?:jpg|jpeg|png))["']/gi;
    let imgMatch: RegExpExecArray | null = pdfImgRegex.exec(html);
    while (imgMatch !== null && imageUrls.length < 8) {
      const candidate: string = imgMatch[1];
      if (candidate.indexOf('__local') >= 0 || candidate.indexOf('pdf') >= 0 || candidate.indexOf('xl') >= 0) {
        addImg(candidate);
      }
      imgMatch = pdfImgRegex.exec(html);
    }

    const contentMatch: RegExpMatchArray | null =
      html.match(/class=["'][^"']*v_news_content[^"']*["'][^>]*>([\s\S]*?)<\/div>/i);
    if (contentMatch !== null) {
      const tagRegex: RegExp = /<img[^>]+(?:orisrc|src)=["']([^"']+)["']/gi;
      let m: RegExpExecArray | null = tagRegex.exec(contentMatch[1]);
      while (m !== null && imageUrls.length < 8) {
        addImg(m[1]);
        m = tagRegex.exec(contentMatch[1]);
      }
    }

    let pdfUrl: string = '';
    const pdfMatch: RegExpMatchArray | null = html.match(/["']([^"']+\.pdf(?:\?[^"']*)?)["']/i);
    if (pdfMatch !== null) {
      pdfUrl = CalendarApiService.resolveBksyUrl(pdfMatch[1], targetUrl);
    }

    if (imageUrls.length === 0 && pdfUrl.length === 0) {
      return undefined;
    }
    return {
      title: title.length > 0 ? title : fallbackTitle,
      url: targetUrl,
      imageUrls: imageUrls,
      pdfUrl: pdfUrl
    };
  }

  /**
   * 抓取本科生院往年校历归档列表（自动翻页，按学年降序排列）
   */
  static async fetchArchiveEntries(): Promise<Array<CalendarArchiveEntry>> {
    const entries: Array<CalendarArchiveEntry> = [{ title: AppPrefsService.str($r('app.string.calendar_this_year')), url: CALENDAR_CURRENT_URL }];
    const seenUrl: Set<string> = new Set<string>([CALENDAR_CURRENT_URL]);
    const visitedPages: Set<string> = new Set<string>();
    let pageUrl: string = CALENDAR_ARCHIVE_URL;

    while (pageUrl.length > 0 && !visitedPages.has(pageUrl) && visitedPages.size < 5) {
      visitedPages.add(pageUrl);
      const res: HttpTextResult = await HttpHelper.getText(pageUrl, 'text/html,application/xhtml+xml', 7000);
      if (!res.ok || res.body.length === 0) {
        break;
      }
      const html: string = res.body;
      const listMatch: RegExpMatchArray | null =
        html.match(/class=["'][^"']*only-list1?[^"']*["'][^>]*>([\s\S]*?)<\/div>/i);
      const scope: string = listMatch !== null ? listMatch[1] : html;
      const linkRegex: RegExp = /<li[^>]*>[\s\S]*?<a[^>]+href=["']([^"']+)["'][^>]*>([\s\S]*?)<\/a>/gi;
      let m: RegExpExecArray | null = linkRegex.exec(scope);
      while (m !== null) {
        const href: string = m[1].trim();
        const title: string = HttpHelper.decodeHtmlEntities(m[2].replace(/<[^>]+>/g, ' '))
          .replace(/\s+/g, ' ')
          .trim();
        const resolved: string = CalendarApiService.resolveBksyUrl(href, pageUrl);
        if (title.length > 0 && resolved.length > 0 && !seenUrl.has(resolved)) {
          seenUrl.add(resolved);
          entries.push({ title: title, url: resolved });
        }
        m = linkRegex.exec(scope);
      }

      // 检测下一页分页链接
      const nextMatch: RegExpMatchArray | null =
        html.match(/<a[^>]+href=["']([^"']+)["'][^>]*>\s*下页\s*<\/a>/i) ??
        html.match(/<a[^>]+class=["'][^"']*p_next[^"']*["'][^>]+href=["']([^"']+)["']/i);
      pageUrl = nextMatch !== null ? CalendarApiService.resolveBksyUrl(nextMatch[1], pageUrl) : '';
    }
    return entries;
  }

  private static resolveBksyUrl(raw: string, baseUrl: string = CALENDAR_CURRENT_URL): string {
    const trimmed: string = raw.trim();
    if (trimmed.length === 0 || trimmed.startsWith('javascript:')) {
      return '';
    }
    if (trimmed.startsWith('https://bksy.shu.edu.cn/')) {
      return trimmed;
    }
    if (trimmed.startsWith('http://bksy.shu.edu.cn/')) {
      return trimmed.replace(/^http:\/\//i, 'https://');
    }
    if (trimmed.startsWith('/')) {
      return `${CALENDAR_ORIGIN}${trimmed}`;
    }
    if (!trimmed.startsWith('http://') && !trimmed.startsWith('https://')) {
      const cleanBase: string = baseUrl.split('?')[0];
      const slashIdx: number = cleanBase.lastIndexOf('/');
      const dirBase: string = slashIdx > 8 ? cleanBase.substring(0, slashIdx + 1) : `${CALENDAR_ORIGIN}/jxxl/`;
      const rel: string = trimmed.replace(/^\.\//, '');
      if (rel.startsWith('../')) {
        return `${CALENDAR_ORIGIN}/${rel.replace(/^(\.\.\/)+/, '')}`;
      }
      return `${dirBase}${rel}`;
    }
    return '';
  }
}
