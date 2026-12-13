'use client';

import React, { useState, useEffect } from 'react';
import { useParams } from 'next/navigation';
import Link from 'next/link';
import { Card, CardContent } from '@/components/ui/Card';
import { Button } from '@/components/ui/Button';
import { Input } from '@/components/ui/Input';
import { Modal } from '@/components/ui/Modal';
import { PrintDoc } from '@/components/PrintDoc';
import { PurchaseOrderPrintSheet } from '@/components/purchase/PurchaseOrderPrintSheet';
import { purchaseApi, PurchaseOrder } from '@/lib/api';
import { formatDate } from '@/lib/utils';
import { useBackHref } from '@/hooks/use-list-url-sync';
import { usePermission } from '@/hooks/usePermission';
import { ArrowLeft, Loader2, CheckCircle2, XCircle, PlayCircle, Ban, Printer } from 'lucide-react';

/** 订单状态映射 */
const ORDER_STATUS: Record<string, { label: string; cls: string }> = {
  '0': { label: '待审核', cls: 'bg-warning-50 text-warning' },
  '1': { label: '已审核', cls: 'bg-primary-50 text-primary' },
  '2': { label: '已驳回', cls: 'bg-error-50 text-error' },
  '3': { label: '执行中', cls: 'bg-info-50 text-info' },
  '4': { label: '部分到货', cls: 'bg-info-50 text-info' },
  '5': { label: '全部到货', cls: 'bg-success-50 text-success' },
  '6': { label: '已完成', cls: 'bg-success-50 text-success' },
  '9': { label: '已取消', cls: 'bg-grey-100 text-grey-600' },
};

export default function PurchaseOrderDetailPage() {
  // 与列表页同一口径：审核/确认执行走 review，取消走 edit
  const { can } = usePermission();
  const params = useParams<{ id: string }>();
  const id = Number(params.id);
  // 返回列表时携带进入时的分页/筛选参数
  const backHref = useBackHref('/purchase/orders');
  const [detail, setDetail] = useState<PurchaseOrder | null>(null);
  const [loading, setLoading] = useState(true);
  const [operating, setOperating] = useState(false);
  const [error, setError] = useState('');
  // 驳回/取消
  const [rejectOpen, setRejectOpen] = useState(false);
  const [rejectRemark, setRejectRemark] = useState('');
  const [cancelOpen, setCancelOpen] = useState(false);
  const [cancelReason, setCancelReason] = useState('');
  // 打印层：数据就绪后调起打印，afterprint 时清空
  const [printDoc, setPrintDoc] = useState<PurchaseOrder | null>(null);

  const loadDetail = async () => {
    try {
      const res = await purchaseApi.orders.get(id);
      setDetail(res);
    } catch { /* ignore */ } finally {
      setLoading(false);
    }
  };

  useEffect(() => { loadDetail(); /* eslint-disable-next-line react-hooks/exhaustive-deps */ }, [id]);

  useEffect(() => {
    if (!printDoc) return;
    const timer = setTimeout(() => window.print(), 120);
    return () => clearTimeout(timer);
  }, [printDoc]);

  useEffect(() => {
    const clear = () => setPrintDoc(null);
    window.addEventListener('afterprint', clear);
    return () => window.removeEventListener('afterprint', clear);
  }, []);

  const runAction = async (fn: () => Promise<void>) => {
    setOperating(true);
    setError('');
    try { await fn(); await loadDetail(); } catch (err: unknown) {
      setError((err as { message?: string })?.message || '操作失败');
    } finally {
      setOperating(false);
    }
  };

  const handleApprove = () => runAction(() => purchaseApi.orders.approve(id));
  const handleConfirm = () => runAction(() => purchaseApi.orders.confirm(id));
  const handleReject = () => runAction(async () => {
    await purchaseApi.orders.reject(id, rejectRemark);
    setRejectOpen(false);
    setRejectRemark('');
  });
  const handleCancel = () => runAction(async () => {
    await purchaseApi.orders.cancel(id, cancelReason);
    setCancelOpen(false);
    setCancelReason('');
  });

  if (loading) {
    return <div className="py-20 text-center text-body text-grey-400">加载中...</div>;
  }
  if (!detail) {
    return <div className="py-20 text-center text-body text-grey-400">订单不存在</div>;
  }

  const st = ORDER_STATUS[detail.status] || { label: detail.status, cls: 'bg-grey-100 text-grey-600' };
  const canWrite = can('purchase:order:edit');
  const canReview = can('purchase:order:review');

  return (
    <div className="space-y-6 animate-fade-in">
      <div className="flex items-center justify-between">
        <div className="flex items-center gap-3">
          <Link href={backHref} className="p-2 rounded-md text-grey-400 hover:text-primary hover:bg-primary-50 transition-colors" title="返回列表">
            <ArrowLeft size={18} />
          </Link>
          <div>
            <h2 className="text-h4 text-text-primary flex items-center gap-2">
              {detail.orderNo}
              <span className={`inline-flex items-center px-2 py-0.5 rounded-full text-caption font-medium ${st.cls}`}>{st.label}</span>
            </h2>
            <p className="text-body text-grey-400 mt-1">采购订单详情 · 订单下发后由供应商端接单确认</p>
          </div>
        </div>
        <div className="flex gap-2">
          <Button variant="outlined" onClick={() => setPrintDoc(detail)} title="打印采购订单（A4）">
            <Printer size={16} className="mr-1" />打印
          </Button>
          {detail.status === '0' && canReview && (
            <>
              <Button variant="success" title="审核通过并下发供应商" onClick={handleApprove} disabled={operating}>
                {operating ? <Loader2 size={16} className="mr-1 animate-spin" /> : <CheckCircle2 size={16} className="mr-1" />}审核通过
              </Button>
              <Button variant="error" title="驳回" onClick={() => { setRejectOpen(true); setRejectRemark(''); setError(''); }}>
                <XCircle size={16} className="mr-1" />驳回
              </Button>
            </>
          )}
          {/* 仅已审核可进入执行中；部分/全部到货已是入库推进后的状态，不能再回退 */}
          {detail.status === '1' && canReview && (
            <Button variant="primary" title="确认订单开始执行" onClick={handleConfirm} disabled={operating}>
              {operating ? <Loader2 size={16} className="mr-1 animate-spin" /> : <PlayCircle size={16} className="mr-1" />}确认执行
            </Button>
          )}
          {/* 仅未进入到货流程的状态可取消；4 部分到货 / 5 全部到货已有入库数据，6/9 为终态 */}
          {['0', '1', '3'].includes(detail.status) && (canWrite || canReview) && (
            <Button variant="outlined" title="取消订单" onClick={() => { setCancelOpen(true); setCancelReason(''); setError(''); }}>
              <Ban size={16} className="mr-1" />取消
            </Button>
          )}
        </div>
      </div>

      {error && <div className="px-4 py-3 rounded-md bg-error-50 text-error text-body">{error}</div>}

      {/* 基本信息 */}
      <Card>
        <CardContent>
          <div className="grid grid-cols-2 md:grid-cols-4 gap-6">
            <div>
              <p className="text-caption text-grey-400 mb-1">供应商</p>
              <p className="text-body text-text-primary">{detail.supplierName || '-'}</p>
            </div>
            <div>
              <p className="text-caption text-grey-400 mb-1">联系人</p>
              <p className="text-body text-text-primary">{detail.contactPerson || '-'} {detail.contactPhone || ''}</p>
            </div>
            <div>
              <p className="text-caption text-grey-400 mb-1">下单日期</p>
              <p className="text-body text-text-primary">{detail.orderDate ? formatDate(detail.orderDate, 'date') : '-'}</p>
            </div>
            <div>
              <p className="text-caption text-grey-400 mb-1">预计交期</p>
              <p className="text-body text-text-primary">{detail.expectedDeliveryDate ? formatDate(detail.expectedDeliveryDate, 'date') : '-'}</p>
            </div>
            <div>
              <p className="text-caption text-grey-400 mb-1">订单金额</p>
              <p className="text-body text-text-primary font-medium">¥{detail.totalAmount?.toLocaleString() ?? '-'}</p>
            </div>
            <div>
              <p className="text-caption text-grey-400 mb-1">结算方式</p>
              <p className="text-body text-text-primary">{detail.paymentTerms || detail.paymentMethod || '-'}</p>
            </div>
            <div>
              <p className="text-caption text-grey-400 mb-1">收货地址</p>
              <p className="text-body text-text-primary">{detail.deliveryAddress || '-'}</p>
            </div>
            <div>
              <p className="text-caption text-grey-400 mb-1">审核人</p>
              <p className="text-body text-text-primary">{detail.reviewerName || '-'}</p>
            </div>
          </div>
          {(detail.remark || detail.reviewRemark || detail.cancelReason) && (
            <div className="mt-4 pt-4 border-t border-border-color space-y-1">
              {detail.remark && <p className="text-body text-grey-500">备注：{detail.remark}</p>}
              {detail.reviewRemark && <p className="text-body text-grey-500">审核意见：{detail.reviewRemark}</p>}
              {detail.cancelReason && <p className="text-body text-error">取消原因：{detail.cancelReason}</p>}
            </div>
          )}
        </CardContent>
      </Card>

      {/* 订单明细 */}
      <Card>
        <CardContent>
          <h3 className="text-body font-medium text-text-primary mb-4">订单明细（{detail.detailList?.length || 0}）</h3>
          <div className="overflow-x-auto">
            <table className="w-full">
              <thead>
                <tr className="border-b border-border-color">
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">物料</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">规格</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">订购数量</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">已收数量</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">单价</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">金额</th>
                </tr>
              </thead>
              <tbody>
                {!detail.detailList || detail.detailList.length === 0 ? (
                  <tr><td colSpan={6} className="py-8 text-center text-body text-grey-400">暂无明细</td></tr>
                ) : detail.detailList.map(it => (
                  <tr key={it.id} className="border-b border-border-color hover:bg-hover-color transition-colors">
                    <td className="py-3 px-3 text-body text-text-primary">
                      <p className="font-medium">{it.materialName}</p>
                      {it.materialId ? <p className="text-caption text-grey-400">物料ID {it.materialId}</p> : null}
                    </td>
                    <td className="py-3 px-3 text-body text-grey-500">{it.specification || '-'}</td>
                    <td className="py-3 px-3 text-body text-grey-500">{it.orderQuantity} {it.unit || ''}</td>
                    <td className="py-3 px-3 text-body text-grey-500">{it.receivedQuantity || 0}</td>
                    <td className="py-3 px-3 text-body text-grey-500">¥{it.unitPrice || '-'}</td>
                    <td className="py-3 px-3 text-body text-text-primary">¥{it.amount?.toLocaleString() || '-'}</td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        </CardContent>
      </Card>

      {/* 操作日志 */}
      <Card>
        <CardContent>
          <h3 className="text-body font-medium text-text-primary mb-4">操作日志</h3>
          {!detail.logs || detail.logs.length === 0 ? (
            <p className="py-6 text-center text-body text-grey-400">暂无日志</p>
          ) : (
            <div className="space-y-4">
              {detail.logs.map(log => (
                <div key={log.id} className="flex gap-4">
                  <div className="flex flex-col items-center">
                    <div className="w-2.5 h-2.5 rounded-full bg-primary mt-1.5" />
                    {log.id !== detail.logs?.[0]?.id && <div className="w-px flex-1 bg-border-color" />}
                  </div>
                  <div className="pb-4 flex-1">
                    <div className="flex items-center justify-between flex-wrap gap-2">
                      <p className="text-body text-text-primary font-medium">
                        {log.operationContent}
                      </p>
                      <p className="text-caption text-grey-400">{log.operationTime ? formatDate(log.operationTime) : ''}</p>
                    </div>
                    <p className="text-caption text-grey-400 mt-0.5">
                      {log.operatorName || '-'} · {log.oldStatus !== '-' ? `${ORDER_STATUS[log.oldStatus]?.label || log.oldStatus} → ` : ''}{ORDER_STATUS[log.newStatus]?.label || log.newStatus}
                    </p>
                  </div>
                </div>
              ))}
            </div>
          )}
        </CardContent>
      </Card>

      {/* 驳回 */}
      <Modal
        open={rejectOpen}
        onClose={() => setRejectOpen(false)}
        title={`驳回订单 - ${detail.orderNo}`}
        width="max-w-sm"
        footer={<>
          <Button variant="outlined" title="取消" onClick={() => setRejectOpen(false)}>取消</Button>
          <Button variant="error" title="确认驳回" onClick={handleReject} disabled={operating}>确认驳回</Button>
        </>}
      >
        <div className="space-y-3">
          <p className="text-body text-text-primary">驳回后订单回到「已驳回」状态，供应商端不可见。</p>
          <Input label="驳回原因" placeholder="请填写驳回原因" value={rejectRemark} onChange={e => setRejectRemark(e.target.value)} />
        </div>
      </Modal>

      {/* 取消 */}
      <Modal
        open={cancelOpen}
        onClose={() => setCancelOpen(false)}
        title={`取消订单 - ${detail.orderNo}`}
        width="max-w-sm"
        footer={<>
          <Button variant="outlined" title="返回" onClick={() => setCancelOpen(false)}>返回</Button>
          <Button variant="error" title="确认取消" onClick={handleCancel} disabled={operating}>确认取消</Button>
        </>}
      >
        <div className="space-y-3">
          <p className="text-body text-text-primary">确定要取消该订单吗？取消后不可恢复。</p>
          <Input label="取消原因" placeholder="请填写取消原因" value={cancelReason} onChange={e => setCancelReason(e.target.value)} />
        </div>
      </Modal>

      {/* 采购订单打印层：屏幕隐藏，window.print() 时按 A4 输出 */}
      {printDoc && (
        <PrintDoc>
          <div className="print-sheet">
            <PurchaseOrderPrintSheet order={printDoc} />
          </div>
        </PrintDoc>
      )}
    </div>
  );
}
