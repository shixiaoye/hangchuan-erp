import { useEffect, useState } from 'react';

interface ListUrlSyncOptions {
  /** keyword 参数名，页面字段为 searchKeyword 时传 'searchKeyword'，默认 'keyword' */
  keywordKey?: string;
  /** status 参数名，页面字段为 searchStatus 时传 'searchStatus'，默认 'status'；无状态筛选传 null */
  statusKey?: string | null;
}

interface ListUrlSyncQuery {
  pageNum: number;
  keyword: string;
  status?: string;
  setPageNum: (v: number) => void;
  setKeyword: (v: string) => void;
  setStatus?: (v: string) => void;
}

/**
 * 列表页查询条件与 URL 双向同步 + 详情页链接生成：
 * 列表 → 详情 → 返回时保持分页与筛选条件。
 */
export function useListUrlSync(
  basePath: string,
  query: ListUrlSyncQuery,
  opts: ListUrlSyncOptions = {},
) {
  const keywordKey = opts.keywordKey ?? 'keyword';
  const statusKey = opts.statusKey ?? 'status';
  const { pageNum, keyword, status, setPageNum, setKeyword, setStatus } = query;

  // 从 URL 恢复查询条件（列表 → 详情 → 返回时保持分页/筛选）
  useEffect(() => {
    const sp = new URLSearchParams(window.location.search);
    const p = Number(sp.get('page')) || 1;
    if (p > 1) setPageNum(p);
    const kw = sp.get(keywordKey);
    if (kw) setKeyword(kw);
    if (statusKey && setStatus) {
      const st = sp.get(statusKey);
      if (st) setStatus(st);
    }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  // 查询条件同步到 URL（replaceState 不触发路由刷新）
  useEffect(() => {
    const sp = new URLSearchParams();
    if (pageNum > 1) sp.set('page', String(pageNum));
    if (keyword) sp.set(keywordKey, keyword);
    if (statusKey && status) sp.set(statusKey, status);
    const qs = sp.toString();
    window.history.replaceState(null, '', basePath + (qs ? `?${qs}` : ''));
  }, [pageNum, keyword, status, basePath, keywordKey, statusKey]);

  // 详情页链接：携带当前分页/筛选条件，返回时可恢复
  const detailHref = (id: number | string) =>
    `${basePath}/${id}?page=${pageNum}${keyword ? `&${keywordKey}=${encodeURIComponent(keyword)}` : ''}${statusKey && status ? `&${statusKey}=${status}` : ''}`;

  return { detailHref };
}

/**
 * 详情页返回列表链接：携带进入时的分页/筛选参数。
 */
export function useBackHref(basePath: string) {
  const [href, setHref] = useState(basePath);
  useEffect(() => {
    setHref(basePath + window.location.search);
  }, [basePath]);
  return href;
}
