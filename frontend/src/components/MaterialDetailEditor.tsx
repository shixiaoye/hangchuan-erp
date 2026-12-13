'use client';

import React, { useState, useEffect, useCallback } from 'react';
import { Modal } from '@/components/ui/Modal';
import { Button } from '@/components/ui/Button';
import { Input } from '@/components/ui/Input';
import { materialApi, MaterialRow } from '@/lib/api';
import { Plus, Trash2, Search, Loader2 } from 'lucide-react';

/**
 * 单据明细行（各单据共用形状）
 *
 * 数量统一叫 qty、单价统一叫 price，提交时由各页面映射回后端字段名
 * （领料 requiredQty / 送货 submitQty / 入库 quantity / 采购 purchaseQuantity），
 * 避免每个单据各写一套行类型。
 */
export interface EditableLine {
  materialId: number;
  materialNo?: string;
  materialName: string;
  spec?: string;
  unit?: string;
  unitWeight?: number;
  qty: number;
  price?: number;
  remark?: string;
  /** 补发场景：对应的原差异明细ID，重新选料时需原样带回去 */
  parentDetailId?: number;
}

interface Props {
  lines: EditableLine[];
  onChange: (lines: EditableLine[]) => void;
  /** 数量列表头（领料「领用数量」、入库「入库数量」…） */
  qtyLabel?: string;
  /** 是否显示单价列（采购/入库类单据需要计价） */
  showPrice?: boolean;
  priceLabel?: string;
  /** 选料弹窗额外提示，用来说明本单据的选料范围 */
  pickerHint?: string;
}

/** 选料弹窗：物料主数据搜索 + 多选，已选中的行回填数量而非重复追加 */
function MaterialPicker({
  open, onClose, onPick, existingIds, hint,
}: {
  open: boolean;
  onClose: () => void;
  onPick: (rows: MaterialRow[]) => void;
  existingIds: Set<number>;
  hint?: string;
}) {
  const [keyword, setKeyword] = useState('');
  const [rows, setRows] = useState<MaterialRow[]>([]);
  const [picked, setPicked] = useState<Set<number>>(new Set());
  const [loading, setLoading] = useState(false);

  const search = useCallback(async (kw: string) => {
    setLoading(true);
    try {
      const res = await materialApi.list({ pageNum: 1, pageSize: 30, keyword: kw || undefined });
      setRows(res.rows || []);
    } catch { setRows([]); } finally { setLoading(false); }
  }, []);

  useEffect(() => {
    // 弹窗每次打开都重新挂载（父级递增 key），因此只需拉一次首屏
    if (!open) return;
    // eslint-disable-next-line react-hooks/set-state-in-effect -- 开弹窗就要拉物料首屏，与本仓其余列表页取数写法一致
    search(keyword);
    // eslint-disable-next-line react-hooks/exhaustive-deps -- keyword 只在打开时取一次，后续搜索由输入框主动触发
  }, [open]);

  const toggle = (id: number) => {
    setPicked(prev => {
      const next = new Set(prev);
      if (next.has(id)) next.delete(id); else next.add(id);
      return next;
    });
  };

  const confirm = () => {
    onPick(rows.filter(r => picked.has(r.id)));
    onClose();
  };

  return (
    <Modal
      open={open}
      onClose={onClose}
      title="选择物料"
      width="max-w-3xl"
      footer={<>
        <Button variant="outlined" onClick={onClose}>取消</Button>
        <Button onClick={confirm} disabled={picked.size === 0} title="添加所选物料">
          添加所选{picked.size > 0 ? `（${picked.size}）` : ''}
        </Button>
      </>}
    >
      <div className="space-y-3">
        {hint && <p className="text-caption text-grey-400">{hint}</p>}
        <div className="flex items-end gap-2">
          <div className="flex-1">
            <Input placeholder="物料名称/编码/规格" value={keyword} onChange={e => setKeyword(e.target.value)}
              onKeyDown={e => e.key === 'Enter' && search(keyword)} />
          </div>
          <Button variant="outlined" onClick={() => search(keyword)} title="搜索"><Search size={16} className="mr-1" />搜索</Button>
        </div>
        <div className="border border-border-color rounded-lg overflow-hidden">
          <div className="max-h-80 overflow-y-auto">
            <table className="w-full text-sm">
              <thead className="sticky top-0 bg-grey-50">
                <tr className="text-left text-caption text-grey-400 border-b border-border-color">
                  <th className="py-2 px-3 w-10">选择</th>
                  <th className="py-2 px-3">物料编码</th>
                  <th className="py-2 px-3">物料名称</th>
                  <th className="py-2 px-3">规格</th>
                  <th className="py-2 px-3">单位</th>
                  <th className="py-2 px-3 text-right">库存</th>
                </tr>
              </thead>
              <tbody>
                {loading ? (
                  <tr><td colSpan={6} className="py-8 text-center"><Loader2 size={16} className="inline animate-spin text-grey-400" /></td></tr>
                ) : rows.length === 0 ? (
                  <tr><td colSpan={6} className="py-8 text-center text-grey-400">未找到物料，请换个关键字</td></tr>
                ) : rows.map(m => {
                  // 已在明细里的物料允许再次勾选（勾选后只更新这一行，不会重复成两行）
                  const added = existingIds.has(m.id);
                  return (
                    <tr key={m.id} className="border-b border-grey-50 hover:bg-hover-color transition-colors">
                      <td className="py-2 px-3">
                        <input type="checkbox" className="accent-primary w-4 h-4" checked={picked.has(m.id)} onChange={() => toggle(m.id)} />
                      </td>
                      <td className="py-2 px-3 text-grey-500">{m.materialCode || '-'}</td>
                      <td className="py-2 px-3 text-text-primary font-medium">
                        {m.materialName}
                        {added && <span className="ml-2 text-caption text-primary">已在明细</span>}
                      </td>
                      <td className="py-2 px-3 text-grey-500">{m.specification || '-'}</td>
                      <td className="py-2 px-3 text-grey-500">{m.unit || '-'}</td>
                      <td className="py-2 px-3 text-right text-grey-500">{m.stock ?? '-'}</td>
                    </tr>
                  );
                })}
              </tbody>
            </table>
          </div>
        </div>
      </div>
    </Modal>
  );
}

/**
 * 物料明细多行编辑器（PC 代录各单据共用）
 *
 * PC 定位是「不装 APP 也能把单据录完」，而领料/入库/送货/采购四类单据的明细
 * 结构几乎一致，故抽成一个组件，避免每页各写一遍选料与行编辑逻辑。
 * 物料编码、名称、规格、单位、单重都从物料主数据带出，录单人只填数量（和单价）。
 */
export function MaterialDetailEditor({
  lines, onChange, qtyLabel = '数量', showPrice = false, priceLabel = '单价', pickerHint,
}: Props) {
  const [pickerOpen, setPickerOpen] = useState(false);
  // 选料弹窗靠重新挂载来清空上次的搜索词与勾选（避免在 effect 里重置 state）
  const [pickerKey, setPickerKey] = useState(0);

  const patch = (index: number, data: Partial<EditableLine>) => {
    onChange(lines.map((l, i) => (i === index ? { ...l, ...data } : l)));
  };

  const remove = (index: number) => onChange(lines.filter((_, i) => i !== index));

  // 选料：同物料合并到已有行（后端不去重，重复行会重复加库存/重复计价）
  const handlePick = (picked: MaterialRow[]) => {
    if (picked.length === 0) return;
    const next = [...lines];
    picked.forEach(m => {
      const spec = m.specification || '';
      const idx = next.findIndex(l => l.materialId === m.id && (l.spec || '') === spec);
      const line: EditableLine = {
        materialId: m.id,
        materialNo: m.materialCode,
        materialName: m.materialName,
        spec,
        unit: m.unit,
        unitWeight: next[idx]?.unitWeight,
        qty: idx >= 0 ? next[idx].qty : 0,
        price: idx >= 0 ? next[idx].price : undefined,
        remark: idx >= 0 ? next[idx].remark : undefined,
        parentDetailId: idx >= 0 ? next[idx].parentDetailId : undefined,
      };
      if (idx >= 0) next[idx] = line; else next.push(line);
    });
    onChange(next);
  };

  const totalQty = lines.reduce((s, l) => s + (l.qty || 0), 0);
  const totalAmount = lines.reduce((s, l) => s + (l.qty || 0) * (l.price || 0), 0);

  return (
    <div>
      <div className="flex items-center justify-between mb-3">
        <h3 className="text-body font-medium text-text-primary">
          物料明细
          <span className="ml-2 text-caption text-grey-400">{lines.length} 项</span>
        </h3>
        <Button size="sm" variant="outlined" onClick={() => { setPickerKey(k => k + 1); setPickerOpen(true); }} title="从物料主数据选择">
          <Plus size={14} className="mr-1" />添加物料
        </Button>
      </div>

      {lines.length === 0 ? (
        <div className="py-10 text-center border border-dashed border-border-color rounded-lg text-body text-grey-400">
          尚未添加物料，点右上角「添加物料」从物料主数据选择
        </div>
      ) : (
        <div className="overflow-x-auto">
          <table className="w-full text-sm">
            <thead>
              <tr className="text-left text-caption text-grey-400 border-b border-border-color">
                <th className="py-2 pr-3">物料编码</th>
                <th className="py-2 pr-3">物料名称</th>
                <th className="py-2 pr-3">规格</th>
                <th className="py-2 pr-3">单位</th>
                <th className="py-2 pr-3 w-28 text-right">{qtyLabel}</th>
                {showPrice && <th className="py-2 pr-3 w-28 text-right">{priceLabel}</th>}
                <th className="py-2 pr-3 w-32">备注</th>
                <th className="py-2 w-10" />
              </tr>
            </thead>
            <tbody>
              {lines.map((l, i) => (
                <tr key={`${l.materialId}-${i}`} className="border-b border-grey-50">
                  <td className="py-2 pr-3 text-grey-500">{l.materialNo || '-'}</td>
                  <td className="py-2 pr-3 text-text-primary font-medium max-w-[200px] truncate">{l.materialName}</td>
                  <td className="py-2 pr-3 text-grey-500">{l.spec || '-'}</td>
                  <td className="py-2 pr-3 text-grey-500">{l.unit || '-'}</td>
                  <td className="py-2 pr-3 text-right">
                    <input type="number" min={0} step="0.01" className="w-24 px-2 py-1 text-right text-body rounded-md border border-grey-200 focus:border-primary focus:outline-none"
                      value={l.qty || ''} placeholder="0" onChange={e => patch(i, { qty: Number(e.target.value) })} />
                  </td>
                  {showPrice && (
                    <td className="py-2 pr-3 text-right">
                      <input type="number" min={0} step="0.01" className="w-24 px-2 py-1 text-right text-body rounded-md border border-grey-200 focus:border-primary focus:outline-none"
                        value={l.price ?? ''} placeholder="0.00" onChange={e => patch(i, { price: Number(e.target.value) })} />
                    </td>
                  )}
                  <td className="py-2 pr-3">
                    <input className="w-full px-2 py-1 text-body rounded-md border border-grey-200 focus:border-primary focus:outline-none"
                      value={l.remark || ''} placeholder="选填" onChange={e => patch(i, { remark: e.target.value })} />
                  </td>
                  <td className="py-2 text-center">
                    <button onClick={() => remove(i)} className="p-1.5 rounded-md text-grey-400 hover:text-error hover:bg-error-50 transition-colors" title="删除该行">
                      <Trash2 size={14} />
                    </button>
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      )}

      {lines.length > 0 && (
        <div className="mt-3 px-4 py-3 rounded-xl bg-grey-50 text-caption text-grey-500">
          合计数量 <span className="font-medium text-text-primary">{totalQty}</span>
          {showPrice && <>，合计金额 <span className="font-medium text-text-primary">¥{totalAmount.toFixed(2)}</span></>}
        </div>
      )}

      <MaterialPicker key={pickerKey} open={pickerOpen} onClose={() => setPickerOpen(false)} onPick={handlePick}
        existingIds={new Set(lines.map(l => l.materialId))} hint={pickerHint} />
    </div>
  );
}
