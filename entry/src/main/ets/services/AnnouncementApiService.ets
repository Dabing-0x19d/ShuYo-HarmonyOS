import { AnnouncementContentBlock, AnnouncementItem, AnnouncementSourceItem, CampusSystemMode } from '../model/ShuYoModels';
import { HttpHelper, HttpTextResult } from './HttpHelper';
import { RcpFetchResult, ShuSessionJar } from './ShuSessionJar';

const MANIFEST_URL = 'https://shuyo.work/announcements/v1/manifest.json';
const SOURCE_BASE_URL = 'https://shuyo.work/announcements/v1/';

export interface OfficialSourceMeta {
  id: string;
  name: string;
  defaultFollow: boolean;
  graduateDefaultFollow?: boolean;
}

/**
 * 完整对齐 shuosc/ShuYo 的 40 个官方校级与学院公告源（7 个校级部门 + 33 个学院/研究院）。
 */
export const SHU_OFFICIAL_SOURCES: Array<OfficialSourceMeta> = [
  { id: 'shu', name: '上海大学官网', defaultFollow: true, graduateDefaultFollow: true },
  { id: 'bksy', name: '本科生院', defaultFollow: true, graduateDefaultFollow: false },
  { id: 'xgb', name: '本科生处', defaultFollow: true, graduateDefaultFollow: false },
  { id: 'dwygb', name: '研究生工作部', defaultFollow: false, graduateDefaultFollow: true },
  { id: 'gs', name: '研究生院·培养管理', defaultFollow: false, graduateDefaultFollow: true },
  { id: 'cwc', name: '财务处', defaultFollow: false },
  { id: 'lib', name: '图书馆', defaultFollow: false },
  { id: 'cie', name: '国际教育学院', defaultFollow: false },
  { id: 'cla', name: '文学院', defaultFollow: false },
  { id: 'ece', name: '环境与化学工程学院', defaultFollow: false },
  { id: 'mat', name: '材料科学与工程学院', defaultFollow: false },
  { id: 'mba', name: 'MBA教育管理中心', defaultFollow: false },
  { id: 'mgi', name: '材料基因组工程研究院', defaultFollow: false },
  { id: 'ms', name: '管理学院', defaultFollow: false },
  { id: 'qwc', name: '钱伟长学院', defaultFollow: false },
  { id: 'scicol', name: '理学院', defaultFollow: false },
  { id: 'scie', name: '通信与信息工程学院', defaultFollow: false },
  { id: 'sfs', name: '外国语学院', defaultFollow: false },
  { id: 'sjc', name: '新闻传播学院', defaultFollow: false },
  { id: 'sme', name: '微电子学院', defaultFollow: false },
  { id: 'smes', name: '力学与工程科学学院', defaultFollow: false },
  { id: 'sociology', name: '社会学院', defaultFollow: false },
  { id: 'tiyu', name: '体育学院', defaultFollow: false },
  { id: 'cs', name: '计算机工程与科学学院', defaultFollow: false },
  { id: 'ai', name: '未来技术学院', defaultFollow: false },
  { id: 'medicine', name: '医学院', defaultFollow: false },
  { id: 'music', name: '音乐学院', defaultFollow: false },
  { id: 'safa', name: '上海美术学院', defaultFollow: false },
  { id: 'cce', name: '继续教育学院', defaultFollow: false },
  { id: 'zhgy', name: '卓越工程师学院', defaultFollow: false },
  { id: 'sfa', name: '上海电影学院', defaultFollow: false },
  { id: 'mkszyxy', name: '马克思主义学院', defaultFollow: false },
  { id: 'law', name: '法学院', defaultFollow: false },
  { id: 'schim', name: '文化遗产与信息管理学院', defaultFollow: false },
  { id: 'soe', name: '经济学院', defaultFollow: false },
  { id: 'silc', name: '悉尼工商学院', defaultFollow: false },
  { id: 'auto', name: '机电工程与自动化学院', defaultFollow: false },
  { id: 'bio', name: '生命科学学院', defaultFollow: false },
  { id: 'ulisboas', name: '里斯本学院', defaultFollow: false },
  { id: 'utseus', name: '中欧工程技术学院', defaultFollow: false }
];

interface CachedSourcePayload {
  version: string;
  items: Array<AnnouncementItem>;
}

/**
 * 上海大学开放通知公告服务（对齐 shuosc/ShuYo）：
 * - 支持全 40 源、ETag 304 协商缓存、手动强制刷新与 SHA-256 校验
 * - 源级别内存缓存 + 按 articleUrl 稳定去重与精确日期倒序
 * - 原文详情支持正文段落、图片、表格、DownloadAttachUrl 附件与 VSB 内嵌 PDF 页面图
 */
export class AnnouncementApiService {
  private static manifestVersions: Map<string, string> = new Map<string, string>();
  private static sourceCache: Map<string, CachedSourcePayload> = new Map<string, CachedSourcePayload>();
  private static manifestEtag: string = '';

  static sourceNameById(id: string): string {
    for (let i = 0; i < SHU_OFFICIAL_SOURCES.length; i++) {
      if (SHU_OFFICIAL_SOURCES[i].id === id) {
        return SHU_OFFICIAL_SOURCES[i].name;
      }
    }
    return '上海大学';
  }

  static buildDefaultSources(system: CampusSystemMode = CampusSystemMode.UNDERGRADUATE): Array<AnnouncementSourceItem> {
    const isGrad: boolean = system === CampusSystemMode.GRADUATE;
    return SHU_OFFICIAL_SOURCES.map((s: OfficialSourceMeta): AnnouncementSourceItem => {
      const followed: boolean = isGrad ? (s.graduateDefaultFollow === true) : s.defaultFollow;
      return { id: s.id, name: s.name, followed: followed };
    });
  }

  static sortAnnouncements(items: Array<AnnouncementItem>): Array<AnnouncementItem> {
    const copy: Array<AnnouncementItem> = [...items];
    copy.sort((a: AnnouncementItem, b: AnnouncementItem): number => {
      const da: string = AnnouncementApiService.dateSortKey(a.dateText);
      const db: string = AnnouncementApiService.dateSortKey(b.dateText);
      if (da !== db) {
        return db.localeCompare(da);
      }
      return a.title.localeCompare(b.title);
    });
    return copy;
  }

  private static dateSortKey(dateText: string): string {
    const m: RegExpMatchArray | null = dateText.match(/(\d{4})[-./年](\d{1,2})[-./月](\d{1,2})/);
    if (m === null) {
      return '0000-00-00';
    }
    return `${m[1]}-${m[2].padStart(2, '0')}-${m[3].padStart(2, '0')}`;
  }

  private static dedupeKey(item: AnnouncementItem): string {
    const url: string = (item.articleUrl ?? '').trim();
    if (url.length > 0) {
      return url;
    }
    return `${item.sourceId}|${item.dateText}|${item.title}`;
  }

  static mergeAndDedupe(
    existing: Array<AnnouncementItem>,
    fetched: Array<AnnouncementItem>,
    replacedSourceIds: Set<string>
  ): Array<AnnouncementItem> {
    const merged: Array<AnnouncementItem> = [];
    const seen: Set<string> = new Set<string>();
    for (let i = 0; i < fetched.length; i++) {
      const item: AnnouncementItem = fetched[i];
      const key: string = AnnouncementApiService.dedupeKey(item);
      if (!seen.has(key)) {
        seen.add(key);
        merged.push(item);
      }
    }
    for (let i = 0; i < existing.length; i++) {
      const item: AnnouncementItem = existing[i];
      if (replacedSourceIds.has(item.sourceId)) {
        continue;
      }
      const key: string = AnnouncementApiService.dedupeKey(item);
      if (!seen.has(key)) {
        seen.add(key);
        merged.push(item);
      }
    }
    return AnnouncementApiService.sortAnnouncements(merged);
  }

  private static async refreshManifest(forceRefresh: boolean): Promise<boolean> {
    const reqHeaders: Record<string, string> = { 'cache-control': 'no-cache' };
    if (!forceRefresh && AnnouncementApiService.manifestEtag.length > 0 && AnnouncementApiService.manifestVersions.size > 0) {
      reqHeaders['if-none-match'] = AnnouncementApiService.manifestEtag;
    }
    const url: string = forceRefresh ? `${MANIFEST_URL}?_=${Date.now()}` : MANIFEST_URL;
    const manifestRes: RcpFetchResult = await ShuSessionJar.fetch('GET', url, {
      accept: 'application/json',
      headers: reqHeaders,
      captureCookies: false,
      connectMs: 8000,
      transferMs: 10000
    });
    if (manifestRes.statusCode === 304) {
      return AnnouncementApiService.manifestVersions.size > 0;
    }
    if (!manifestRes.ok) {
      return AnnouncementApiService.manifestVersions.size > 0;
    }
    if (manifestRes.etag.length > 0) {
      AnnouncementApiService.manifestEtag = manifestRes.etag;
    }
    const manifestObj: Record<string, Object> | undefined = HttpHelper.parseJsonObject(manifestRes.body);
    if (manifestObj === undefined) {
      return AnnouncementApiService.manifestVersions.size > 0;
    }
    const sourcesRaw: Object | undefined = manifestObj['sources'];
    if (sourcesRaw === undefined || typeof sourcesRaw !== 'object') {
      return AnnouncementApiService.manifestVersions.size > 0;
    }
    const versionsRecord: Record<string, Object> = sourcesRaw as Record<string, Object>;
    const keys: Array<string> = Object.keys(versionsRecord);
    for (let i = 0; i < keys.length; i++) {
      const k: string = keys[i];
      const v: string = HttpHelper.strField(versionsRecord, k);
      if (/^[a-f0-9]{64}$/i.test(v)) {
        AnnouncementApiService.manifestVersions.set(k, v.toLowerCase());
      }
    }
    return AnnouncementApiService.manifestVersions.size > 0;
  }

  static async fetchLiveAnnouncements(
    sourceIds: Array<string>,
    forceRefresh: boolean = false
  ): Promise<Array<AnnouncementItem>> {
    const ready: boolean = await AnnouncementApiService.refreshManifest(forceRefresh);
    if (!ready) {
      return [];
    }

    const targets: Array<string> = sourceIds.length > 0 ? sourceIds : ['shu', 'bksy', 'xgb'];
    const uniqueTargets: Array<string> = [];
    for (let i = 0; i < targets.length; i++) {
      if (uniqueTargets.indexOf(targets[i]) < 0) {
        uniqueTargets.push(targets[i]);
      }
    }

    const batches: Array<Array<AnnouncementItem>> = [];
    // 分批并发（每批最多 8 个源），避免切换「全部来源」时瞬间并发 40 路阻塞
    for (let start = 0; start < uniqueTargets.length; start += 8) {
      const chunk: Array<string> = uniqueTargets.slice(start, start + 8);
      const tasks: Array<Promise<Array<AnnouncementItem>>> = [];
      for (let i = 0; i < chunk.length; i++) {
        const sid: string = chunk[i];
        const ver: string | undefined = AnnouncementApiService.manifestVersions.get(sid);
        if (ver !== undefined) {
          tasks.push(AnnouncementApiService.fetchSingleSource(sid, ver, forceRefresh));
        }
      }
      const chunkResults: Array<Array<AnnouncementItem>> = await Promise.all(tasks);
      for (let i = 0; i < chunkResults.length; i++) {
        batches.push(chunkResults[i]);
      }
    }

    const merged: Array<AnnouncementItem> = [];
    const seenKeys: Set<string> = new Set<string>();
    for (let i = 0; i < batches.length; i++) {
      const batch: Array<AnnouncementItem> = batches[i];
      for (let j = 0; j < batch.length; j++) {
        const item: AnnouncementItem = batch[j];
        const key: string = AnnouncementApiService.dedupeKey(item);
        if (!seenKeys.has(key)) {
          seenKeys.add(key);
          merged.push(item);
        }
      }
    }
    return AnnouncementApiService.sortAnnouncements(merged);
  }

  static async fetchSingleSource(
    sourceId: string,
    version: string,
    forceRefresh: boolean = false
  ): Promise<Array<AnnouncementItem>> {
    const cached: CachedSourcePayload | undefined = AnnouncementApiService.sourceCache.get(sourceId);
    if (!forceRefresh && cached !== undefined && cached.version === version && cached.items.length > 0) {
      return cached.items;
    }

    const url: string = `${SOURCE_BASE_URL}${encodeURIComponent(sourceId)}.json?v=${encodeURIComponent(version)}`;
    const res: HttpTextResult = await HttpHelper.getText(url, 'application/json', 8000, true);
    if (!res.ok || res.body.length === 0) {
      return cached !== undefined ? cached.items : [];
    }
    const digest: string = await ShuSessionJar.digestHex('SHA256', res.body);
    if (digest.length === 64 && digest !== version) {
      return cached !== undefined ? cached.items : [];
    }
    const root: Record<string, Object> | undefined = HttpHelper.parseJsonObject(res.body);
    if (root === undefined || !Array.isArray(root['items'])) {
      return cached !== undefined ? cached.items : [];
    }
    const rows: Array<Object> = root['items'] as Array<Object>;
    const srcName: string = AnnouncementApiService.sourceNameById(sourceId);
    const list: Array<AnnouncementItem> = [];
    for (let i = 0; i < rows.length && i < 30; i++) {
      const rowObj: Record<string, Object> = rows[i] as Record<string, Object>;
      const title: string = HttpHelper.strField(rowObj, 'title').trim();
      const articleUrl: string = HttpHelper.strField(rowObj, 'url').trim();
      const dateText: string = HttpHelper.strField(rowObj, 'dateText').trim();
      const summary: string = HttpHelper.strField(rowObj, 'summary').trim();
      const columnName: string = HttpHelper.strField(rowObj, 'column').trim();
      if (title.length === 0) {
        continue;
      }
      // 稳定 ID：以原文 URL 或源+日期+标题为准，不受列表排序下标偏移影响
      const stableId: string = articleUrl.length > 0
        ? `${sourceId}:${articleUrl}`
        : `${sourceId}:${dateText}:${title}`;
      list.push({
        id: stableId,
        title: title,
        sourceId: sourceId,
        sourceName: srcName,
        dateText: dateText,
        department: columnName.length > 0 ? columnName : srcName,
        summary: summary.length > 0 ? summary : title,
        paragraphs: summary.length > 0 ? [summary] : [title],
        articleUrl: articleUrl
      });
    }
    AnnouncementApiService.sourceCache.set(sourceId, { version: version, items: list });
    return list;
  }

  static async fetchArticleBlocks(articleUrl: string): Promise<Array<AnnouncementContentBlock>> {
    if (articleUrl.length === 0 || (!articleUrl.startsWith('https://') && !articleUrl.startsWith('http://'))) {
      return [];
    }
    const res: HttpTextResult = await HttpHelper.getText(articleUrl, 'text/html,application/xhtml+xml', 8000);
    if (!res.ok || res.body.length === 0) {
      return [];
    }
    const html: string = res.body;
    const blocks: Array<AnnouncementContentBlock> = [];
    const seenImages: Set<string> = new Set<string>();
    const seenLinks: Set<string> = new Set<string>();

    const contentMatch: RegExpMatchArray | null =
      html.match(/class=["'][^"']*(?:v_news_content|vsb_content)[^"']*["'][^>]*>([\s\S]*?)<\/div>/i) ??
      html.match(/id=["'](?:vsb_content|js_content)["'][^>]*>([\s\S]*?)<\/div>/i);
    const scope: string = contentMatch !== null ? contentMatch[1] : html;

    // 1. 解析 VSB 内嵌 PDF 页面图与原始 PDF 链接（对齐 ShuYo showVsbpdfIframe）
    const scriptRegex: RegExp = /<script[^>]*>([\s\S]*?)<\/script>/gi;
    let sMatch: RegExpExecArray | null = scriptRegex.exec(scope);
    while (sMatch !== null) {
      const code: string = sMatch[1];
      const pdfMatch: RegExpMatchArray | null = code.match(/showVsbpdfIframe\(\s*["']([^"']+\.pdf[^"']*)["']/i);
      if (pdfMatch !== null) {
        const imgInScript: RegExp = /["']([^"']+\.(?:jpg|jpeg|png))["']/gi;
        let im: RegExpExecArray | null = imgInScript.exec(code);
        while (im !== null) {
          const imgUrl: string = ShuSessionJar.resolveLocation(articleUrl, im[1]);
          if (imgUrl.length > 0 && !seenImages.has(imgUrl)) {
            seenImages.add(imgUrl);
            blocks.push({ kind: 'image', text: '', url: imgUrl });
          }
          im = imgInScript.exec(code);
        }
        const pdfUrl: string = ShuSessionJar.resolveLocation(articleUrl, pdfMatch[1]);
        if (pdfUrl.length > 0 && !seenLinks.has(pdfUrl)) {
          seenLinks.add(pdfUrl);
          blocks.push({ kind: 'link', text: '查看原始 PDF 文件', url: pdfUrl });
        }
      }
      sMatch = scriptRegex.exec(scope);
    }

    const cleaned: string = scope
      .replace(/<script[\s\S]*?<\/script>/gi, '')
      .replace(/<style[\s\S]*?<\/style>/gi, '');

    // 2. 按文档顺序提取段落、标题、图片与表格
    const tokenRegex: RegExp = /<(table)[^>]*>([\s\S]*?)<\/table>|<img\b[^>]*>|<(?:p|li|h2|h3)[^>]*>([\s\S]*?)<\/(?:p|li|h2|h3)>/gi;
    let tok: RegExpExecArray | null = tokenRegex.exec(cleaned);
    while (tok !== null && blocks.length < 60) {
      const full: string = tok[0];
      if (tok[1] !== undefined) {
        // HTML 表格
        const rows: Array<Array<string>> = [];
        const trRegex: RegExp = /<tr[^>]*>([\s\S]*?)<\/tr>/gi;
        let trM: RegExpExecArray | null = trRegex.exec(tok[2]);
        while (trM !== null && rows.length < 30) {
          const cells: Array<string> = [];
          const tdRegex: RegExp = /<(?:td|th)[^>]*>([\s\S]*?)<\/(?:td|th)>/gi;
          let tdM: RegExpExecArray | null = tdRegex.exec(trM[1]);
          while (tdM !== null) {
            const cellText: string = HttpHelper.decodeHtmlEntities(tdM[1].replace(/<[^>]+>/g, ' '))
              .replace(/\s+/g, ' ')
              .trim();
            cells.push(cellText);
            tdM = tdRegex.exec(trM[1]);
          }
          if (cells.some((c: string) => c.length > 0)) {
            rows.push(cells);
          }
          trM = trRegex.exec(tok[2]);
        }
        if (rows.length > 0) {
          blocks.push({ kind: 'table', text: '', rows: rows });
        }
      } else if (full.toLowerCase().startsWith('<img')) {
        const src: string = AnnouncementApiService.extractImgSrc(full);
        const imgUrl: string = ShuSessionJar.resolveLocation(articleUrl, src);
        if (imgUrl.length > 0 && !seenImages.has(imgUrl)) {
          seenImages.add(imgUrl);
          blocks.push({ kind: 'image', text: '', url: imgUrl });
        }
      } else if (tok[3] !== undefined) {
        const inner: string = tok[3];
        // 提取内嵌图片
        const innerImgs: RegExp = /<img\b[^>]*>/gi;
        let im: RegExpExecArray | null = innerImgs.exec(inner);
        while (im !== null) {
          const imgUrl: string = ShuSessionJar.resolveLocation(articleUrl, AnnouncementApiService.extractImgSrc(im[0]));
          if (imgUrl.length > 0 && !seenImages.has(imgUrl)) {
            seenImages.add(imgUrl);
            blocks.push({ kind: 'image', text: '', url: imgUrl });
          }
          im = innerImgs.exec(inner);
        }
        // 提取段落文本
        const text: string = HttpHelper.decodeHtmlEntities(inner.replace(/<[^>]+>/g, ' '))
          .replace(/\s+/g, ' ')
          .trim();
        if (text.length >= 2) {
          const prefix: string = full.toLowerCase().startsWith('<li') ? '• ' : '';
          blocks.push({ kind: 'text', text: `${prefix}${text}` });
        }
        // 提取段落内附件链接
        const innerLinks: RegExp = /<a\b[^>]*href=["']([^"']+)["'][^>]*>([\s\S]*?)<\/a>/gi;
        let lm: RegExpExecArray | null = innerLinks.exec(inner);
        while (lm !== null) {
          const href: string = lm[1].trim();
          if (!href.toLowerCase().startsWith('javascript:')) {
            const resolved: string = ShuSessionJar.resolveLocation(articleUrl, href);
            const lbl: string = HttpHelper.decodeHtmlEntities(lm[2].replace(/<[^>]+>/g, ' ')).replace(/\s+/g, ' ').trim();
            if (resolved.length > 0 && !seenLinks.has(resolved) &&
              (href.indexOf('DownloadAttachUrl') >= 0 || /\.(pdf|docx?|xlsx?|pptx?|zip|rar)$/i.test(resolved))) {
              seenLinks.add(resolved);
              blocks.push({ kind: 'link', text: lbl.length > 0 ? lbl : '查看附件', url: resolved });
            }
          }
          lm = innerLinks.exec(inner);
        }
      }
      tok = tokenRegex.exec(cleaned);
    }

    // 3. 补充扫描整页的 DownloadAttachUrl 附件链接
    const attachRegex: RegExp = /<a\b[^>]*href=["']([^"']*DownloadAttachUrl[^"']*)["'][^>]*>([\s\S]*?)<\/a>/gi;
    let am: RegExpExecArray | null = attachRegex.exec(html);
    while (am !== null) {
      const linkUrl: string = ShuSessionJar.resolveLocation(articleUrl, am[1]);
      const lbl: string = HttpHelper.decodeHtmlEntities(am[2].replace(/<[^>]+>/g, ' ')).replace(/\s+/g, ' ').trim();
      if (linkUrl.length > 0 && !seenLinks.has(linkUrl)) {
        seenLinks.add(linkUrl);
        blocks.push({ kind: 'link', text: lbl.length > 0 ? lbl : '下载附件', url: linkUrl });
      }
      am = attachRegex.exec(html);
    }

    return blocks;
  }

  private static extractImgSrc(imgTag: string): string {
    const attrOrder: Array<RegExp> = [
      /\borisrc=["']([^"']+)["']/i,
      /\bdata-src=["']([^"']+)["']/i,
      /\bsrc=["']([^"']+)["']/i,
      /\bvurl=["']([^"']+)["']/i
    ];
    for (let i = 0; i < attrOrder.length; i++) {
      const m: RegExpMatchArray | null = imgTag.match(attrOrder[i]);
      if (m !== null && m[1].trim().length > 0 && !m[1].trim().startsWith('data:')) {
        return m[1].trim();
      }
    }
    return '';
  }

  static async fetchArticleParagraphs(articleUrl: string): Promise<Array<string>> {
    const blocks: Array<AnnouncementContentBlock> = await AnnouncementApiService.fetchArticleBlocks(articleUrl);
    return blocks
      .filter((b: AnnouncementContentBlock) => b.kind === 'text' && b.text.length > 0)
      .map((b: AnnouncementContentBlock) => b.text);
  }
}
