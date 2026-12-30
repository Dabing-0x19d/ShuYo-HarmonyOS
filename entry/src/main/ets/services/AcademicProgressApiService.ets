import { AcademicRankingInfo, ProgressCourseItem, ProgressModuleNode } from '../model/ShuYoModels';
import { AcademicTransportHelper } from './AcademicTransportHelper';
import { AppPrefsService } from './AppPrefsService';
import { HttpHelper } from './HttpHelper';
import { RcpFetchResult, ShuSessionJar } from './ShuSessionJar';

const PROGRESS_INDEX_PATH = '/jwglxt/xsxy/xsxyqk_cxXsxyqkIndex.html?echarts=1&gnmkdm=N105515&layout=default';
const PROGRESS_COURSE_PATH = '/jwglxt/xsxy/xsxyqk_cxJxzxjhxfyqKcxx.html?gnmkdm=N105515';
const PROGRESS_OTHER_COURSE_PATH = '/jwglxt/xsxy/xsxyqk_cxJxzxjhxfyqFKcxx.html?gnmkdm=N105515';
const PROGRESS_CERT_PATH = '/jwglxt/xsxy/xsxyqk_cxZgzsInfo.html?gnmkdm=N105515';
const RANKING_INDEX_PATH = '/jwglxt/cjpmtj/cjpmtj_cxLnCjpmcxIndex.html?gnmkdm=N309107&layout=default';
const RANKING_QUERY_PATH = '/jwglxt/cjpmtj/cjpmtj_cxLnCjpmcxIndex.html?doType=query&gnmkdm=N309107';

export interface AcademicProgressSyncResult {
  ok: boolean;
  message: string;
  gpa: string;
  plannedCourses: number;
  passedCourses: number;
  ongoingCourses: number;
  modules: Array<ProgressModuleNode>;
  ranking?: AcademicRankingInfo;
}

interface RawProgressNodeMeta {
  id: string;
  parentId: string;
  name: string;
  requiredCredits: number;
  earnedCredits: number;
  courseKind: string;
  isLeaf: boolean;
}

interface RawProgressIndex {
  studentId: string;
  gpa: string;
  plannedCourses: number;
  passedCourses: number;
  ongoingCourses: number;
  formValues: Record<string, string>;
  nodes: Array<RawProgressNodeMeta>;
}

/**
 * 本科生学业修读进度（培养方案树、计划内/外课程、资格证书）与历年成绩排名统计服务。
 */
export class AcademicProgressApiService {
  static async syncProgressAndRanking(
    expectedStudentId: string,
    allowWebVpn: boolean
  ): Promise<AcademicProgressSyncResult> {
    if (!ShuSessionJar.hasSsoSession()) {
      return {
        ok: false,
        message: AppPrefsService.str($r('app.string.svc_prog_login_required')),
        gpa: '',
        plannedCourses: 0,
        passedCourses: 0,
        ongoingCourses: 0,
        modules: []
      };
    }

    const res = await AcademicTransportHelper.executeUndergradWithFallback<AcademicProgressSyncResult>(
      allowWebVpn,
      async (useWebVpn: boolean): Promise<AcademicProgressSyncResult | undefined> => {
        const idxRes: RcpFetchResult = await AcademicTransportHelper.sendUndergradRequest(
          'GET',
          PROGRESS_INDEX_PATH,
          useWebVpn,
          undefined,
          PROGRESS_INDEX_PATH
        );
        if (!idxRes.ok || AcademicTransportHelper.isLoginRedirectHtml(idxRes.body)) {
          return undefined;
        }
        const parsedIndex: RawProgressIndex | undefined = AcademicProgressApiService.parseProgressIndex(idxRes.body);
        if (parsedIndex === undefined || parsedIndex.nodes.length === 0) {
          return undefined;
        }

        const modules: Array<ProgressModuleNode> = [];
        const leafNodes: Array<RawProgressNodeMeta> = parsedIndex.nodes.filter(
          (n: RawProgressNodeMeta) => n.isLeaf && n.id !== 'zgzsxx'
        );

        for (let start = 0; start < leafNodes.length; start += 4) {
          const batch: Array<RawProgressNodeMeta> = leafNodes.slice(start, start + 4);
          const tasks: Array<Promise<ProgressModuleNode>> = batch.map(
            async (node: RawProgressNodeMeta): Promise<ProgressModuleNode> => {
              const courses: Array<ProgressCourseItem> = await AcademicProgressApiService.fetchProgressNodeCourses(
                node,
                parsedIndex,
                useWebVpn
              );
              return {
                id: node.id,
                name: node.name,
                requiredCredits: node.requiredCredits,
                earnedCredits: node.earnedCredits,
                courses: courses
              };
            }
          );
          const done: Array<ProgressModuleNode> = await Promise.all(tasks);
          for (let k = 0; k < done.length; k++) {
            modules.push(done[k]);
          }
        }

        const hasCert: boolean = parsedIndex.nodes.some((n: RawProgressNodeMeta) => n.id === 'zgzsxx');
        if (hasCert) {
          const certs: Array<ProgressCourseItem> = await AcademicProgressApiService.fetchCertificates(useWebVpn);
          if (certs.length > 0) {
            modules.push({
              id: 'zgzsxx',
              name: AppPrefsService.str($r('app.string.svc_prog_cert_title')),
              requiredCredits: certs.length,
              earnedCredits: certs.filter((c: ProgressCourseItem) => c.status === AppPrefsService.str($r('app.string.progress_status_passed'))).length,
              courses: certs
            });
          }
        }

        const ranking: AcademicRankingInfo | undefined = await AcademicProgressApiService.fetchRanking(
          expectedStudentId.length > 0 ? expectedStudentId : parsedIndex.studentId,
          parsedIndex,
          useWebVpn
        );

        return {
          ok: true,
          message: AppPrefsService.fmt($r('app.string.svc_prog_synced_fmt'), parsedIndex.gpa || ranking?.gpa || '--'),
          gpa: parsedIndex.gpa,
          plannedCourses: parsedIndex.plannedCourses,
          passedCourses: parsedIndex.passedCourses,
          ongoingCourses: parsedIndex.ongoingCourses,
          modules: modules,
          ranking: ranking
        };
      }
    );

    if (res.value !== undefined) {
      return res.value;
    }
    return {
      ok: false,
      message: AppPrefsService.str($r('app.string.svc_prog_connect_fail')),
      gpa: '',
      plannedCourses: 0,
      passedCourses: 0,
      ongoingCourses: 0,
      modules: []
    };
  }

  private static parseProgressIndex(html: string): RawProgressIndex | undefined {
    const formValues: Record<string, string> = {};
    const formMatch: RegExpMatchArray | null = html.match(/<form[^>]*id=["']form["'][^>]*>([\s\S]*?)<\/form>/i);
    const formScope: string = formMatch !== null ? formMatch[1] : html;
    const inputRegex: RegExp = /<input[^>]+>/gi;
    let im: RegExpExecArray | null = inputRegex.exec(formScope);
    while (im !== null) {
      const tag: string = im[0];
      const nm: RegExpMatchArray | null = tag.match(/name=["']([^"']+)["']/i);
      if (nm !== null) {
        const vm: RegExpMatchArray | null = tag.match(/value=["']([^"']*)["']/i);
        formValues[nm[1]] = vm !== null ? vm[1] : '';
      }
      im = inputRegex.exec(formScope);
    }

    const alertMatch: RegExpMatchArray | null = html.match(/id=["']alertBox["'][^>]*>([\s\S]*?)<\/div>/i);
    const summaryText: string = alertMatch !== null
      ? HttpHelper.decodeHtmlEntities(alertMatch[1].replace(/<[^>]+>/g, ' '))
      : '';
    const gpaMatch: RegExpMatchArray | null = summaryText.match(/GPA[）)\s]*[：:]?\s*(\d+(?:\.\d+)?)/i);
    const plannedMatch: RegExpMatchArray | null = summaryText.match(/计划总课程\s*(\d+)/);
    const passedMatch: RegExpMatchArray | null = summaryText.match(/通过\s*(\d+)/);
    const ongoingMatch: RegExpMatchArray | null = summaryText.match(/在读\s*(\d+)/);

    const nodes: Array<RawProgressNodeMeta> = [];
    const seen: Set<string> = new Set<string>();
    const nodeRegex: RegExp = /<li id='li([^']+)'[^\n]*?fxfyqjd_id='([^']*)'/g;
    let nm: RegExpExecArray | null = nodeRegex.exec(html);
    while (nm !== null) {
      const id: string = nm[1];
      const parentId: string = nm[2];
      if (!seen.has(id) && id !== 'zgzsxx' && id !== 'cxcyqkxfyq') {
        const startIdx: number = nm.index + nm[0].length;
        const fragment: string = html.substring(startIdx, Math.min(html.length, startIdx + 1500));
        const escapedId: string = id.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
        const titleMatch: RegExpMatchArray | null = fragment.match(
          new RegExp(`xfyqjd_id='${escapedId}'\\s+jdkcsx='([^']*)'\\s+leaf='([^']*)'\\s+sfmjd='([^']*)'`)
        );
        const credMatch: RegExpMatchArray | null = fragment.match(
          new RegExp(`id='p${escapedId}'\\s+yxxf='([^']*)'\\s+yqzdxf='([^']*)'\\s+sftg='([^']*)'>`)
        );
        if (titleMatch !== null && credMatch !== null && credMatch.index !== undefined) {
          const nameSlice: string = fragment.substring(
            credMatch.index + credMatch[0].length,
            Math.min(fragment.length, credMatch.index + credMatch[0].length + 180)
          );
          const litRegex: RegExp = /"([^"<>+]{1,100})"/g;
          let lm: RegExpExecArray | null = litRegex.exec(nameSlice);
          let nodeName: string = '';
          while (lm !== null) {
            const candidate: string = HttpHelper.decodeHtmlEntities(lm[1]).replace(/\u00a0/g, ' ').trim();
            if (candidate.length > 0 && candidate.indexOf(':') < 0 && candidate.indexOf('$') < 0) {
              nodeName = candidate;
              break;
            }
            lm = litRegex.exec(nameSlice);
          }
          if (nodeName.length > 0) {
            seen.add(id);
            nodes.push({
              id: id,
              parentId: parentId,
              name: nodeName,
              earnedCredits: Number(credMatch[1]) || 0,
              requiredCredits: Number(credMatch[2]) || 0,
              courseKind: titleMatch[1],
              isLeaf: titleMatch[3] === '1'
            });
          }
        }
      }
      nm = nodeRegex.exec(html);
    }

    if (html.indexOf('zgzsxx') >= 0 && html.indexOf('资格证书信息') >= 0) {
      nodes.push({
        id: 'zgzsxx',
        parentId: '',
        name: '资格证书信息',
        requiredCredits: 0,
        earnedCredits: 0,
        courseKind: 'certificate',
        isLeaf: true
      });
    }

    return {
      studentId: formValues['xh_id'] ?? '',
      gpa: gpaMatch !== null ? gpaMatch[1] : '',
      plannedCourses: plannedMatch !== null ? Number(plannedMatch[1]) : 0,
      passedCourses: passedMatch !== null ? Number(passedMatch[1]) : 0,
      ongoingCourses: ongoingMatch !== null ? Number(ongoingMatch[1]) : 0,
      formValues: formValues,
      nodes: nodes
    };
  }

  private static async fetchProgressNodeCourses(
    node: RawProgressNodeMeta,
    index: RawProgressIndex,
    useWebVpn: boolean
  ): Promise<Array<ProgressCourseItem>> {
    const path: string = node.courseKind === '1' ? PROGRESS_COURSE_PATH : PROGRESS_OTHER_COURSE_PATH;
    const params: Record<string, string> = {
      'fromXh_id': '',
      'xfyqjd_id': node.id,
      'xh_id': index.studentId
    };
    if (node.id === 'qtkcxfyq') {
      const extraKeys: Array<string> = [
        'cjlrxn', 'cjlrxq', 'bkcjlrxn', 'bkcjlrxq', 'xscjcxkz', 'cjcxkzzt', 'cjztkz', 'cjzt'
      ];
      for (let i = 0; i < extraKeys.length; i++) {
        params[extraKeys[i]] = index.formValues[extraKeys[i]] ?? '';
      }
    }
    const res: RcpFetchResult = await AcademicTransportHelper.sendUndergradRequest(
      'POST',
      path,
      useWebVpn,
      ShuSessionJar.buildFormBody(params),
      PROGRESS_INDEX_PATH,
      false
    );
    if (!res.ok) {
      return [];
    }
    try {
      const parsed: Object = JSON.parse(res.body) as Object;
      if (!Array.isArray(parsed)) {
        return [];
      }
      const rows: Array<Object> = parsed as Array<Object>;
      const out: Array<ProgressCourseItem> = [];
      for (let i = 0; i < rows.length; i++) {
        const r: Record<string, Object> = rows[i] as Record<string, Object>;
        const rawStatus: string = HttpHelper.strField(r, 'XDZT');
        const status: string = rawStatus === '4' || rawStatus.indexOf('通过') >= 0
          ? AppPrefsService.str($r('app.string.progress_status_passed'))
          : (rawStatus === '2' || rawStatus.indexOf('在读') >= 0 || rawStatus.indexOf('修读') >= 0
            ? AppPrefsService.str($r('app.string.progress_status_ongoing'))
            : AppPrefsService.str($r('app.string.progress_status_unstarted')));
        const yr: string = HttpHelper.strField(r, 'CJXNMC', HttpHelper.strField(r, 'XNMC', HttpHelper.strField(r, 'JYXDXNMC')));
        const tm: string = HttpHelper.strField(r, 'CJXQMC', HttpHelper.strField(r, 'XQMMC', HttpHelper.strField(r, 'JYXDXQMC')));
        out.push({
          code: HttpHelper.strField(r, 'KCH', HttpHelper.strField(r, 'KCH_ID', `${node.id}-${i}`)),
          name: HttpHelper.strField(r, 'KCMC', AppPrefsService.str($r('app.string.svc_prog_course_default'))),
          status: status,
          credits: HttpHelper.strField(r, 'XF', HttpHelper.strField(r, 'JHXF', '0')),
          grade: HttpHelper.strField(r, 'CJ', HttpHelper.strField(r, 'MAXCJ', '-')) || '-',
          gradePoint: HttpHelper.strField(r, 'JD', '-') || '-',
          termLabel: `${yr} ${tm}`.trim() || AppPrefsService.str($r('app.string.svc_prog_plan_default')),
          nature: HttpHelper.strField(r, 'KCXZMC', HttpHelper.strField(r, 'KCLBMC', node.name))
        });
      }
      return out;
    } catch (_e) {
      return [];
    }
  }

  private static async fetchCertificates(useWebVpn: boolean): Promise<Array<ProgressCourseItem>> {
    const res: RcpFetchResult = await AcademicTransportHelper.sendUndergradRequest(
      'POST',
      PROGRESS_CERT_PATH,
      useWebVpn,
      '',
      PROGRESS_INDEX_PATH,
      false
    );
    if (!res.ok) {
      return [];
    }
    try {
      const parsed: Object = JSON.parse(res.body) as Object;
      if (!Array.isArray(parsed)) {
        return [];
      }
      return (parsed as Array<Object>).map((item: Object, idx: number): ProgressCourseItem => {
        const r: Record<string, Object> = item as Record<string, Object>;
        const statusStr: string = HttpHelper.strField(r, 'SFHD');
        const passed: boolean = statusStr === '是' || statusStr === '1' || statusStr.indexOf('获得') >= 0;
        return {
          code: `CERT-${idx}`,
          name: HttpHelper.strField(r, 'XMMC', AppPrefsService.str($r('app.string.svc_prog_cert_item'))),
          status: passed ? AppPrefsService.str($r('app.string.progress_status_passed')) : AppPrefsService.str($r('app.string.progress_status_unstarted')),
          credits: '0',
          grade: passed ? AppPrefsService.str($r('app.string.svc_prog_cert_obtained')) : AppPrefsService.str($r('app.string.svc_prog_cert_not_obtained')),
          gradePoint: '-',
          termLabel: AppPrefsService.str($r('app.string.svc_prog_cert_item')),
          nature: AppPrefsService.str($r('app.string.svc_prog_cert_nature'))
        };
      });
    } catch (_e) {
      return [];
    }
  }

  private static async fetchRanking(
    expectedStudentId: string,
    progressIndex: RawProgressIndex,
    useWebVpn: boolean
  ): Promise<AcademicRankingInfo | undefined> {
    const idxRes: RcpFetchResult = await AcademicTransportHelper.sendUndergradRequest(
      'GET',
      RANKING_INDEX_PATH,
      useWebVpn,
      undefined,
      RANKING_INDEX_PATH,
      false
    );
    if (!idxRes.ok || AcademicTransportHelper.isLoginRedirectHtml(idxRes.body)) {
      return undefined;
    }
    const queryForm: string = ShuSessionJar.buildFormBody({
      '_search': 'false',
      'nd': `${Date.now()}`,
      'queryModel.showCount': '15',
      'queryModel.currentPage': '1',
      'queryModel.sortName': ' ',
      'queryModel.sortOrder': 'asc',
      'time': '0'
    });
    const qRes: RcpFetchResult = await AcademicTransportHelper.sendUndergradRequest(
      'POST',
      RANKING_QUERY_PATH,
      useWebVpn,
      queryForm,
      RANKING_INDEX_PATH,
      false
    );
    if (!qRes.ok) {
      return undefined;
    }
    const root: Record<string, Object> | undefined = HttpHelper.parseJsonObject(qRes.body);
    if (root === undefined || !Array.isArray(root['items'])) {
      return undefined;
    }
    const items: Array<Record<string, Object>> = (root['items'] as Array<Object>).map(
      (o: Object) => o as Record<string, Object>
    );
    const matched: Array<Record<string, Object>> = expectedStudentId.length > 0
      ? items.filter((it: Record<string, Object>) => {
        const xhId: string = HttpHelper.strField(it, 'xh_id').trim();
        const xh: string = HttpHelper.strField(it, 'xh').trim();
        return xhId === expectedStudentId || xh === expectedStudentId;
      })
      : items;
    if (matched.length === 0) {
      return undefined;
    }
    matched.sort((a: Record<string, Object>, b: Record<string, Object>) => {
      const keyA: string = `${String(HttpHelper.numField(a, 'xnm', 0)).padStart(4, '0')}-${String(HttpHelper.numField(a, 'xqm', 0)).padStart(3, '0')}-${HttpHelper.strField(a, 'czsj')}`;
      const keyB: string = `${String(HttpHelper.numField(b, 'xnm', 0)).padStart(4, '0')}-${String(HttpHelper.numField(b, 'xqm', 0)).padStart(3, '0')}-${HttpHelper.strField(b, 'czsj')}`;
      return keyB.localeCompare(keyA);
    });
    const latest: Record<string, Object> = matched[0];
    return {
      termLabel: `${HttpHelper.strField(latest, 'xnmc')} ${HttpHelper.strField(latest, 'xqmc')}`.trim() || AppPrefsService.str($r('app.string.svc_prog_latest_term')),
      collegeName: HttpHelper.strField(latest, 'jgmc', HttpHelper.strField(latest, 'zsxymc', AppPrefsService.str($r('app.string.shu_university')))),
      majorName: HttpHelper.strField(latest, 'xxzymc', HttpHelper.strField(latest, 'zymc', AppPrefsService.str($r('app.string.svc_prog_current_major')))),
      gpa: progressIndex.gpa.length > 0 ? progressIndex.gpa : HttpHelper.strField(latest, 'pjxfjd', '0.00'),
      collegeRank: HttpHelper.numField(latest, 'njjgpjjdpm', 0),
      collegeCount: HttpHelper.numField(latest, 'njjgrs', 0),
      majorRank: HttpHelper.numField(latest, 'njxxzypjjdpm', 0),
      majorCount: HttpHelper.numField(latest, 'njxxzyrs', 0),
      plannedCourses: progressIndex.plannedCourses,
      passedCourses: progressIndex.passedCourses,
      ongoingCourses: progressIndex.ongoingCourses
    };
  }
}
