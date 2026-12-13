'use client';

import React, { useState, useEffect } from 'react';
import { useParams } from 'next/navigation';
import Link from 'next/link';
import { Card, CardContent } from '@/components/ui/Card';
import { Button } from '@/components/ui/Button';
import { Input } from '@/components/ui/Input';
import { Modal } from '@/components/ui/Modal';
import { warehouseApi, ShippingRow } from '@/lib/api';
import { ShippingPrintSheet } from '@/components/warehouse/ShippingPrintSheet';
import { PrintDoc } from '@/components/PrintDoc';
import { formatDate } from '@/lib/utils';
import { useBackHref } from '@/hooks/use-list-url-sync';
import { usePermission } from '@/hooks/usePermission';
import { ArrowLeft, Loader2, Truck, Printer, CheckCircle2, XCircle } from 'lucide-react';

const SHIPPING_STATUS: Record<string, { label: string; cls: string }> = {
  '0': { label: '待发货', cls: 'bg-warning-50 text-warning' },
  '1': { label: '已发货', cls: 'bg-success-50 text-success' },
  '9': { label: '已取消', cls: 'bg-grey-100 text-grey-600' },
};

export default function WarehouseShippingDetailPage() {
  // 确认发货是发货主管动作，取消单归建单人
  const { can } = usePermission();
  const params = useParams<{ id: string }>();
  const id = Number(params.id);
  const backHref = useBackHref('/warehouse/shipping');
  const [row, setRow] = useState<ShippingRow | null>(null);
  const [loading, setLoading] = useState(true);
  const [refreshKey, setRefreshKey] = useState(0);
  const [actionType, setActionType] = useState<'confirm' | 'cancel' | null>(null);
  const [remark, setRemark] = useState('');
  const [submitting, setSubmitting] = useState(false);
  const [error, setError] = useState('');

  useEffect(() => {
    setLoading(true);
    warehouseApi.shippings.get(id).then(setRow).catch(() => {}).finally(() => setLoading(false));
  }, [id, refreshKey]);

  const openAction = (type: 'confirm' | 'cancel') => {
    setActionType(type);
    setRemark('');
    setError('');
  };

  const handleAction = async () => {
    if (!row) return;
    setSubmitting(true);
    setError('');
    try {
      if (actionType === 'confirm') await warehouseApi.shippings.confirm(row.id);
      else await warehouseApi.shippings.cancel(row.id, remark);
      setActionType(null);
      setRefreshKey(k => k + 1);
    } catch (err: unknown) {
      setError((err as { message?: string })?.message || '操作失败');
    } finally {
      setSubmitting(false);
    }
  };

  const handlePrint = () => {
    window.print();
  };

  if (loading) {
    return <div className="py-16 text-center text-body text-grey-400"><Loader2 size={22} className="inline animate-spin" /> 加载中...</div>;
  }
  if (!row) {
    return <div className="py-16 text-center text-body text-grey-400">发货单不存在</div>;
  }

  const st = SHIPPING_STATUS[row.status] || { label: row.status, cls: 'bg-grey-100 text-grey-600' };
  const canConfirm = can('warehouse:shipping:confirm');
  const canWrite = can('warehouse:shipping:edit');
  const totalTon = row.totalWeightTon ?? 0;

  return (
    <>
      <div className="space-y-6 animate-fade-in print:hidden">
      {/* 顶部操作栏（打印时隐藏） */}
      <div className="no-print flex items-center justify-between">
        <div className="flex items-center gap-3">
          <Link href={backHref} className="p-2 rounded-md text-grey-400 hover:text-primary hover:bg-primary-50 transition-colors" title="返回列表">
            <ArrowLeft size={18} />
          </Link>
          <div>
            <h2 className="text-h4 text-text-primary flex items-center gap-2">{row.shippingNo} <span className={`inline-flex items-center px-2 py-0.5 rounded-full text-caption font-medium ${st.cls}`}>{st.label}</span></h2>
            <p className="text-body text-grey-400 mt-1">发货单详情</p>
          </div>
        </div>
        <div className="flex gap-2">
          <Button variant="outlined" onClick={handlePrint} title="打印发货单"><Printer size={16} className="mr-1" />打印</Button>
          {row.status === '0' && (canConfirm || canWrite) && (
            <>
              {canConfirm && <Button variant="success" onClick={() => openAction('confirm')} title="确认发货"><CheckCircle2 size={16} className="mr-1" />确认发货</Button>}
              {canWrite && <Button variant="outlined" onClick={() => openAction('cancel')} title="取消发货单"><XCircle size={16} className="mr-1" />取消</Button>}
            </>
          )}
        </div>
      </div>

      {/* 单据头部 */}
        <div className="mb-6 print:mb-4">
          <h1 className="text-h2 text-text-primary font-bold text-center">发 货 单</h1>
          <div className="flex items-center justify-between mt-3">
            <p className="text-body text-grey-500">单号：<span className="font-medium text-text-primary">{row.shippingNo}</span></p>
            <p className="text-body text-grey-500">发货日期：<span className="font-medium text-text-primary">{row.deliveryDate ? formatDate(row.deliveryDate, 'date') : formatDate(row.createTime, 'date')}</span></p>
          </div>
        </div>

        {/* 基本信息 */}
        <Card>
          <CardContent>
            <div className="grid grid-cols-2 md:grid-cols-4 gap-6">
              <div>
                <p className="text-caption text-grey-400 mb-1">生产订单</p>
                <p className="text-body text-text-primary">{row.productionOrderNo || '-'}</p>
              </div>
              <div>
                <p className="text-caption text-grey-400 mb-1">项目</p>
                <p className="text-body text-text-primary">{row.projectName || '-'}</p>
              </div>
              <div>
                <p className="text-caption text-grey-400 mb-1">产品</p>
                <p className="text-body text-text-primary">{row.productName || '-'}</p>
              </div>
              <div>
                <p className="text-caption text-grey-400 mb-1">收货客户</p>
                <p className="text-body text-text-primary">{row.customerName || '-'}</p>
              </div>
              <div className="col-span-2">
                <p className="text-caption text-grey-400 mb-1">收货地址</p>
                <p className="text-body text-text-primary">{row.deliveryAddress || '-'}</p>
              </div>
              <div>
                <p className="text-caption text-grey-400 mb-1">发货仓库</p>
                <p className="text-body text-text-primary">{row.warehouseName || '-'}</p>
              </div>
              <div>
                <p className="text-caption text-grey-400 mb-1">合同号</p>
                <p className="text-body text-text-primary">{row.contractNo || '-'}</p>
              </div>
            </div>
          </CardContent>
        </Card>

        {/* 车辆信息 */}
        <Card>
          <CardContent>
            <div className="flex items-center gap-2 mb-4">
              <Truck size={18} className="text-primary" />
              <h3 className="text-body font-medium text-text-primary">车辆信息</h3>
            </div>
            <div className="grid grid-cols-2 md:grid-cols-4 gap-6">
              <div>
                <p className="text-caption text-grey-400 mb-1">车牌号</p>
                <p className="text-body text-text-primary font-medium">{row.licensePlate || '-'}</p>
              </div>
              <div>
                <p className="text-caption text-grey-400 mb-1">司机</p>
                <p className="text-body text-text-primary">{row.driverName || '-'}</p>
              </div>
              <div>
                <p className="text-caption text-grey-400 mb-1">司机电话</p>
                <p className="text-body text-text-primary">{row.driverPhone || '-'}</p>
              </div>
              <div>
                <p className="text-caption text-grey-400 mb-1">发货人</p>
                <p className="text-body text-text-primary">{row.outboundPersonName || '-'} {row.outboundTime ? `· ${formatDate(row.outboundTime, 'datetime')}` : ''}</p>
              </div>
            </div>
          </CardContent>
        </Card>

        {/* 明细 */}
        <Card>
          <CardContent>
            <h3 className="text-body font-medium text-text-primary mb-4">发货构件明细</h3>
            <div className="overflow-x-auto">
              <table className="w-full">
                <thead>
                  <tr className="border-b border-border-color">
                    <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">#</th>
                    <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">构件编号</th>
                    <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">名称/规格</th>
                    <th className="text-right py-3 px-3 text-caption font-medium text-grey-400 uppercase">单重(kg)</th>
                    <th className="text-right py-3 px-3 text-caption font-medium text-grey-400 uppercase">数量</th>
                    <th className="text-right py-3 px-3 text-caption font-medium text-grey-400 uppercase">预估重量(吨)</th>
                    <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">备注</th>
                  </tr>
                </thead>
                <tbody>
                  {(row.detailList || []).map((d, idx) => (
                    <tr key={d.id} className="border-b border-border-color hover:bg-hover-color transition-colors">
                      <td className="py-2.5 px-3 text-body text-grey-400">{idx + 1}</td>
                      <td className="py-2.5 px-3 text-body text-text-primary font-medium">{d.componentCode || '-'}</td>
                      <td className="py-2.5 px-3 text-body text-grey-500">{d.materialName || ''}<span className="text-grey-400"> {d.spec ? `· ${d.spec}` : ''}</span></td>
                      <td className="py-2.5 px-3 text-right text-body text-grey-500">{d.unitWeight ?? '-'}</td>
                      <td className="py-2.5 px-3 text-right text-body text-text-primary font-medium">{d.shipQty} <span className="text-caption text-grey-400">{d.unit || ''}</span></td>
                      <td className="py-2.5 px-3 text-right text-body text-text-primary">{(d.weightTon ?? 0).toFixed(2)}</td>
                      <td className="py-2.5 px-3 text-body text-grey-500">{d.remark || '-'}</td>
                    </tr>
                  ))}
                  {!row.detailList?.length && (
                    <tr><td colSpan={7} className="py-8 text-center text-body text-grey-400">暂无明细</td></tr>
                  )}
                </tbody>
                {row.detailList && row.detailList.length > 0 && (
                  <tfoot>
                    <tr className="border-t-2 border-border-color">
                      <td className="py-3 px-3 text-body text-text-primary font-bold" colSpan={4}>合计</td>
                      <td className="py-3 px-3 text-right text-body text-text-primary font-bold">{row.totalQuantity ?? '-'} 件</td>
                      <td className="py-3 px-3 text-right text-body text-text-primary font-bold">{totalTon.toFixed(2)} 吨</td>
                      <td className="py-3 px-3"></td>
                    </tr>
                  </tfoot>
                )}
              </table>
            </div>
          </CardContent>
        </Card>

        {/* 备注 */}
        {row.remark ? (
          <Card>
            <CardContent>
              <p className="text-caption text-grey-400 mb-1">备注</p>
              <p className="text-body text-text-primary">{row.remark}</p>
            </CardContent>
          </Card>
        ) : null}

        <div className="flex items-end justify-between mt-10 mb-4">
          <div className="text-center">
            <p className="text-body text-grey-500 mb-8">发货人签字：</p>
            <p className="text-caption text-grey-400">（发货人）</p>
          </div>
          <div className="text-center">
            <p className="text-body text-grey-500 mb-8">收货人签字：</p>
            <p className="text-caption text-grey-400">（收货方）</p>
          </div>
        </div>

      {/* 确认发货/取消 */}
      <Modal
        open={actionType !== null}
        onClose={() => !submitting && setActionType(null)}
        title={{ confirm: '确认发货', cancel: '取消发货单' }[actionType || 'confirm']}
        width="max-w-md"
        footer={<>
          <Button variant="outlined" title="取消" onClick={() => setActionType(null)} disabled={submitting}>取消</Button>
          <Button title="确定" onClick={handleAction} disabled={submitting} variant={actionType === 'cancel' ? 'error' : 'success'}>
            {submitting && <Loader2 size={16} className="mr-1 animate-spin" />}确定
          </Button>
        </>}
      >
        <div className="space-y-3">
          <p className="text-body text-text-primary">
            {actionType === 'confirm' && '确认后将记录发货人与发货时间，完成本次装车发货？'}
            {actionType === 'cancel' && '取消后该发货单作废？'}
          </p>
          {actionType === 'cancel' && <Input label="取消原因" placeholder="填写取消原因（可选）" value={remark} onChange={e => setRemark(e.target.value)} />}
          {error && <div className="px-3 py-2 rounded-md bg-error-50 text-error text-body">{error}</div>}
        </div>
      </Modal>
      </div>

      {/* ============ A4 打印单据（Portal 到 body，仅打印时输出） ============ */}
      <PrintDoc>
        <div className="print-sheet">
          <ShippingPrintSheet row={row} />
        </div>
      </PrintDoc>
    </>
  );
}
