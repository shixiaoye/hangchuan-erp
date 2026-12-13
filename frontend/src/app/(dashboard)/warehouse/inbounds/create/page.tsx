'use client';

import React, { useState, useEffect } from 'react';
import { useRouter } from 'next/navigation';
import Link from 'next/link';
import { Card, CardContent } from '@/components/ui/Card';
import { Button } from '@/components/ui/Button';
import { Input } from '@/components/ui/Input';
import { Select } from '@/components/ui/Select';
import { warehouseApi, productionApi, ProductionOrder, WarehouseRow, InboundRow } from '@/lib/api';
import { useTenant } from '@/hooks/use-tenant';
import { ArrowLeft, Loader2, Factory } from 'lucide-react';

/**
 * 生产入库（PC 代录入）
 *
 * 背景：生产端工人常只领任务、不上报构件入库，导致成品物料不生成、交付进度「入库吨」恒为 0、
 * 库存账失真。此页直接调用后端已有的 POST /api/warehouse/inbound/production（inbound_type=6），
 * 按吨补录，后续仍走原有「审核 → 确认入库」链路。
 *
 * 上限口径与后端 productionComponentStats / OrderBomStats 完全一致（只统计生效份 BOM），
 * 避免前端显示的可用量与实际校验值错位。
 */
export default function WarehouseProductionInboundCreatePage() {
  const router = useRouter();
  const { tenantParams } = useTenant();

  const [orders, setOrders] = useState<ProductionOrder[]>([]);
  const [warehouses, setWarehouses] = useState<WarehouseRow[]>([]);
  const [orderId, setOrderId] = useState<number>(0);
  const [whId, setWhId] = useState<number>(0);
  const [quantity, setQuantity] = useState('');
  const [remark, setRemark] = useState('');

  const [limitTon, setLimitTon] = useState(0);      // 构件理论总重（生效份）
  const [doneTon, setDoneTon] = useState(0);        // 已确认入库吨（status=2）
  const [pendingTon, setPendingTon] = useState(0);  // 在途吨（待审核/已审核）
  const [loadingStat, setLoadingStat] = useState(false);
  const [submitting, setSubmitting] = useState(false);
  const [error, setError] = useState('');

  useEffect(() => {
    (async () => {
      try {
        // 后端仅允许已审核(3)/生产中(4) 的订单提交生产入库
        const [oRes, wRes] = await Promise.all([
          productionApi.orders.list(tenantParams({ pageNum: 1, pageSize: 100, statusIn: '3,4' })),
          warehouseApi.warehouses.list(tenantParams({})),
        ]);
        setOrders(oRes.rows || []);
        setWarehouses(wRes || []);
      } catch { /* ignore */ }
    })();
  }, []);

  // 选订单 → 拉上限与已入库量（setState 全部放在异步回调/事件处理里，避免 effect 同步 setState 触发级联渲染）
  useEffect(() => {
    if (!orderId) return;
    let ignore = false;
    (async () => {
      try {
        const [stats, inboundRes] = await Promise.all([
          productionApi.orders.bomStats(orderId),
          warehouseApi.inbounds.list(tenantParams({
            productionOrderId: orderId, inboundType: '6', pageNum: 1, pageSize: 200,
          })),
        ]);
        if (ignore) return;
        const order = orders.find(o => o.id === orderId);
        // 无构件数据时后端回退订单计划数量，前端保持一致
        setLimitTon(stats?.componentWeightTon > 0
          ? stats.componentWeightTon
          : (order?.productQuantity ?? 0));
        const rows: InboundRow[] = inboundRes.rows || [];
        setDoneTon(rows.filter(r => r.status === '2').reduce((s, r) => s + (r.totalQuantity || 0), 0));
        setPendingTon(rows.filter(r => r.status === '0' || r.status === '1').reduce((s, r) => s + (r.totalQuantity || 0), 0));
      } catch {
        /* 拉不到上限时不阻塞填写，提交仍由后端校验 */
        if (!ignore) { setLimitTon(0); setDoneTon(0); setPendingTon(0); }
      } finally {
        if (!ignore) setLoadingStat(false);
      }
    })();
    return () => { ignore = true; };
  }, [orderId, orders]);

  // 切换订单：在事件处理里重置上限展示，不在 effect 体内同步 setState
  const pickOrder = (v: string) => {
    const id = v ? Number(v) : 0;
    setLimitTon(0); setDoneTon(0); setPendingTon(0);
    setLoadingStat(!!id);
    setOrderId(id);
  };

  const remainTon = Math.max(0, limitTon - doneTon - pendingTon);
  const qtyNum = parseFloat(quantity) || 0;
  const overLimit = limitTon > 0 && doneTon + qtyNum > limitTon;

  const handleSubmit = async () => {
    setError('');
    if (!orderId) { setError('请选择生产订单'); return; }
    if (!whId) { setError('请选择入库仓库'); return; }
    if (qtyNum <= 0) { setError('入库吨数必须大于 0'); return; }
    setSubmitting(true);
    try {
      const res = await warehouseApi.inbounds.createProduction({
        productionOrderId: orderId,
        warehouseId: whId,
        quantity: qtyNum,
        remark: remark || undefined,
      });
      router.push(`/warehouse/inbounds/${res.id}`);
    } catch (err: unknown) {
      setError((err as { message?: string })?.message || '提交失败');
    } finally {
      setSubmitting(false);
    }
  };

  const orderOptions = [
    { label: '请选择生产订单', value: '' },
    ...orders.map(o => ({
      label: `${o.orderNo} · ${o.productName || ''}（${o.status === '4' ? '生产中' : '已审核'}）`,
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
          <Link href="/warehouse/inbounds" className="p-2 rounded-md text-grey-400 hover:text-primary hover:bg-primary-50 transition-colors" title="返回列表">
            <ArrowLeft size={18} />
          </Link>
          <div>
            <h2 className="text-h4 text-text-primary">代录入生产入库</h2>
            <p className="text-body text-grey-400 mt-1">
              生产端工人未上报时，由 PC 按构件清单理论总重代录入；提交后仍需仓库
              <Link href="/warehouse/inbounds" className="text-primary hover:underline mx-1">审核并确认入库</Link>
            </p>
          </div>
        </div>
      </div>

      <Card>
        <CardContent>
          <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
            <Select label="生产订单" value={orderId ? String(orderId) : ''} options={orderOptions}
              onChange={pickOrder} />
            <Select label="入库仓库" value={whId ? String(whId) : ''} options={whOptions}
              onChange={v => setWhId(v ? Number(v) : 0)} />
          </div>

          {orderId ? (
            <div className="mt-4 p-4 rounded-xl bg-grey-50">
              {loadingStat ? (
                <div className="text-center py-2"><Loader2 size={16} className="inline animate-spin text-grey-400" /></div>
              ) : (
                <div className="grid grid-cols-2 md:grid-cols-4 gap-4">
                  <div><p className="text-caption text-grey-400">构件理论总重</p><p className="font-medium text-text-primary">{limitTon.toFixed(3)} 吨</p></div>
                  <div><p className="text-caption text-grey-400">已确认入库</p><p className="font-medium text-success">{doneTon.toFixed(3)} 吨</p></div>
                  <div><p className="text-caption text-grey-400">在途未确认</p><p className="font-medium text-warning">{pendingTon.toFixed(3)} 吨</p></div>
                  <div>
                    <p className="text-caption text-grey-400">剩余可入库</p>
                    <div className="flex items-center gap-2">
                      <p className="font-medium text-text-primary">{remainTon.toFixed(3)} 吨</p>
                      {remainTon > 0 ? (
                        <Button size="sm" variant="text" onClick={() => setQuantity(remainTon.toFixed(3))} title="按剩余可入库量填入">全额填入</Button>
                      ) : null}
                    </div>
                  </div>
                </div>
              )}
              <p className="text-caption text-grey-400 mt-3">理论总重按生效份 BOM 统计，重复导入的多份清单不会被重复计入。</p>
            </div>
          ) : (
            <div className="mt-4 py-6 text-center text-body text-grey-400">请选择生产订单以查看入库上限</div>
          )}

          <div className="grid grid-cols-1 md:grid-cols-2 gap-4 mt-4">
            <Input label="入库吨数" type="number" value={quantity} onChange={e => setQuantity(e.target.value)} placeholder="本次生产完成的构件重量（吨）" />
            <Input label="备注" value={remark} onChange={e => setRemark(e.target.value)} placeholder="选填，建议注明代录入原因" />
          </div>

          {overLimit ? (
            <p className="mt-3 text-body text-error">
              已入库 {doneTon.toFixed(3)} 吨 + 本次 {qtyNum.toFixed(3)} 吨将超过构件总量 {limitTon.toFixed(3)} 吨
            </p>
          ) : null}
          {error ? <p className="mt-3 text-body text-error">{error}</p> : null}

          <div className="mt-5 flex justify-end gap-2">
            <Link href="/warehouse/inbounds"><Button variant="outlined">取消</Button></Link>
            <Button onClick={handleSubmit} disabled={submitting || overLimit} title="提交生产入库单">
              {submitting ? <Loader2 size={16} className="mr-1 inline animate-spin" /> : <Factory size={16} className="mr-1" />}
              提交生产入库
            </Button>
          </div>
        </CardContent>
      </Card>
    </div>
  );
}
