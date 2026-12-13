'use client';

import React, { useState, useEffect } from 'react';
import { useParams } from 'next/navigation';
import Link from 'next/link';
import { Card, CardContent } from '@/components/ui/Card';
import { Button } from '@/components/ui/Button';
import { Input } from '@/components/ui/Input';
import { Select } from '@/components/ui/Select';
import { Checkbox } from '@/components/ui/Checkbox';
import { Modal } from '@/components/ui/Modal';
import { Drawer } from '@/components/ui/Drawer';
import { purchaseApi, PurchaseRequest, SplitPreviewData, SupplierOption, SplitResult } from '@/lib/api';
import { formatDate } from '@/lib/utils';
import { useBackHref } from '@/hooks/use-list-url-sync';
import { usePermission } from '@/hooks/usePermission';
import { ArrowLeft, Loader2, Split, UserCog, CheckCircle2, XCircle, AlertTriangle, Send, BadgeCheck } from 'lucide-react';

/** 申请状态映射（0待审核 1已审核 2已驳回 3已转单） */
const REQUEST_STATUS: Record<string, { label: string; cls: string }> = {
  '0': { label: '待审核', cls: 'bg-warning-50 text-warning' },
  '1': { label: '已审核', cls: 'bg-primary-50 text-primary' },
  '2': { label: '已驳回', cls: 'bg-error-50 text-error' },
  '3': { label: '已转单', cls: 'bg-success-50 text-success' },
};

/** 申请来源映射（1自动生成 2手动申请；历史数据默认按自动生成展示） */
const REQUEST_SOURCE: Record<string, string> = {
  '1': '自动生成',
  '2': '手动申请',
};

export default function PurchaseRequestDetailPage() {
  // 审核与拆单都属采购审核岗动作，共用一个权限串
  const { can } = usePermission();
  const params = useParams<{ id: string }>();
  const id = Number(params.id);
  // 返回列表时携带进入时的分页/筛选参数
  const backHref = useBackHref('/purchase/requests');
  const [detail, setDetail] = useState<PurchaseRequest | null>(null);
  const [loading, setLoading] = useState(true);
  const [preview, setPreview] = useState<SplitPreviewData | null>(null);
  const [previewLoading, setPreviewLoading] = useState(false);
  const [splitting, setSplitting] = useState(false);
  const [splitResult, setSplitResult] = useState<SplitResult | null>(null);
  const [error, setError] = useState('');
  // 审核
  const [reviewTarget, setReviewTarget] = useState<'approve' | 'reject' | null>(null);
  const [reviewRemark, setReviewRemark] = useState('');
  const [reviewing, setReviewing] = useState(false);
  // 人工分配
  const [suppliers, setSuppliers] = useState<SupplierOption[]>([]);
  const [manualOpen, setManualOpen] = useState(false);
  const [manualAssign, setManualAssign] = useState<Record<number, string>>({});
  const [manualError, setManualError] = useState('');
  // 批量分配（未分配明细多时一键全部/勾选指定供应商）
  const [batchSupplier, setBatchSupplier] = useState('');
  const [selectedManual, setSelectedManual] = useState<Set<number>>(new Set());

  const loadDetail = async () => {
    try {
      const res = await purchaseApi.requests.get(id);
      setDetail(res);
    } catch { /* ignore */ } finally {
      setLoading(false);
    }
  };

  useEffect(() => {
    let ignore = false;
    (async () => {
      try {
        const res = await purchaseApi.requests.get(id);
        if (!ignore) setDetail(res);
      } catch { /* ignore */ } finally {
        if (!ignore) setLoading(false);
      }
    })();
    return () => { ignore = true; };
  }, [id]);

  useEffect(() => {
    purchaseApi.suppliers.options().then(setSuppliers).catch(() => setSuppliers([]));
  }, []);

  const loadPreview = async () => {
    setPreviewLoading(true);
    setError('');
    try {
      const res = await purchaseApi.requests.splitPreview(id);
      setPreview(res);
      const initial: Record<number, string> = {};
      res.unassigned.forEach(it => { initial[it.itemId] = ''; });
      setManualAssign(initial);
    } catch (err: unknown) {
      setError((err as { message?: string })?.message || '拆单预览失败');
      setPreview(null);
    } finally {
      setPreviewLoading(false);
    }
  };

  /** 一键自动拆单：按首选供应商生成订单并下发 */
  const handleSplit = async () => {
    setSplitting(true);
    setError('');
    try {
      const res = await purchaseApi.requests.split(id);
      setSplitResult(res);
      setPreview(null);
      await loadDetail();
    } catch (err: unknown) {
      setError((err as { message?: string })?.message || '拆单失败');
    } finally {
      setSplitting(false);
    }
  };

  const handleReview = async () => {
    if (!reviewTarget) return;
    setReviewing(true);
    setError('');
    try {
      await purchaseApi.requests.approve(id, reviewTarget === 'approve' ? '1' : '2', reviewRemark);
      setReviewTarget(null);
      setReviewRemark('');
      await loadDetail();
    } catch (err: unknown) {
      setError((err as { message?: string })?.message || '操作失败');
    } finally {
      setReviewing(false);
    }
  };

  /** 人工分配：为未分配明细指定供应商后执行 */
  const supplierOptions = suppliers.map(s => ({ label: `${s.supplierName}${s.contactPerson ? `（${s.contactPerson}）` : ''}`, value: String(s.id) }));

  /** 批量指定：应用到勾选的明细 */
  const applyBatchToSelected = () => {
    if (!batchSupplier || selectedManual.size === 0) return;
    setManualAssign(prev => {
      const next = { ...prev };
      selectedManual.forEach(id => { next[id] = batchSupplier; });
      return next;
    });
    setSelectedManual(new Set());
  };

  /** 批量指定：应用到全部未分配明细 */
  const applyBatchToAll = () => {
    if (!batchSupplier) return;
    setManualAssign(prev => {
      const next = { ...prev };
      (preview?.unassigned || []).forEach(it => { next[it.itemId] = batchSupplier; });
      return next;
    });
    setSelectedManual(new Set());
  };

  const toggleManual = (itemId: number) => {
    setSelectedManual(prev => {
      const next = new Set(prev);
      if (next.has(itemId)) next.delete(itemId); else next.add(itemId);
      return next;
    });
  };

  const unassignedItems = preview?.unassigned || [];
  const allManualSelected = unassignedItems.length > 0 && unassignedItems.every(it => selectedManual.has(it.itemId));

  const handleManualSplit = async () => {
    const assignments: { supplierId: number; itemIds: number[] }[] = [];
    const bySupplier = new Map<string, number[]>();
    for (const it of preview?.unassigned || []) {
      const sid = manualAssign[it.itemId];
      if (!sid) continue;
      const ids = bySupplier.get(sid) || [];
      ids.push(it.itemId);
      bySupplier.set(sid, ids);
    }
    if (bySupplier.size === 0) {
      setManualError('请至少为一条明细选择供应商');
      return;
    }
    bySupplier.forEach((itemIds, supplierId) => {
      assignments.push({ supplierId: Number(supplierId), itemIds });
    });
    setSplitting(true);
    setManualError('');
    try {
      const res = await purchaseApi.requests.splitManual(id, assignments);
      setSplitResult(res);
      setManualOpen(false);
      setPreview(null);
      await loadDetail();
    } catch (err: unknown) {
      setManualError((err as { message?: string })?.message || '分配失败');
    } finally {
      setSplitting(false);
    }
  };

  if (loading) {
    return <div className="py-20 text-center text-body text-grey-400">加载中...</div>;
  }
  if (!detail) {
    return <div className="py-20 text-center text-body text-grey-400">申请单不存在</div>;
  }

  const st = REQUEST_STATUS[detail.status] || { label: detail.status, cls: 'bg-grey-100 text-grey-600' };
  const canReview = can('purchase:request:review');
  const hasUnassigned = (preview?.unassignedCount || 0) > 0;

  return (
    <div className="space-y-6 animate-fade-in">
      <div className="flex items-center justify-between">
        <div className="flex items-center gap-3">
          <Link href={backHref} className="p-2 rounded-md text-grey-400 hover:text-primary hover:bg-primary-50 transition-colors" title="返 回列表">
            <ArrowLeft size={18} />
          </Link>
          <div>
            <h2 className="text-h4 text-text-primary flex items-center gap-2">
              {detail.requestNo}
              <span className={`inline-flex items-center px-2 py-0.5 rounded-full text-caption font-medium ${st.cls}`}>{st.label}</span>
            </h2>
            <p className="text-body text-grey-400 mt-1">采购申请详情 · 审核通过后可一键拆单自动下发供应商</p>
          </div>
        </div>
        <div className="flex gap-2">
          {detail.status === '0' && canReview && (
            <>
              <Button variant="success" title="审核通过" onClick={() => { setReviewTarget('approve'); setReviewRemark(''); setError(''); }}>
                <CheckCircle2 size={16} className="mr-1" />审核通过
              </Button>
              <Button variant="error" title="驳回" onClick={() => { setReviewTarget('reject'); setReviewRemark(''); setError(''); }}>
                <XCircle size={16} className="mr-1" />驳回
              </Button>
            </>
          )}
          {detail.status === '1' && canReview && (
            <Button onClick={loadPreview} disabled={previewLoading} title="按首选供应商拆单预览">
              {previewLoading ? <Loader2 size={16} className="mr-1 animate-spin" /> : <Split size={16} className="mr-1" />}拆单预览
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
              <p className="text-caption text-grey-400 mb-1">申请人</p>
              <p className="text-body text-text-primary">{detail.applicantName || '-'}</p>
            </div>
            <div>
              <p className="text-caption text-grey-400 mb-1">来源</p>
              <p className="text-body text-text-primary">{REQUEST_SOURCE[detail.requestType] || '自动生成'}</p>
            </div>
            <div>
              <p className="text-caption text-grey-400 mb-1">申请日期</p>
              <p className="text-body text-text-primary">{detail.applicationDate ? formatDate(detail.applicationDate, 'date') : '-'}</p>
            </div>
            <div>
              <p className="text-caption text-grey-400 mb-1">生产单号</p>
              <p className="text-body text-text-primary">{detail.productionOrderNo || '-'}</p>
            </div>
            <div>
              <p className="text-caption text-grey-400 mb-1">BOM 单号</p>
              <p className="text-body text-text-primary">{detail.bomNo || '-'}</p>
            </div>
            <div>
              <p className="text-caption text-grey-400 mb-1">明细 / 数量</p>
              <p className="text-body text-text-primary">{detail.totalItems} 项 / {detail.totalQuantity} 件</p>
            </div>
            <div>
              <p className="text-caption text-grey-400 mb-1">预估金额</p>
              <p className="text-body text-text-primary font-medium">{detail.estimatedAmount ? `¥${detail.estimatedAmount.toLocaleString()}` : '-'}</p>
            </div>
            <div>
              <p className="text-caption text-grey-400 mb-1">审核人</p>
              <p className="text-body text-text-primary">{detail.reviewerName || '-'}</p>
            </div>
            <div>
              <p className="text-caption text-grey-400 mb-1">优先级</p>
              <p className="text-body text-text-primary">{detail.priority === '1' ? '紧急' : detail.priority === '2' ? '重要' : '一般'}</p>
            </div>
          </div>
          {detail.remark && (
            <div className="mt-4 pt-4 border-t border-border-color">
              <p className="text-caption text-grey-400 mb-1">备注</p>
              <p className="text-body text-text-primary">{detail.remark}</p>
            </div>
          )}
        </CardContent>
      </Card>

      {/* 拆单预览 */}
      {preview && (
        <Card>
          <CardContent>
            <div className="flex items-center justify-between mb-4">
              <div>
                <h3 className="text-body font-medium text-text-primary flex items-center gap-2">
                  <BadgeCheck size={16} className="text-success" />拆单预览
                </h3>
                <p className="text-caption text-grey-400 mt-0.5">
                  将生成 {preview.groupCount} 张采购订单（按首选供应商分组），未分配 {preview.unassignedCount} 条
                </p>
              </div>
              <div className="flex gap-2">
                <Button variant="outlined" size="sm" title="关闭预览" onClick={() => setPreview(null)}>关闭</Button>
                {hasUnassigned && (
                  <Button variant="warning" size="sm" title="为未分配明细指定供应商" onClick={() => { setManualOpen(true); setManualError(''); setSelectedManual(new Set()); setBatchSupplier(''); }}>
                    <UserCog size={14} className="mr-1" />分配未分配明细
                  </Button>
                )}
                <Button variant="success" size="sm" title="一键自动拆单并下发供应商" onClick={handleSplit} disabled={splitting}>
                  {splitting ? <Loader2 size={14} className="mr-1 animate-spin" /> : <Send size={14} className="mr-1" />}一键拆单下发
                </Button>
              </div>
            </div>

            {/* 分组订单 */}
            {preview.groups.map(g => (
              <div key={g.supplierId} className="mb-4 rounded-lg border border-border-color overflow-hidden">
                <div className="flex flex-wrap items-center justify-between gap-2 px-4 py-3 bg-hover-color">
                  <div>
                    <p className="text-body font-medium text-text-primary">{g.supplierName}</p>
                    <p className="text-caption text-grey-400">{g.itemCount} 项物料 · 交期 {g.leadTime > 0 ? `${g.leadTime} 天` : '默认'}</p>
                  </div>
                  <p className="text-body text-text-primary font-medium">¥{g.totalAmount.toLocaleString()}</p>
                </div>
                <table className="w-full">
                  <thead>
                    <tr className="border-b border-border-color bg-grey-50">
                      <th className="text-left py-2 px-4 text-caption font-medium text-grey-400">物料</th>
                      <th className="text-left py-2 px-4 text-caption font-medium text-grey-400">规格</th>
                      <th className="text-left py-2 px-4 text-caption font-medium text-grey-400">数量</th>
                      <th className="text-left py-2 px-4 text-caption font-medium text-grey-400">单价</th>
                      <th className="text-left py-2 px-4 text-caption font-medium text-grey-400">金额</th>
                    </tr>
                  </thead>
                  <tbody>
                    {g.items.map(it => (
                      <tr key={it.itemId} className="border-b border-border-color">
                        <td className="py-2 px-4 text-body text-text-primary">
                          <p className="font-medium">{it.materialName}</p>
                          {it.materialCode && <p className="text-caption text-grey-400">{it.materialCode}</p>}
                        </td>
                        <td className="py-2 px-4 text-body text-grey-500">{it.specification || '-'}</td>
                        <td className="py-2 px-4 text-body text-grey-500">{it.requiredQuantity} {it.unit || ''}</td>
                        <td className="py-2 px-4 text-body text-grey-500">¥{it.unitPrice}</td>
                        <td className="py-2 px-4 text-body text-text-primary">¥{it.amount.toLocaleString()}</td>
                      </tr>
                    ))}
                  </tbody>
                </table>
              </div>
            ))}

            {/* 未分配明细 */}
            {hasUnassigned && (
              <div className="rounded-lg border border-warning-200 bg-warning-50 overflow-hidden">
                <div className="flex items-center gap-2 px-4 py-3">
                  <AlertTriangle size={16} className="text-warning" />
                  <p className="text-body font-medium text-warning">未分配明细（{preview.unassigned.length} 条）— 这些物料暂无供应商配置，请手动指定供应商或先维护物料-供应商映射</p>
                </div>
                <table className="w-full bg-white">
                  <thead>
                    <tr className="border-b border-border-color">
                      <th className="text-left py-2 px-4 text-caption font-medium text-grey-400">物料</th>
                      <th className="text-left py-2 px-4 text-caption font-medium text-grey-400">规格</th>
                      <th className="text-left py-2 px-4 text-caption font-medium text-grey-400">数量</th>
                      <th className="text-left py-2 px-4 text-caption font-medium text-grey-400">预估单价</th>
                    </tr>
                  </thead>
                  <tbody>
                    {preview.unassigned.map(it => (
                      <tr key={it.itemId} className="border-b border-border-color">
                        <td className="py-2 px-4 text-body text-text-primary">
                          <p className="font-medium">{it.materialName}</p>
                          {it.materialCode && <p className="text-caption text-grey-400">{it.materialCode}</p>}
                        </td>
                        <td className="py-2 px-4 text-body text-grey-500">{it.specification || '-'}</td>
                        <td className="py-2 px-4 text-body text-grey-500">{it.requiredQuantity} {it.unit || ''}</td>
                        <td className="py-2 px-4 text-body text-grey-500">¥{it.unitPrice || '-'}</td>
                      </tr>
                    ))}
                  </tbody>
                </table>
              </div>
            )}
          </CardContent>
        </Card>
      )}

      {/* 申请明细 */}
      <Card>
        <CardContent>
          <h3 className="text-body font-medium text-text-primary mb-4">申请明细（{detail.detailList?.length || 0}）</h3>
          <div className="overflow-x-auto">
            <table className="w-full">
              <thead>
                <tr className="border-b border-border-color">
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">物料</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">规格</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">数量</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">预估单价</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">预估金额</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">实际单价</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">供应商</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">状态</th>
                </tr>
              </thead>
              <tbody>
                {!detail.detailList || detail.detailList.length === 0 ? (
                  <tr><td colSpan={8} className="py-8 text-center text-body text-grey-400">暂无明细</td></tr>
                ) : detail.detailList.map(it => (
                  <tr key={it.id} className="border-b border-border-color hover:bg-hover-color transition-colors">
                    <td className="py-3 px-3 text-body text-text-primary">
                      <p className="font-medium">{it.materialName}</p>
                      {it.materialCode && <p className="text-caption text-grey-400">{it.materialCode}</p>}
                    </td>
                    <td className="py-3 px-3 text-body text-grey-500">{it.specification || '-'}</td>
                    <td className="py-3 px-3 text-body text-grey-500">{it.requiredQuantity} {it.unit || ''}</td>
                    <td className="py-3 px-3 text-body text-grey-500">{it.estimatedPrice ? `¥${it.estimatedPrice}` : '-'}</td>
                    <td className="py-3 px-3 text-body text-grey-500">{it.estimatedAmount ? `¥${it.estimatedAmount.toLocaleString()}` : '-'}</td>
                    <td className="py-3 px-3 text-body text-grey-500">{it.actualPrice ? `¥${it.actualPrice}` : '-'}</td>
                    <td className="py-3 px-3 text-body text-grey-500">{it.suggestedSupplier || '-'}</td>
                    <td className="py-3 px-3">
                      {it.status === '1' ? (
                        <span className="inline-flex items-center px-2 py-0.5 rounded-full text-caption font-medium bg-success-50 text-success">已转单</span>
                      ) : (
                        <span className="inline-flex items-center px-2 py-0.5 rounded-full text-caption font-medium bg-grey-100 text-grey-600">待分配</span>
                      )}
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        </CardContent>
      </Card>

      {/* 审核 */}
      <Modal
        open={reviewTarget !== null}
        onClose={() => setReviewTarget(null)}
        title={reviewTarget === 'approve' ? '审核通过' : '审核驳回'}
        width="max-w-sm"
        footer={<>
          <Button variant="outlined" title="取消" onClick={() => setReviewTarget(null)}>取消</Button>
          <Button variant={reviewTarget === 'reject' ? 'error' : 'success'} title="确认" onClick={handleReview} disabled={reviewing}>
            {reviewing && <Loader2 size={16} className="mr-1 animate-spin" />}确认
          </Button>
        </>}
      >
        <div className="space-y-3">
          <p className="text-body text-text-primary">
            {reviewTarget === 'approve'
              ? '审核通过后即可一键拆单，系统将按物料首选供应商自动生成采购订单并下发。'
              : '驳回后申请单回到「已驳回」状态。'}
          </p>
          <Input label="审核意见" placeholder="选填" value={reviewRemark} onChange={e => setReviewRemark(e.target.value)} />
          {error && <div className="px-3 py-2 rounded-md bg-error-50 text-error text-body">{error}</div>}
        </div>
      </Modal>

      {/* 人工分配未分配明细抽屉 */}
      <Drawer
        open={manualOpen}
        onClose={() => setManualOpen(false)}
        title="人工分配未分配明细"
        width="max-w-2xl"
        footer={<>
          <Button variant="outlined" title="取消" onClick={() => setManualOpen(false)}>取消</Button>
          <Button variant="success" title="按分配生成订单并下发" onClick={handleManualSplit} disabled={splitting}>
            {splitting ? <Loader2 size={16} className="mr-1 animate-spin" /> : <Send size={16} className="mr-1" />}生成订单下发
          </Button>
        </>}
      >
        <div className="space-y-3">
          <p className="text-body text-grey-500">
            共 {unassignedItems.length} 条未分配明细。可先批量指定供应商（应用到全部 / 勾选后应用到勾选），再对个别明细下拉微调，系统按供应商分组生成采购订单并自动下发。
          </p>
          {/* 批量工具栏 */}
          <div className="flex flex-wrap items-end gap-2 p-3 rounded-lg bg-primary-50">
            <div className="w-56">
              <Select label="批量指定供应商" placeholder="选择供应商" value={batchSupplier} options={supplierOptions} onChange={setBatchSupplier} />
            </div>
            <Button variant="outlined" size="sm" disabled={!batchSupplier || selectedManual.size === 0} onClick={applyBatchToSelected} title="将勾选的明细指定为该供应商">
              应用到勾选{selectedManual.size > 0 ? `（${selectedManual.size}）` : ''}
            </Button>
            <Button variant="outlined" size="sm" disabled={!batchSupplier} onClick={applyBatchToAll} title="将所有未分配明细一次性指定为该供应商">
              应用到全部（{unassignedItems.length}）
            </Button>
          </div>
          {manualError && <div className="px-3 py-2 rounded-md bg-error-50 text-error text-body">{manualError}</div>}
          <div className="overflow-x-auto">
            <table className="w-full">
              <thead>
                <tr className="border-b border-border-color">
                  <th className="py-2 px-3 w-10">
                    <Checkbox
                      checked={allManualSelected}
                      onChange={(c: boolean) => { setSelectedManual(c ? new Set(unassignedItems.map(it => it.itemId)) : new Set()); }}
                      disabled={unassignedItems.length === 0}
                    />
                  </th>
                  <th className="text-left py-2 px-3 text-caption font-medium text-grey-400">物料</th>
                  <th className="text-left py-2 px-3 text-caption font-medium text-grey-400">规格</th>
                  <th className="text-left py-2 px-3 text-caption font-medium text-grey-400">数量</th>
                  <th className="text-left py-2 px-3 text-caption font-medium text-grey-400 w-56">指定供应商</th>
                </tr>
              </thead>
              <tbody>
                {unassignedItems.map(it => (
                  <tr key={it.itemId} className="border-b border-border-color">
                    <td className="py-2 px-3">
                      <Checkbox checked={selectedManual.has(it.itemId)} onChange={() => toggleManual(it.itemId)} />
                    </td>
                    <td className="py-2 px-3 text-body text-text-primary">
                      <p className="font-medium">{it.materialName}</p>
                      {it.materialCode && <p className="text-caption text-grey-400">{it.materialCode}</p>}
                    </td>
                    <td className="py-2 px-3 text-body text-grey-500">{it.specification || '-'}</td>
                    <td className="py-2 px-3 text-body text-grey-500">{it.requiredQuantity} {it.unit || ''}</td>
                    <td className="py-2 px-3">
                      <Select
                        value={manualAssign[it.itemId] || ''}
                        options={[{ label: '请选择供应商', value: '' }, ...supplierOptions]}
                        onChange={v => setManualAssign(prev => ({ ...prev, [it.itemId]: v }))}
                      />
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        </div>
      </Drawer>

      {/* 拆单成功 */}
      <Modal
        open={splitResult !== null}
        onClose={() => setSplitResult(null)}
        title="拆单成功，订单已下发供应商"
        width="max-w-sm"
        footer={<>
          <Button variant="outlined" title="继续处理申请" onClick={() => setSplitResult(null)}>关闭</Button>
          <Link href="/purchase/orders"><Button title="查看采购订单">查看采购订单</Button></Link>
        </>}
      >
        <div className="space-y-3">
          <p className="text-body text-text-primary">
            已生成 <span className="text-success font-medium">{splitResult?.orderCount}</span> 张采购订单，状态为「已审核」，供应商端立即可见接单。
          </p>
          <div className="flex flex-wrap gap-2">
            {(splitResult?.orders || []).map(no => (
              <span key={no} className="inline-flex items-center px-2.5 py-1 rounded-md bg-primary-50 text-primary text-caption font-medium">{no}</span>
            ))}
          </div>
          <p className="text-body text-grey-500">供应商确认后订单进入执行中，到货后由仓库端完成入库，全程无需采购人工干预。</p>
        </div>
      </Modal>
    </div>
  );
}
