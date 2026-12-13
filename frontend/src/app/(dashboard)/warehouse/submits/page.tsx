'use client';

import React, { useState, useEffect } from 'react';
import Link from 'next/link';
import { Card, CardContent } from '@/components/ui/Card';
import { Button } from '@/components/ui/Button';
import { Input } from '@/components/ui/Input';
import { Select } from '@/components/ui/Select';
import { Modal } from '@/components/ui/Modal';
import { Pagination } from '@/components/ui/Pagination';
import { warehouseApi, SubmitRow, SubmitStats, WarehouseRow } from '@/lib/api';
import { formatDate } from '@/lib/utils';
import { useListUrlSync } from '@/hooks/use-list-url-sync';
import { useTenant } from '@/hooks/use-tenant';
import { usePermission } from '@/hooks/usePermission';
import { useAuthStore } from '@/store/auth-store';
import { Search, RotateCw, Truck, ClipboardCheck, PackageCheck, AlertTriangle, Loader2, XCircle, PackagePlus, RotateCcw, CheckCheck } from 'lucide-react';

/** 送货单状态（0待确认 1已到货 2已审核 3已入库 4有差异 9已驳回） */
const SUBMIT_STATUS: Record<string, { label: string; cls: string }> = {
  '0': { label: '待确认', cls: 'bg-warning-50 text-warning' },
  '1': { label: '已到货', cls: 'bg-info-50 text-info' },
  '2': { label: '已审核', cls: 'bg-primary-50 text-primary' },
  '3': { label: '已入库', cls: 'bg-success-50 text-success' },
  '4': { label: '有差异', cls: 'bg-error-50 text-error' },
  '9': { label: '已驳回', cls: 'bg-grey-100 text-grey-600' },
};

const statusOptions = [
  { label: '全部', value: '' },
  { label: '待确认', value: '0' },
  { label: '已到货', value: '1' },
  { label: '已审核', value: '2' },
  { label: '已入库', value: '3' },
  { label: '有差异', value: '4' },
  { label: '已驳回', value: '9' },
];

/** 差异处理状态（replenish_status）：0 未处理不展示，避免正常单也多一列噪声 */
const REPLENISH_LABEL: Record<string, { label: string; cls: string }> = {
  '1': { label: '待补发', cls: 'text-warning' },
  '2': { label: '已补发', cls: 'text-success' },
  '3': { label: '核销待确认', cls: 'text-warning' },
  '4': { label: '已核销', cls: 'text-grey-500' },
};

/** 核销原因（与供应商端同口径：1损坏 2规格不符 3已协商免补发） */
const WRITE_OFF_TYPES = [
  { label: '损坏', value: '1' },
  { label: '规格不符', value: '2' },
  { label: '已协商免补发', value: '3' },
];

export default function WarehouseSubmitsPage() {
  const [rows, setRows] = useState<SubmitRow[]>([]);
  const [total, setTotal] = useState(0);
  const [loading, setLoading] = useState(false);
  const [pageNum, setPageNum] = useState(1);
  const [pageSize] = useState(10);
  const [keyword, setKeyword] = useState('');
  const [status, setStatus] = useState('');
  const [stats, setStats] = useState<SubmitStats>({ total: 0, pendingConfirm: 0, confirmed: 0, reviewed: 0, inbound: 0, diff: 0 });
  const [refreshKey, setRefreshKey] = useState(0);

  // 租户：S 顶栏筛选 + 列表租户列
  const { isAdmin, selectedTenantId, tenantParams, TenantHeader, tenantCell } = useTenant();
  // 查询条件与 URL 同步：跳详情/返回时保持分页筛选
  const { detailHref } = useListUrlSync('/warehouse/submits', { pageNum, keyword, status, setPageNum, setKeyword, setStatus });
  // 操作
  const [actionType, setActionType] = useState<'confirm' | 'review' | 'inbound' | 'reject' | 'write-off-apply' | 'write-off-confirm' | null>(null);
  const [actionRow, setActionRow] = useState<SubmitRow | null>(null);
  const [actionRemark, setActionRemark] = useState('');
  const [writeOffType, setWriteOffType] = useState('1');
  // 收货仓库：供应商 APP 提交时不采集仓库，未指定的送货单在确认到货时由仓库端选定
  const [warehouses, setWarehouses] = useState<WarehouseRow[]>([]);
  const [assignWhId, setAssignWhId] = useState(0);
  const [submitting, setSubmitting] = useState(false);
  const [error, setError] = useState('');
  // 列表请求失败时 rows 会保留上一次成功的值，页面看着"一切正常"其实是旧快照
  // （实测踩过：APP 已审核、PC 因服务不可用一直显示上轮取到的已到货，排查成本极高），必须显式告知
  const [loadError, setLoadError] = useState('');
  const [loadedAt, setLoadedAt] = useState<number | null>(null);
  // 代录/审核/核销权限：按 /user/perms 下发的按钮权限判定
  const { can } = usePermission();
  const canWrite = can('warehouse:submit:edit');
  const canReview = can('warehouse:submit:review');
  const canWriteOff = can('warehouse:submit:writeOff');
  const nickName = useAuthStore(s => s.loginResponse?.nickName || s.loginResponse?.userName || '');

  useEffect(() => {
    let ignore = false;
    setLoading(true);
    (async () => {
      try {
        const params: Record<string, unknown> = { pageNum, pageSize };
        if (keyword) params.keyword = keyword;
        if (status) params.status = status;
        tenantParams(params);
        const res = await warehouseApi.submits.list(params);
        if (!ignore) {
          setRows(res.rows || []);
          setTotal(res.total || 0);
          setLoadError('');
          setLoadedAt(Date.now());
        }
      } catch (err: unknown) {
        if (!ignore) setLoadError((err as { message?: string })?.message || '网络异常');
      } finally {
        if (!ignore) setLoading(false);
      }
    })();
    return () => { ignore = true; };
  }, [pageNum, pageSize, keyword, status, selectedTenantId, refreshKey]);

  useEffect(() => {
    warehouseApi.submits.stats(tenantParams({})).then(setStats).catch(() => {});
  }, [selectedTenantId, refreshKey]);

  useEffect(() => {
    warehouseApi.warehouses.list(tenantParams({})).then(setWarehouses).catch(() => setWarehouses([]));
  }, [selectedTenantId]);

  const handleSearch = () => { setPageNum(1); setRefreshKey(k => k + 1); };
  // 重试只重新取数，不动分页/筛选条件
  const handleRetry = () => setRefreshKey(k => k + 1);
  const handleReset = () => { setKeyword(''); setStatus(''); setPageNum(1); setRefreshKey(k => k + 1); };

  const openAction = (row: SubmitRow, type: 'confirm' | 'review' | 'inbound' | 'reject' | 'write-off-apply' | 'write-off-confirm') => {
    setActionRow(row);
    setActionType(type);
    setActionRemark('');
    setWriteOffType('1');
    setAssignWhId(0);
    setError('');
  };

  const handleAction = async () => {
    if (!actionRow) return;
    // 单据未落仓库时必须先选定，否则入库库存会写到不存在的仓库上（后端同样强校验）
    if (actionType === 'confirm' && !actionRow.whId && !assignWhId) {
      setError('请选择收货仓库');
      return;
    }
    setSubmitting(true);
    setError('');
    try {
      if (actionType === 'confirm') {
        await warehouseApi.submits.confirm(actionRow.id, actionRemark, assignWhId); // 确认到货 0→1
      } else if (actionType === 'review') {
        await warehouseApi.submits.review(actionRow.id, true, actionRemark); // 审核通过 1→2
      } else if (actionType === 'inbound') {
        await warehouseApi.submits.confirmInbound(actionRow.id, actionRemark); // 确认入库 2→3
      } else if (actionType === 'write-off-apply') {
        // 代录核销申请：供应商无 APP 时由采购/仓管登记免补发意见（0→3）
        await warehouseApi.submits.applyWriteOff(actionRow.id, { writeOffType, writeOffRemark: actionRemark, operator: nickName });
      } else if (actionType === 'write-off-confirm') {
        await warehouseApi.submits.confirmWriteOff(actionRow.id, nickName, actionRemark); // 核销确认 3→4，单关 4→3
      } else {
        await warehouseApi.submits.review(actionRow.id, false, actionRemark); // 驳回
      }
      setActionRow(null);
      setRefreshKey(k => k + 1);
    } catch (err: unknown) {
      setError((err as { message?: string })?.message || '操作失败');
    } finally {
      setSubmitting(false);
    }
  };

  const statCards = [
    { key: '', label: '送货单总数', value: stats.total ?? 0, icon: Truck, bg: 'bg-primary-50', color: 'text-primary' },
    { key: '0', label: '待收货', value: stats.pendingConfirm ?? 0, icon: Truck, bg: 'bg-warning-50', color: 'text-warning' },
    { key: '2', label: '已审核待入库', value: stats.reviewed ?? 0, icon: ClipboardCheck, bg: 'bg-info-50', color: 'text-info' },
    { key: '3', label: '已入库', value: stats.inbound ?? 0, icon: PackageCheck, bg: 'bg-success-50', color: 'text-success' },
  ];

  const actionMeta = {
    confirm: { title: '确认到货', desc: '确认该送货单货物已到仓库（状态 待确认 → 已到货）' },
    review: { title: '审核通过', desc: '审核通过后进入待入库（状态 已到货 → 已审核）' },
    inbound: { title: '确认入库', desc: '按实收数量增加库存，自动生成入库单（状态 已审核 → 已入库）' },
    reject: { title: '驳回送货单', desc: '驳回后送货单作废，需供应商重新发货' },
    'write-off-apply': { title: '代录核销申请', desc: '供应商确认不补发时登记免补发意见（差异未处理 → 待确认核销），提交后仍需在本页确认核销才能关闭差异' },
    'write-off-confirm': { title: '确认核销', desc: '确认免补发，差异关闭不再挂账（状态 有差异 → 已入库，库存仍按已实收保留）' },
  }[actionType || 'confirm'];

  return (
    <div className="space-y-6 animate-fade-in">
      <div className="flex items-center justify-between">
        <div>
          <h2 className="text-h4 text-text-primary">供应商送货单</h2>
          <p className="text-body text-grey-400 mt-1">发货 → 收货 → 审核 → 一键入库，完成采购到货闭环；供应商未用 APP 时可在 PC 代录</p>
        </div>
        {canWrite && (
          <Link href="/warehouse/submits/create">
            <Button title="代录送货单"><PackagePlus size={16} className="mr-1" />代录送货单</Button>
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
              <Input label="单号/供应商/采购订单" placeholder="输入搜索" value={keyword} onChange={e => setKeyword(e.target.value)} onKeyDown={e => e.key === 'Enter' && handleSearch()} />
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

      {/* 加载失败提示：下方表格仍是上一次成功取到的数据，不标明就会被当成"两端状态不一致" */}
      {loadError && (
        <div className="flex flex-wrap items-center gap-3 px-4 py-3 rounded-md bg-error-50">
          <AlertTriangle size={16} className="text-error shrink-0" />
          <p className="text-body text-error">
            列表刷新失败（{loadError}）
            {loadedAt === null
              ? '，暂无可用数据'
              : `，当前显示的是 ${formatDate(new Date(loadedAt))} 取到的数据，可能已不是最新`}
          </p>
          <Button variant="outlined" size="sm" onClick={handleRetry}>重试</Button>
        </div>
      )}

      {/* 列表 */}
      <Card>
        <CardContent>
          <div className="overflow-x-auto">
            <table className="w-full">
              <thead>
                <tr className="border-b border-border-color">
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">送货单号</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">供应商</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">采购订单</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">数量/重量/金额</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">收货仓库</th>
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
                  <tr><td colSpan={isAdmin ? 9 : 8} className="py-12 text-center text-body text-grey-400">{loadError ? '加载失败，暂无数据' : '暂无送货单'}</td></tr>
                ) : rows.map(row => {
                  const st = SUBMIT_STATUS[row.status] || { label: row.status, cls: 'bg-grey-100 text-grey-600' };
                  return (
                    <tr key={row.id} className="border-b border-border-color hover:bg-hover-color transition-colors">
                      <td className="py-3 px-3">
                        <Link href={detailHref(row.id)} className="text-primary text-body hover:underline font-medium">{row.submitNo}</Link>
                      </td>
                      <td className="py-3 px-3 text-body text-text-primary">{row.supplierName || '-'}</td>
                      <td className="py-3 px-3 text-body text-grey-500">{row.purchaseOrderNo || '-'}</td>
                      <td className="py-3 px-3">
                        <p className="text-body text-text-primary">{row.totalQuantity ?? '-'}</p>
                        {row.totalWeight ? <p className="text-caption text-grey-400">{row.totalWeight} kg</p> : null}
                        <p className="text-caption text-grey-400">¥{(row.totalAmount ?? 0).toLocaleString()}</p>
                      </td>
                      <td className="py-3 px-3 text-body text-grey-500">{row.whName || '-'}</td>
                      <td className="py-3 px-3">
                        <span className={`inline-flex items-center px-2 py-0.5 rounded-full text-caption font-medium ${st.cls}`}>{st.label}</span>
                        {row.status === '4' && row.replenishStatus && REPLENISH_LABEL[row.replenishStatus] && (
                          <p className={`mt-1 text-caption ${REPLENISH_LABEL[row.replenishStatus].cls}`}>{REPLENISH_LABEL[row.replenishStatus].label}</p>
                        )}
                      </td>
                      {tenantCell(row.tenantId)}
                      <td className="py-3 px-3 text-body text-grey-500 text-sm">{row.createTime ? formatDate(row.createTime, 'date') : '-'}</td>
                      <td className="py-3 px-3">
                        <div className="flex items-center justify-center gap-1">
                          {row.status === '0' && canReview && (
                            <Button size="sm" title="确认到货" onClick={() => openAction(row, 'confirm')}><Truck size={14} className="mr-1" />确认到货</Button>
                          )}
                          {row.status === '1' && canReview && (
                            <>
                              <Button size="sm" variant="success" title="审核通过" onClick={() => openAction(row, 'review')}><ClipboardCheck size={14} className="mr-1" />审核</Button>
                              <Button size="sm" variant="outlined" title="驳回" onClick={() => openAction(row, 'reject')}><XCircle size={14} className="mr-1" />驳回</Button>
                            </>
                          )}
                          {row.status === '2' && canReview && (
                            <Button size="sm" variant="success" title="确认入库" onClick={() => openAction(row, 'inbound')}><PackageCheck size={14} className="mr-1" />确认入库</Button>
                          )}
                          {row.status === '4' && (
                            <>
                              <span className="inline-flex items-center gap-1 text-caption text-error"><AlertTriangle size={14} />有差异</span>
                              {canWrite && (row.replenishStatus === '0' || row.replenishStatus === '1' || !row.replenishStatus) && (
                                <Link href={`/warehouse/submits/create?parentSubmitId=${row.id}`}>
                                  <Button size="sm" variant="outlined" title="按未补完的差异物料建补发单"><RotateCcw size={14} className="mr-1" />代录补发</Button>
                                </Link>
                              )}
                              {canWriteOff && (row.replenishStatus === '0' || !row.replenishStatus) && (
                                <Button size="sm" variant="outlined" title="供应商确认不补发时登记免补发意见" onClick={() => openAction(row, 'write-off-apply')}>申请核销</Button>
                              )}
                              {canWriteOff && row.replenishStatus === '3' && (
                                <Button size="sm" variant="success" title="确认免补发并关闭差异" onClick={() => openAction(row, 'write-off-confirm')}><CheckCheck size={14} className="mr-1" />确认核销</Button>
                              )}
                            </>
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
        title={actionMeta?.title || ''}
        width="max-w-md"
        footer={<>
          <Button variant="outlined" title="取消" onClick={() => setActionRow(null)} disabled={submitting}>取消</Button>
          <Button
            title={actionMeta?.title}
            onClick={handleAction}
            disabled={submitting}
            variant={actionType === 'reject' ? 'error' : actionType === 'confirm' || actionType === 'write-off-apply' ? 'warning' : 'success'}
          >
            {submitting && <Loader2 size={16} className="mr-1 animate-spin" />}{actionMeta?.title}
          </Button>
        </>}
      >
        <div className="space-y-3">
          <p className="text-body text-text-primary">{actionMeta?.desc}</p>
          {actionType === 'confirm' && !actionRow?.whId && (
            <Select label="收货仓库" value={assignWhId ? String(assignWhId) : ''}
              options={[{ label: '请选择仓库', value: '' }, ...warehouses.map(w => ({ label: w.whName, value: String(w.id) }))]}
              onChange={v => setAssignWhId(v ? Number(v) : 0)} />
          )}
          {actionType === 'write-off-apply' && (
            <Select label="核销原因" value={writeOffType} options={WRITE_OFF_TYPES} onChange={setWriteOffType} />
          )}
          {actionRow && (
            <p className="text-body text-grey-500">送货单 <span className="text-primary font-medium">{actionRow.submitNo}</span> · {actionRow.supplierName} · ¥{(actionRow.totalAmount ?? 0).toLocaleString()}</p>
          )}
          <Input label="备注" placeholder="填写操作备注（可选）" value={actionRemark} onChange={e => setActionRemark(e.target.value)} />
          {error && <div className="px-3 py-2 rounded-md bg-error-50 text-error text-body">{error}</div>}
        </div>
      </Modal>
    </div>
  );
}
