'use client';

import React, { useState, useEffect, useMemo, useCallback } from 'react';
import Link from 'next/link';
import { Card, CardContent } from '@/components/ui/Card';
import { Button } from '@/components/ui/Button';
import { Input } from '@/components/ui/Input';
import { Select } from '@/components/ui/Select';
import { Drawer } from '@/components/ui/Drawer';
import { Pagination } from '@/components/ui/Pagination';
import { warehouseApi, ContractProgressRow, ContractProgressComponentRow } from '@/lib/api';
import { useTenant } from '@/hooks/use-tenant';
import { useListUrlSync } from '@/hooks/use-list-url-sync';
import { usePermission } from '@/hooks/usePermission';
import { Search, RotateCw, AlertTriangle, Truck, ClipboardCheck, ClipboardList, Boxes, ArrowDownToLine, PackageSearch } from 'lucide-react';

/** 交付状态：以构件支数判定（全部发出即完成），吨只作校验量 */
const PROGRESS_STATUS: Record<string, { label: string; cls: string; bar: string }> = {
  '0': { label: '未发货', cls: 'bg-grey-100 text-grey-600', bar: 'bg-grey-300' },
  '1': { label: '装车中', cls: 'bg-warning-50 text-warning', bar: 'bg-warning' },
  '2': { label: '已发完', cls: 'bg-success-50 text-success', bar: 'bg-success' },
  '3': { label: '超发', cls: 'bg-error-50 text-error', bar: 'bg-error' },
  '4': { label: '未导入清单', cls: 'bg-info-50 text-info', bar: 'bg-info' },
};

/** 构件行状态 */
const COMP_STATUS: Record<string, string> = {
  '0': '未发', '1': '部分发', '2': '已发完', '3': '超发', '4': '清单外',
};

const statusOptions = [
  { label: '全部', value: '' },
  { label: '未发货', value: '0' },
  { label: '装车中', value: '1' },
  { label: '已发完', value: '2' },
  { label: '超发', value: '3' },
  { label: '未导入清单', value: '4' },
];

const detailFilters = [
  { label: '全部构件', value: '' },
  { label: '未发完', value: 'open' },
  { label: '已发过', value: 'shipped' },
  { label: '清单外异常', value: 'orphan' },
];

const ton = (v?: number) => (v ?? 0).toFixed(3);
const qty = (v?: number) => (v ?? 0).toLocaleString('zh-CN', { maximumFractionDigits: 0 });

export default function WarehouseContractProgressPage() {
  // 交付进度页本身只读，顶部「新建发货单」是跳发货单建档，受发货权限控制
  const { can } = usePermission();
  const canCreateShipping = can('warehouse:shipping:edit');

  const [rows, setRows] = useState<ContractProgressRow[]>([]);
  const [loading, setLoading] = useState(false);
  const [keyword, setKeyword] = useState('');
  const [progress, setProgress] = useState('');
  const [refreshKey, setRefreshKey] = useState(0);
  const [pageNum, setPageNum] = useState(1);
  const [pageSize] = useState(10);
  const [error, setError] = useState('');

  const { tenantParams, selectedTenantId } = useTenant();

  // 查询条件与 URL 同步，支持从合同页带 keyword 跳入
  useListUrlSync('/warehouse/contract-progress', { pageNum, keyword, status: progress, setPageNum, setKeyword, setStatus: setProgress });

  // 构件明细抽屉
  const [drawerRow, setDrawerRow] = useState<ContractProgressRow | null>(null);
  const [details, setDetails] = useState<ContractProgressComponentRow[]>([]);
  const [detailLoading, setDetailLoading] = useState(false);
  const [detailFilter, setDetailFilter] = useState('');

  useEffect(() => {
    let ignore = false;
    setLoading(true);
    setError('');
    (async () => {
      try {
        const params: Record<string, unknown> = {};
        if (keyword) params.keyword = keyword;
        if (progress) params.progress = progress;
        tenantParams(params);
        const res = await warehouseApi.progress.list(params);
        if (!ignore) setRows(res || []);
      } catch (err: unknown) {
        if (!ignore) setError((err as { message?: string })?.message || '交付进度查询失败');
      } finally {
        if (!ignore) setLoading(false);
      }
    })();
    return () => { ignore = true; };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [keyword, progress, selectedTenantId, refreshKey]);

  const openDetail = useCallback((row: ContractProgressRow) => {
    setDrawerRow(row);
    setDetails([]);
    setDetailFilter('');
    setDetailLoading(true);
    warehouseApi.progress.components(row.contractId)
      .then(res => setDetails(res?.details || []))
      .catch(() => setDetails([]))
      .finally(() => setDetailLoading(false));
  }, []);

  const handleSearch = () => { setPageNum(1); setRefreshKey(k => k + 1); };
  const handleReset = () => { setKeyword(''); setProgress(''); setPageNum(1); setRefreshKey(k => k + 1); };

  // 状态分布（统计卡随筛选条件变化重新计算无意义，这里按全量口径展示）
  const counts = useMemo(() => {
    const c: Record<string, number> = { '0': 0, '1': 0, '2': 0, '3': 0, '4': 0 };
    rows.forEach(r => { c[r.status] = (c[r.status] ?? 0) + 1; });
    return c;
  }, [rows]);

  const totals = useMemo(() => ({
    required: rows.reduce((s, r) => s + (r.requiredQty || 0), 0),
    shipped: rows.reduce((s, r) => s + (r.shippedQty || 0), 0),
    baseTon: rows.reduce((s, r) => s + (r.baseTon || 0), 0),
    shippedTon: rows.reduce((s, r) => s + (r.shippedTon || 0), 0),
  }), [rows]);

  const paged = rows.slice((pageNum - 1) * pageSize, pageNum * pageSize);
  const warningCount = rows.filter(r => (r.warnings?.length ?? 0) > 0).length;

  const shownDetails = details.filter(d => {
    if (detailFilter === 'open') return d.status === '0' || d.status === '1' || d.status === '3';
    if (detailFilter === 'shipped') return (d.shippedQty || 0) > 0;
    if (detailFilter === 'orphan') return d.status === '4';
    return true;
  });

  const statCards = [
    { label: '合同总数', value: rows.length, icon: ClipboardCheck, bg: 'bg-primary-50', color: 'text-primary', filter: '' },
    { label: '装车中', value: counts['1'], icon: Truck, bg: 'bg-warning-50', color: 'text-warning', filter: '1' },
    { label: '已发完', value: counts['2'], icon: Boxes, bg: 'bg-success-50', color: 'text-success', filter: '2' },
    { label: '超发/异常', value: counts['3'] + warningCount, icon: AlertTriangle, bg: 'bg-error-50', color: 'text-error', filter: '3' },
  ];

  return (
    <div className="space-y-6 animate-fade-in">
      <div className="flex items-center justify-between">
        <div>
          <h2 className="text-h4 text-text-primary">合同构件交付进度</h2>
          <p className="text-body text-grey-400 mt-1">
            以构件<span className="text-text-primary">支数</span>为主账、理论<span className="text-text-primary">吨</span>为派生值；清单全部构件发出即视为交付完成
          </p>
        </div>
        {canCreateShipping && (
          <Link href="/warehouse/shipping/create">
            <Button title="按订单勾选构件装车发货"><ArrowDownToLine size={16} className="mr-1" />新建发货单</Button>
          </Link>
        )}
      </div>

      {/* 统计卡 */}
      <div className="grid grid-cols-1 sm:grid-cols-2 xl:grid-cols-4 gap-6">
        {statCards.map(item => {
          const Icon = item.icon;
          const active = progress === item.filter && item.filter !== '';
          return (
            <Card key={item.label} bordered={false} className="!shadow-none">
              <div
                className={`flex items-center gap-4 cursor-pointer ${active ? 'opacity-100' : 'opacity-90'}`}
                onClick={() => { setProgress(item.filter); setPageNum(1); }}
              >
                <div className={`w-12 h-12 rounded-lg ${item.bg} ${item.color} flex items-center justify-center flex-shrink-0`}>
                  <Icon size={24} />
                </div>
                <div>
                  <p className="text-caption text-grey-400 mb-0.5">{item.label}</p>
                  <p className="text-h3 text-text-primary font-bold leading-none">{item.value}</p>
                </div>
              </div>
            </Card>
          );
        })}
      </div>

      {/* 全局吨数口径（报给甲方的累计量） */}
      <Card>
        <CardContent>
          <div className="flex flex-wrap items-center gap-6 text-body">
            <span className="text-grey-400">当前列表合计</span>
            <span>需求 <b className="text-text-primary">{qty(totals.required)}</b> 支</span>
            <span>已发 <b className="text-text-primary">{qty(totals.shipped)}</b> 支</span>
            <span>基准吨 <b className="text-text-primary">{ton(totals.baseTon)}</b> 吨</span>
            <span>已发吨 <b className="text-text-primary">{ton(totals.shippedTon)}</b> 吨</span>
            <span className="text-grey-400">（吨为按清单理论单重推算，非实际过磅重量）</span>
          </div>
        </CardContent>
      </Card>

      {/* 搜索区 */}
      <Card>
        <CardContent>
          <div className="flex flex-wrap items-end gap-4">
            <div className="w-64">
              <Input label="合同号/合同名/客户" placeholder="输入搜索" value={keyword} onChange={e => setKeyword(e.target.value)} onKeyDown={e => e.key === 'Enter' && handleSearch()} />
            </div>
            <div className="w-36">
              <Select label="交付状态" value={progress} options={statusOptions} onChange={setProgress} />
            </div>
            <div className="flex gap-2">
              <Button variant="outlined" onClick={handleSearch} title="搜索"><Search size={16} className="mr-1" />搜索</Button>
              <Button variant="text" onClick={handleReset} title="重置"><RotateCw size={16} className="mr-1" />重置</Button>
            </div>
          </div>
        </CardContent>
      </Card>

      {error && (
        <div className="px-3 py-2 rounded-md bg-error-50 text-error text-body">{error}</div>
      )}

      {/* 进度列表 */}
      <Card>
        <CardContent>
          <div className="overflow-x-auto">
            <table className="w-full">
              <thead>
                <tr className="border-b border-border-color">
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">合同</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">项目/客户</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">基准清单</th>
                  <th className="text-right py-3 px-3 text-caption font-medium text-grey-400 uppercase">需求/已发/剩余</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase w-40">支数完成度</th>
                  <th className="text-right py-3 px-3 text-caption font-medium text-grey-400 uppercase">基准吨/已发吨</th>
                  <th className="text-right py-3 px-3 text-caption font-medium text-grey-400 uppercase">入库吨</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">状态</th>
                  <th className="text-center py-3 px-3 text-caption font-medium text-grey-400 uppercase">操作</th>
                </tr>
              </thead>
              <tbody>
                {loading ? (
                  <tr><td colSpan={9} className="py-12 text-center text-body text-grey-400">加载中...</td></tr>
                ) : paged.length === 0 ? (
                  <tr><td colSpan={9} className="py-12 text-center text-body text-grey-400">暂无合同交付数据</td></tr>
                ) : paged.map(row => {
                  const st = PROGRESS_STATUS[row.status] || { label: row.status, cls: 'bg-grey-100 text-grey-600', bar: 'bg-grey-300' };
                  const warns = row.warnings || [];
                  return (
                    <tr key={row.contractId} className="border-b border-border-color hover:bg-hover-color transition-colors">
                      <td className="py-3 px-3">
                        <Link href={`/business/contracts/${row.contractId}`} className="text-primary text-body hover:underline font-medium">
                          {row.contractNo || row.contractName || `合同#${row.contractId}`}
                        </Link>
                        <p className="text-caption text-grey-400 mt-0.5">{row.contractName}</p>
                      </td>
                      <td className="py-3 px-3 text-body text-grey-500">
                        {row.projectName || '-'}
                        <span className="text-grey-400">{row.customerName ? ` · ${row.customerName}` : ''}</span>
                      </td>
                      <td className="py-3 px-3 text-body text-text-primary">
                        {row.effectiveBomNo || <span className="text-grey-400">未导入</span>}
                        {row.bomCount > 1 && (
                          <span className="ml-1 inline-flex items-center px-1.5 py-0.5 rounded-full bg-warning-50 text-warning text-caption" title={`该合同共有 ${row.bomCount} 份清单，需清理重复`}>
                            {row.bomCount} 份
                          </span>
                        )}
                      </td>
                      <td className="py-3 px-3 text-right text-body">
                        <span className="text-text-primary font-medium">{qty(row.requiredQty)}</span>
                        <span className="text-grey-400"> / </span>
                        <span className="text-success font-medium">{qty(row.shippedQty)}</span>
                        <span className="text-grey-400"> / </span>
                        <span className="text-warning">{qty(row.remainQty)}</span>
                      </td>
                      <td className="py-3 px-3">
                        <div className="h-2 rounded-full bg-grey-100 overflow-hidden">
                          <div className={`h-2 rounded-full ${st.bar}`} style={{ width: `${Math.min(row.progressPct || 0, 100)}%` }} />
                        </div>
                        <p className="text-caption text-grey-400 mt-1">
                          {(row.progressPct || 0).toFixed(2)}%
                          {row.rawProgressPct > 100 ? `（实际 ${row.rawProgressPct.toFixed(2)}%）` : ''}
                        </p>
                      </td>
                      <td className="py-3 px-3 text-right text-body text-text-primary">
                        {ton(row.baseTon)}<span className="text-grey-400"> / </span>{ton(row.shippedTon)}
                      </td>
                      <td className="py-3 px-3 text-right text-body text-grey-500">{ton(row.inboundTon)}</td>
                      <td className="py-3 px-3">
                        <span className={`inline-flex items-center px-2 py-0.5 rounded-full text-caption font-medium ${st.cls}`}>{st.label}</span>
                        {warns.length > 0 && (
                          <span className="ml-1 inline-flex items-center text-error" title={warns.join('\n')}>
                            <AlertTriangle size={14} />
                          </span>
                        )}
                      </td>
                      <td className="py-3 px-3 text-center">
                        <Button size="sm" variant="text" title="查看构件级交付明细" onClick={() => openDetail(row)}>
                          <PackageSearch size={14} className="mr-1" />构件明细
                        </Button>
                      </td>
                    </tr>
                  );
                })}
              </tbody>
            </table>
          </div>
          <Pagination current={pageNum} pageSize={pageSize} total={rows.length} onChange={setPageNum} />
        </CardContent>
      </Card>

      {/* 口径说明 */}
      <Card>
        <CardContent>
          <div className="flex gap-3">
            <ClipboardList size={18} className="text-grey-400 flex-shrink-0 mt-0.5" />
            <div className="text-caption text-grey-400 space-y-1">
              <p>· <b className="text-grey-500">需求支数</b>只按该合同的「生效清单」（最新已审核构件清单）统计，重复导入的清单不重复计数；带「N 份」角标即表示存在重复清单待清理。</p>
              <p>· <b className="text-grey-500">已发支数</b>按该合同下全部发货单累计，若发货打在已废弃清单上，会计入「清单外异常」。</p>
              <p>· <b className="text-grey-500">吨</b>为清单理论单重 × 支数推算，用于对甲方开单；实际过磅重量与理论重的差异需在装车环节另行登记。</p>
            </div>
          </div>
        </CardContent>
      </Card>

      {/* 构件明细抽屉 */}
      <Drawer
        open={drawerRow !== null}
        onClose={() => setDrawerRow(null)}
        title={drawerRow ? `${drawerRow.contractNo || drawerRow.contractName || '合同'} · 构件交付明细` : ''}
        width="max-w-4xl"
      >
        {drawerRow && (
          <div className="space-y-4">
            <div className="grid grid-cols-2 sm:grid-cols-4 gap-3 text-body">
              <div><p className="text-caption text-grey-400">需求支数</p><p className="font-medium text-text-primary">{qty(drawerRow.requiredQty)}</p></div>
              <div><p className="text-caption text-grey-400">已发支数</p><p className="font-medium text-success">{qty(drawerRow.shippedQty)}</p></div>
              <div><p className="text-caption text-grey-400">剩余支数</p><p className="font-medium text-warning">{qty(drawerRow.remainQty)}</p></div>
              <div><p className="text-caption text-grey-400">完成度</p><p className="font-medium text-text-primary">{(drawerRow.progressPct || 0).toFixed(2)}%</p></div>
              <div><p className="text-caption text-grey-400">基准吨</p><p className="font-medium text-text-primary">{ton(drawerRow.baseTon)}</p></div>
              <div><p className="text-caption text-grey-400">已发吨</p><p className="font-medium text-text-primary">{ton(drawerRow.shippedTon)}</p></div>
              <div><p className="text-caption text-grey-400">入库吨（参考）</p><p className="font-medium text-grey-500">{ton(drawerRow.inboundTon)}</p></div>
              <div><p className="text-caption text-grey-400">口径漂移</p><p className={`font-medium ${Math.abs(drawerRow.driftTon || 0) > 0.01 ? 'text-error' : 'text-grey-500'}`}>{ton(drawerRow.driftTon)} 吨</p></div>
            </div>

            {(drawerRow.warnings?.length ?? 0) > 0 && (
              <div className="rounded-md bg-warning-50 px-3 py-2 space-y-1">
                {drawerRow.warnings.map((w, i) => (
                  <p key={i} className="text-caption text-warning flex items-start gap-2">
                    <AlertTriangle size={14} className="flex-shrink-0 mt-0.5" />{w}
                  </p>
                ))}
              </div>
            )}

            <Select label="构件筛选" value={detailFilter} options={detailFilters} onChange={setDetailFilter} />

            <div className="overflow-x-auto max-h-[52vh] overflow-y-auto">
              <table className="w-full">
                <thead className="sticky top-0 bg-white">
                  <tr className="border-b border-border-color">
                    <th className="text-left py-2 px-2 text-caption font-medium text-grey-400">编号</th>
                    <th className="text-left py-2 px-2 text-caption font-medium text-grey-400">规格 / 长度 / 材质</th>
                    <th className="text-right py-2 px-2 text-caption font-medium text-grey-400">单重kg</th>
                    <th className="text-right py-2 px-2 text-caption font-medium text-grey-400">需求</th>
                    <th className="text-right py-2 px-2 text-caption font-medium text-grey-400">已发</th>
                    <th className="text-right py-2 px-2 text-caption font-medium text-grey-400">剩余</th>
                    <th className="text-right py-2 px-2 text-caption font-medium text-grey-400">理论吨</th>
                    <th className="text-left py-2 px-2 text-caption font-medium text-grey-400">状态</th>
                  </tr>
                </thead>
                <tbody>
                  {detailLoading ? (
                    <tr><td colSpan={8} className="py-8 text-center text-body text-grey-400">加载中...</td></tr>
                  ) : shownDetails.length === 0 ? (
                    <tr><td colSpan={8} className="py-8 text-center text-body text-grey-400">无匹配构件</td></tr>
                  ) : shownDetails.map((d, i) => (
                    <tr key={`${d.bomDetailId}-${d.componentCode}-${i}`} className="border-b border-border-color">
                      <td className="py-2 px-2 text-body text-text-primary font-medium">{d.componentCode || '-'}</td>
                      <td className="py-2 px-2 text-caption text-grey-500">
                        {d.spec || '-'}{d.length ? ` / ${d.length}` : ''}{d.materialType ? ` / ${d.materialType}` : ''}
                      </td>
                      <td className="py-2 px-2 text-right text-body text-grey-500">{(d.unitWeight || 0).toFixed(2)}</td>
                      <td className="py-2 px-2 text-right text-body text-text-primary">{qty(d.requiredQty)}</td>
                      <td className="py-2 px-2 text-right text-body text-success">{qty(d.shippedQty)}</td>
                      <td className="py-2 px-2 text-right text-body text-warning">{qty(d.remainQty)}</td>
                      <td className="py-2 px-2 text-right text-body text-grey-500">{ton(d.baseTon)}</td>
                      <td className="py-2 px-2">
                        <span className={`text-caption ${d.status === '3' || d.status === '4' ? 'text-error' : 'text-grey-500'}`}>
                          {COMP_STATUS[d.status] || d.status}
                        </span>
                      </td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
            <p className="text-caption text-grey-400">
              共 {shownDetails.length} 行 · 清单构件 {details.filter(d => d.status !== '4').length} 项
              {details.filter(d => d.status === '4').length > 0 ? `，另有 ${details.filter(d => d.status === '4').length} 项不在生效清单内` : ''}
            </p>
          </div>
        )}
      </Drawer>
    </div>
  );
}
