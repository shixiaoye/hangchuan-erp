'use client';

import React, { useState, useEffect } from 'react';
import { useParams } from 'next/navigation';
import Link from 'next/link';
import { Card, CardContent } from '@/components/ui/Card';
import { Button } from '@/components/ui/Button';
import { Input } from '@/components/ui/Input';
import { Modal } from '@/components/ui/Modal';
import { warehouseApi, OutboundRow, LogRow } from '@/lib/api';
import { formatDate } from '@/lib/utils';
import { useBackHref } from '@/hooks/use-list-url-sync';
import { usePermission } from '@/hooks/usePermission';
import { ArrowLeft, Loader2, ClipboardCheck, PackageCheck, XCircle } from 'lucide-react';

const OUTBOUND_STATUS: Record<string, { label: string; cls: string }> = {
  '0': { label: '待审核', cls: 'bg-warning-50 text-warning' },
  '1': { label: '已审核', cls: 'bg-primary-50 text-primary' },
  '2': { label: '已出库', cls: 'bg-success-50 text-success' },
  '9': { label: '已取消', cls: 'bg-grey-100 text-grey-600' },
};

const OUTBOUND_TYPE: Record<string, string> = {
  '0': '领料出库', '1': '销售出库', '2': '调拨出库', '3': '盘亏出库', '4': '其他出库',
};

export default function WarehouseOutboundDetailPage() {
  // 审核类按钮统一受按钮权限控制
  const { can } = usePermission();
  const params = useParams<{ id: string }>();
  const id = Number(params.id);
  // 返回列表时携带进入时的分页/筛选参数
  const backHref = useBackHref('/warehouse/outbounds');
  const [row, setRow] = useState<OutboundRow | null>(null);
  const [loading, setLoading] = useState(true);
  const [refreshKey, setRefreshKey] = useState(0);
  const [actionType, setActionType] = useState<'review' | 'confirm' | 'reject' | null>(null);
  const [remark, setRemark] = useState('');
  const [submitting, setSubmitting] = useState(false);
  const [error, setError] = useState('');

  useEffect(() => {
    setLoading(true);
    warehouseApi.outbounds.get(id).then(setRow).catch(() => {}).finally(() => setLoading(false));
  }, [id, refreshKey]);

  const openAction = (type: 'review' | 'confirm' | 'reject') => {
    setActionType(type);
    setRemark('');
    setError('');
  };

  const handleAction = async () => {
    if (!row) return;
    setSubmitting(true);
    setError('');
    try {
      if (actionType === 'review') await warehouseApi.outbounds.review(row.id, true, remark);
      else if (actionType === 'confirm') await warehouseApi.outbounds.confirm(row.id, remark);
      else await warehouseApi.outbounds.review(row.id, false, remark);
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
    return <div className="py-20 text-center text-body text-grey-400">出库单不存在</div>;
  }

  const st = OUTBOUND_STATUS[row.status] || { label: row.status, cls: 'bg-grey-100 text-grey-600' };

  const canReview = can('warehouse:outbound:review');

  const actionBtn = (() => {
    if (!canReview) return null;
    if (row.status === '0') return (<>
      <Button variant="success" title="审核通过" onClick={() => openAction('review')}><ClipboardCheck size={16} className="mr-1" />审核通过</Button>
      <Button variant="error" title="驳回" onClick={() => openAction('reject')}><XCircle size={16} className="mr-1" />驳回</Button>
    </>);
    if (row.status === '1') return <Button variant="success" title="确认出库" onClick={() => openAction('confirm')}><PackageCheck size={16} className="mr-1" />确认出库</Button>;
    return null;
  })();

  return (
    <div className="space-y-6 animate-fade-in">
      <div className="flex items-center justify-between">
        <div className="flex items-center gap-3">
          <Link href={backHref} className="p-2 rounded-md text-grey-400 hover:text-primary hover:bg-primary-50 transition-colors" title="返回列表">
            <ArrowLeft size={18} />
          </Link>
          <div>
            <h2 className="text-h4 text-text-primary flex items-center gap-2">{row.outboundNo} <span className={`inline-flex items-center px-2 py-0.5 rounded-full text-caption font-medium ${st.cls}`}>{st.label}</span></h2>
            <p className="text-body text-grey-400 mt-1">{OUTBOUND_TYPE[row.outboundType] || row.outboundType} · 出库单详情</p>
          </div>
        </div>
        <div className="flex gap-2">{actionBtn}</div>
      </div>

      {/* 基本信息 */}
      <Card>
        <CardContent>
          <div className="grid grid-cols-2 md:grid-cols-4 gap-6">
            <div>
              <p className="text-caption text-grey-400 mb-1">仓库</p>
              <p className="text-body text-text-primary">{row.whName || '-'}</p>
            </div>
            <div>
              <p className="text-caption text-grey-400 mb-1">生产订单</p>
              {row.productionOrderNo ? (
                <Link href={`/production/orders/${row.productionOrderId}`} className="text-primary text-body hover:underline">{row.productionOrderNo}</Link>
              ) : <p className="text-body text-text-primary">-</p>}
            </div>
            <div>
              <p className="text-caption text-grey-400 mb-1">申请人</p>
              <p className="text-body text-text-primary">{row.applicantName || '-'}</p>
            </div>
            <div>
              <p className="text-caption text-grey-400 mb-1">创建时间</p>
              <p className="text-body text-text-primary">{row.createTime ? formatDate(row.createTime, 'datetime') : '-'}</p>
            </div>
            <div>
              <p className="text-caption text-grey-400 mb-1">总数量 / 种类</p>
              <p className="text-body text-text-primary">{row.totalQuantity ?? '-'} / {row.totalVariety ?? '-'}</p>
            </div>
            <div>
              <p className="text-caption text-grey-400 mb-1">出库人</p>
              <p className="text-body text-text-primary">{row.outboundPersonName || '-'} {row.outboundTime ? `· ${formatDate(row.outboundTime, 'datetime')}` : ''}</p>
            </div>
            {row.reviewerName ? (
              <div>
                <p className="text-caption text-grey-400 mb-1">审核人</p>
                <p className="text-body text-text-primary">{row.reviewerName} {row.reviewTime ? `· ${formatDate(row.reviewTime, 'datetime')}` : ''}</p>
              </div>
            ) : null}
            {row.cancelReason ? (
              <div>
                <p className="text-caption text-grey-400 mb-1">取消原因</p>
                <p className="text-body text-error">{row.cancelReason}</p>
              </div>
            ) : null}
          </div>
        </CardContent>
      </Card>

      {/* 明细 */}
      <Card>
        <CardContent>
          <h3 className="text-body font-medium text-text-primary mb-4">出库明细</h3>
          <div className="overflow-x-auto">
            <table className="w-full">
              <thead>
                <tr className="border-b border-border-color">
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">物料</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">规格</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">申请数量</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">实出数量</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">库位</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">备注</th>
                </tr>
              </thead>
              <tbody>
                {(row.detailList || []).map(d => (
                  <tr key={d.id} className="border-b border-border-color hover:bg-hover-color transition-colors">
                    <td className="py-3 px-3 text-body text-text-primary">
                      <p className="font-medium">{d.materialName}</p>
                      {d.componentCode ? (
                        <p className="text-caption text-primary">构件 {d.componentCode}</p>
                      ) : (
                        <p className="text-caption text-grey-400">{d.materialNo}</p>
                      )}
                    </td>
                    <td className="py-3 px-3 text-body text-grey-500">{d.spec || '-'}</td>
                    <td className="py-3 px-3 text-body text-text-primary">{d.requiredQty} <span className="text-caption text-grey-400">{d.unit || ''}</span></td>
                    <td className="py-3 px-3 text-body text-text-primary">{d.actualQty ?? d.requiredQty} <span className="text-caption text-grey-400">{d.unit || ''}</span></td>
                    <td className="py-3 px-3 text-body text-grey-500">{d.stockLocation || '-'}</td>
                    <td className="py-3 px-3 text-body text-grey-500">{d.remark || '-'}</td>
                  </tr>
                ))}
                {!row.detailList?.length && (
                  <tr><td colSpan={6} className="py-8 text-center text-body text-grey-400">暂无明细</td></tr>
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
        title={{ review: '审核出库单', confirm: '确认出库', reject: '驳回出库单' }[actionType || 'review']}
        width="max-w-md"
        footer={<>
          <Button variant="outlined" title="取消" onClick={() => setActionType(null)} disabled={submitting}>取消</Button>
          <Button title="确定" onClick={handleAction} disabled={submitting} variant={actionType === 'reject' ? 'error' : 'success'}>
            {submitting && <Loader2 size={16} className="mr-1 animate-spin" />}确定
          </Button>
        </>}
      >
        <div className="space-y-3">
          <p className="text-body text-text-primary">
            {actionType === 'review' && '审核通过后该出库单进入待出库状态？'}
            {actionType === 'confirm' && '确认出库将按明细数量扣减库存，完成出库？'}
            {actionType === 'reject' && '驳回后该出库单作废？'}
          </p>
          <Input label="备注" placeholder="填写操作备注（可选）" value={remark} onChange={e => setRemark(e.target.value)} />
          {error && <div className="px-3 py-2 rounded-md bg-error-50 text-error text-body">{error}</div>}
        </div>
      </Modal>
    </div>
  );
}
