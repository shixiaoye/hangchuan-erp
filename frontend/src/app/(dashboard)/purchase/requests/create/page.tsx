'use client';

import React, { useState, useEffect } from 'react';
import { useRouter } from 'next/navigation';
import Link from 'next/link';
import { Card, CardContent } from '@/components/ui/Card';
import { Button } from '@/components/ui/Button';
import { Input } from '@/components/ui/Input';
import { Select } from '@/components/ui/Select';
import { MaterialDetailEditor, EditableLine } from '@/components/MaterialDetailEditor';
import { purchaseApi, productionApi, ProductionOrder } from '@/lib/api';
import { useTenant } from '@/hooks/use-tenant';
import { ArrowLeft, Loader2, FilePlus2 } from 'lucide-react';

/** 优先级（t_purchase_request.priority）：0一般 1紧急 2重要，后端空值兜底为 0 */
const PRIORITY_OPTIONS = [
  { label: '一般', value: '0' },
  { label: '紧急', value: '1' },
  { label: '重要', value: '2' },
];

/**
 * 新建采购申请（PC 代录入）
 *
 * 背景：采购申请原先只有两条来路——缺料池拆单和提料自动生成，采购员想直接补一单
 * （辅料、耗材、样品料）只能登 APP 或改走缺料池。此页调用后端已有的
 * POST /api/purchase/requests，建出来仍是待审核(0)，后续审核 → 拆单分配供应商 →
 * 生成采购订单的链路完全不变。
 *
 * 超管代录要显式选归属租户：物料主数据按租户隔离，申请单落到默认租户 1 就
 * 在本租户的待审核列表里见不到（后端也会按关联生产订单/物料的租户兜底）。
 */
export default function PurchaseRequestCreatePage() {
  const router = useRouter();
  const { isAdmin, selectedTenantId, tenants, tenantParams } = useTenant();

  const [orders, setOrders] = useState<ProductionOrder[]>([]);
  const [tenantId, setTenantId] = useState(selectedTenantId || 0);
  const [orderNo, setOrderNo] = useState('');
  const [priority, setPriority] = useState('0');
  const [remark, setRemark] = useState('');
  const [lines, setLines] = useState<EditableLine[]>([]);

  const [submitting, setSubmitting] = useState(false);
  const [error, setError] = useState('');

  useEffect(() => {
    // 仅用于「关联生产订单」下拉，取在产及已完成的订单（历史订单也可能要补料）
    const base: Record<string, unknown> = { pageNum: 1, pageSize: 100, statusIn: '3,4,5' };
    productionApi.orders.list(tenantId ? { ...base, tenantId } : tenantParams(base))
      .then(res => setOrders(res.rows || []))
      .catch(() => {});
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [tenantId]);

  const valid = lines.filter(l => l.qty > 0);
  const estimatedAmount = valid.reduce((s, l) => s + l.qty * (l.price || 0), 0);

  const handleSubmit = async () => {
    setError('');
    if (isAdmin && !tenantId) { setError('请选择归属租户'); return; }
    if (valid.length === 0) { setError('请至少添加 1 项物料并填写采购数量'); return; }
    if (valid.some(l => !l.price)) { setError('请为每项物料填写预估单价（审核与拆单按金额排序）'); return; }
    setSubmitting(true);
    try {
      const res = await purchaseApi.requests.create({
        tenantId: tenantId || undefined,
        productionOrderNo: orderNo || undefined,
        priority,
        estimatedAmount,
        remark: remark.trim() || undefined,
        detailList: valid.map(l => ({
          materialId: l.materialId,
          materialCode: l.materialNo,
          materialName: l.materialName,
          specification: l.spec,
          unit: l.unit,
          requiredQuantity: l.qty,
          estimatedPrice: l.price,
          estimatedAmount: l.qty * (l.price || 0),
          remark: l.remark || undefined,
        })),
      });
      router.push(`/purchase/requests/${res.id}`);
    } catch (err: unknown) {
      setError((err as { message?: string })?.message || '创建失败');
    } finally {
      setSubmitting(false);
    }
  };

  return (
    <div className="space-y-6 animate-fade-in">
      <div className="flex items-center gap-3">
        <Link href="/purchase/requests" className="p-2 rounded-md text-grey-400 hover:text-primary hover:bg-primary-50 transition-colors" title="返回列表">
          <ArrowLeft size={18} />
        </Link>
        <div>
          <h2 className="text-h4 text-text-primary">新建采购申请</h2>
          <p className="text-body text-grey-400 mt-1">
            辅料/耗材等计划外采购由 PC 直接建单；提交后为待审核，
            <Link href="/purchase/requests" className="text-primary hover:underline mx-1">审核通过再拆单分配供应商</Link>
          </p>
        </div>
      </div>

      <Card>
        <CardContent>
          <div className="grid grid-cols-1 md:grid-cols-3 xl:grid-cols-4 gap-4">
            {isAdmin && (
              <Select label="所属租户" value={String(tenantId)}
                options={[{ label: '请选择租户', value: '0' }, ...tenants.filter(t => t.status === '0').map(t => ({ label: t.name, value: String(t.id) }))]}
                onChange={v => { setTenantId(Number(v)); setOrderNo(''); }} />
            )}
            <Select label="关联生产订单" value={orderNo}
              options={[
                { label: '不关联（计划外采购）', value: '' },
                ...orders.map(o => ({ label: `${o.orderNo} · ${o.productName || ''}`, value: o.orderNo })),
              ]}
              onChange={setOrderNo} />
            <Select label="优先级" value={priority} options={PRIORITY_OPTIONS} onChange={setPriority} />
            <Input label="备注" value={remark} onChange={e => setRemark(e.target.value)} placeholder="选填，建议写明采购原因" />
          </div>
        </CardContent>
      </Card>

      <Card>
        <CardContent>
          <MaterialDetailEditor lines={lines} onChange={setLines} qtyLabel="采购数量" showPrice priceLabel="预估单价"
            pickerHint="预估单价用于金额汇总与后续拆单核价，必填" />
          {valid.length > 0 ? (
            <p className="mt-3 text-caption text-grey-500">预估金额合计 <span className="font-medium text-text-primary">¥{estimatedAmount.toFixed(2)}</span></p>
          ) : null}
          {error ? <p className="mt-4 text-body text-error">{error}</p> : null}
          <div className="mt-5 flex justify-end gap-2">
            <Link href="/purchase/requests"><Button variant="outlined">取消</Button></Link>
            <Button onClick={handleSubmit} disabled={submitting} title="提交采购申请">
              {submitting ? <Loader2 size={16} className="mr-1 inline animate-spin" /> : <FilePlus2 size={16} className="mr-1" />}
              提交采购申请
            </Button>
          </div>
        </CardContent>
      </Card>
    </div>
  );
}
