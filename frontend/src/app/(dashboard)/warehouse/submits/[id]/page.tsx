'use client';

import React, { useState, useEffect } from 'react';
import { useParams } from 'next/navigation';
import Link from 'next/link';
import { Card, CardContent } from '@/components/ui/Card';
import { Button } from '@/components/ui/Button';
import { Input } from '@/components/ui/Input';
import { Select } from '@/components/ui/Select';
import { Modal } from '@/components/ui/Modal';
import { warehouseApi, SubmitRow, LogRow, WarehouseRow } from '@/lib/api';
import { formatDate } from '@/lib/utils';
import { useBackHref } from '@/hooks/use-list-url-sync';
import { usePermission } from '@/hooks/usePermission';
import { useAuthStore } from '@/store/auth-store';
import { ArrowLeft, Loader2, Truck, ClipboardCheck, PackageCheck, XCircle, AlertTriangle, RotateCcw, RotateCw, CheckCheck } from 'lucide-react';

const SUBMIT_STATUS: Record<string, { label: string; cls: string }> = {
  '0': { label: '待确认', cls: 'bg-warning-50 text-warning' },
  '1': { label: '已到货', cls: 'bg-info-50 text-info' },
  '2': { label: '已审核', cls: 'bg-primary-50 text-primary' },
  '3': { label: '已入库', cls: 'bg-success-50 text-success' },
  '4': { label: '有差异', cls: 'bg-error-50 text-error' },
  '9': { label: '已驳回', cls: 'bg-grey-100 text-grey-600' },
};

/** 差异处理状态（replenish_status） */
const REPLENISH_LABEL: Record<string, string> = {
  '0': '未处理', '1': '待补发', '2': '已补发', '3': '核销待确认', '4': '已核销',
};

const WRITE_OFF_TYPES = [
  { label: '损坏', value: '1' },
  { label: '规格不符', value: '2' },
  { label: '已协商免补发', value: '3' },
];

export default function WarehouseSubmitDetailPage() {
  const params = useParams<{ id: string }>();
  const id = Number(params.id);
  // 返回列表时携带进入时的分页/筛选参数
  const backHref = useBackHref('/warehouse/submits');
  const [row, setRow] = useState<SubmitRow | null>(null);
  const [loading, setLoading] = useState(true);
  const [refreshKey, setRefreshKey] = useState(0);
  // 操作
  const [actionType, setActionType] = useState<'confirm' | 'review' | 'inbound' | 'reject' | 'write-off-apply' | 'write-off-confirm' | null>(null);
  const [remark, setRemark] = useState('');
  const [writeOffType, setWriteOffType] = useState('1');
  // 收货仓库：供应商 APP 提交时不采集仓库（其无从知晓甲方有哪些仓库），
  // 未落仓库的送货单在本页确认到货时选定，选定后不再改派
  const [warehouses, setWarehouses] = useState<WarehouseRow[]>([]);
  const [assignWhId, setAssignWhId] = useState(0);
  const [submitting, setSubmitting] = useState(false);
  const [error, setError] = useState('');
  // 详情刷新失败时 row 会保留上一次成功的值（列表跳进来再失败就是旧快照），必须显式告知
  const [loadError, setLoadError] = useState('');
  const [loadedAt, setLoadedAt] = useState<number | null>(null);
  // 代录/审核/核销权限：按 /user/perms 下发的按钮权限判定
  const { can } = usePermission();
  const canWrite = can('warehouse:submit:edit');
  const canReview = can('warehouse:submit:review');
  const canWriteOff = can('warehouse:submit:writeOff');
  const nickName = useAuthStore(s => s.loginResponse?.nickName || s.loginResponse?.userName || '');

  useEffect(() => {
    setLoading(true);
    warehouseApi.submits.get(id)
      .then(r => { setRow(r); setLoadError(''); setLoadedAt(Date.now()); })
      .catch((err: unknown) => setLoadError((err as { message?: string })?.message || '网络异常'))
      .finally(() => setLoading(false));
  }, [id, refreshKey]);

  useEffect(() => {
    warehouseApi.warehouses.list().then(setWarehouses).catch(() => setWarehouses([]));
  }, []);

  const openAction = (type: 'confirm' | 'review' | 'inbound' | 'reject' | 'write-off-apply' | 'write-off-confirm') => {
    setActionType(type);
    setRemark('');
    setWriteOffType('1');
    setAssignWhId(0);
    setError('');
  };

  const handleAction = async () => {
    if (!row) return;
    // 单据未落仓库时必须先选定，否则入库库存会写到不存在的仓库上（后端同样强校验）
    if (actionType === 'confirm' && !row.whId && !assignWhId) {
      setError('请选择收货仓库');
      return;
    }
    setSubmitting(true);
    setError('');
    try {
      if (actionType === 'confirm') await warehouseApi.submits.confirm(row.id, remark, assignWhId);
      else if (actionType === 'review') await warehouseApi.submits.review(row.id, true, remark);
      else if (actionType === 'inbound') await warehouseApi.submits.confirmInbound(row.id, remark);
      else if (actionType === 'write-off-apply') await warehouseApi.submits.applyWriteOff(row.id, { writeOffType, writeOffRemark: remark, operator: nickName });
      else if (actionType === 'write-off-confirm') await warehouseApi.submits.confirmWriteOff(row.id, nickName, remark);
      else await warehouseApi.submits.review(row.id, false, remark);
      setActionType(null);
      setRefreshKey(k => k + 1);
    } catch (err: unknown) {
      setError((err as { message?: string })?.message || '操作失败');
    } finally {
      setSubmitting(false);
    }
  };

  if (loading) {
    return <div className="py-20 text-center text-body text-grey-400">加载中...</div>;
  }
  if (!row) {
    return (
      <div className="py-20 text-center">
        <p className="text-body text-grey-400">{loadError ? `加载失败（${loadError}），请确认后端服务是否正常` : '送货单不存在'}</p>
        {loadError && (
          <Button variant="outlined" size="sm" className="mt-4" onClick={() => setRefreshKey(k => k + 1)} title="重试">
            <RotateCw size={14} className="mr-1" />重试
          </Button>
        )}
      </div>
    );
  }

  const st = SUBMIT_STATUS[row.status] || { label: row.status, cls: 'bg-grey-100 text-grey-600' };
  const hasDiff = row.detailList?.some(d => (d.diffQty || 0) !== 0);
  // 剩余待补：差异数量 - 已补发数量（补发单预填与入口展示都以此为准）
  const remainDiff = (row.detailList || []).reduce((s, d) => s + Math.max(0, (d.diffQty || 0) - (d.replenishedQuantity || 0)), 0);
  const replenish = REPLENISH_LABEL[row.replenishStatus || '0'] || '';

  const actionBtn = (() => {
    switch (row.status) {
      case '0': return canReview ? <Button variant="warning" title="确认到货" onClick={() => openAction('confirm')}><Truck size={16} className="mr-1" />确认到货</Button> : null;
      case '1': return canReview ? (<>
        <Button variant="success" title="审核通过" onClick={() => openAction('review')}><ClipboardCheck size={16} className="mr-1" />审核通过</Button>
        <Button variant="error" title="驳回" onClick={() => openAction('reject')}><XCircle size={16} className="mr-1" />驳回</Button>
      </>) : null;
      case '2': return canReview ? <Button variant="success" title="确认入库" onClick={() => openAction('inbound')}><PackageCheck size={16} className="mr-1" />确认入库</Button> : null;
      case '4':
        // 差异单在 PC 上可走完闭环：补发（建补发单）或免补发（申请核销 → 确认核销）
        if (!canWrite && !canWriteOff) return null;
        return (<>
          {canWrite && remainDiff > 0 && (row.replenishStatus === '0' || row.replenishStatus === '1' || !row.replenishStatus) && (
            <Link href={`/warehouse/submits/create?parentSubmitId=${row.id}`}>
              <Button title="按未补完的差异物料建补发单"><RotateCcw size={16} className="mr-1" />代录补发单</Button>
            </Link>
          )}
          {canWriteOff && (row.replenishStatus === '0' || !row.replenishStatus) && (
            <Button variant="outlined" title="供应商确认不补发时登记免补发意见" onClick={() => openAction('write-off-apply')}>申请核销</Button>
          )}
          {canWriteOff && row.replenishStatus === '3' && (
            <Button variant="success" title="确认免补发并关闭差异" onClick={() => openAction('write-off-confirm')}><CheckCheck size={16} className="mr-1" />确认核销</Button>
          )}
        </>);
      default: return null;
    }
  })();

  return (
    <div className="space-y-6 animate-fade-in">
      <div className="flex items-center justify-between">
        <div className="flex items-center gap-3">
          <Link href={backHref} className="p-2 rounded-md text-grey-400 hover:text-primary hover:bg-primary-50 transition-colors" title="返回列表">
            <ArrowLeft size={18} />
          </Link>
          <div>
            <h2 className="text-h4 text-text-primary flex items-center gap-2">{row.submitNo} <span className={`inline-flex items-center px-2 py-0.5 rounded-full text-caption font-medium ${st.cls}`}>{st.label}</span></h2>
            <p className="text-body text-grey-400 mt-1">{row.supplierName} · 送货单详情</p>
          </div>
        </div>
        <div className="flex gap-2">{actionBtn}</div>
      </div>

      {loadError && (
        <div className="flex flex-wrap items-center gap-2 px-4 py-3 rounded-lg bg-error-50 text-error text-body">
          <AlertTriangle size={16} />
          <span>
            详情刷新失败（{loadError}），当前页面为 {loadedAt ? formatDate(new Date(loadedAt)) : '--'} 取到的数据，可能已不是最新
          </span>
          <Button variant="outlined" size="sm" onClick={() => setRefreshKey(k => k + 1)} title="重试">重试</Button>
        </div>
      )}

      {hasDiff && (
        <div className="flex items-center gap-2 px-4 py-3 rounded-lg bg-error-50 text-error text-body">
          <AlertTriangle size={16} /> 本送货单存在收货差异（送货/实收不一致），确认入库时将按实收数量入库并标记差异。
          {row.writeOffType && <span className="ml-2">核销原因：{WRITE_OFF_TYPES.find(t => t.value === row.writeOffType)?.label || row.writeOffType}{row.writeOffRemark ? `（${row.writeOffRemark}）` : ''}</span>}
        </div>
      )}

      {/* 基本信息 */}
      <Card>
        <CardContent>
          <div className="grid grid-cols-2 md:grid-cols-4 gap-6">
            <div>
              <p className="text-caption text-grey-400 mb-1">供应商</p>
              <p className="text-body text-text-primary">{row.supplierName || '-'}</p>
            </div>
            <div>
              <p className="text-caption text-grey-400 mb-1">采购订单</p>
              {row.purchaseOrderNo ? (
                <Link href={`/purchase/orders/${row.purchaseOrderId}`} className="text-primary text-body hover:underline">{row.purchaseOrderNo}</Link>
              ) : <p className="text-body text-text-primary">-</p>}
            </div>
            <div>
              <p className="text-caption text-grey-400 mb-1">收货仓库</p>
              <p className="text-body text-text-primary">{row.whName || '待指定'}</p>
            </div>
            <div>
              <p className="text-caption text-grey-400 mb-1">创建时间</p>
              <p className="text-body text-text-primary">{row.createTime ? formatDate(row.createTime, 'datetime') : '-'}</p>
            </div>
            <div>
              <p className="text-caption text-grey-400 mb-1">总数量</p>
              <p className="text-body text-text-primary">{row.totalQuantity ?? '-'}</p>
            </div>
            <div>
              <p className="text-caption text-grey-400 mb-1">总重量</p>
              <p className="text-body text-text-primary">{row.totalWeight ? `${row.totalWeight} kg` : '-'}</p>
            </div>
            <div>
              <p className="text-caption text-grey-400 mb-1">总金额</p>
              <p className="text-body text-text-primary">¥{(row.totalAmount ?? 0).toLocaleString()}</p>
            </div>
            {row.status === '4' ? (
              <div>
                <p className="text-caption text-grey-400 mb-1">差异处理</p>
                <p className="text-body text-text-primary">{replenish}{remainDiff > 0 ? `（剩余待补 ${remainDiff}）` : ''}</p>
              </div>
            ) : null}
            {row.parentSubmitId ? (
              <div>
                <p className="text-caption text-grey-400 mb-1">补发来源单</p>
                <Link href={`/warehouse/submits/${row.parentSubmitId}`} className="text-primary text-body hover:underline">#{row.parentSubmitId}</Link>
              </div>
            ) : null}
            {row.inboundOrderId ? (
              <div>
                <p className="text-caption text-grey-400 mb-1">关联入库单</p>
                <Link href={`/warehouse/inbounds/${row.inboundOrderId}`} className="text-primary text-body hover:underline">查看入库单</Link>
              </div>
            ) : null}
            {row.reviewRemark ? (
              <div>
                <p className="text-caption text-grey-400 mb-1">审核备注</p>
                <p className="text-body text-text-primary">{row.reviewRemark}</p>
              </div>
            ) : null}
          </div>
        </CardContent>
      </Card>

      {/* 明细 */}
      <Card>
        <CardContent>
          <h3 className="text-body font-medium text-text-primary mb-4">送货明细</h3>
          <div className="overflow-x-auto">
            <table className="w-full">
              <thead>
                <tr className="border-b border-border-color">
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">物料</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">规格</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">送货数量</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">实收数量</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">单重(kg)</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">总重(kg)</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">差异</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">单价</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">金额</th>
                </tr>
              </thead>
              <tbody>
                {(row.detailList || []).map(d => (
                  <tr key={d.id} className="border-b border-border-color hover:bg-hover-color transition-colors">
                    <td className="py-3 px-3 text-body text-text-primary">
                      <p className="font-medium">{d.materialName}</p>
                      <p className="text-caption text-grey-400">{d.materialNo}</p>
                    </td>
                    <td className="py-3 px-3 text-body text-grey-500">{d.spec || '-'}</td>
                    <td className="py-3 px-3 text-body text-text-primary">{d.submitQty} <span className="text-caption text-grey-400">{d.unit || ''}</span></td>
                    <td className="py-3 px-3 text-body text-text-primary">{d.receiptQty ?? d.submitQty} <span className="text-caption text-grey-400">{d.unit || ''}</span></td>
                    <td className="py-3 px-3 text-body text-grey-500">{d.unitWeight || '-'}</td>
                    <td className="py-3 px-3 text-body text-text-primary">{d.totalWeight || '-'}</td>
                    <td className="py-3 px-3">
                      {d.diffQty ? (
                        <span className="inline-flex items-center px-2 py-0.5 rounded-full text-caption font-medium bg-error-50 text-error">{d.diffQty}</span>
                      ) : <span className="text-caption text-grey-300">-</span>}
                    </td>
                    <td className="py-3 px-3 text-body text-grey-500">¥{d.unitPrice ?? '-'}</td>
                    <td className="py-3 px-3 text-body text-text-primary">¥{(d.amount ?? 0).toLocaleString()}</td>
                  </tr>
                ))}
                {!row.detailList?.length && (
                  <tr><td colSpan={9} className="py-8 text-center text-body text-grey-400">暂无明细</td></tr>
                )}
              </tbody>
            </table>
          </div>
        </CardContent>
      </Card>

      {/* 操作日志 */}
      {row.logList && row.logList.length > 0 && (
        <Card>
          <CardContent>
            <h3 className="text-body font-medium text-text-primary mb-4">操作日志</h3>
            <div className="space-y-0">
              {row.logList.map((log: LogRow) => (
                <div key={log.id} className="flex gap-4 py-2.5 border-b border-border-color last:border-0">
                  <div className="w-32 flex-shrink-0 text-caption text-grey-400 pt-0.5">{log.operateTime ? formatDate(log.operateTime, 'datetime') : '-'}</div>
                  <div className="flex-1">
                    <p className="text-body text-text-primary">{log.operateContent || log.operateType}</p>
                    <p className="text-caption text-grey-400 mt-0.5">{log.operatorName || '-'}</p>
                  </div>
                </div>
              ))}
            </div>
          </CardContent>
        </Card>
      )}

      {/* 操作确认 */}
      <Modal
        open={actionType !== null}
        onClose={() => !submitting && setActionType(null)}
        title={{ confirm: '确认到货', review: '审核通过', inbound: '确认入库', reject: '驳回送货单', 'write-off-apply': '代录核销申请', 'write-off-confirm': '确认核销' }[actionType || 'confirm']}
        width="max-w-md"
        footer={<>
          <Button variant="outlined" title="取消" onClick={() => setActionType(null)} disabled={submitting}>取消</Button>
          <Button
            title="确定"
            onClick={handleAction}
            disabled={submitting}
            variant={actionType === 'reject' ? 'error' : actionType === 'confirm' || actionType === 'write-off-apply' ? 'warning' : 'success'}
          >
            {submitting && <Loader2 size={16} className="mr-1 animate-spin" />}确定
          </Button>
        </>}
      >
        <div className="space-y-3">
          <p className="text-body text-text-primary">
            {actionType === 'confirm' && '确认该送货单货物已到仓库？'}
            {actionType === 'review' && '审核通过后进入待入库状态，仓库可执行确认入库？'}
            {actionType === 'inbound' && '确认入库将按实收数量增加库存并生成入库单，采购订单自动标记到货？'}
            {actionType === 'reject' && '驳回后送货单作废，需供应商重新发货？'}
            {actionType === 'write-off-apply' && '登记免补发意见后仍需确认核销才会关闭差异（与供应商 APP 申请→仓库确认两步一致）？'}
            {actionType === 'write-off-confirm' && '确认免补发，差异关闭不再挂账，库存仍按已实收保留？'}
          </p>
          {actionType === 'confirm' && !row.whId && (
            <Select label="收货仓库" value={assignWhId ? String(assignWhId) : ''}
              options={[{ label: '请选择仓库', value: '' }, ...warehouses.map(w => ({ label: w.whName, value: String(w.id) }))]}
              onChange={v => setAssignWhId(v ? Number(v) : 0)} />
          )}
          {actionType === 'write-off-apply' && (
            <Select label="核销原因" value={writeOffType} options={WRITE_OFF_TYPES} onChange={setWriteOffType} />
          )}
          <Input label="备注" placeholder="填写操作备注（可选）" value={remark} onChange={e => setRemark(e.target.value)} />
          {error && <div className="px-3 py-2 rounded-md bg-error-50 text-error text-body">{error}</div>}
        </div>
      </Modal>
    </div>
  );
}
