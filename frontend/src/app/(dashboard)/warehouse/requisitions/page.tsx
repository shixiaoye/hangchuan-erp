'use client';

import React, { useState, useEffect } from 'react';
import Link from 'next/link';
import { Card, CardContent } from '@/components/ui/Card';
import { Button } from '@/components/ui/Button';
import { Input } from '@/components/ui/Input';
import { Select } from '@/components/ui/Select';
import { Modal } from '@/components/ui/Modal';
import { Pagination } from '@/components/ui/Pagination';
import { warehouseApi, RequisitionRow, OrderStats } from '@/lib/api';
import { formatDate } from '@/lib/utils';
import { useListUrlSync } from '@/hooks/use-list-url-sync';
import { useTenant } from '@/hooks/use-tenant';
import { usePermission } from '@/hooks/usePermission';
import { Search, RotateCw, ClipboardList, ClipboardCheck, PackageCheck, CheckCheck, Loader2, XCircle, Plus } from 'lucide-react';

/** 领料单状态（0待审核 1已审核 2已驳回 3已领料 4已完成 5缺料 9已取消） */
// 5=缺料 由「一键提料」写库（提料时发现库存不足）：PC 早先没收录这个值，
// 导致缺料单在列表上直接显示成裸数字 "5"，也没法按状态筛出来。
const REQ_STATUS: Record<string, { label: string; cls: string }> = {
  '0': { label: '待审核', cls: 'bg-warning-50 text-warning' },
  '1': { label: '已审核', cls: 'bg-primary-50 text-primary' },
  '2': { label: '已驳回', cls: 'bg-grey-100 text-grey-600' },
  '3': { label: '已领料', cls: 'bg-info-50 text-info' },
  '4': { label: '已完成', cls: 'bg-success-50 text-success' },
  '5': { label: '缺料', cls: 'bg-error-50 text-error' },
  '9': { label: '已取消', cls: 'bg-grey-100 text-grey-600' },
};

const statusOptions = [
  { label: '全部', value: '' },
  { label: '待审核', value: '0' },
  { label: '已审核', value: '1' },
  { label: '已驳回', value: '2' },
  { label: '已领料', value: '3' },
  { label: '已完成', value: '4' },
  { label: '缺料', value: '5' },
  { label: '已取消', value: '9' },
];

export default function WarehouseRequisitionsPage() {
  const [rows, setRows] = useState<RequisitionRow[]>([]);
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
  const { detailHref } = useListUrlSync('/warehouse/requisitions', { pageNum, keyword, status, setPageNum, setKeyword, setStatus });
  // 代录/审核权限：按 /user/perms 下发的按钮权限判定
  const { can } = usePermission();
  const canWrite = can('warehouse:requisition:edit');
  const canReview = can('warehouse:requisition:review');
  const [actionRow, setActionRow] = useState<RequisitionRow | null>(null);
  const [actionType, setActionType] = useState<'review' | 'pick' | 'complete' | 'reject' | null>(null);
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
        const res = await warehouseApi.requisitions.list(params);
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
    warehouseApi.requisitions.stats(tenantParams({})).then(setStats).catch(() => {});
  }, [selectedTenantId, refreshKey]);

  const handleSearch = () => { setPageNum(1); setRefreshKey(k => k + 1); };
  const handleReset = () => { setKeyword(''); setStatus(''); setPageNum(1); setRefreshKey(k => k + 1); };

  const openAction = (row: RequisitionRow, type: 'review' | 'pick' | 'complete' | 'reject') => {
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
      if (actionType === 'review') await warehouseApi.requisitions.review(actionRow.id, true, remark);
      else if (actionType === 'pick') await warehouseApi.requisitions.confirmPick(actionRow.id, remark);
      // 完成领料会写入实际领料日期，经营统计按这个日期归集消耗，不能省
      else if (actionType === 'complete') await warehouseApi.requisitions.complete(actionRow.id);
      else await warehouseApi.requisitions.review(actionRow.id, false, remark);
      setActionRow(null);
      setRefreshKey(k => k + 1);
    } catch (err: unknown) {
      setError((err as { message?: string })?.message || '操作失败');
    } finally {
      setSubmitting(false);
    }
  };

  const statCards = [
    { key: '', label: '领料单总数', value: stats.total ?? 0, icon: ClipboardList, bg: 'bg-primary-50', color: 'text-primary' },
    { key: '0', label: '待审核', value: stats.pendingCount ?? 0, icon: ClipboardCheck, bg: 'bg-warning-50', color: 'text-warning' },
    { key: '1', label: '已审核待领料', value: stats.approvedCount ?? 0, icon: PackageCheck, bg: 'bg-info-50', color: 'text-info' },
    { key: '4', label: '已完成', value: stats.doneCount ?? 0, icon: PackageCheck, bg: 'bg-success-50', color: 'text-success' },
  ];

  return (
    <div className="space-y-6 animate-fade-in">
      <div className="flex items-center justify-between">
        <div>
          <h2 className="text-h4 text-text-primary">领料单</h2>
          <p className="text-body text-grey-400 mt-1">生产领料审核与出库确认，联动生产订单与库存扣减</p>
        </div>
        {canWrite && (
          <Link href="/warehouse/requisitions/create">
            <Button title="零星/补料领用自建领料单（按清单提料请去生产订单）"><Plus size={16} className="mr-1" />新建领料单</Button>
          </Link>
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
              <Input label="单号/仓库/申请人" placeholder="输入搜索" value={keyword} onChange={e => setKeyword(e.target.value)} onKeyDown={e => e.key === 'Enter' && handleSearch()} />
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
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">领料单号</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">仓库</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">生产订单</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">申请人</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">数量</th>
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
                  <tr><td colSpan={isAdmin ? 9 : 8} className="py-12 text-center text-body text-grey-400">暂无领料单</td></tr>
                ) : rows.map(row => {
                  const st = REQ_STATUS[row.status] || { label: row.status, cls: 'bg-grey-100 text-grey-600' };
                  return (
                    <tr key={row.id} className="border-b border-border-color hover:bg-hover-color transition-colors">
                      <td className="py-3 px-3">
                        <Link href={detailHref(row.id)} className="text-primary text-body hover:underline font-medium">{row.requisitionNo}</Link>
                      </td>
                      <td className="py-3 px-3 text-body text-grey-500">{row.whName || '-'}</td>
                      <td className="py-3 px-3 text-body text-grey-500">{row.productionOrderNo || '-'}</td>
                      <td className="py-3 px-3 text-body text-grey-500">{row.applicantName || '-'}</td>
                      <td className="py-3 px-3 text-body text-text-primary">{row.totalQuantity ?? '-'}</td>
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
                            <Button size="sm" variant="success" title="确认领料" onClick={() => openAction(row, 'pick')}><PackageCheck size={14} className="mr-1" />确认领料</Button>
                          )}
                          {row.status === '3' && canReview && (
                            <Button size="sm" variant="success" title="完成领料" onClick={() => openAction(row, 'complete')}><CheckCheck size={14} className="mr-1" />完成领料</Button>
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
        title={{ review: '审核领料单', pick: '确认领料', complete: '完成领料', reject: '驳回领料单' }[actionType || 'review']}
        width="max-w-md"
        footer={<>
          <Button variant="outlined" title="取消" onClick={() => setActionRow(null)} disabled={submitting}>取消</Button>
          <Button title="确定" onClick={handleAction} disabled={submitting} variant={actionType === 'reject' ? 'error' : 'success'}>
            {submitting && <Loader2 size={16} className="mr-1 animate-spin" />}确定
          </Button>
        </>}
      >
        <div className="space-y-3">
          <p className="text-body text-text-primary">
            {actionType === 'review' && '审核通过后该领料单进入待领料状态？'}
            {actionType === 'pick' && '确认领料将按明细数量扣减库存，完成出库？'}
            {actionType === 'complete' && '完成领料后本单归档为已完成，并按今天计入经营统计的消耗，确认完成？'}
            {actionType === 'reject' && '驳回后该领料单作废？'}
          </p>
          {actionRow && (
            <p className="text-body text-grey-500">领料单 <span className="text-primary font-medium">{actionRow.requisitionNo}</span> · {actionRow.whName}</p>
          )}
          {actionType !== 'complete' && (
            <Input label="备注" placeholder="填写操作备注（可选）" value={remark} onChange={e => setRemark(e.target.value)} />
          )}
          {error && <div className="px-3 py-2 rounded-md bg-error-50 text-error text-body">{error}</div>}
        </div>
      </Modal>
    </div>
  );
}
