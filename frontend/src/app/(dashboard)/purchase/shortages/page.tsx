'use client';

import React, { useState, useEffect, useMemo } from 'react';
import Link from 'next/link';
import { Card, CardContent } from '@/components/ui/Card';
import { Button } from '@/components/ui/Button';
import { Input } from '@/components/ui/Input';
import { Select } from '@/components/ui/Select';
import { Checkbox } from '@/components/ui/Checkbox';
import { Modal } from '@/components/ui/Modal';
import { Pagination } from '@/components/ui/Pagination';
import { purchaseApi, ShortageRow, MergeShortageResult } from '@/lib/api';
import { formatDate } from '@/lib/utils';
import { useTenant } from '@/hooks/use-tenant';
import { usePermission } from '@/hooks/usePermission';
import { Search, RotateCw, PackagePlus, Loader2, AlertTriangle, Layers } from 'lucide-react';

/** 缺料状态映射（0待采购 1采购中 2已解决 3已挂起） */
const SHORTAGE_STATUS: Record<string, { label: string; cls: string }> = {
  '0': { label: '待采购', cls: 'bg-warning-50 text-warning' },
  '1': { label: '采购中', cls: 'bg-info-50 text-info' },
  '2': { label: '已解决', cls: 'bg-success-50 text-success' },
  '3': { label: '已挂起', cls: 'bg-grey-100 text-grey-600' },
};

export default function PurchaseShortagesPage() {
  const [rows, setRows] = useState<ShortageRow[]>([]);
  const [total, setTotal] = useState(0);
  const [loading, setLoading] = useState(false);
  const [pageNum, setPageNum] = useState(1);
  const [pageSize] = useState(10);
  const [searchKeyword, setSearchKeyword] = useState('');
  const [searchSpec, setSearchSpec] = useState('');
  const [searchStatus, setSearchStatus] = useState('');
  const [stats, setStats] = useState({ pending: 0, inPurchase: 0, resolved: 0, held: 0, total: 0, pendingQuantity: 0 });
  const [refreshKey, setRefreshKey] = useState(0);
  // 租户：S 顶栏筛选 + 列表租户列
  const { isAdmin, selectedTenantId, tenantParams, TenantHeader, tenantCell } = useTenant();
  // 缺料池查看不拦，但「合并生成采购申请」是写动作，受按钮权限控制
  const { can } = usePermission();
  const canGenerate = can('purchase:shortage:generate');
  // 勾选
  const [selected, setSelected] = useState<Set<number>>(new Set());
  // 合并
  const [merging, setMerging] = useState(false);
  const [mergeResult, setMergeResult] = useState<MergeShortageResult | null>(null);

  /** 加载缺料列表 */
  useEffect(() => {
    let ignore = false;
    setLoading(true);
    (async () => {
      try {
        const params: Record<string, unknown> = { pageNum, pageSize };
        if (searchKeyword) params.materialName = searchKeyword;
        if (searchSpec) params.specification = searchSpec;
        if (searchStatus) params.status = searchStatus;
        tenantParams(params);
        const res = await purchaseApi.shortagePool.list(params);
        if (!ignore) {
          setRows(res.rows || []);
          setTotal(res.total || 0);
        }
      } catch { /* ignore */ } finally {
        if (!ignore) setLoading(false);
      }
    })();
    return () => { ignore = true; };
  }, [pageNum, pageSize, searchKeyword, searchSpec, searchStatus, selectedTenantId, refreshKey]);

  /** 加载统计 */
  useEffect(() => {
    purchaseApi.shortagePool.summary(tenantParams({})).then(setStats).catch(() => {});
  }, [selectedTenantId, refreshKey]);

  const handleSearch = () => { setPageNum(1); setRefreshKey(k => k + 1); };
  const handleReset = () => { setSearchKeyword(''); setSearchSpec(''); setSearchStatus(''); setPageNum(1); setRefreshKey(k => k + 1); };
  const handleStatFilter = (status: string) => { setSearchStatus(status); setPageNum(1); setRefreshKey(k => k + 1); };

  /** 可合并的行（待采购/已挂起） */
  const mergeableRows = useMemo(() => rows.filter(r => r.status === '0' || r.status === '3'), [rows]);
  const selectedMergeable = useMemo(
    () => [...selected].filter(id => mergeableRows.some(r => r.id === id)),
    [selected, mergeableRows]
  );

  const toggleSelect = (id: number) => {
    setSelected(prev => {
      const next = new Set(prev);
      if (next.has(id)) next.delete(id); else next.add(id);
      return next;
    });
  };

  const toggleAll = (checked: boolean) => {
    setSelected(prev => {
      const next = new Set(prev);
      if (checked) mergeableRows.forEach(r => next.add(r.id));
      else mergeableRows.forEach(r => next.delete(r.id));
      return next;
    });
  };

  /** 一键合并缺料 → 生成采购申请 */
  const handleMerge = async () => {
    if (selectedMergeable.length === 0) return;
    setMerging(true);
    try {
      const res = await purchaseApi.shortagePool.merge(selectedMergeable);
      setMergeResult(res);
      setSelected(new Set());
      setRefreshKey(k => k + 1);
    } catch (err: unknown) {
      setMergeResult({ purchaseRequestId: 0, requestNo: '', shortageCount: 0, boundCount: 0 } as MergeShortageResult);
    } finally {
      setMerging(false);
    }
  };

  const statCards = [
    { key: '', label: '缺料总数', value: stats.total, icon: Layers, bg: 'bg-primary-50', color: 'text-primary' },
    { key: '0', label: '待采购', value: stats.pending, icon: AlertTriangle, bg: 'bg-warning-50', color: 'text-warning' },
    { key: '1', label: '采购中', value: stats.inPurchase, icon: Loader2, bg: 'bg-info-50', color: 'text-info' },
    { key: '2', label: '已解决', value: stats.resolved, icon: PackagePlus, bg: 'bg-success-50', color: 'text-success' },
  ];

  const statusOptions = [
    { label: '全部', value: '' },
    { label: '待采购', value: '0' },
    { label: '采购中', value: '1' },
    { label: '已解决', value: '2' },
    { label: '已挂起', value: '3' },
  ];

  return (
    <div className="space-y-6 animate-fade-in">
      <div className="flex items-center justify-between">
        <div>
          <h2 className="text-h4 text-text-primary">缺料池</h2>
          <p className="text-body text-grey-400 mt-1">汇总 BOM 用料与库存差异，一键合并生成采购申请，直达采购闭环</p>
        </div>
        {canGenerate && (
          <Button
            onClick={handleMerge}
            disabled={selectedMergeable.length === 0 || merging}
            title={selectedMergeable.length ? `合并选中 ${selectedMergeable.length} 条缺料生成采购申请` : '请先勾选待采购/已挂起的缺料记录'}
          >
            {merging ? <Loader2 size={16} className="mr-1 animate-spin" /> : <PackagePlus size={16} className="mr-1" />}
            一键合并生成申请{selectedMergeable.length > 0 && `(${selectedMergeable.length})`}
          </Button>
        )}
      </div>

      {/* 统计卡 */}
      <div className="grid grid-cols-1 sm:grid-cols-2 xl:grid-cols-4 gap-6">
        {statCards.map(item => {
          const Icon = item.icon;
          const active = searchStatus === item.key;
          return (
            <Card key={item.key || 'all'} bordered={false} hover onClick={() => handleStatFilter(item.key)}>
              <div className={`flex items-center gap-4 ${active ? 'opacity-100' : ''}`}>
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

      {/* 搜索区 */}
      <Card>
        <CardContent>
          <div className="flex flex-wrap items-end gap-4">
            <div className="w-64">
              <Input label="物料名称" placeholder="输入物料名称" value={searchKeyword} onChange={e => setSearchKeyword(e.target.value)} onKeyDown={e => e.key === 'Enter' && handleSearch()} />
            </div>
            <div className="w-48">
              <Input label="规格" placeholder="输入规格型号" value={searchSpec} onChange={e => setSearchSpec(e.target.value)} onKeyDown={e => e.key === 'Enter' && handleSearch()} />
            </div>
            <div className="w-36">
              <Select label="状态" value={searchStatus} options={statusOptions} onChange={setSearchStatus} />
            </div>
            <div className="flex gap-2">
              <Button variant="outlined" onClick={handleSearch} title="搜索"><Search size={16} className="mr-1" />搜索</Button>
              <Button variant="text" onClick={handleReset} title="重置搜索条件"><RotateCw size={16} className="mr-1" />重置</Button>
            </div>
          </div>
        </CardContent>
      </Card>

      {/* 缺料列表 */}
      <Card>
        <CardContent>
          <div className="overflow-x-auto">
            <table className="w-full">
              <thead>
                <tr className="border-b border-border-color">
                  <th className="text-left py-3 px-3 w-10">
                    <Checkbox
                      checked={mergeableRows.length > 0 && selectedMergeable.length === mergeableRows.length}
                      onChange={toggleAll}
                      disabled={mergeableRows.length === 0}
                    />
                  </th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">物料</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">规格</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">需求/库存/缺料</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">来源单据</th>
                  {TenantHeader}
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">状态</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">关联申请</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">创建时间</th>
                </tr>
              </thead>
              <tbody>
                {loading ? (
                  <tr><td colSpan={isAdmin ? 9 : 8} className="py-12 text-center text-body text-grey-400">加载中...</td></tr>
                ) : rows.length === 0 ? (
                  <tr><td colSpan={isAdmin ? 9 : 8} className="py-12 text-center text-body text-grey-400">暂无缺料记录</td></tr>
                ) : rows.map(row => {
                  const st = SHORTAGE_STATUS[row.status] || { label: row.status, cls: 'bg-grey-100 text-grey-600' };
                  const selectable = row.status === '0' || row.status === '3';
                  return (
                    <tr key={row.id} className="border-b border-border-color hover:bg-hover-color transition-colors">
                      <td className="py-3 px-3">
                        <Checkbox checked={selected.has(row.id)} onChange={() => toggleSelect(row.id)} disabled={!selectable} />
                      </td>
                      <td className="py-3 px-3 text-body text-text-primary">
                        <p className="font-medium">{row.materialName || '-'}</p>
                        {row.materialType && <p className="text-caption text-grey-400">{row.materialType}</p>}
                      </td>
                      <td className="py-3 px-3 text-body text-grey-500">
                        {row.specification || '-'}{row.length ? ` × ${row.length}` : ''}
                      </td>
                      <td className="py-3 px-3">
                        <p className="text-body text-text-primary">{row.shortageQuantity} <span className="text-caption text-grey-400">{row.unit || ''}</span></p>
                        <p className="text-caption text-grey-400">库存 {row.currentStock} / 需求 {row.requiredQuantity}</p>
                      </td>
                      <td className="py-3 px-3 text-body text-grey-500">
                        <p>{row.productionOrderNo || '-'}</p>
                        {row.bomNo && <p className="text-caption text-grey-400">{row.bomNo}</p>}
                      </td>
                      {tenantCell(row.tenantId)}
                      <td className="py-3 px-3">
                        <span className={`inline-flex items-center px-2 py-0.5 rounded-full text-caption font-medium ${st.cls}`}>{st.label}</span>
                      </td>
                      <td className="py-3 px-3">
                        {row.purchaseRequestId ? (
                          <Link href={`/purchase/requests/${row.purchaseRequestId}`} className="text-primary text-body hover:underline">查看申请单</Link>
                        ) : (
                          <span className="text-caption text-grey-300">-</span>
                        )}
                      </td>
                      <td className="py-3 px-3 text-body text-grey-500 text-sm">{row.createTime ? formatDate(row.createTime, 'date') : '-'}</td>
                    </tr>
                  );
                })}
              </tbody>
            </table>
          </div>
          <Pagination current={pageNum} pageSize={pageSize} total={total} onChange={setPageNum} />
        </CardContent>
      </Card>

      {/* 合并成功 */}
      <Modal
        open={mergeResult !== null}
        onClose={() => setMergeResult(null)}
        title="合并成功"
        width="max-w-sm"
        footer={
          mergeResult?.purchaseRequestId ? (
            <>
              <Button variant="outlined" title="关闭" onClick={() => setMergeResult(null)}>关闭</Button>
              <Link href={`/purchase/requests/${mergeResult.purchaseRequestId}`}><Button title="查看采购申请">查看采购申请</Button></Link>
            </>
          ) : (
            <Button title="关闭" onClick={() => setMergeResult(null)}>关闭</Button>
          )
        }
      >
        <div className="space-y-3">
          {mergeResult?.purchaseRequestId ? (
            <>
              <p className="text-body text-text-primary">
                已生成采购申请 <span className="text-primary font-medium">{mergeResult.requestNo}</span>，
                覆盖 <span className="font-medium">{mergeResult.shortageCount}</span> 条缺料记录，缺料池已自动标记为采购中。
              </p>
              <p className="text-body text-grey-500">下一步：前往申请单审核 → 一键拆单 → 订单自动下发供应商。</p>
            </>
          ) : (
            <p className="text-body text-error">合并失败，请确认所选缺料记录状态可合并（待采购/已挂起）后重试。</p>
          )}
        </div>
      </Modal>
    </div>
  );
}
