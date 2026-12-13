'use client';

import React, { useCallback, useEffect, useMemo, useState } from 'react';
import { Card, CardContent } from '@/components/ui/Card';
import { Button } from '@/components/ui/Button';
import { Input } from '@/components/ui/Input';
import { Modal } from '@/components/ui/Modal';
import { Pagination } from '@/components/ui/Pagination';
import { Tooltip } from '@/components/ui/Tooltip';
import { fileManagerApi, FileKind, FileListResult, FileObjectRow } from '@/lib/api';
import { usePermission } from '@/hooks/usePermission';
import { cn, formatDate } from '@/lib/utils';
import {
  AlertTriangle, Eye, FileText, Film, FolderOpen, Image as ImageIcon,
  Link2, Loader2, Music, RefreshCw, Search, Trash2,
} from 'lucide-react';

/**
 * 文件管理：直接浏览「当前生效的那个桶」里的对象。
 *
 * 数据不来自数据库表，而是对象存储的 LIST —— 换成 MinIO 之前在 OSS 传的历史文件、
 * 以及手工放进桶里的对象都能看到。这也意味着这里删的是全平台共用的物理对象，
 * 没有回收站，所以删除前会提示「是否仍被业务数据引用」。
 */

const PAGE_SIZE = 24;

const KIND_TABS: { key: FileKind | ''; label: string }[] = [
  { key: '', label: '全部' },
  { key: 'image', label: '图片' },
  { key: 'video', label: '视频' },
  { key: 'audio', label: '音频' },
  { key: 'file', label: '文件' },
];

/** 无缩略图时的占位图标 */
function KindIcon({ kind, size = 40 }: { kind: FileKind; size?: number }) {
  const cls = 'text-grey-300';
  if (kind === 'video') return <Film size={size} className={cls} />;
  if (kind === 'audio') return <Music size={size} className={cls} />;
  if (kind === 'image') return <ImageIcon size={size} className={cls} />;
  return <FileText size={size} className={cls} />;
}

/** 字节数转人类可读；桶里可能存在 0 字节对象（上传中断），显示 0 B 而不是空 */
function formatSize(bytes: number): string {
  if (!bytes || bytes < 0) return '0 B';
  const units = ['B', 'KB', 'MB', 'GB', 'TB'];
  let v = bytes;
  let i = 0;
  while (v >= 1024 && i < units.length - 1) {
    v /= 1024;
    i++;
  }
  return `${v >= 10 || i === 0 ? Math.round(v) : v.toFixed(1)} ${units[i]}`;
}

export default function FileManagerPage() {
  const { can } = usePermission();
  const canDelete = can('system:file:delete');

  const [kind, setKind] = useState<FileKind | ''>('');
  const [keyword, setKeyword] = useState('');
  const [appliedKeyword, setAppliedKeyword] = useState('');
  const [page, setPage] = useState(1);

  const [data, setData] = useState<FileListResult | null>(null);
  const [loading, setLoading] = useState(false);
  const [pageError, setPageError] = useState('');
  const [notice, setNotice] = useState('');

  const [selected, setSelected] = useState<Set<string>>(new Set());
  const [preview, setPreview] = useState<FileObjectRow | null>(null);
  const [deleteTargets, setDeleteTargets] = useState<FileObjectRow[] | null>(null);
  const [deleteError, setDeleteError] = useState('');
  // 后端发现「列表拉取后又被业务引用」时第一次会拒，进入强删态再点一次才带 force
  const [forceDelete, setForceDelete] = useState(false);
  const [deleting, setDeleting] = useState(false);
  const [copiedKey, setCopiedKey] = useState('');

  // 稳定引用：否则 selectedRows 的依赖每次渲染都变，useMemo 形同虚设
  const rows = useMemo(() => data?.rows ?? [], [data]);

  const fetchList = useCallback(async () => {
    setLoading(true);
    setPageError('');
    try {
      const res = await fileManagerApi.list({ kind, keyword: appliedKeyword, page, pageSize: PAGE_SIZE });
      setData(res);
      // 删空当页后回落，避免停在「第 5 页 / 共 3 页」的空列表
      const maxPage = Math.max(1, Math.ceil((res?.total || 0) / PAGE_SIZE));
      if (page > maxPage) setPage(maxPage);
    } catch (err: unknown) {
      setData(null);
      // 非超管手输 URL 进来时后端返 403，把原因显示出来，不给一张空表
      setPageError((err as { message?: string })?.message || '读取对象存储失败');
    } finally {
      setLoading(false);
    }
  }, [kind, appliedKeyword, page]);

  useEffect(() => {
    // eslint-disable-next-line react-hooks/set-state-in-effect -- 进页/换页签/翻页就拉列表，与本仓其余列表页取数写法一致
    void fetchList();
  }, [fetchList]);

  const selectedRows = useMemo(() => rows.filter(r => selected.has(r.key)), [rows, selected]);
  const blockedCount = useMemo(() => selectedRows.filter(r => r.refs > 0).length, [selectedRows]);
  // 删除弹窗看的是「本次要删的这批」，单选删除时与 selected 无关
  const blockedInTargets = useMemo(() => (deleteTargets || []).filter(r => r.refs > 0).length, [deleteTargets]);

  const openDelete = (targets: FileObjectRow[]) => {
    setDeleteError('');
    setForceDelete(false);
    setDeleteTargets(targets);
  };

  const handleSearch = () => {
    const next = keyword.trim();
    setSelected(new Set());
    if (next === appliedKeyword && page === 1) {
      // 查询条件没变（不会触发 effect）时手动刷一次，让「搜索」按钮始终有反应
      void fetchList();
      return;
    }
    // 只改状态让 effect 统一取数，避免 setPage 与直接 fetch 同时发出两次请求
    setPage(1);
    setAppliedKeyword(next);
  };

  const switchKind = (next: FileKind | '') => {
    if (next === kind) return;
    setKind(next);
    setPage(1);
    setSelected(new Set());
  };

  const toggleSelect = (key: string) => {
    setSelected(prev => {
      const next = new Set(prev);
      if (next.has(key)) next.delete(key);
      else next.add(key);
      return next;
    });
  };

  const toggleSelectAll = () => {
    setSelected(prev => {
      if (rows.length > 0 && rows.every(r => prev.has(r.key))) return new Set();
      return new Set(rows.map(r => r.key));
    });
  };

  const copyLink = async (row: FileObjectRow) => {
    if (!row.url) {
      setPageError('当前存储厂商未配置访问地址，无法复制链接');
      return;
    }
    try {
      await navigator.clipboard.writeText(row.url);
      setCopiedKey(row.key);
      window.setTimeout(() => setCopiedKey(k => (k === row.key ? '' : k)), 1500);
    } catch {
      setPageError(`复制失败，请手动复制：${row.url}`);
    }
  };

  const handleDelete = async () => {
    if (!deleteTargets || deleteTargets.length === 0) return;
    setDeleting(true);
    setDeleteError('');
    setNotice('');
    try {
      // 已经弹窗确认过「含被引用的文件」，这里才带 force，否则后端会拒绝
      const force = forceDelete || deleteTargets.some(r => r.refs > 0);
      const res = await fileManagerApi.remove(deleteTargets.map(r => r.key), force);
      const removed = new Set(deleteTargets.map(r => r.key));
      setSelected(prev => {
        const next = new Set(prev);
        removed.forEach(k => next.delete(k));
        return next;
      });
      setDeleteTargets(null);
      setForceDelete(false);
      if (res?.failed?.length) {
        setPageError(`${res.deleted} 个已删除，${res.failed.length} 个失败：${res.failed.map(f => f.error).join('；')}`);
      } else {
        setNotice(`已删除 ${res?.deleted ?? 0} 个文件`);
      }
      await fetchList();
    } catch (err: unknown) {
      const msg = (err as { message?: string })?.message || '删除失败';
      // 引用检查可能比列表数据新：不关弹窗，提示后让按钮变「仍要删除」，再点一次即强删
      setDeleteError(msg);
      if (msg.includes('force')) setForceDelete(true);
    } finally {
      setDeleting(false);
    }
  };

  const totalAll = data?.counts
    ? data.counts.image + data.counts.video + data.counts.audio + data.counts.file
    : 0;

  return (
    <div className="space-y-6 animate-fade-in">
      <div className="flex items-start justify-between gap-4">
        <div>
          <h2 className="text-h4 text-text-primary flex items-center gap-2">
            <FolderOpen size={18} className="text-primary" />
            文件管理
          </h2>
          <p className="text-body text-grey-400 mt-1">
            浏览当前生效的桶，支持预览、复制链接与删除
            {data?.provider && (
              <span className="ml-1">
                （{data.provider} / <span className="font-mono">{data.bucket}</span>）
              </span>
            )}
          </p>
        </div>
        <div className="flex items-center gap-2">
          <Tooltip content="重新读取桶内对象">
            <Button variant="outlined" title="刷新" onClick={() => void fetchList()} loading={loading}>
              <RefreshCw size={15} />
            </Button>
          </Tooltip>
        </div>
      </div>

      {/* 类型页签 + 搜索 */}
      <Card>
        <CardContent>
          <div className="flex flex-wrap items-center justify-between gap-3">
            <div className="flex flex-wrap items-center gap-1">
              {KIND_TABS.map(tab => {
                const count = tab.key === '' ? totalAll : data?.counts?.[tab.key] ?? 0;
                const active = kind === tab.key;
                return (
                  <button
                    key={tab.key || 'all'}
                    onClick={() => switchKind(tab.key)}
                    className={cn(
                      'px-3 py-1.5 rounded-md text-body transition-colors',
                      active ? 'bg-primary text-white' : 'text-grey-500 hover:bg-hover-color'
                    )}
                  >
                    {tab.label}
                    <span className={cn('ml-1 text-caption', active ? 'text-white/80' : 'text-grey-400')}>{count}</span>
                  </button>
                );
              })}
            </div>

            <div className="flex items-center gap-2">
              {/* 固定宽度：Input 根节点是 w-full，直接放 flex 行里会被右侧按钮挤到换行 */}
              <div className="w-56 sm:w-64 shrink-0">
                <Input
                  placeholder="按文件名 / 目录搜索"
                  value={keyword}
                  onChange={e => setKeyword(e.target.value)}
                  onKeyDown={e => {
                    if (e.key === 'Enter') handleSearch();
                  }}
                />
              </div>
              <Button variant="outlined" title="搜索" onClick={handleSearch}>
                <Search size={15} className="mr-1" />搜索
              </Button>
            </div>
          </div>

          {rows.length > 0 && (
            <div className="flex items-center justify-between mt-3 pt-3 border-t border-border-color">
              <label className="inline-flex items-center gap-2 text-body text-grey-500 cursor-pointer select-none">
                <input
                  type="checkbox"
                  checked={rows.length > 0 && rows.every(r => selected.has(r.key))}
                  onChange={toggleSelectAll}
                  className="w-4 h-4 rounded border-border-color accent-primary"
                />
                全选本页
              </label>
              <div className="flex items-center gap-2">
                <span className="text-caption text-grey-400">
                  已选 {selectedRows.length} 个
                  {blockedCount > 0 && <span className="text-warning">（{blockedCount} 个被引用）</span>}
                </span>
                {canDelete && (
                  <Button
                    variant="error"
                    title="删除选中的文件"
                    disabled={selectedRows.length === 0}
                    onClick={() => openDelete(selectedRows)}
                  >
                    <Trash2 size={15} className="mr-1" />批量删除
                  </Button>
                )}
              </div>
            </div>
          )}
        </CardContent>
      </Card>

      {pageError && <div className="px-4 py-3 rounded-lg bg-error-50 text-error text-body">{pageError}</div>}
      {notice && <div className="px-4 py-3 rounded-lg bg-success-50 text-success text-body">{notice}</div>}

      {/* 桶内对象超过单次扫描上限：只提示，不假装这就是全部 */}
      {data?.truncated && (
        <div className="px-4 py-3 rounded-lg bg-warning-50 text-warning text-body flex items-start gap-2">
          <AlertTriangle size={16} className="mt-0.5 shrink-0" />
          <span>
            桶内对象超过单次浏览上限（{data.limit} 个），当前只对最近扫描到的 {data.scanned} 个对象排序与筛选；
            更早的文件请用文件名搜索定位。
          </span>
        </div>
      )}

      {/* 对象网格 */}
      <Card>
        <CardContent>
          {loading ? (
            <div className="py-20 flex items-center justify-center gap-2 text-body text-grey-400">
              <Loader2 size={18} className="animate-spin" />读取对象存储...
            </div>
          ) : rows.length === 0 ? (
            <div className="py-20 text-center text-body text-grey-400">
              {data ? '没有符合条件的文件' : '对象存储未就绪，请先在「文件存储」页启用一套配置'}
            </div>
          ) : (
            <div className="grid grid-cols-2 sm:grid-cols-3 lg:grid-cols-4 xl:grid-cols-6 gap-4">
              {rows.map(row => {
                const checked = selected.has(row.key);
                return (
                  <div
                    key={row.key}
                    className={cn(
                      // 不加 overflow-hidden：它会同时裁掉左上角复选框和悬停 Tooltip；
                      // 圆角从 xl 收到 lg，避免 12px 半径切到 8px 处的复选框
                      'group relative rounded-lg border bg-white transition-all',
                      checked ? 'border-primary ring-1 ring-primary' : 'border-border-color hover:border-primary/40'
                    )}
                  >
                    <div className="relative aspect-square bg-grey-50 flex items-center justify-center overflow-hidden rounded-t-lg">
                      {row.kind === 'image' && row.url ? (
                        // eslint-disable-next-line @next/next/no-img-element -- 桶地址是运行时配置，无法进 next/image 的域名白名单
                        <img
                          src={row.url}
                          alt={row.name}
                          loading="lazy"
                          className="w-full h-full object-cover"
                          onError={e => {
                            e.currentTarget.style.opacity = '0';
                          }}
                        />
                      ) : (
                        <KindIcon kind={row.kind} />
                      )}

                      <input
                        type="checkbox"
                        checked={checked}
                        onChange={() => toggleSelect(row.key)}
                        aria-label={`选择 ${row.name}`}
                        className="absolute top-2.5 left-2.5 w-4 h-4 rounded border-border-color accent-primary cursor-pointer"
                      />

                      {/* 悬停操作：预览 / 复制链接 / 删除 */}
                      <div className="absolute top-2 right-2 flex items-center gap-1 opacity-0 group-hover:opacity-100 transition-opacity">
                        <Tooltip content="预览">
                          <button
                            onClick={() => setPreview(row)}
                            className="p-1.5 rounded-md bg-black/50 text-white hover:bg-black/70 transition-colors"
                          >
                            <Eye size={14} />
                          </button>
                        </Tooltip>
                        <Tooltip content={copiedKey === row.key ? '已复制' : '复制链接'}>
                          <button
                            onClick={() => void copyLink(row)}
                            className="p-1.5 rounded-md bg-black/50 text-white hover:bg-black/70 transition-colors"
                          >
                            <Link2 size={14} />
                          </button>
                        </Tooltip>
                        {canDelete && (
                          <Tooltip content="删除">
                            <button
                              onClick={() => openDelete([row])}
                              className="p-1.5 rounded-md bg-black/50 text-white hover:bg-error transition-colors"
                            >
                              <Trash2 size={14} />
                            </button>
                          </Tooltip>
                        )}
                      </div>

                      {row.refs > 0 && (
                        <span className="absolute bottom-2 left-2 px-1.5 py-0.5 rounded text-caption bg-warning-50 text-warning">
                          引用 {row.refs}
                        </span>
                      )}
                    </div>

                    <div className="p-2.5">
                      <p className="text-body text-text-primary truncate" title={row.key}>{row.name}</p>
                      <p className="text-caption text-grey-400 mt-0.5">
                        {formatSize(row.size)} · {formatDate(row.lastModified, 'date')}
                      </p>
                    </div>
                  </div>
                );
              })}
            </div>
          )}

          {data && data.total > 0 && (
            <Pagination current={page} pageSize={PAGE_SIZE} total={data.total} onChange={p => { setPage(p); setSelected(new Set()); }} />
          )}
        </CardContent>
      </Card>

      {/* 预览 */}
      <Modal
        open={preview !== null}
        onClose={() => setPreview(null)}
        title={preview?.name || '预览'}
        width="max-w-3xl"
        footer={
          <>
            {preview?.url && (
              <Button variant="outlined" title="在新窗口打开" onClick={() => window.open(preview.url, '_blank', 'noopener')}>
                <Link2 size={15} className="mr-1" />打开原文件
              </Button>
            )}
            <Button title="关闭" onClick={() => setPreview(null)}>关闭</Button>
          </>
        }
      >
        {preview && (
          <div className="space-y-3">
            <div className="flex items-center justify-center bg-grey-50 rounded-lg overflow-hidden min-h-[200px]">
              {!preview.url ? (
                <p className="py-16 text-body text-grey-400">当前存储厂商未配置访问地址，无法预览</p>
              ) : preview.kind === 'image' ? (
                // eslint-disable-next-line @next/next/no-img-element -- 桶地址是运行时配置，无法进 next/image 的域名白名单
                <img src={preview.url} alt={preview.name} className="max-h-[65vh] object-contain" />
              ) : preview.kind === 'video' ? (
                <video src={preview.url} controls className="max-h-[65vh] w-full" />
              ) : preview.kind === 'audio' ? (
                <div className="py-10 w-full px-6">
                  <Music size={40} className="mx-auto text-grey-300 mb-4" />
                  <audio src={preview.url} controls className="w-full" />
                </div>
              ) : (
                <div className="py-16 text-center">
                  <FileText size={40} className="mx-auto text-grey-300 mb-3" />
                  <p className="text-body text-grey-500">该类型不支持在线预览，请打开原文件</p>
                </div>
              )}
            </div>
            <div className="text-caption text-grey-400 leading-5 break-all">
              <p>对象 key：<span className="font-mono">{preview.key}</span></p>
              <p>大小 {formatSize(preview.size)} · 修改时间 {formatDate(preview.lastModified)}</p>
              {preview.refs > 0 && (
                <p className="text-warning">该文件仍被业务数据引用 {preview.refs} 处，删除后对应位置会显示坏图/无法播放</p>
              )}
            </div>
          </div>
        )}
      </Modal>

      {/* 删除确认 */}
      <Modal
        open={deleteTargets !== null}
        onClose={() => { setDeleteTargets(null); setForceDelete(false); }}
        title="确认删除文件"
        width="max-w-lg"
        footer={
          <>
            <Button variant="outlined" title="取消" onClick={() => setDeleteTargets(null)}>取消</Button>
            <Button variant="error" title="确认删除" onClick={handleDelete} loading={deleting}>
              {forceDelete || blockedInTargets > 0 ? '仍要删除' : '确认删除'}
            </Button>
          </>
        }
      >
        <p className="text-body text-text-primary">
          将删除 {deleteTargets?.length || 0} 个文件，对象存储没有回收站，<strong>删除后不可恢复</strong>。
        </p>
        <ul className="mt-3 max-h-40 overflow-auto rounded-md bg-grey-50 px-3 py-2 space-y-1">
          {deleteTargets?.slice(0, 20).map(t => (
            <li key={t.key} className="text-caption text-grey-500 truncate font-mono" title={t.key}>{t.key}</li>
          ))}
          {(deleteTargets?.length || 0) > 20 && (
            <li className="text-caption text-grey-400">...等共 {deleteTargets?.length} 个</li>
          )}
        </ul>
        {blockedInTargets > 0 && (
          <div className="mt-3 px-3 py-2 rounded-md bg-error-50 text-error text-body flex items-start gap-2">
            <AlertTriangle size={16} className="mt-0.5 shrink-0" />
            <span>
              其中 {blockedInTargets} 个文件仍被合同附件 / 跟进图片语音 / 用户头像引用，
              删除后业务页面会出现坏图或无法播放。
            </span>
          </div>
        )}
        {deleteError && (
          <div className="mt-3 px-3 py-2 rounded-md bg-error-50 text-error text-body">{deleteError}</div>
        )}
      </Modal>
    </div>
  );
}
