'use client';

import React, { useState, useEffect } from 'react';
import { useRouter } from 'next/navigation';
import Link from 'next/link';
import { Card, CardContent } from '@/components/ui/Card';
import { Button } from '@/components/ui/Button';
import { Input } from '@/components/ui/Input';
import { Select } from '@/components/ui/Select';
import { DatePicker } from '@/components/ui/DatePicker';
import { MaterialDetailEditor, EditableLine } from '@/components/MaterialDetailEditor';
import { warehouseApi, purchaseApi, SupplierOption, WarehouseRow, PurchaseOrder, PurchaseOrderItem, SubmitRow } from '@/lib/api';
import { useTenant } from '@/hooks/use-tenant';
import { ArrowLeft, Loader2, Truck, Wand2 } from 'lucide-react';

/** 可送货的采购订单状态（1已审核 3执行中 4部分到货）；列表接口只支持单值 status，故拉回来前端筛 */
const DELIVERABLE_STATUS = ['1', '3', '4'];
const DELIVERABLE_LABEL: Record<string, string> = { '1': '已审核', '3': '执行中', '4': '部分到货' };

/**
 * 代录供应商送货单（PC 代供应商端 APP）
 *
 * 背景：送货单原先只能由供应商端 APP 出货建单（走 /wechat/supplier 独立登录域）。
 * 供应商不装 APP 时，仓库只能等对方补单，到货却已入库，账实分叉。此页调用仓库域已有的
 * POST /api/warehouse/submit，与供应商 APP 建单后进的是同一张 t_submit_order，
 * 后续「仓库确认 → 审核 → 确认入库」链路完全不变。
 *
 * 选了采购订单会按待发数量带出明细并锁定供应商，避免手抄；也可以完全不关联，
 * 用于供应商随车送来的手写单补录。
 *
 * 补发模式：从差异单详情页带 ?parentSubmitId= 进来时，按原单未补完的差异明细
 * 预填并逐行记录 parentDetailId，提交后与原单在同一闭环里（确认入库自动回写已补发数量）。
 */
export default function WarehouseSubmitCreatePage() {
  const router = useRouter();
  const { tenantParams } = useTenant();

  const [suppliers, setSuppliers] = useState<SupplierOption[]>([]);
  const [warehouses, setWarehouses] = useState<WarehouseRow[]>([]);
  const [orders, setOrders] = useState<PurchaseOrder[]>([]);
  const [supplierId, setSupplierId] = useState(0);
  const [whId, setWhId] = useState(0);
  const [orderId, setOrderId] = useState(0);
  const [deliveryNoteNo, setDeliveryNoteNo] = useState('');
  const [deliveryDate, setDeliveryDate] = useState('');
  const [licensePlate, setLicensePlate] = useState('');
  const [driverName, setDriverName] = useState('');
  const [driverPhone, setDriverPhone] = useState('');
  const [remark, setRemark] = useState('');
  const [lines, setLines] = useState<EditableLine[]>([]);
  // 补发模式下的原差异单（非空即为补发单）
  const [parent, setParent] = useState<SubmitRow | null>(null);

  const [loadingOrder, setLoadingOrder] = useState(false);
  const [submitting, setSubmitting] = useState(false);
  const [error, setError] = useState('');

  useEffect(() => {
    (async () => {
      try {
        const [sRes, wRes, oRes] = await Promise.all([
          purchaseApi.suppliers.options().catch(() => [] as SupplierOption[]),
          warehouseApi.warehouses.list(tenantParams({})).catch(() => [] as WarehouseRow[]),
          purchaseApi.orders.list(tenantParams({ pageNum: 1, pageSize: 200 })).catch(() => null),
        ]);
        setSuppliers(sRes || []);
        setWarehouses(wRes || []);
        // 只保留可送货的订单：待审核/已驳回/已取消的单子供应商不应该发货
        setOrders((oRes?.rows || []).filter(o => DELIVERABLE_STATUS.includes(o.status)));
      } catch { /* ignore */ }
    })();
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  /** date 输入值转后端 RFC3339（Go 侧 delivery_date 是 *time.Time，纯日期无法解析） */
  const toIso = (s: string) => (s ? `${s}T00:00:00+08:00` : undefined);

  // 补发入口：?parentSubmitId= 带原差异单进来（不依赖 useSearchParams，避免预渲染需要 Suspense 包裹）
  useEffect(() => {
    const pid = Number(new URLSearchParams(window.location.search).get('parentSubmitId')) || 0;
    if (!pid) return;
    (async () => {
      try {
        const src = await warehouseApi.submits.get(pid);
        setParent(src);
        if (src.supplierId) setSupplierId(src.supplierId);
        if (src.whId) setWhId(src.whId);
        if (src.purchaseOrderId) setOrderId(src.purchaseOrderId);
        setRemark(`补发：原送货单[${src.submitNo}]差异物料`);
        // 只带未补完的差异行：剩余待补 = 差异数量 - 已补发数量
        const pending = (src.detailList || [])
          .map(d => ({ d, remain: (d.diffQty || 0) - (d.replenishedQuantity || 0) }))
          .filter(x => x.remain > 0);
        setLines(pending.map(x => ({
          materialId: x.d.materialId,
          materialNo: x.d.materialNo,
          materialName: x.d.materialName,
          spec: x.d.spec,
          unit: x.d.unit,
          unitWeight: x.d.unitWeight,
          qty: x.remain,
          price: x.d.unitPrice,
          parentDetailId: x.d.id,
        })));
      } catch { /* 拉不到原单时退回普通代录 */ }
    })();
  }, []);

  // 选采购订单 → 带出供应商与待发物料行（在事件处理里 setState，不在 effect 体内同步触发）
  const pickOrder = async (v: string) => {
    const id = v ? Number(v) : 0;
    setOrderId(id);
    if (!id) return;
    const inList = orders.find(o => o.id === id);
    if (inList?.supplierId) setSupplierId(inList.supplierId);
    setLoadingOrder(true);
    try {
      const detail = await purchaseApi.orders.get(id);
      const items: PurchaseOrderItem[] = (detail.detailList || []).filter(i => (i.pendingQuantity ?? 0) > 0);
      setLines(items.map(i => ({
        materialId: i.materialId,
        materialName: i.materialName,
        spec: i.specification,
        unit: i.unit,
        qty: i.pendingQuantity,
        price: i.unitPrice,
      })));
    } catch { /* 拉不到明细时保留空白明细，仍可手工加行 */ } finally {
      setLoadingOrder(false);
    }
  };

  const valid = lines.filter(l => l.qty > 0);
  const totalAmount = valid.reduce((s, l) => s + l.qty * (l.price || 0), 0);

  const handleSubmit = async () => {
    setError('');
    if (!supplierId) { setError('请选择供应商'); return; }
    if (!whId) { setError('请选择收货仓库'); return; }
    if (valid.length === 0) { setError('请至少添加 1 项物料并填写送货数量'); return; }
    const supplier = suppliers.find(s => s.id === supplierId);
    const wh = warehouses.find(w => w.id === whId);
    // 补发时原单对应的采购订单可能已全部到货（不在可送货列表里），从原单带出
    const order = orders.find(o => o.id === orderId)
      || (parent?.purchaseOrderId ? { id: parent.purchaseOrderId, orderNo: parent.purchaseOrderNo } as PurchaseOrder : undefined);
    setSubmitting(true);
    try {
      const res = await warehouseApi.submits.create({
        supplierId,
        supplierName: supplier?.supplierName,
        whId,
        whName: wh?.whName,
        purchaseOrderId: order ? order.id : undefined,
        purchaseOrderNo: order?.orderNo,
        deliveryNoteNo: deliveryNoteNo.trim() || undefined,
        licensePlate: licensePlate.trim() || undefined,
        driverName: driverName.trim() || undefined,
        driverPhone: driverPhone.trim() || undefined,
        deliveryDate: toIso(deliveryDate),
        remark: remark.trim() || undefined,
        parentSubmitId: parent?.id,
        detailList: valid.map(l => ({
          materialId: l.materialId,
          materialNo: l.materialNo,
          materialName: l.materialName,
          spec: l.spec,
          unit: l.unit,
          unitWeight: l.unitWeight,
          submitQty: l.qty,
          unitPrice: l.price,
          remark: l.remark || undefined,
          parentDetailId: parent ? l.parentDetailId : undefined,
        })),
      });
      router.push(`/warehouse/submits/${res.id}`);
    } catch (err: unknown) {
      setError((err as { message?: string })?.message || '创建失败');
    } finally {
      setSubmitting(false);
    }
  };

  return (
    <div className="space-y-6 animate-fade-in">
      <div className="flex items-center gap-3">
        <Link href="/warehouse/submits" className="p-2 rounded-md text-grey-400 hover:text-primary hover:bg-primary-50 transition-colors" title="返回列表">
          <ArrowLeft size={18} />
        </Link>
        <div>
          <h2 className="text-h4 text-text-primary">{parent ? '代录补发单' : '代录送货单'}</h2>
          <p className="text-body text-grey-400 mt-1">
            {parent
              ? `按原差异单 ${parent.submitNo} 的未补完物料建发，确认入库后差异自动回写；提交后仍需`
              : '供应商未使用 APP 时由仓库/采购按其手写送货单代录；提交后仍需'}
            <Link href="/warehouse/submits" className="text-primary hover:underline mx-1">仓库确认收货数量再审核入库</Link>
          </p>
        </div>
      </div>

      <Card>
        <CardContent>
          <div className="grid grid-cols-1 md:grid-cols-2 xl:grid-cols-4 gap-4">
            <Select label="关联采购订单" value={orderId ? String(orderId) : ''}
              options={[
                { label: '不关联（随车补录）', value: '' },
                ...(parent && !orders.some(o => o.id === parent.purchaseOrderId) && parent.purchaseOrderId
                  ? [{ label: `${parent.purchaseOrderNo || parent.purchaseOrderId}（原差异单）`, value: String(parent.purchaseOrderId) }]
                  : []),
                ...orders.map(o => ({ label: `${o.orderNo} · ${o.supplierName || ''}（${DELIVERABLE_LABEL[o.status] || o.status}）`, value: String(o.id) })),
              ]}
              onChange={pickOrder} disabled={!!parent} />
            <Select label="供应商" value={supplierId ? String(supplierId) : ''}
              options={[{ label: '请选择供应商', value: '' }, ...suppliers.map(s => ({ label: s.supplierName, value: String(s.id) }))]}
              onChange={v => setSupplierId(v ? Number(v) : 0)} />
            <Select label="收货仓库" value={whId ? String(whId) : ''}
              options={[{ label: '请选择仓库', value: '' }, ...warehouses.map(w => ({ label: w.whName, value: String(w.id) }))]}
              onChange={v => setWhId(v ? Number(v) : 0)} />
            <DatePicker label="发货日期" value={deliveryDate} onChange={setDeliveryDate} />
          </div>
          <div className="grid grid-cols-1 md:grid-cols-2 xl:grid-cols-4 gap-4 mt-4">
            <Input label="送货单号" value={deliveryNoteNo} onChange={e => setDeliveryNoteNo(e.target.value)} placeholder="对方手写单号，选填" />
            <Input label="车牌号" value={licensePlate} onChange={e => setLicensePlate(e.target.value)} placeholder="选填" />
            <Input label="司机" value={driverName} onChange={e => setDriverName(e.target.value)} placeholder="选填" />
            <Input label="司机电话" value={driverPhone} onChange={e => setDriverPhone(e.target.value)} placeholder="选填" />
          </div>
          <div className="mt-4">
            <Input label="备注" value={remark} onChange={e => setRemark(e.target.value)} placeholder="建议注明代录原因与对方联系人" />
          </div>
          {orderId && !parent ? (
            <div className="mt-3 flex items-center justify-between gap-3">
              <p className="text-caption text-grey-400">
                {loadingOrder ? '正在按采购订单带出待发物料…' : '已按采购订单带出发货明细，可直接调整实送数量'}
              </p>
              <Button size="sm" variant="text" onClick={() => pickOrder(String(orderId))} disabled={loadingOrder} title="重新按待发数量带出明细">
                <Wand2 size={14} className="mr-1" />重新带出明细
              </Button>
            </div>
          ) : null}
        </CardContent>
      </Card>

      <Card>
        <CardContent>
          <MaterialDetailEditor lines={lines} onChange={setLines} qtyLabel={parent ? '补发数量' : '送货数量'} showPrice priceLabel="单价(元)"
            pickerHint={parent
              ? '已按原单剩余差异预填，可减少不能超出；补发行逐行记录来源差异，确认入库后自动闭合'
              : '送货数量按对方实际装车量填，仓库确认收货时会再核对一次差异'} />
          {valid.length > 0 ? (
            <p className="mt-3 text-caption text-grey-500">
              金额合计 <span className="font-medium text-text-primary">¥{totalAmount.toFixed(2)}</span>
              ，合计重量 <span className="font-medium text-text-primary">{(valid.reduce((s, l) => s + (l.unitWeight || 0) * l.qty, 0) / 1000).toFixed(3)} 吨</span>
              （单重取自物料主数据，缺失时按 0 计）
            </p>
          ) : null}
          {error ? <p className="mt-4 text-body text-error">{error}</p> : null}
          <div className="mt-5 flex justify-end gap-2">
            <Link href="/warehouse/submits"><Button variant="outlined">取消</Button></Link>
            <Button onClick={handleSubmit} disabled={submitting || loadingOrder} title={parent ? '提交补发单' : '提交送货单'}>
              {submitting ? <Loader2 size={16} className="mr-1 inline animate-spin" /> : <Truck size={16} className="mr-1" />}
              {parent ? '提交补发单' : '提交送货单'}
            </Button>
          </div>
        </CardContent>
      </Card>
    </div>
  );
}
