'use client';

import React, { useState, useEffect } from 'react';
import { useRouter } from 'next/navigation';
import Link from 'next/link';
import { Card, CardContent } from '@/components/ui/Card';
import { Button } from '@/components/ui/Button';
import { Input } from '@/components/ui/Input';
import { Select } from '@/components/ui/Select';
import { MaterialDetailEditor, EditableLine } from '@/components/MaterialDetailEditor';
import { warehouseApi, productionApi, ProductionOrder, WarehouseRow } from '@/lib/api';
import { useTenant } from '@/hooks/use-tenant';
import { useAuthStore } from '@/store/auth-store';
import { ArrowLeft, Loader2, ClipboardList } from 'lucide-react';

/**
 * 新建领料单（PC 代录入）
 *
 * 背景：领料单原先只能由仓库端 APP 建单，仓库员不装 APP 时生产线等料。此页调用后端
 * 已有的 POST /api/warehouse/requisition（与 APP 同一接口），提交后仍是待审核，
 * 后续走原有「审核 → 确认领料」链路，确认领料时才实际扣库存。
 *
 * 与「一键提料」的区别：提料是按构件清单自动汇总原料需求，这里是仓库/生产人员
 * 手工补录零星领料（辅料、耗材、BOM 外挂物料）。
 */
export default function WarehouseRequisitionCreatePage() {
  const router = useRouter();
  const { tenantParams } = useTenant();
  const nickName = useAuthStore(s => s.loginResponse?.nickName || s.loginResponse?.userName || '');

  const [warehouses, setWarehouses] = useState<WarehouseRow[]>([]);
  const [orders, setOrders] = useState<ProductionOrder[]>([]);
  const [whId, setWhId] = useState(0);
  const [orderId, setOrderId] = useState(0);
  const [applicantName, setApplicantName] = useState(nickName);
  const [purpose, setPurpose] = useState('');
  const [remark, setRemark] = useState('');
  const [lines, setLines] = useState<EditableLine[]>([]);

  const [submitting, setSubmitting] = useState(false);
  const [error, setError] = useState('');

  useEffect(() => {
    (async () => {
      try {
        const [wRes, oRes] = await Promise.all([
          warehouseApi.warehouses.list(tenantParams({})),
          productionApi.orders.list(tenantParams({ pageNum: 1, pageSize: 100, statusIn: '3,4,5' })),
        ]);
        setWarehouses(wRes || []);
        setOrders(oRes.rows || []);
      } catch { /* ignore */ }
    })();
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  const handleSubmit = async () => {
    setError('');
    if (!whId) { setError('请选择领料仓库'); return; }
    if (!applicantName.trim()) { setError('请填写领料申请人'); return; }
    const valid = lines.filter(l => l.qty > 0);
    if (valid.length === 0) { setError('请至少添加 1 项物料并填写领用数量'); return; }
    const wh = warehouses.find(w => w.id === whId);
    const order = orders.find(o => o.id === orderId);
    setSubmitting(true);
    try {
      const res = await warehouseApi.requisitions.create({
        whId,
        whName: wh?.whName,
        productionOrderId: order ? order.id : undefined,
        productionOrderNo: order?.orderNo,
        applicantName: applicantName.trim(),
        purpose: purpose.trim() || undefined,
        remark: remark.trim() || undefined,
        detailList: valid.map(l => ({
          materialId: l.materialId,
          materialName: l.materialName,
          spec: l.spec,
          unit: l.unit,
          requiredQty: l.qty,
          remark: l.remark || undefined,
        })),
      });
      router.push(`/warehouse/requisitions/${res.id}`);
    } catch (err: unknown) {
      setError((err as { message?: string })?.message || '创建失败');
    } finally {
      setSubmitting(false);
    }
  };

  return (
    <div className="space-y-6 animate-fade-in">
      <div className="flex items-center gap-3">
        <Link href="/warehouse/requisitions" className="p-2 rounded-md text-grey-400 hover:text-primary hover:bg-primary-50 transition-colors" title="返回列表">
          <ArrowLeft size={18} />
        </Link>
        <div>
          <h2 className="text-h4 text-text-primary">新建领料单</h2>
          <p className="text-body text-grey-400 mt-1">
            零星/补料领用由 PC 代录；提交后为待审核，仓库
            <Link href="/warehouse/requisitions" className="text-primary hover:underline mx-1">审核并确认领料</Link>
            时才实际扣减库存
          </p>
        </div>
      </div>

      <Card>
        <CardContent>
          <div className="grid grid-cols-1 md:grid-cols-2 xl:grid-cols-4 gap-4">
            <Select label="领料仓库" value={whId ? String(whId) : ''}
              options={[{ label: '请选择仓库', value: '' }, ...warehouses.map(w => ({ label: w.whName, value: String(w.id) }))]}
              onChange={v => setWhId(v ? Number(v) : 0)} />
            <Select label="关联生产订单" value={orderId ? String(orderId) : ''}
              options={[
                { label: '不关联（零星领料）', value: '' },
                ...orders.map(o => ({
                  label: `${o.orderNo} · ${o.productName || ''}（${o.status === '5' ? '已完成' : o.status === '4' ? '生产中' : '已审核'}）`,
                  value: String(o.id),
                })),
              ]}
              onChange={v => setOrderId(v ? Number(v) : 0)} />
            <Input label="领料申请人" value={applicantName} onChange={e => setApplicantName(e.target.value)} placeholder="必填，留痕到人" />
            <Input label="领料用途" value={purpose} onChange={e => setPurpose(e.target.value)} placeholder="如 切割领料/补料" />
          </div>
          <div className="mt-4">
            <Input label="备注" value={remark} onChange={e => setRemark(e.target.value)} placeholder="选填" />
          </div>
        </CardContent>
      </Card>

      <Card>
        <CardContent>
          <MaterialDetailEditor lines={lines} onChange={setLines} qtyLabel="领用数量"
            pickerHint="按物料主数据领用；同一物料重复选择只会更新已有行，不会拆成两行" />
          {error ? <p className="mt-4 text-body text-error">{error}</p> : null}
          <div className="mt-5 flex justify-end gap-2">
            <Link href="/warehouse/requisitions"><Button variant="outlined">取消</Button></Link>
            <Button onClick={handleSubmit} disabled={submitting} title="提交领料单">
              {submitting ? <Loader2 size={16} className="mr-1 inline animate-spin" /> : <ClipboardList size={16} className="mr-1" />}
              提交领料单
            </Button>
          </div>
        </CardContent>
      </Card>
    </div>
  );
}
