'use client';

import React, { useState, useEffect } from 'react';
import { useParams } from 'next/navigation';
import Link from 'next/link';
import { Card, CardContent } from '@/components/ui/Card';
import { Button } from '@/components/ui/Button';
import { Input } from '@/components/ui/Input';
import { Modal } from '@/components/ui/Modal';
import { warehouseApi, productionApi, RequisitionRow, LogRow } from '@/lib/api';
import { formatDate, cn } from '@/lib/utils';
import { useBackHref } from '@/hooks/use-list-url-sync';
import { usePermission } from '@/hooks/usePermission';
import { ArrowLeft, Loader2, ClipboardCheck, PackageCheck, CheckCheck, XCircle, AlertTriangle, RefreshCw, CheckCircle2 } from 'lucide-react';

const REQ_STATUS: Record<string, { label: string; cls: string }> = {
  '0': { label: '待审核', cls: 'bg-warning-50 text-warning' },
  '1': { label: '已审核', cls: 'bg-primary-50 text-primary' },
  '2': { label: '已驳回', cls: 'bg-grey-100 text-grey-600' },
  '3': { label: '已领料', cls: 'bg-info-50 text-info' },
  '4': { label: '已完成', cls: 'bg-success-50 text-success' },
  // 缺料（提料时发现库存不足）：补货入库后需要人手动重算一次才能回到可领料，
  // 这个动作以前只有生产端 APP 能点，PC 侧本页面之前连这个状态值都没收录。
  '5': { label: '缺料', cls: 'bg-error-50 text-error' },
  '9': { label: '已取消', cls: 'bg-grey-100 text-grey-600' },
};

export default function WarehouseRequisitionDetailPage() {
  // 审核类按钮统一受按钮权限控制
  const { can } = usePermission();
  const params = useParams<{ id: string }>();
  const id = Number(params.id);
  // 返回列表时携带进入时的分页/筛选参数
  const backHref = useBackHref('/warehouse/requisitions');
  const [row, setRow] = useState<RequisitionRow | null>(null);
  const [loading, setLoading] = useState(true);
  const [refreshKey, setRefreshKey] = useState(0);
  const [actionType, setActionType] = useState<'review' | 'pick' | 'complete' | 'reject' | 'requalify' | null>(null);
  const [remark, setRemark] = useState('');
  const [submitting, setSubmitting] = useState(false);
  const [error, setError] = useState('');
  // 重算后的结果提示（后端把“全部补足/仍缺 N 项”写在 msg 里，前端只拿到 data，所以自己拼）
  const [notice, setNotice] = useState<{ type: 'success' | 'warn'; text: string } | null>(null);

  useEffect(() => {
    setLoading(true);
    warehouseApi.requisitions.get(id).then(setRow).catch(() => {}).finally(() => setLoading(false));
  }, [id, refreshKey]);

  const openAction = (type: 'review' | 'pick' | 'complete' | 'reject' | 'requalify') => {
    setActionType(type);
    setRemark('');
    setError('');
    setNotice(null);
  };

  const handleAction = async () => {
    if (!row) return;
    setSubmitting(true);
    setError('');
    try {
      if (actionType === 'review') await warehouseApi.requisitions.review(row.id, true, remark);
      else if (actionType === 'pick') await warehouseApi.requisitions.confirmPick(row.id, remark);
      // 完成领料会写入实际领料日期，经营统计按这个日期归集消耗，不能省
      else if (actionType === 'complete') await warehouseApi.requisitions.complete(row.id);
      else if (actionType === 'requalify') {
        const res = await productionApi.orders.requisitionRequalify(row.id);
        setNotice(res.status === '1'
          ? { type: 'success', text: '重新校验完成：全部物料已补足，单据已回到可领料状态' }
          : { type: 'warn', text: `重新校验完成：仍有 ${res.shortageCount} 项物料缺料，可到缺料池继续补货` });
      } else await warehouseApi.requisitions.review(row.id, false, remark);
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
    return <div className="py-20 text-center text-body text-grey-400">领料单不存在</div>;
  }

  const st = REQ_STATUS[row.status] || { label: row.status, cls: 'bg-grey-100 text-grey-600' };
  const hasShortage = row.detailList?.some(d => d.stockSufficient === '0');

  const canReview = can('warehouse:requisition:review');
  const canRequalify = can('warehouse:requisition:requalify');

  const actionBtn = (
    <>
      {canReview && row.status === '0' && (<>
        <Button variant="success" title="审核通过" onClick={() => openAction('review')}><ClipboardCheck size={16} className="mr-1" />审核通过</Button>
        <Button variant="error" title="驳回" onClick={() => openAction('reject')}><XCircle size={16} className="mr-1" />驳回</Button>
      </>)}
      {canReview && row.status === '1' && <Button variant="success" title="确认领料" onClick={() => openAction('pick')}><PackageCheck size={16} className="mr-1" />确认领料</Button>}
      {canReview && row.status === '3' && <Button variant="success" title="完成领料" onClick={() => openAction('complete')}><CheckCheck size={16} className="mr-1" />完成领料</Button>}
      {/* 重算与审核是两个独立动作（采购补货入库后想先看看还缺不缺，不需要审核权），所以单独一个权限位 */}
      {canRequalify && row.status === '5' && (
        <Button variant="outlined" title="按当前库存重新校验缺料行" onClick={() => openAction('requalify')}><RefreshCw size={16} className="mr-1" />缺料重新校验</Button>
      )}
    </>
  );

  return (
    <div className="space-y-6 animate-fade-in">
      <div className="flex items-center justify-between">
        <div className="flex items-center gap-3">
          <Link href={backHref} className="p-2 rounded-md text-grey-400 hover:text-primary hover:bg-primary-50 transition-colors" title="返回列表">
            <ArrowLeft size={18} />
          </Link>
          <div>
            <h2 className="text-h4 text-text-primary flex items-center gap-2">{row.requisitionNo} <span className={`inline-flex items-center px-2 py-0.5 rounded-full text-caption font-medium ${st.cls}`}>{st.label}</span></h2>
            <p className="text-body text-grey-400 mt-1">领料单详情</p>
          </div>
        </div>
        <div className="flex gap-2">{actionBtn}</div>
      </div>

      {notice && (
        <div className={cn(
          'flex items-center gap-2 px-4 py-3 rounded-lg text-body',
          notice.type === 'success' ? 'bg-success-50 text-success' : 'bg-warning-50 text-warning',
        )}>
          {notice.type === 'success' ? <CheckCircle2 size={16} /> : <AlertTriangle size={16} />}
          {notice.text}
        </div>
      )}

      {hasShortage && (
        <div className="flex items-center gap-2 px-4 py-3 rounded-lg bg-warning-50 text-warning text-body">
          <AlertTriangle size={16} />
          {row.status === '5'
            ? '本单缺料：补货入库后点右上「缺料重新校验」重算，全部补足才会回到可领料状态。'
            : '部分物料库存不足，可在缺料池发起采购补货。'}
        </div>
      )}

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
              <p className="text-caption text-grey-400 mb-1">领料人</p>
              <p className="text-body text-text-primary">{row.pickPersonName || '-'} {row.pickTime ? `· ${formatDate(row.pickTime, 'datetime')}` : ''}</p>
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
          <h3 className="text-body font-medium text-text-primary mb-4">领料明细</h3>
          <div className="overflow-x-auto">
            <table className="w-full">
              <thead>
                <tr className="border-b border-border-color">
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">物料</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">规格</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">申请数量</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">实领数量</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">当前库存</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">库存状态</th>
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
                    <td className="py-3 px-3 text-body text-text-primary">{d.requiredQty} <span className="text-caption text-grey-400">{d.unit || ''}</span></td>
                    <td className="py-3 px-3 text-body text-text-primary">{d.actualQty ?? d.requiredQty} <span className="text-caption text-grey-400">{d.unit || ''}</span></td>
                    <td className="py-3 px-3 text-body text-grey-500">{d.currentStock ?? '-'}</td>
                    <td className="py-3 px-3">
                      {d.stockSufficient === '0' ? (
                        <span className="inline-flex items-center px-2 py-0.5 rounded-full text-caption font-medium bg-warning-50 text-warning">缺料</span>
                      ) : (
                        <span className="inline-flex items-center px-2 py-0.5 rounded-full text-caption font-medium bg-success-50 text-success">充足</span>
                      )}
                    </td>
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
        title={{ review: '审核领料单', pick: '确认领料', complete: '完成领料', reject: '驳回领料单', requalify: '缺料重新校验' }[actionType || 'review']}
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
            {actionType === 'review' && '审核通过后该领料单进入待领料状态？'}
            {actionType === 'pick' && '确认领料将按明细数量扣减库存，完成出库？'}
            {actionType === 'complete' && '完成领料后本单归档为已完成，并按今天计入经营统计的消耗，确认完成？'}
            {actionType === 'reject' && '驳回后该领料单作废？'}
            {actionType === 'requalify' && '按当前仓库可用库存逐行重算缺料：已补足的会标记充足并把缺料池对应行结案；仍缺的只刷新缺口数。'}
          </p>
          {actionType !== 'requalify' && actionType !== 'complete' && (
            <Input label="备注" placeholder="填写操作备注（可选）" value={remark} onChange={e => setRemark(e.target.value)} />
          )}
          {error && <div className="px-3 py-2 rounded-md bg-error-50 text-error text-body">{error}</div>}
        </div>
      </Modal>
    </div>
  );
}
