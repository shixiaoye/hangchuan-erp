'use client';

import React, { useState, useEffect } from 'react';
import { useRouter } from 'next/navigation';
import Link from 'next/link';
import { Card, CardContent } from '@/components/ui/Card';
import { Button } from '@/components/ui/Button';
import { Input } from '@/components/ui/Input';
import { Select } from '@/components/ui/Select';
import { warehouseApi, productionApi, ProductionOrder, WarehouseRow, BomDetailData } from '@/lib/api';
import { useTenant } from '@/hooks/use-tenant';
import { ArrowLeft, Loader2, PackagePlus } from 'lucide-react';

// 对甲方发货（旧「销售发货」）已归并到「发货单」，此处只保留内部出库类型
const OUTBOUND_TYPE_OPTIONS = [
  { label: '领料出库', value: '0' },
  { label: '调拨出库', value: '2' },
  { label: '盘亏出库', value: '3' },
  { label: '其他出库', value: '4' },
];

/** 已选构件：构件 + 发货数量 */
interface SelectedItem {
  detail: BomDetailData;
  qty: number;
}

export default function WarehouseOutboundCreatePage() {
  const router = useRouter();
  const { tenantParams } = useTenant();

  const [orders, setOrders] = useState<ProductionOrder[]>([]);
  const [warehouses, setWarehouses] = useState<WarehouseRow[]>([]);
  const [orderId, setOrderId] = useState<number>(0);
  const [whId, setWhId] = useState<number>(0);
  const [outboundType, setOutboundType] = useState('0');
  const [applicantName, setApplicantName] = useState('');
  const [remark, setRemark] = useState('');

  const [components, setComponents] = useState<BomDetailData[]>([]);
  const [selected, setSelected] = useState<Record<number, SelectedItem>>({});
  const [loadingComps, setLoadingComps] = useState(false);
  const [submitting, setSubmitting] = useState(false);
  const [error, setError] = useState('');

  // 订单/仓库下拉
  useEffect(() => {
    (async () => {
      try {
        const [oRes, wRes] = await Promise.all([
          productionApi.orders.list(tenantParams({ pageNum: 1, pageSize: 100, statusIn: '3,4,5' })),
          warehouseApi.warehouses.list(tenantParams({})),
        ]);
        setOrders(oRes.rows || []);
        setWarehouses(wRes || []);
      } catch { /* ignore */ }
    })();
  }, []);

  // 选择订单 → 加载构件清单（detailType=1 构件行，未发货）
  useEffect(() => {
    if (!orderId) {
      setComponents([]);
      setSelected({});
      return;
    }
    setLoadingComps(true);
    setSelected({});
    productionApi.orders.components(orderId, { detailType: '1' })
      .then((list) => {
        const rows = (list || []).filter(c => c.constructionStatus !== 'SHIPPED');
        setComponents(rows);
      })
      .catch(() => setComponents([]))
      .finally(() => setLoadingComps(false));
  }, [orderId]);

  const toggle = (c: BomDetailData) => {
    setSelected(prev => {
      const next = { ...prev };
      if (next[c.id]) {
        delete next[c.id];
      } else {
        next[c.id] = { detail: c, qty: 1 };
      }
      return next;
    });
  };

  const setQty = (id: number, qty: number) => {
    setSelected(prev => {
      if (!prev[id]) return prev;
      return { ...prev, [id]: { ...prev[id], qty: Math.max(0, qty) } };
    });
  };

  const selectedList = Object.values(selected).filter(s => s.qty > 0);

  const handleSubmit = async () => {
    setError('');
    if (!orderId) { setError('请选择生产订单'); return; }
    if (!whId) { setError('请选择出库仓库'); return; }
    if (selectedList.length === 0) { setError('请至少选择 1 个构件并填写发货数量'); return; }
    setSubmitting(true);
    try {
      const res = await warehouseApi.outbounds.create({
        whId,
        productionOrderId: orderId,
        outboundType,
        applicantName: applicantName || undefined,
        remark: remark || undefined,
        detailList: selectedList.map(s => ({ bomDetailId: s.detail.id, requiredQty: s.qty })),
      });
      router.push(`/warehouse/outbounds/${res.id}`);
    } catch (err: unknown) {
      setError((err as { message?: string })?.message || '创建失败');
    } finally {
      setSubmitting(false);
    }
  };

  const orderOptions = [
    { label: '请选择生产订单', value: '' },
    ...orders.map(o => ({
      label: `${o.orderNo} · ${o.productName || ''}（${o.status === '5' ? '已完成' : o.status === '4' ? '生产中' : '已审核'}）`,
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
          <Link href="/warehouse/outbounds" className="p-2 rounded-md text-grey-400 hover:text-primary hover:bg-primary-50 transition-colors" title="返回列表">
            <ArrowLeft size={18} />
          </Link>
          <div>
            <h2 className="text-h4 text-text-primary">新建出库单</h2>
            <p className="text-body text-grey-400 mt-1">用于领料/调拨/盘亏等内部出库；对甲方发货请改用
              <Link href="/warehouse/shipping/create" className="text-primary hover:underline mx-1">发货单</Link>
              按构件编号清点装车
            </p>
          </div>
        </div>
      </div>

      {/* 单据信息 */}
      <Card>
        <CardContent>
          <div className="grid grid-cols-1 md:grid-cols-4 gap-4">
            <Select label="生产订单" value={orderId ? String(orderId) : ''} options={orderOptions}
              onChange={v => setOrderId(v ? Number(v) : 0)} />
            <Select label="出库仓库" value={whId ? String(whId) : ''} options={whOptions}
              onChange={v => setWhId(v ? Number(v) : 0)} />
            <Select label="出库类型" value={outboundType} options={OUTBOUND_TYPE_OPTIONS} onChange={setOutboundType} />
            <Input label="申请人" value={applicantName} onChange={e => setApplicantName(e.target.value)} placeholder="选填" />
          </div>
          <div className="mt-4">
            <Input label="备注" value={remark} onChange={e => setRemark(e.target.value)} placeholder="选填" />
          </div>
        </CardContent>
      </Card>

      {/* 构件选择 */}
      <Card>
        <CardContent>
          <div className="flex items-center justify-between mb-4">
            <h3 className="text-body font-medium text-text-primary">
              构件清单
              {orderId ? <span className="ml-2 text-caption text-grey-400">已选 {selectedList.length} 种构件</span> : null}
            </h3>
            <span className="text-caption text-grey-400">仅显示未发货构件（SHIPPED 已过滤）</span>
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
                    <th className="py-2 pr-3 w-10">选择</th>
                    <th className="py-2 pr-3">构件编号</th>
                    <th className="py-2 pr-3">规格</th>
                    <th className="py-2 pr-3 text-right">单重(kg)</th>
                    <th className="py-2 pr-3 text-right">总重(kg)</th>
                    <th className="py-2 pr-3 text-right">状态</th>
                    <th className="py-2 pr-3 text-right">发货数量</th>
                  </tr>
                </thead>
                <tbody>
                  {components.map(c => {
                    const sel = selected[c.id];
                    const checked = !!sel && sel.qty > 0;
                    return (
                      <tr key={c.id} className={`border-b border-grey-50 hover:bg-grey-50/50 ${checked ? 'bg-primary-50/40' : ''}`}>
                        <td className="py-2 pr-3">
                          <input type="checkbox" className="accent-primary w-4 h-4" checked={checked}
                            onChange={() => toggle(c)} />
                        </td>
                        <td className="py-2 pr-3 text-body text-text-primary font-medium">{c.materialCode || '-'}</td>
                        <td className="py-2 pr-3 text-body text-grey-500">{c.specification || '-'}</td>
                        <td className="py-2 pr-3 text-right text-body text-grey-500">{c.unitWeight ?? '-'}</td>
                        <td className="py-2 pr-3 text-right text-body text-grey-500">{c.totalWeight ?? '-'}</td>
                        <td className="py-2 pr-3 text-right">
                          <span className={`inline-flex items-center px-2 py-0.5 rounded-full text-caption ${
                            c.constructionStatus === 'WAREHOUSED' ? 'bg-success-50 text-success' : 'bg-warning-50 text-warning'
                          }`}>{c.constructionStatus || '-'}</span>
                        </td>
                        <td className="py-2 pr-3 text-right">
                          <input type="number" min={0} className="w-20 px-2 py-1 text-right text-body rounded-md border border-grey-200 focus:border-primary focus:outline-none disabled:bg-grey-50"
                            value={sel?.qty ?? 0} disabled={!checked}
                            onChange={e => setQty(c.id, Number(e.target.value))} />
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
              <p className="text-caption text-grey-500 mb-2">已选构件合计：{selectedList.length} 种，预计发货重量 <span className="font-medium text-text-primary">{selectedList.reduce((sum, s) => sum + (s.detail.unitWeight || 0) * s.qty, 0).toFixed(1)} kg</span></p>
            </div>
          ) : null}

          {error ? <p className="mt-4 text-body text-error">{error}</p> : null}

          <div className="mt-4 flex justify-end gap-2">
            <Link href="/warehouse/outbounds"><Button variant="outlined">取消</Button></Link>
            <Button onClick={handleSubmit} disabled={submitting} title="创建出库单">
              {submitting ? <Loader2 size={16} className="mr-1 inline animate-spin" /> : <PackagePlus size={16} className="mr-1" />}
              创建出库单
            </Button>
          </div>
        </CardContent>
      </Card>
    </div>
  );
}
