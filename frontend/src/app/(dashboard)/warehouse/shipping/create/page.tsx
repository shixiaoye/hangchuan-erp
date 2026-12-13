'use client';

import React, { useState, useEffect } from 'react';
import { useRouter } from 'next/navigation';
import Link from 'next/link';
import { Card, CardContent } from '@/components/ui/Card';
import { Button } from '@/components/ui/Button';
import { Input } from '@/components/ui/Input';
import { Select } from '@/components/ui/Select';
import { DatePicker } from '@/components/ui/DatePicker';
import { warehouseApi, ShippingOrderRow, ShippingComponentRow, WarehouseRow } from '@/lib/api';
import { useTenant } from '@/hooks/use-tenant';
import { ArrowLeft, Loader2, Truck, XCircle, Plus, Minus } from 'lucide-react';

/** 已选构件：构件 + 发货数量 */
interface SelectedItem {
  comp: ShippingComponentRow;
  qty: number;
}

export default function WarehouseShippingCreatePage() {
  const router = useRouter();
  const { tenantParams } = useTenant();

  const [orders, setOrders] = useState<ShippingOrderRow[]>([]);
  const [warehouses, setWarehouses] = useState<WarehouseRow[]>([]);
  const [orderId, setOrderId] = useState<number>(0);
  const [whId, setWhId] = useState<number>(0);
  const [keyword, setKeyword] = useState('');

  // 车辆信息
  const [licensePlate, setLicensePlate] = useState('');
  const [driverName, setDriverName] = useState('');
  const [driverPhone, setDriverPhone] = useState('');
  const [deliveryDate, setDeliveryDate] = useState('');
  const [remark, setRemark] = useState('');

  const [components, setComponents] = useState<ShippingComponentRow[]>([]);
  const [selected, setSelected] = useState<Record<number, SelectedItem>>({});
  const [loadingComps, setLoadingComps] = useState(false);
  const [submitting, setSubmitting] = useState(false);
  const [error, setError] = useState('');

  // 可发货订单 + 仓库
  useEffect(() => {
    (async () => {
      try {
        const [oRes, wRes] = await Promise.all([
          warehouseApi.shippings.orders(tenantParams({})),
          warehouseApi.warehouses.list(tenantParams({})),
        ]);
        // 该接口直接返回 DB 列名（order_no/project_name 等下划线字段），
        // 与前端 ShippingOrderRow 的驼峰命名不一致，不做转换下拉项会全部显示为空
        setOrders((oRes || []).map((raw) => {
          const o = raw as unknown as Record<string, unknown>;
          return {
            id: Number(o.id) || 0,
            orderNo: String(o.orderNo ?? o.order_no ?? ''),
            contractId: Number(o.contractId ?? o.contract_id) || undefined,
            contractNo: (o.contractNo ?? o.contract_no) as string | undefined,
            customerName: (o.customerName ?? o.customer_name) as string | undefined,
            productName: (o.productName ?? o.product_name) as string | undefined,
            status: String(o.status ?? ''),
            projectName: (o.projectName ?? o.project_name) as string | undefined,
          };
        }));
        setWarehouses(wRes || []);
      } catch { /* ignore */ }
    })();
  }, []);

  // 选订单 → 加载构件清单（需求/已发/可发/单重）
  useEffect(() => {
    if (!orderId) {
      setComponents([]);
      setSelected({});
      return;
    }
    setLoadingComps(true);
    setSelected({});
    warehouseApi.shippings.components(orderId)
      .then((list) => setComponents(list || []))
      .catch(() => setComponents([]))
      .finally(() => setLoadingComps(false));
  }, [orderId]);

  const setQty = (id: number, qty: number) => {
    const comp = components.find(c => c.bomDetailId === id);
    if (!comp) return;
    const max = comp.availableQty;
    const val = Math.max(0, Math.min(max, qty));
    setSelected(prev => ({ ...prev, [id]: { comp, qty: val } }));
  };

  const addQty = (id: number, delta: number) => {
    const cur = selected[id]?.qty ?? 0;
    setQty(id, cur + delta);
  };

  // 单击构件行：首次选中默认数量 1，再点累加
  const handleRowClick = (comp: ShippingComponentRow) => {
    if (comp.availableQty <= 0) return;
    const cur = selected[comp.bomDetailId]?.qty ?? 0;
    const next = Math.min(comp.availableQty, cur + 1);
    setSelected(prev => ({ ...prev, [comp.bomDetailId]: { comp, qty: next } }));
  };

  const removeItem = (id: number) => {
    setSelected(prev => {
      const next = { ...prev };
      delete next[id];
      return next;
    });
  };

  // 手动输入本次数量：清空=取消该构件；输入值按 0~可发数量 截断
  const setQtyInput = (comp: ShippingComponentRow, raw: string) => {
    if (raw.trim() === '') {
      removeItem(comp.bomDetailId);
      return;
    }
    const n = Math.floor(Number(raw));
    if (!Number.isFinite(n)) return;
    const val = Math.max(0, Math.min(comp.availableQty, n));
    setSelected(prev => ({ ...prev, [comp.bomDetailId]: { comp, qty: val } }));
  };

  const selectedList = Object.values(selected).filter(s => s.qty > 0);
  const totalQty = selectedList.reduce((sum, s) => sum + s.qty, 0);
  const totalTon = selectedList.reduce((sum, s) => sum + (s.comp.unitWeight || 0) * s.qty / 1000, 0);

  const handleSubmit = async () => {
    setError('');
    if (!orderId) { setError('请选择生产订单'); return; }
    if (selectedList.length === 0) { setError('请至少选择 1 个构件并填写发货数量'); return; }
    setSubmitting(true);
    try {
      const res = await warehouseApi.shippings.create({
        productionOrderId: orderId,
        warehouseId: whId || undefined,
        licensePlate: licensePlate || undefined,
        driverName: driverName || undefined,
        driverPhone: driverPhone || undefined,
        deliveryDate: deliveryDate || undefined,
        remark: remark || undefined,
        detailList: selectedList.map(s => ({ bomDetailId: s.comp.bomDetailId, shipQty: s.qty })),
      });
      router.push(`/warehouse/shipping/${res.id}`);
    } catch (err: unknown) {
      setError((err as { message?: string })?.message || '创建失败');
    } finally {
      setSubmitting(false);
    }
  };

  const orderOptions = [
    { label: '请选择生产订单', value: '' },
    ...orders.map(o => ({
      label: `${o.orderNo} · ${o.productName || ''}${o.projectName ? `（${o.projectName}）` : ''}`,
      value: String(o.id),
    })),
  ];
  const whOptions = [
    { label: '请选择仓库', value: '' },
    ...warehouses.map(w => ({ label: w.whName, value: String(w.id) })),
  ];

  return (
    <div className="space-y-6 animate-fade-in">
      <div className="flex items-center justify-between">
        <div className="flex items-center gap-3">
          <Link href="/warehouse/shipping" className="p-2 rounded-md text-grey-400 hover:text-primary hover:bg-primary-50 transition-colors" title="返回列表">
            <ArrowLeft size={18} />
          </Link>
          <div>
            <h2 className="text-h4 text-text-primary">新建发货单</h2>
            <p className="text-body text-grey-400 mt-1">选生产订单→按构件填写发货数量（可直接输入，也可单击累加），一辆车一张发货单，预估重量=单重×数量/1000</p>
          </div>
        </div>
      </div>

      {/* 单据信息 */}
      <Card>
        <CardContent>
          <div className="grid grid-cols-1 md:grid-cols-3 gap-4">
            <Select label="生产订单" value={orderId ? String(orderId) : ''} options={orderOptions}
              onChange={v => setOrderId(v ? Number(v) : 0)} />
            <Select label="发货仓库" value={whId ? String(whId) : ''} options={whOptions}
              onChange={v => setWhId(v ? Number(v) : 0)} />
            <DatePicker label="发货日期" value={deliveryDate} onChange={setDeliveryDate} placeholder="请选择发货日期" />
          </div>
          <div className="mt-4">
            <Input label="备注" value={remark} onChange={e => setRemark(e.target.value)} placeholder="选填" />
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
          <div className="grid grid-cols-1 md:grid-cols-3 gap-4">
            <Input label="车牌号" value={licensePlate} onChange={e => setLicensePlate(e.target.value)} placeholder="如 苏A12345" />
            <Input label="司机姓名" value={driverName} onChange={e => setDriverName(e.target.value)} placeholder="选填" />
            <Input label="司机电话" value={driverPhone} onChange={e => setDriverPhone(e.target.value)} placeholder="选填" />
          </div>
        </CardContent>
      </Card>

      {/* 构件选择 */}
      <Card>
        <CardContent>
          <div className="flex items-center justify-between mb-4">
            <h3 className="text-body font-medium text-text-primary">
              构件清单
              {orderId ? <span className="ml-2 text-caption text-grey-400">已选 {selectedList.length} 种构件 · {totalQty} 件</span> : null}
            </h3>
            <span className="text-caption text-grey-400">可直接输入数量，或单击行累加 1 件；需求/已发/可发均展示</span>
          </div>

          {!orderId ? (
            <div className="py-10 text-center text-body text-grey-400">请先选择生产订单</div>
          ) : loadingComps ? (
            <div className="py-10 text-center"><Loader2 size={20} className="inline animate-spin text-grey-400" /></div>
          ) : components.length === 0 ? (
            <div className="py-10 text-center text-body text-grey-400">该订单没有可发货的构件</div>
          ) : (
            <div className="overflow-x-auto">
              <table className="w-full text-sm">
                <thead>
                  <tr className="text-left text-caption text-grey-400 border-b border-grey-100">
                    <th className="py-2 pr-3">构件编号</th>
                    <th className="py-2 pr-3">规格</th>
                    <th className="py-2 pr-3 text-right">单重(kg)</th>
                    <th className="py-2 pr-3 text-right">需求</th>
                    <th className="py-2 pr-3 text-right">已发</th>
                    <th className="py-2 pr-3 text-right">可发</th>
                    <th className="py-2 pr-3 text-right">本次数量(件)</th>
                    <th className="py-2 pr-3 text-right">预估重量(吨)</th>
                    <th className="py-2 pr-3 text-center">操作</th>
                  </tr>
                </thead>
                <tbody>
                  {components.map(comp => {
                    const sel = selected[comp.bomDetailId];
                    const checked = !!sel && sel.qty > 0;
                    const disabled = comp.availableQty <= 0;
                    return (
                      <tr key={comp.bomDetailId}
                        onClick={() => handleRowClick(comp)}
                        className={`border-b border-grey-50 hover:bg-grey-50/50 cursor-pointer transition-colors ${checked ? 'bg-primary-50/40' : ''} ${disabled ? 'opacity-50 cursor-not-allowed' : ''}`}>
                        <td className="py-2 pr-3 text-body text-text-primary font-medium">{comp.componentCode || '-'}</td>
                        <td className="py-2 pr-3 text-body text-grey-500">{comp.spec || '-'}</td>
                        <td className="py-2 pr-3 text-right text-body text-grey-500">{comp.unitWeight ?? '-'}</td>
                        <td className="py-2 pr-3 text-right text-body text-grey-500">{comp.requiredQuantity}</td>
                        <td className="py-2 pr-3 text-right text-body text-grey-500">{comp.shippedQty}</td>
                        <td className="py-2 pr-3 text-right text-body text-text-primary font-medium">{comp.availableQty}</td>
                        <td className="py-2 pr-3 text-right" onClick={e => e.stopPropagation()}>
                          <input
                            type="number"
                            min={0}
                            max={comp.availableQty}
                            step={1}
                            inputMode="numeric"
                            value={sel ? String(sel.qty) : ''}
                            placeholder="0"
                            disabled={disabled}
                            onFocus={e => e.currentTarget.select()}
                            onChange={e => setQtyInput(comp, e.target.value)}
                            className="w-20 px-2 py-1 text-right text-body rounded-md border border-input-border bg-[rgba(0,0,0,0.025)] outline-none transition-colors focus:border-primary focus:shadow-[0_0_0_2px_var(--color-primary-light)] disabled:opacity-50 disabled:cursor-not-allowed"
                          />
                        </td>
                        <td className="py-2 pr-3 text-right text-body text-grey-500">{checked ? ((comp.unitWeight || 0) * sel.qty / 1000).toFixed(2) : '-'}</td>
                        <td className="py-2 pr-3 text-center">
                          <div className="flex items-center justify-center gap-1" onClick={e => e.stopPropagation()}>
                            <Button size="sm" variant="outlined" title="减1" disabled={!checked} onClick={() => addQty(comp.bomDetailId, -1)}><Minus size={12} /></Button>
                            <Button size="sm" variant="outlined" title="加1" disabled={disabled} onClick={() => addQty(comp.bomDetailId, 1)}><Plus size={12} /></Button>
                            {checked && <Button size="sm" variant="text" title="移除" onClick={() => removeItem(comp.bomDetailId)}><XCircle size={14} /></Button>}
                          </div>
                        </td>
                      </tr>
                    );
                  })}
                </tbody>
              </table>
            </div>
          )}

          {selectedList.length > 0 ? (
            <div className="mt-4 p-4 rounded-xl bg-grey-50">
              <p className="text-caption text-grey-500 mb-1">已选构件合计：{selectedList.length} 种，共 <span className="font-medium text-text-primary">{totalQty}</span> 件</p>
              <p className="text-caption text-grey-500">预估发货总重量：<span className="font-medium text-text-primary">{totalTon.toFixed(2)} 吨</span></p>
            </div>
          ) : null}

          {error ? <p className="mt-4 text-body text-error">{error}</p> : null}

          <div className="mt-4 flex justify-end gap-2">
            <Link href="/warehouse/shipping"><Button variant="outlined">取消</Button></Link>
            <Button onClick={handleSubmit} disabled={submitting} title="创建发货单">
              {submitting ? <Loader2 size={16} className="mr-1 inline animate-spin" /> : <Truck size={16} className="mr-1" />}
              创建发货单
            </Button>
          </div>
        </CardContent>
      </Card>
    </div>
  );
}
