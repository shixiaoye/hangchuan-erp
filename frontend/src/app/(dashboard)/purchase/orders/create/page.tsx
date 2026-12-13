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
import { purchaseApi, SupplierOption } from '@/lib/api';
import { useTenant } from '@/hooks/use-tenant';
import { ArrowLeft, Loader2, ShoppingCart } from 'lucide-react';

/**
 * 新建采购订单（PC 代录入）
 *
 * 正常来路是采购申请审核 → 拆单分配供应商自动生成；但急料、换供应商重下、以及
 * 申请单还没走完流程就要先落订单的场景，PC 需要能直接建。此页调用后端已有的
 * POST /api/purchase/orders，建出来仍是待审核(0)，后续
 * 审核 → 确认 → 供应商送货（送货单）链路不变。
 *
 * 不选「关联采购申请」：手工单与申请单绑上会让拆单/到货统计把两张单算成同一批需求。
 */
export default function PurchaseOrderCreatePage() {
  const router = useRouter();
  // 超管代录时要显式指定归属租户：物料/供应商都挂在具体租户下，单据落到默认租户 1
  // 就成了本租户列表里看不到的孤账（后端也会按供应商租户兜底，这里选了就以此为准）
  const { isAdmin, selectedTenantId, tenants } = useTenant();

  const [suppliers, setSuppliers] = useState<SupplierOption[]>([]);
  const [tenantId, setTenantId] = useState(selectedTenantId || 0);
  const [supplierId, setSupplierId] = useState(0);
  const [orderDate, setOrderDate] = useState('');
  const [expectedDate, setExpectedDate] = useState('');
  const [deliveryAddress, setDeliveryAddress] = useState('');
  const [contactPerson, setContactPerson] = useState('');
  const [contactPhone, setContactPhone] = useState('');
  const [paymentTerms, setPaymentTerms] = useState('');
  const [remark, setRemark] = useState('');
  const [lines, setLines] = useState<EditableLine[]>([]);

  const [submitting, setSubmitting] = useState(false);
  const [error, setError] = useState('');

  useEffect(() => {
    purchaseApi.suppliers.options().then(res => setSuppliers(res || [])).catch(() => {});
  }, []);

  // 选定租户后只给看该租户的供应商（非超管本来就只拉到自己租户的）
  const supplierChoices = tenantId ? suppliers.filter(s => !s.tenantId || s.tenantId === tenantId) : suppliers;

  /** date 输入值转后端 RFC3339（Go 侧 *time.Time，纯日期无法解析） */
  const toIso = (s: string) => (s ? `${s}T00:00:00+08:00` : undefined);

  const valid = lines.filter(l => l.qty > 0);
  const totalAmount = valid.reduce((s, l) => s + l.qty * (l.price || 0), 0);

  const handleSubmit = async () => {
    setError('');
    if (!supplierId) { setError('请选择供应商'); return; }
    if (isAdmin && !tenantId) { setError('请选择归属租户'); return; }
    if (!orderDate) { setError('请选择下单日期'); return; }
    if (valid.length === 0) { setError('请至少添加 1 项物料并填写采购数量'); return; }
    if (valid.some(l => !l.price)) { setError('请为每项物料填写单价（对账与入库成本按此计算）'); return; }
    const supplier = supplierChoices.find(s => s.id === supplierId);
    setSubmitting(true);
    try {
      const res = await purchaseApi.orders.create({
        tenantId: tenantId || undefined,
        supplierId,
        supplierName: supplier?.supplierName,
        orderDate: toIso(orderDate),
        expectedDeliveryDate: toIso(expectedDate),
        totalAmount,
        paymentTerms: paymentTerms.trim() || undefined,
        deliveryAddress: deliveryAddress.trim() || undefined,
        contactPerson: contactPerson.trim() || undefined,
        contactPhone: contactPhone.trim() || undefined,
        remark: remark.trim() || undefined,
        detailList: valid.map(l => ({
          materialId: l.materialId,
          materialName: l.materialName,
          specification: l.spec,
          unit: l.unit,
          orderQuantity: l.qty,
          unitPrice: l.price,
          unitWeight: l.unitWeight,
          // 总重按 单重×数量 落库，与后端拆单口径一致；物料没维护单重则留空
          totalWeight: l.unitWeight ? Number((l.unitWeight * l.qty).toFixed(4)) : undefined,
          remark: l.remark || undefined,
        })),
      });
      router.push(`/purchase/orders/${res.id}`);
    } catch (err: unknown) {
      setError((err as { message?: string })?.message || '创建失败');
    } finally {
      setSubmitting(false);
    }
  };

  return (
    <div className="space-y-6 animate-fade-in">
      <div className="flex items-center gap-3">
        <Link href="/purchase/orders" className="p-2 rounded-md text-grey-400 hover:text-primary hover:bg-primary-50 transition-colors" title="返回列表">
          <ArrowLeft size={18} />
        </Link>
        <div>
          <h2 className="text-h4 text-text-primary">新建采购订单</h2>
          <p className="text-body text-grey-400 mt-1">
            急料或需直接下单时由 PC 代录；提交后为待审核，
            <Link href="/purchase/orders" className="text-primary hover:underline mx-1">审核确认后供应商才开始送货</Link>
          </p>
        </div>
      </div>

      <Card>
        <CardContent>
          <div className="grid grid-cols-1 md:grid-cols-2 xl:grid-cols-4 gap-4">
            {isAdmin && (
              <Select label="所属租户" value={String(tenantId)}
                options={[{ label: '请选择租户', value: '0' }, ...tenants.filter(t => t.status === '0').map(t => ({ label: t.name, value: String(t.id) }))]}
                onChange={v => { const next = Number(v); setTenantId(next); setSupplierId(0); }} />
            )}
            <Select label="供应商" value={supplierId ? String(supplierId) : ''}
              options={[{ label: '请选择供应商', value: '' }, ...supplierChoices.map(s => ({ label: s.supplierName, value: String(s.id) }))]}
              onChange={v => setSupplierId(v ? Number(v) : 0)} />
            <DatePicker label="下单日期" value={orderDate} onChange={setOrderDate} />
            <DatePicker label="期望到货" value={expectedDate} onChange={setExpectedDate} />
            <Input label="结算方式" value={paymentTerms} onChange={e => setPaymentTerms(e.target.value)} placeholder="如 月结30天，选填" />
          </div>
          <div className="grid grid-cols-1 md:grid-cols-2 xl:grid-cols-4 gap-4 mt-4">
            <Input label="收货地址" value={deliveryAddress} onChange={e => setDeliveryAddress(e.target.value)} placeholder="选填" />
            <Input label="联系人" value={contactPerson} onChange={e => setContactPerson(e.target.value)} placeholder="选填" />
            <Input label="联系电话" value={contactPhone} onChange={e => setContactPhone(e.target.value)} placeholder="选填" />
            <Input label="备注" value={remark} onChange={e => setRemark(e.target.value)} placeholder="选填" />
          </div>
        </CardContent>
      </Card>

      <Card>
        <CardContent>
          <MaterialDetailEditor lines={lines} onChange={setLines} qtyLabel="采购数量" showPrice priceLabel="单价(元)"
            pickerHint="单价将对账与入库成本生效，必填；同一物料重复选择只更新已有行" />
          {valid.length > 0 ? (
            <p className="mt-3 text-caption text-grey-500">订单金额合计 <span className="font-medium text-text-primary">¥{totalAmount.toFixed(2)}</span></p>
          ) : null}
          {error ? <p className="mt-4 text-body text-error">{error}</p> : null}
          <div className="mt-5 flex justify-end gap-2">
            <Link href="/purchase/orders"><Button variant="outlined">取消</Button></Link>
            <Button onClick={handleSubmit} disabled={submitting} title="提交采购订单">
              {submitting ? <Loader2 size={16} className="mr-1 inline animate-spin" /> : <ShoppingCart size={16} className="mr-1" />}
              提交采购订单
            </Button>
          </div>
        </CardContent>
      </Card>
    </div>
  );
}
