'use client';

import React, { useState, useEffect } from 'react';
import Link from 'next/link';
import { Card, CardContent } from '@/components/ui/Card';
import { Button } from '@/components/ui/Button';
import { Input } from '@/components/ui/Input';
import { Select } from '@/components/ui/Select';
import { Modal } from '@/components/ui/Modal';
import { Pagination } from '@/components/ui/Pagination';
import { warehouseApi, InboundRow, OrderStats } from '@/lib/api';
import { formatDate } from '@/lib/utils';
import { useListUrlSync } from '@/hooks/use-list-url-sync';
import { useTenant } from '@/hooks/use-tenant';
import { usePermission } from '@/hooks/usePermission';
import { Search, RotateCw, ArrowDownToLine, ClipboardCheck, PackageCheck, Loader2, XCircle, PackagePlus, Boxes } from 'lucide-react';

/** 入库单状态（0待审核 1已审核 2已入库 9已取消） */
const INBOUND_STATUS: Record<string, { label: string; cls: string }> = {
  '0': { label: '待审核', cls: 'bg-warning-50 text-warning' },
  '1': { label: '已审核', cls: 'bg-primary-50 text-primary' },
  '2': { label: '已入库', cls: 'bg-success-50 text-success' },
  '9': { label: '已取消', cls: 'bg-grey-100 text-grey-600' },
};

const INBOUND_TYPE: Record<string, string> = {
  '0': '采购入库', '1': '退货入库', '2': '调拨入库', '3': '盘盈入库', '4': '手动入库', '5': 'OCR入库', '6': '生产入库',
};

const statusOptions = [
  { label: '全部', value: '' },
  { label: '待审核', value: '0' },
  { label: '已审核', value: '1' },
  { label: '已入库', value: '2' },
  { label: '已取消', value: '9' },
];

export default function WarehouseInboundsPage() {
  const [rows, setRows] = useState<InboundRow[]>([]);
  const [total, setTotal] = useState(0);
  const [loading, setLoading] = useState(false);
  const [pageNum, setPageNum] = useState(1);
  const [pageSize] = useState(10);
  const [keyword, setKeyword] = useState('');
  const [status, setStatus] = useState('');
  const [stats, setStats] = useState<OrderStats>({ pendingCount: 0, approvedCount: 0, doneCount: 0, total: 0 });
  const [refreshKey, setRefreshKey] = useState(0);

  // 租户：S 顶栏筛选 + 列表租户列
  const { isAdmin, selectedTenantId, tenantParams, TenantHeader, tenantCell } = useTenant();
  // 查询条件与 URL 同步：跳详情/返回时保持分页筛选
  const { detailHref } = useListUrlSync('/warehouse/inbounds', { pageNum, keyword, status, setPageNum, setKeyword, setStatus });
  // 代录/审核权限：按 /user/perms 下发的按钮权限判定
  const { can } = usePermission();
  const canWrite = can('warehouse:inbound:edit');
  const canReview = can('warehouse:inbound:review');
  // 操作
  const [actionRow, setActionRow] = useState<InboundRow | null>(null);
  const [actionType, setActionType] = useState<'review' | 'confirm' | 'reject' | null>(null);
  const [remark, setRemark] = useState('');
  const [submitting, setSubmitting] = useState(false);
  const [error, setError] = useState('');

  useEffect(() => {
    let ignore = false;
    setLoading(true);
    (async () => {
      try {
        const params: Record<string, unknown> = { pageNum, pageSize };
        if (keyword) params.keyword = keyword;
        if (status) params.status = status;
        tenantParams(params);
        const res = await warehouseApi.inbounds.list(params);
        if (!ignore) {
          setRows(res.rows || []);
          setTotal(res.total || 0);
        }
      } catch { /* ignore */ } finally {
        if (!ignore) setLoading(false);
      }
    })();
    return () => { ignore = true; };
  }, [pageNum, pageSize, keyword, status, selectedTenantId, refreshKey]);

  useEffect(() => {
    warehouseApi.inbounds.stats(tenantParams({})).then(setStats).catch(() => {});
  }, [selectedTenantId, refreshKey]);

  const handleSearch = () => { setPageNum(1); setRefreshKey(k => k + 1); };
  const handleReset = () => { setKeyword(''); setStatus(''); setPageNum(1); setRefreshKey(k => k + 1); };

  const openAction = (row: InboundRow, type: 'review' | 'confirm' | 'reject') => {
    setActionRow(row);
    setActionType(type);
    setRemark('');
    setError('');
  };

  const handleAction = async () => {
    if (!actionRow) return;
    setSubmitting(true);
    setError('');
    try {
      if (actionType === 'review') await warehouseApi.inbounds.review(actionRow.id, true, remark);
      else if (actionType === 'confirm') await warehouseApi.inbounds.confirm(actionRow.id, remark);
      else await warehouseApi.inbounds.review(actionRow.id, false, remark);
      setActionRow(null);
      setRefreshKey(k => k + 1);
    } catch (err: unknown) {
      setError((err as { message?: string })?.message || '操作失败');
    } finally {
      setSubmitting(false);
    }
  };

  const statCards = [
    { key: '', label: '入库单总数', value: stats.total ?? 0, icon: ArrowDownToLine, bg: 'bg-primary-50', color: 'text-primary' },
    { key: '0', label: '待审核', value: stats.pendingCount ?? 0, icon: ClipboardCheck, bg: 'bg-warning-50', color: 'text-warning' },
    { key: '1', label: '已审核待入库', value: stats.approvedCount ?? 0, icon: PackageCheck, bg: 'bg-info-50', color: 'text-info' },
    { key: '2', label: '已入库', value: stats.doneCount ?? 0, icon: PackageCheck, bg: 'bg-success-50', color: 'text-success' },
  ];

  return (
    <div className="space-y-6 animate-fade-in">
      <div className="flex items-center justify-between">
        <div>
          <h2 className="text-h4 text-text-primary">入库单</h2>
          <p className="text-body text-grey-400 mt-1">采购到货 / 退货 / 生产入库统一管理，审核后确认入库自动增加库存</p>
        </div>
        {canWrite && (
          <div className="flex gap-2">
            <Link href="/warehouse/inbounds/create/manual">
              <Button variant="outlined" title="无上游单据的退货/盘盈/手动入库代录"><Boxes size={16} className="mr-1" />手工入库代录</Button>
            </Link>
            <Link href="/warehouse/inbounds/create">
              <Button title="代生产端录入构件入库"><PackagePlus size={16} className="mr-1" />代录入生产入库</Button>
            </Link>
          </div>
        )}
      </div>

      {/* 统计卡 */}
      <div className="grid grid-cols-1 sm:grid-cols-2 xl:grid-cols-4 gap-6">
        {statCards.map(item => {
          const Icon = item.icon;
          return (
            <Card key={item.key || 'all'} bordered={false} className="!shadow-none">
              <div className="flex items-center gap-4">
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
              <Input label="单号/仓库/供应商" placeholder="输入搜索" value={keyword} onChange={e => setKeyword(e.target.value)} onKeyDown={e => e.key === 'Enter' && handleSearch()} />
            </div>
            <div className="w-36">
              <Select label="状态" value={status} options={statusOptions} onChange={setStatus} />
            </div>
            <div className="flex gap-2">
              <Button variant="outlined" onClick={handleSearch} title="搜索"><Search size={16} className="mr-1" />搜索</Button>
              <Button variant="text" onClick={handleReset} title="重置"><RotateCw size={16} className="mr-1" />重置</Button>
            </div>
          </div>
        </CardContent>
      </Card>

      {/* 列表 */}
      <Card>
        <CardContent>
          <div className="overflow-x-auto">
            <table className="w-full">
              <thead>
                <tr className="border-b border-border-color">
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">入库单号</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">类型</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">来源</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">仓库</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">数量/重量</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">状态</th>
                  {TenantHeader}
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">创建时间</th>
                  <th className="text-center py-3 px-3 text-caption font-medium text-grey-400 uppercase">操作</th>
                </tr>
              </thead>
              <tbody>
                {loading ? (
                  <tr><td colSpan={isAdmin ? 9 : 8} className="py-12 text-center text-body text-grey-400">加载中...</td></tr>
                ) : rows.length === 0 ? (
                  <tr><td colSpan={isAdmin ? 9 : 8} className="py-12 text-center text-body text-grey-400">暂无入库单</td></tr>
                ) : rows.map(row => {
                  const st = INBOUND_STATUS[row.status] || { label: row.status, cls: 'bg-grey-100 text-grey-600' };
                  return (
                    <tr key={row.id} className="border-b border-border-color hover:bg-hover-color transition-colors">
                      <td className="py-3 px-3">
                        <Link href={detailHref(row.id)} className="text-primary text-body hover:underline font-medium">{row.inboundNo}</Link>
                      </td>
                      <td className="py-3 px-3">
                        <span className="text-body text-grey-600">{INBOUND_TYPE[row.inboundType] || row.inboundType}</span>
                      </td>
                      <td className="py-3 px-3 text-body text-grey-500">
                        {row.supplierName || row.purchaseOrderNo || '-'}
                      </td>
                      <td className="py-3 px-3 text-body text-grey-500">{row.whName || '-'}</td>
                      <td className="py-3 px-3">
                        <p className="text-body text-text-primary">{row.totalQuantity ?? '-'}</p>
                        {row.totalWeight ? <p className="text-caption text-grey-400">{row.totalWeight} kg</p> : null}
                      </td>
                      <td className="py-3 px-3">
                        <span className={`inline-flex items-center px-2 py-0.5 rounded-full text-caption font-medium ${st.cls}`}>{st.label}</span>
                      </td>
                      {tenantCell(row.tenantId)}
                      <td className="py-3 px-3 text-body text-grey-500 text-sm">{row.createTime ? formatDate(row.createTime, 'date') : '-'}</td>
                      <td className="py-3 px-3">
                        <div className="flex items-center justify-center gap-1">
                          {row.status === '0' && canReview && (
                            <>
                              <Button size="sm" variant="success" title="审核通过" onClick={() => openAction(row, 'review')}><ClipboardCheck size={14} className="mr-1" />审核</Button>
                              <Button size="sm" variant="outlined" title="驳回" onClick={() => openAction(row, 'reject')}><XCircle size={14} className="mr-1" />驳回</Button>
                            </>
                          )}
                          {row.status === '1' && canReview && (
                            <Button size="sm" variant="success" title="确认入库" onClick={() => openAction(row, 'confirm')}><PackageCheck size={14} className="mr-1" />确认入库</Button>
                          )}
                          <Link href={detailHref(row.id)}><Button size="sm" variant="text" title="查看详情">详情</Button></Link>
                        </div>
                      </td>
                    </tr>
                  );
                })}
              </tbody>
            </table>
          </div>
          <Pagination current={pageNum} pageSize={pageSize} total={total} onChange={setPageNum} />
        </CardContent>
      </Card>

      {/* 操作确认 */}
      <Modal
        open={actionRow !== null}
        onClose={() => !submitting && setActionRow(null)}
        title={{ review: '审核入库单', confirm: '确认入库', reject: '驳回入库单' }[actionType || 'review']}
        width="max-w-md"
        footer={<>
          <Button variant="outlined" title="取消" onClick={() => setActionRow(null)} disabled={submitting}>取消</Button>
          <Button
            title="确定"
            onClick={handleAction}
            disabled={submitting}
            variant={actionType === 'reject' ? 'error' : 'success'}
          >
            {submitting && <Loader2 size={16} className="mr-1 animate-spin" />}确定
          </Button>
        </>}
      >
        <div className="space-y-3">
          <p className="text-body text-text-primary">
            {actionType === 'review' && '审核通过后该入库单进入待入库状态？'}
            {actionType === 'confirm' && '确认入库将按明细数量增加库存，完成入库？'}
            {actionType === 'reject' && '驳回后该入库单作废？'}
          </p>
          {actionRow && (
            <p className="text-body text-grey-500">入库单 <span className="text-primary font-medium">{actionRow.inboundNo}</span> · {actionRow.whName}</p>
          )}
          <Input label="备注" placeholder="填写操作备注（可选）" value={remark} onChange={e => setRemark(e.target.value)} />
          {error && <div className="px-3 py-2 rounded-md bg-error-50 text-error text-body">{error}</div>}
        </div>
      </Modal>
    </div>
  );
}
