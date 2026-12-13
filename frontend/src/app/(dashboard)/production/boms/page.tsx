'use client';

import React, { useState, useEffect, useMemo } from 'react';
import { Card, CardContent } from '@/components/ui/Card';
import { Button } from '@/components/ui/Button';
import { Input } from '@/components/ui/Input';
import { Select } from '@/components/ui/Select';
import { Modal } from '@/components/ui/Modal';
import { Drawer } from '@/components/ui/Drawer';
import { Tooltip } from '@/components/ui/Tooltip';
import { Checkbox } from '@/components/ui/Checkbox';
import { productionApi, warehouseApi, BomListData, BomDetailData, BomStockValidateResult, WarehouseRow } from '@/lib/api';
import { formatDate, cn } from '@/lib/utils';
import { useTenant } from '@/hooks/use-tenant';
import { usePermission } from '@/hooks/usePermission';
import {
  Search, RotateCw, Eye, Loader2,
  Upload, Boxes, PackagePlus, ClipboardList, Printer,
} from 'lucide-react';
import Link from 'next/link';
import { BomImportDrawer } from '@/components/production/BomImportDrawer';
import { BomPrintSheet } from '@/components/production/BomPrintSheet';
import { PrintDoc } from '@/components/PrintDoc';

/** BOM 状态映射（0草稿 1待审核 2已生效 3已驳回；导入即生效，审核流程已取消） */
const BOM_STATUS: Record<string, { label: string; cls: string }> = {
  '0': { label: '草稿', cls: 'bg-grey-100 text-grey-600' },
  '1': { label: '待审核', cls: 'bg-warning-50 text-warning' },
  '2': { label: '已生效', cls: 'bg-success-50 text-success' },
  '3': { label: '已驳回', cls: 'bg-error-50 text-error' },
};

export default function BomListPage() {
  const [boms, setBoms] = useState<BomListData[]>([]);
  const [loading, setLoading] = useState(false);
  const [searchValue, setSearchValue] = useState('');
  const [searchStatus, setSearchStatus] = useState('');
  const [refreshKey, setRefreshKey] = useState(0);
  // 勾选（打印 + 批量生成采购申请共用）：勾选本身不限制状态，草稿清单也能打印；
  // 批量生成申请时再按「已生效 + 生效份」过滤，避免重复采购。
  const [selectedIds, setSelectedIds] = useState<Set<number>>(new Set());
  const [printDocs, setPrintDocs] = useState<BomListData[]>([]);
  const [printing, setPrinting] = useState(false);
  // 租户：S 顶栏筛选 + 列表租户列
  const { isAdmin, selectedTenantId, tenantParams, TenantHeader, tenantCell } = useTenant();
  // 按钮权限：导入、库存预检、生成采购申请、生成领料单各自独立
  const { can } = usePermission();
  const canImport = can('production:bom:import');
  const canGenerate = can('purchase:shortage:generate');
  const canRequisition = can('production:order:requisition');
  // 批量生成采购申请：与单条预检同一个后端能力，只是粒度不同，故单独一个权限位
  const canBatchPurchase = can('production:bom:batchPurchase');
  // 明细
  const [detailBom, setDetailBom] = useState<BomListData | null>(null);
  const [detailLoading, setDetailLoading] = useState(false);
  const [details, setDetails] = useState<BomDetailData[]>([]);
  const [detailTab, setDetailTab] = useState<'component' | 'material'>('component');
  // Excel 导入（上传/预检/确认状态由 BomImportDrawer 内部维护）
  const [importOpen, setImportOpen] = useState(false);
  // 原料库存预检
  const [stockBom, setStockBom] = useState<BomListData | null>(null);
  const [stockResult, setStockResult] = useState<BomStockValidateResult | null>(null);
  const [stockLoading, setStockLoading] = useState(false);
  const [stockGenerating, setStockGenerating] = useState(false);
  const [stockMsg, setStockMsg] = useState<{ type: 'success' | 'error'; text: string } | null>(null);

  useEffect(() => {
    let ignore = false;
    (async () => {
      setLoading(true);
      try {
        const params: Record<string, unknown> = {};
        if (searchValue) params.searchValue = searchValue;
        if (searchStatus) params.status = searchStatus;
        tenantParams(params);
        const res = await productionApi.boms.list(params);
        if (!ignore) {
          setBoms(res || []);
          // 搜索/筛选/刷新后原勾选项可能已不在列表，清空避免打印到不可见清单
          setSelectedIds(new Set());
        }
      } catch { /* ignore */ } finally {
        if (!ignore) setLoading(false);
      }
    })();
    return () => { ignore = true; };
  }, [searchValue, searchStatus, selectedTenantId, refreshKey]);

  const handleSearch = () => setRefreshKey(k => k + 1);
  const handleReset = () => { setSearchValue(''); setSearchStatus(''); setRefreshKey(k => k + 1); };

  // 明细按类型拆分：构件（detail_type=1，旧数据为空） / 原料（detail_type=2）
  const compDetails = details.filter(d => d.detailType !== '2');
  const matDetails = details.filter(d => d.detailType === '2');

  const openDetail = async (bom: BomListData) => {
    setDetailBom(bom);
    setDetails([]);
    setDetailLoading(true);
    setDetailTab('component');
    try {
      const res = await productionApi.boms.get(bom.id);
      setDetailBom(res);
      setDetails(res.details || []);
    } catch { /* ignore */ } finally {
      setDetailLoading(false);
    }
  };

  // ---------- 原料库存预检（全仓汇总口径，仅提示不扣减） ----------

  const openStockCheck = async (bom: BomListData) => {
    setStockBom(bom);
    setStockResult(null);
    setStockMsg(null);
    setStockLoading(true);
    try {
      const res = await productionApi.boms.stockValidate(bom.id);
      setStockResult(res);
    } catch { /* ignore */ } finally {
      setStockLoading(false);
    }
  };

  const handleStockGenerate = async () => {
    if (!stockBom || !stockResult || stockResult.sufficient) return;
    setStockGenerating(true);
    setStockMsg(null);
    try {
      const res = await productionApi.boms.stockGenerate(stockBom.id);
      if (res.isExisting && res.requestId) {
        setStockMsg({ type: 'success', text: `该 BOM 已存在采购申请单 ${res.requestNo}，可直接前往审核` });
        setStockResult(prev => prev ? { ...prev, generated: { requestId: res.requestId!, requestNo: res.requestNo } } : prev);
      } else if (res.requestId) {
        setStockMsg({ type: 'success', text: `采购申请单 ${res.requestNo} 已生成，可直接前往审核` });
        setStockResult(prev => prev ? { ...prev, generated: { requestId: res.requestId!, requestNo: res.requestNo } } : prev);
      } else {
        setStockMsg({ type: 'error', text: '库存已充足，无需生成采购申请单' });
      }
    } catch (err: unknown) {
      setStockMsg({ type: 'error', text: (err as { message?: string })?.message || '生成采购申请失败' });
    } finally {
      setStockGenerating(false);
    }
  };

  // ---------- 批量生成采购申请（多张清单一次生成，每张各一张申请）----------
  // 只允许勾「已生效 + 生效份」：草稿/待审清单的量还没定稿，冗余份会让同一订单
  // 生成两张申请（后端只按 bom_id 去重，不按订单去重）= 重复采购。
  const [batchOpen, setBatchOpen] = useState(false);
  const [batchPriority, setBatchPriority] = useState('2');
  const [batchSubmitting, setBatchSubmitting] = useState(false);
  const [batchResult, setBatchResult] = useState<{ created: number; existing: number; sufficient: number; failed: number } | null>(null);
  const [batchError, setBatchError] = useState('');

  const batchableBoms = useMemo(
    () => boms.filter(b => b.status === '2' && b.isEffective !== false),
    [boms]
  );
  // 搜索/翻页后原选中项可能已不在当前列表：以可勾选集为准回筛，避免提交不可选项
  const selectedBatchable = useMemo(
    () => batchableBoms.filter(b => selectedIds.has(b.id)),
    [batchableBoms, selectedIds]
  );
  const allSelected = boms.length > 0 && boms.every(b => selectedIds.has(b.id));

  const toggleSelect = (id: number) => {
    setSelectedIds(prev => {
      const next = new Set(prev);
      if (next.has(id)) next.delete(id); else next.add(id);
      return next;
    });
  };

  const toggleSelectAll = (checked: boolean) => {
    setSelectedIds(checked ? new Set(boms.map(b => b.id)) : new Set());
  };

  // ---------- 打印（A4 单据）----------

  /** 打印前逐张拉详情：列表接口不带明细，单据需要构件/原料行 */
  const handlePrint = async (ids: number[]) => {
    if (!ids.length || printing) return;
    setPrinting(true);
    try {
      const docs = await Promise.all(ids.map(id => productionApi.boms.get(id)));
      setPrintDocs(docs);
    } catch (err: unknown) {
      alert((err as { message?: string })?.message || '获取BOM清单失败');
    } finally {
      setPrinting(false);
    }
  };

  const handlePrintSelected = () => {
    handlePrint(boms.filter(b => selectedIds.has(b.id)).map(b => b.id));
  };

  // 打印层渲染完成后调起打印；关闭打印窗口时清理，避免下次进入页面误打印
  React.useEffect(() => {
    if (!printDocs.length) return;
    const timer = setTimeout(() => window.print(), 120);
    return () => clearTimeout(timer);
  }, [printDocs]);

  React.useEffect(() => {
    const clear = () => setPrintDocs([]);
    window.addEventListener('afterprint', clear);
    return () => window.removeEventListener('afterprint', clear);
  }, []);

  const openBatch = () => {
    setBatchPriority('2');
    setBatchResult(null);
    setBatchError('');
    setBatchOpen(true);
  };

  const handleBatchGenerate = async () => {
    if (selectedBatchable.length === 0 || batchSubmitting) return;
    // 后端逐张串查库存，单次上限 100；在前端先卡住比提交后吃一个 400 好读
    if (selectedBatchable.length > 100) {
      setBatchError(`单次最多提交 100 张，当前选中 ${selectedBatchable.length} 张，请分批生成`);
      return;
    }
    setBatchSubmitting(true);
    setBatchError('');
    try {
      const res = await productionApi.boms.stockGenerateBatch(selectedBatchable.map(b => b.id), batchPriority);
      setBatchResult({
        created: res?.createdCount ?? 0,
        existing: res?.existingCount ?? 0,
        sufficient: res?.sufficientCount ?? 0,
        failed: res?.failedCount ?? 0,
      });
      setSelectedIds(new Set());
      setRefreshKey(k => k + 1);
    } catch (err: unknown) {
      setBatchError((err as { message?: string })?.message || '批量生成采购申请失败');
    } finally {
      setBatchSubmitting(false);
    }
  };

  // ---------- 按提料单生成领料单（PC 代工人提料）----------
  // 生产端工人可能只领任务不上报，而原料库存只有「领料单被确认拣料」才扣减。
  // 库存不扣减 = 可用量长期虚高 = 预检判“充足” = 该采的不采（漏采、生产断料）。
  const [reqBom, setReqBom] = useState<BomListData | null>(null);
  const [reqWarehouses, setReqWarehouses] = useState<WarehouseRow[]>([]);
  const [reqWhId, setReqWhId] = useState('');
  const [reqExisting, setReqExisting] = useState<string[]>([]);
  const [reqSubmitting, setReqSubmitting] = useState(false);
  const [reqResult, setReqResult] = useState<{ no: string; items: number; shortage: number; requestId: number } | null>(null);
  const [reqError, setReqError] = useState('');

  const openGenerateRequisition = async (bom: BomListData) => {
    setReqBom(bom);
    setReqWhId('');
    setReqResult(null);
    setReqError('');
    setReqExisting([]);
    try {
      const [whRes, existRes] = await Promise.all([
        warehouseApi.warehouses.list().catch(() => [] as WarehouseRow[]),
        // 同订单已有待审核领料单时提醒，避免重复点击产生多张可被重复拣料的单
        warehouseApi.requisitions.list({ pageNum: 1, pageSize: 20, keyword: bom.productionOrderNo, status: '0' })
          .catch(() => null),
      ]);
      setReqWarehouses(whRes || []);
      const rows = (existRes?.rows ?? []) as { requisitionNo?: string; productionOrderNo?: string }[];
      setReqExisting(rows.filter(r => r.productionOrderNo === bom.productionOrderNo)
        .map(r => r.requisitionNo || '').filter(Boolean));
    } catch { /* ignore */ }
  };

  const handleGenerateRequisition = async () => {
    if (!reqBom || !reqWhId || reqSubmitting) return;
    setReqSubmitting(true);
    setReqError('');
    try {
      const res = await productionApi.boms.generateRequisition(reqBom.productionOrderId, Number(reqWhId));
      setReqResult({ no: res.requisitionNo, items: res.totalItems, shortage: res.shortageCount, requestId: res.purchaseRequestId || 0 });
    } catch (err: unknown) {
      setReqError((err as { message?: string })?.message || '生成领料单失败');
    } finally {
      setReqSubmitting(false);
    }
  };

  const statusOptions = [
    { label: '全部', value: '' },
    { label: '已生效', value: '2' },
  ];

  return (
    <div className="space-y-6 animate-fade-in">
      <div className="flex items-center justify-between">
        <div>
          <h2 className="text-h4 text-text-primary">BOM 清单</h2>
          <p className="text-body text-grey-400 mt-1">Excel 导入后自动生效，可直接用于提料生产；同一订单只保留一份生效清单</p>
        </div>
        <div className="flex items-center gap-2">
          {canBatchPurchase && (
            <Button
              variant="outlined"
              onClick={openBatch}
              disabled={selectedBatchable.length === 0}
              title={selectedBatchable.length ? `为勾选的 ${selectedBatchable.length} 张清单逐个生成采购申请` : '请先勾选已生效且为生效份的 BOM 清单'}
            >
              <PackagePlus size={16} className="mr-1" />批量生成申请{selectedBatchable.length > 0 && `(${selectedBatchable.length})`}
            </Button>
          )}
          {canImport && (
            <Button onClick={() => setImportOpen(true)} title="上传拆图软件导出的构件清单与提料单，自动生成 BOM">
              <Upload size={16} className="mr-1" />导入 BOM
            </Button>
          )}
        </div>
      </div>

      {/* 搜索区 */}
      <Card>
        <CardContent>
          <div className="flex flex-wrap items-end gap-4">
            <div className="w-64">
              <Input label="关键字" placeholder="BOM编号/订单号/订单名称/技术员" value={searchValue} onChange={e => setSearchValue(e.target.value)} onKeyDown={e => e.key === 'Enter' && handleSearch()} />
            </div>
            <div className="w-36">
              <Select label="状态" value={searchStatus} options={statusOptions} onChange={setSearchStatus} />
            </div>
            <div className="flex gap-2">
              <Button variant="outlined" onClick={handleSearch} title="搜索BOM清单"><Search size={16} className="mr-1" />搜索</Button>
              <Button variant="text" onClick={handleReset} title="重置搜索条件"><RotateCw size={16} className="mr-1" />重置</Button>
            </div>
          </div>
        </CardContent>
      </Card>

      {/* BOM 列表 */}
      <Card>
        <CardContent>
          <div className="mb-3 flex flex-wrap items-center justify-between gap-3">
            <p className="text-caption text-grey-400">勾选清单可一次打印多张（每张单独一页），也可点击行末打印图标单张打印</p>
            <div className="flex items-center gap-2">
              {selectedIds.size > 0 && <span className="text-caption text-grey-400">已选 {selectedIds.size} 张</span>}
              <Button size="sm" variant="outlined" disabled={selectedIds.size === 0 || printing} loading={printing} onClick={handlePrintSelected} title="打印勾选的 BOM 清单">
                {!printing && <Printer size={14} className="mr-1" />}打印选中
              </Button>
            </div>
          </div>
          <div className="overflow-x-auto">
            <table className="w-full">
              <thead>
                <tr className="border-b border-border-color">
                  <th className="text-left py-3 px-3 w-10">
                    <Checkbox checked={allSelected} onChange={toggleSelectAll} disabled={boms.length === 0} />
                  </th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">BOM编号</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">生产订单</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase" title="同一订单只有一份清单参与装车与预检；多份说明重复导入">清单份数</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">技术员</th>
                  {TenantHeader}
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">明细数</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase" title="构件理论总重（kg），不含原料行">总重量</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">状态</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase" title="导入 BOM 时的操作人">导入人</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">创建时间</th>
                  <th className="text-center py-3 px-3 text-caption font-medium text-grey-400 uppercase">操作</th>
                </tr>
              </thead>
              <tbody>
                {loading ? (
                  <tr><td colSpan={isAdmin ? 12 : 11} className="py-12 text-center text-body text-grey-400">加载中...</td></tr>
                ) : boms.length === 0 ? (
                  <tr><td colSpan={isAdmin ? 12 : 11} className="py-12 text-center text-body text-grey-400">暂无数据</td></tr>
                ) : boms.map(bom => {
                  const st = BOM_STATUS[bom.status] || { label: bom.status, cls: 'bg-grey-100 text-grey-600' };
                  return (
                    <tr key={bom.id} className="border-b border-border-color hover:bg-hover-color transition-colors">
                      <td className="py-3 px-3">
                        <Checkbox checked={selectedIds.has(bom.id)} onChange={() => toggleSelect(bom.id)} />
                      </td>
                      <td className="py-3 px-3">
                        <button
                          type="button"
                          onClick={() => openDetail(bom)}
                          title="查看 BOM 明细"
                          className="text-body text-primary font-medium hover:underline"
                        >{bom.bomNo || '-'}</button>
                      </td>
                      <td className="py-3 px-3">
                        <p className="text-body text-grey-500">{bom.productionOrderNo || '-'}</p>
                        {bom.productionOrderName && (
                          <p className="text-caption text-grey-400 mt-0.5">{bom.productionOrderName}</p>
                        )}
                      </td>
                      <td className="py-3 px-3">
                        {(bom.bomCountInOrder ?? 0) > 1 ? (
                          <span
                            title={`该订单共 ${bom.bomCountInOrder} 份清单（重复导入会使构件数与理论总重翻倍），装车与预检只认生效份`}
                            className={cn('inline-flex items-center px-2 py-0.5 rounded-full text-caption font-medium whitespace-nowrap',
                              bom.isEffective ? 'bg-warning-50 text-warning' : 'bg-grey-100 text-grey-400')}
                          >{bom.isEffective ? `生效·共${bom.bomCountInOrder}份` : `冗余·共${bom.bomCountInOrder}份`}</span>
                        ) : bom.isEffective ? (
                          <span className="text-caption text-grey-400">唯一生效</span>
                        ) : (
                          <span className="text-caption text-grey-300">-</span>
                        )}
                      </td>
                      <td className="py-3 px-3 text-body text-grey-500">{bom.technicianDisplayName || bom.technicianName || '-'}</td>
                      {tenantCell(bom.tenantId)}
                      <td className="py-3 px-3 text-body text-grey-500">{bom.totalItems}</td>
                      <td className="py-3 px-3 text-body text-grey-500">{bom.totalWeight ? `${bom.totalWeight.toLocaleString()} kg` : '-'}</td>
                      <td className="py-3 px-3">
                        <span className={`inline-flex items-center px-2 py-0.5 rounded-full text-caption font-medium ${st.cls}`}>{st.label}</span>
                      </td>
                      <td className="py-3 px-3 text-body text-grey-500">{bom.reviewerName || '-'}</td>
                      <td className="py-3 px-3 text-body text-grey-500 text-sm">{bom.createTime ? formatDate(bom.createTime) : '-'}</td>
                      <td className="py-3 px-3">
                        <div className="flex items-center justify-center gap-1 flex-wrap">
                          {canGenerate && <Tooltip content="原料库存预检"><button onClick={() => openStockCheck(bom)} className="p-1.5 rounded-md text-grey-400 hover:text-warning hover:bg-warning-50 transition-colors"><Boxes size={15} /></button></Tooltip>}
                          {canRequisition && bom.status === '2' && bom.isEffective !== false && (
                            <Tooltip content="按提料单生成领料单（工人不上报时由 PC 代提料，会扣减原料库存并写入缺料池）">
                              <button onClick={() => openGenerateRequisition(bom)} className="p-1.5 rounded-md text-grey-400 hover:text-primary hover:bg-primary-50 transition-colors"><ClipboardList size={15} /></button>
                            </Tooltip>
                          )}
                          <Tooltip content="打印清单"><button onClick={() => handlePrint([bom.id])} disabled={printing} className="p-1.5 rounded-md text-grey-400 hover:text-primary hover:bg-primary-50 transition-colors disabled:opacity-40"><Printer size={15} /></button></Tooltip>
                          <Tooltip content="查看明细"><button onClick={() => openDetail(bom)} className="p-1.5 rounded-md text-grey-400 hover:text-info hover:bg-info-50 transition-colors"><Eye size={15} /></button></Tooltip>
                        </div>
                      </td>
                    </tr>
                  );
                })}
              </tbody>
            </table>
          </div>
        </CardContent>
      </Card>

      {/* Excel 导入抽屉（BOM 清单页：下拉选订单） */}
      <BomImportDrawer
        open={importOpen}
        onClose={() => setImportOpen(false)}
        tenantId={selectedTenantId}
        onImported={() => setRefreshKey(k => k + 1)}
      />

      {/* 原料库存预检 Drawer（全仓汇总口径：需求 vs 可用库存，缺口可一键生成采购申请） */}
      <Drawer
        open={stockBom !== null}
        onClose={() => setStockBom(null)}
        title={`原料库存预检 - ${stockBom?.bomNo || ''}`}
        width="max-w-3xl"
        footer={
          stockLoading ? (
            <Button variant="outlined" title="关闭" onClick={() => setStockBom(null)}>关闭</Button>
          ) : stockResult ? (
            <>
              {stockResult.generated ? (
                <Link href={`/purchase/requests/${stockResult.generated.requestId}`}><Button title="查看采购申请">查看采购申请</Button></Link>
              ) : stockResult.insufficientCount > 0 ? (
                <Button onClick={handleStockGenerate} disabled={stockGenerating} title="将全部缺口物料生成采购申请单（草稿待审核）">
                  {stockGenerating ? <Loader2 size={16} className="mr-1 animate-spin" /> : <PackagePlus size={16} className="mr-1" />}
                  生成采购申请
                </Button>
              ) : (
                <Button variant="outlined" title="关闭" onClick={() => setStockBom(null)}>关闭</Button>
              )}
            </>
          ) : (
            <Button variant="outlined" title="关闭" onClick={() => setStockBom(null)}>关闭</Button>
          )
        }
      >
        {stockLoading ? (
          <div className="py-12 text-center text-body text-grey-400">
            <Loader2 size={24} className="inline animate-spin mr-2" />正在汇总全仓库存...
          </div>
        ) : stockResult ? (
          <div className="flex-1 min-h-0 flex flex-col gap-4">
            {/* 统计卡 */}
            <div className="grid grid-cols-3 gap-3 shrink-0">
              <div className="px-3 py-2.5 rounded-lg bg-grey-100">
                <p className="text-caption text-grey-400">原料项数</p>
                <p className="text-h3 font-bold text-text-primary">{stockResult.totalItems} 项</p>
              </div>
              <div className={`px-3 py-2.5 rounded-lg ${stockResult.insufficientCount > 0 ? 'bg-error-50' : 'bg-success-50'}`}>
                <p className="text-caption text-grey-400">库存不足</p>
                <p className={`text-h3 font-bold ${stockResult.insufficientCount > 0 ? 'text-error' : 'text-success'}`}>{stockResult.insufficientCount} 项</p>
              </div>
              <div className="px-3 py-2.5 rounded-lg bg-grey-100">
                <p className="text-caption text-grey-400">结论</p>
                <p className={`text-h3 font-bold ${stockResult.sufficient ? 'text-success' : 'text-warning'}`}>{stockResult.sufficient ? '库存充足' : '存在缺口'}</p>
              </div>
            </div>
            {/* 明细表 */}
            <div className="flex-1 min-h-0 overflow-y-auto border border-border-color rounded-lg">
              <table className="w-full">
                <thead className="sticky top-0 bg-white">
                  <tr className="border-b border-border-color">
                    <th className="text-left py-2.5 px-3 text-caption font-medium text-grey-400 uppercase">物料</th>
                    <th className="text-left py-2.5 px-3 text-caption font-medium text-grey-400 uppercase">规格</th>
                    <th className="text-left py-2.5 px-3 text-caption font-medium text-grey-400 uppercase">需求</th>
                    <th className="text-left py-2.5 px-3 text-caption font-medium text-grey-400 uppercase">可用库存</th>
                    <th className="text-left py-2.5 px-3 text-caption font-medium text-grey-400 uppercase">缺口</th>
                    <th className="text-left py-2.5 px-3 text-caption font-medium text-grey-400 uppercase">状态</th>
                  </tr>
                </thead>
                <tbody>
                  {stockResult.details.length === 0 ? (
                    <tr><td colSpan={6} className="py-8 text-center text-body text-grey-400">该 BOM 无原料明细（detail_type=2），或尚未导入提料单文件</td></tr>
                  ) : stockResult.details.map((it, idx) => (
                    <tr key={idx} className={`border-b border-border-color ${it.stockSufficient ? '' : 'bg-error-50/40'}`}>
                      <td className="py-2.5 px-3 text-body text-text-primary">
                        <p className="font-medium">{it.materialName || '-'}</p>
                        {it.materialCode && <p className="text-caption text-grey-400">{it.materialCode}</p>}
                      </td>
                      <td className="py-2.5 px-3 text-body text-grey-500">{it.specification || '-'}</td>
                      <td className="py-2.5 px-3 text-body text-grey-500">{it.requiredQuantity} {it.unit || ''}</td>
                      <td className="py-2.5 px-3 text-body text-grey-500">{it.currentStock} {it.unit || ''}</td>
                      <td className="py-2.5 px-3 text-body">
                        {it.stockSufficient ? <span className="text-grey-300">-</span> : <span className="text-error font-medium">{it.shortageQuantity} {it.unit || ''}</span>}
                      </td>
                      <td className="py-2.5 px-3">
                        <span className={`inline-flex items-center px-2 py-0.5 rounded-full text-caption font-medium ${it.stockSufficient ? 'bg-success-50 text-success' : 'bg-error-50 text-error'}`}>
                          {it.stockSufficient ? '充足' : '缺料'}
                        </span>
                      </td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
            <p className="text-caption text-grey-400 shrink-0">
              注：库存为全仓可用库存汇总（乐观口径，仅提示不扣减）；实际领料以提料单按仓库校验为准。
              缺口物料生成采购申请后，在「采购 → 采购申请」审核，再一键拆单下发供应商。
            </p>
            {stockMsg && (
              <div className={`px-3 py-2 rounded-md text-body shrink-0 ${stockMsg.type === 'success' ? 'bg-success-50 text-success' : 'bg-error-50 text-error'}`}>{stockMsg.text}</div>
            )}
          </div>
        ) : (
          <div className="py-12 text-center text-body text-grey-400">预检失败，请重试</div>
        )}
      </Drawer>

      {/* 按提料单生成领料单 Drawer（工人不上报时由 PC 代提料：领料单确认后扣减原料库存） */}
      <Drawer
        open={reqBom !== null}
        onClose={() => setReqBom(null)}
        title={`按提料单生成领料单 - ${reqBom?.bomNo || ''}`}
        width="max-w-xl"
        footer={
          reqResult ? (
            <>
              <Button variant="outlined" title="关闭" onClick={() => setReqBom(null)}>关闭</Button>
              <Link href="/warehouse/requisitions"><Button title="前往领料单审核">去领料单审核</Button></Link>
            </>
          ) : (
            <>
              <Button variant="outlined" title="取消" onClick={() => setReqBom(null)}>取消</Button>
              <Button onClick={handleGenerateRequisition} disabled={!reqWhId || reqSubmitting} title="按该清单的原料行汇总生成一张待审核领料单">
                {reqSubmitting ? <Loader2 size={16} className="mr-1 animate-spin" /> : <ClipboardList size={16} className="mr-1" />}
                生成领料单
              </Button>
            </>
          )
        }
      >
        {reqBom && (
          <div className="space-y-4">
            <p className="text-body text-grey-500">
              订单 {reqBom.productionOrderNo || '-'}。已生效清单的原料行（提料单）将汇总为一张待审核领料单，
              仓库管理员在「仓库 → 领料单」审核并确认拣料后，原料库存才会真实扣减。
            </p>
            {reqExisting.length > 0 && (
              <div className="px-3 py-2 rounded-md bg-warning-50 text-warning text-body">
                该订单已有 {reqExisting.length} 张待审核领料单（{reqExisting.join('、')}），再生成会出现重复领料，请先确认旧单是否在处理。
              </div>
            )}
            {reqResult ? (
              <div className="space-y-2">
                <div className="px-3 py-2.5 rounded-lg bg-success-50 text-success text-body">
                  领料单 {reqResult.no} 已生成（{reqResult.items} 项物料）
                </div>
                {reqResult.shortage > 0 ? (
                  <p className="text-body text-grey-500">
                    其中 {reqResult.shortage} 项库存不足，已写入缺料池
                    {reqResult.requestId ? `并生成采购申请草稿（#${reqResult.requestId}）` : ''}，请到「采购 → 缺料池 / 采购申请」审核。
                  </p>
                ) : (
                  <p className="text-body text-grey-500">全部物料库存充足，本次无需采购。</p>
                )}
              </div>
            ) : (
              <div>
                <label className="block mb-1.5 text-body font-medium text-text-primary">领料仓库</label>
                {reqWarehouses.length === 0 ? (
                  <p className="text-body text-grey-400">暂无可用仓库</p>
                ) : (
                  <div className="grid grid-cols-2 gap-2">
                    {reqWarehouses.map(w => {
                      const selected = reqWhId === String(w.id);
                      return (
                        <button
                          key={w.id}
                          type="button"
                          onClick={() => setReqWhId(String(w.id))}
                          className={cn(
                            'flex items-start gap-2.5 px-3 py-2.5 rounded-md border text-body text-left transition-colors',
                            selected
                              ? 'border-primary bg-primary-50 text-primary font-medium'
                              : 'border-input-border text-text-primary hover:border-primary hover:bg-primary-50/50'
                          )}
                        >
                          <span className={cn(
                            'mt-1 h-4 w-4 shrink-0 rounded-full border flex items-center justify-center',
                            selected ? 'border-primary' : 'border-grey-300'
                          )}>
                            {selected && <span className="h-2 w-2 rounded-full bg-primary" />}
                          </span>
                          <span className="min-w-0">
                            <span className="block truncate">{w.whName}</span>
                            {w.whCode && <span className="block text-caption text-grey-400">{w.whCode}</span>}
                          </span>
                        </button>
                      );
                    })}
                  </div>
                )}
                {reqWarehouses.length > 0 && (
                  <p className="mt-2 text-caption text-grey-400">共 {reqWarehouses.length} 个仓库，生成后由该仓库管理员审核拣料。</p>
                )}
              </div>
            )}
            {reqError && <div className="px-3 py-2 rounded-md bg-error-50 text-error text-body">{reqError}</div>}
          </div>
        )}
      </Drawer>

      {/* 批量生成采购申请 Modal（每张已审核清单各生成一张申请草稿，缺口行写进申请明细） */}
      <Modal
        open={batchOpen}
        onClose={() => !batchSubmitting && setBatchOpen(false)}
        title="批量生成采购申请"
        width="max-w-lg"
        footer={batchResult ? (
          <>
            <Button variant="outlined" title="关闭" onClick={() => setBatchOpen(false)}>关闭</Button>
            <Link href="/purchase/requests"><Button title="前往采购申请审核">去采购申请审核</Button></Link>
          </>
        ) : (
          <>
            <Button variant="outlined" title="取消" onClick={() => setBatchOpen(false)} disabled={batchSubmitting}>取消</Button>
            <Button onClick={handleBatchGenerate} disabled={selectedBatchable.length === 0 || batchSubmitting} title="逐张校验库存并生成采购申请单（草稿）">
              {batchSubmitting ? <Loader2 size={16} className="mr-1 animate-spin" /> : <PackagePlus size={16} className="mr-1" />}
              确认生成({selectedBatchable.length})
            </Button>
          </>
        )}
      >
        {batchResult ? (
          <div className="space-y-3">
            <div className="px-3 py-2.5 rounded-lg bg-success-50 text-success text-body">
              {batchResult.created > 0
                ? `新增 ${batchResult.created} 张采购申请单（草稿，待审核）`
                : '本次没有新增采购申请单'}
            </div>
            {/* 跳过的张数逐条给理由：只说“回执数少于勾选数”等于让用户自己猜 */}
            {(batchResult.existing > 0 || batchResult.sufficient > 0 || batchResult.failed > 0) && (
              <ul className="text-body text-grey-500 space-y-1">
                {batchResult.existing > 0 && <li>· {batchResult.existing} 张早已存在采购申请，未重复生成</li>}
                {batchResult.sufficient > 0 && <li>· {batchResult.sufficient} 张全仓库存充足，无需采购</li>}
                {batchResult.failed > 0 && <li>· {batchResult.failed} 张未处理（清单不存在或无权访问，请分页重试）</li>}
              </ul>
            )}
            <p className="text-body text-grey-500">
              请在「采购 → 采购申请」逐张审核并拆单下发供应商。
            </p>
          </div>
        ) : (
          <div className="space-y-4">
            <p className="text-body text-grey-500">
              将为以下 {selectedBatchable.length} 张清单逐张比对全仓可用库存，并按缺口各生成一张采购申请草稿（不是合并成一张）。
            </p>
            <div className="max-h-48 overflow-y-auto border border-border-color rounded-lg divide-y divide-border-color">
              {selectedBatchable.map(b => (
                <div key={b.id} className="px-3 py-2 text-body">
                  <span className="text-primary font-medium">{b.bomNo || `#${b.id}`}</span>
                  <span className="text-grey-400 ml-2">{b.productionOrderNo || '-'}</span>
                  <span className="text-grey-400 ml-2">{b.totalItems} 项明细</span>
                </div>
              ))}
            </div>
            <Select
              label="优先级"
              value={batchPriority}
              options={[{ label: '一般', value: '0' }, { label: '紧急', value: '1' }, { label: '重要', value: '2' }]}
              onChange={setBatchPriority}
            />
            {batchError && <div className="px-3 py-2 rounded-md bg-error-50 text-error text-body">{batchError}</div>}
          </div>
        )}
      </Modal>

      {/* 明细 Drawer（构件 / 原料 Tab 切换，半屏） */}
      <Drawer
        open={detailBom !== null}
        onClose={() => setDetailBom(null)}
        title={`BOM 明细 - ${detailBom?.bomNo || ''}`}
        width="max-w-4xl"
        footer={
          <Button
            variant="outlined"
            onClick={() => detailBom && setPrintDocs([detailBom])}
            disabled={detailLoading || printing}
            title="打印当前 BOM 清单（A4）"
          >
            <Printer size={16} className="mr-1" />打印
          </Button>
        }
      >
        {detailLoading ? (
          <div className="py-12 text-center text-body text-grey-400">加载中...</div>
        ) : (
          <div className="flex-1 min-h-0 flex flex-col space-y-6">
            {detailBom && (
              <div className="grid grid-cols-2 sm:grid-cols-4 gap-3">
                {([
                  ['生产订单', detailBom.productionOrderNo],
                  // 名称统一取生产订单名称，不再展示 Excel 导入的工程名称
                  ['生产订单名称', detailBom.productionOrderName],
                  ['来源文件', detailBom.sourceFiles],
                  ['技术员', detailBom.technicianDisplayName || detailBom.technicianName],
                ] as [string, string | undefined][]).map(([label, value]) => (
                  <div key={label}>
                    <p className="text-caption text-grey-400 mb-0.5">{label}</p>
                    <p className="text-body text-text-primary">{value || '-'}</p>
                  </div>
                ))}
              </div>
            )}
            {/* 构件/原料 Tab */}
            <div className="flex gap-2 border-b border-border-color pb-2">
              <button
                type="button"
                onClick={() => setDetailTab('component')}
                className={cn('px-3 py-1.5 rounded-md text-body transition-colors', detailTab === 'component' ? 'bg-primary-50 text-primary font-medium' : 'text-grey-500 hover:text-primary')}
              >构件（{compDetails.length}）</button>
              <button
                type="button"
                onClick={() => setDetailTab('material')}
                className={cn('px-3 py-1.5 rounded-md text-body transition-colors', detailTab === 'material' ? 'bg-primary-50 text-primary font-medium' : 'text-grey-500 hover:text-primary')}
              >原料（{matDetails.length}）</button>
            </div>
            <div className="flex-1 min-h-0 overflow-x-auto overflow-y-auto">
              {detailTab === 'component' ? (
                <table className="w-full">
                  <thead className="sticky top-0 bg-white">
                    <tr className="border-b border-border-color">
                      <th className="text-left py-2.5 px-3 text-caption font-medium text-grey-400 uppercase">构件编号</th>
                      <th className="text-left py-2.5 px-3 text-caption font-medium text-grey-400 uppercase">规格</th>
                      <th className="text-left py-2.5 px-3 text-caption font-medium text-grey-400 uppercase">材质</th>
                      <th className="text-left py-2.5 px-3 text-caption font-medium text-grey-400 uppercase">长度</th>
                      <th className="text-left py-2.5 px-3 text-caption font-medium text-grey-400 uppercase">数量</th>
                      <th className="text-left py-2.5 px-3 text-caption font-medium text-grey-400 uppercase">单重</th>
                      <th className="text-left py-2.5 px-3 text-caption font-medium text-grey-400 uppercase">总重</th>
                    </tr>
                  </thead>
                  <tbody>
                    {compDetails.length === 0 ? (
                      <tr><td colSpan={7} className="py-8 text-center text-body text-grey-400">暂无构件</td></tr>
                    ) : compDetails.map(d => (
                      <tr key={d.id} className="border-b border-border-color">
                        <td className="py-2.5 px-3 text-body text-primary">{d.materialCode || '-'}</td>
                        <td className="py-2.5 px-3 text-body text-grey-500">{d.specification || '-'}</td>
                        <td className="py-2.5 px-3 text-body text-grey-500">{d.materialType || '-'}</td>
                        <td className="py-2.5 px-3 text-body text-grey-500">{d.length || '-'}</td>
                        <td className="py-2.5 px-3 text-body text-grey-500">{d.requiredQuantity} {d.unit || ''}</td>
                        <td className="py-2.5 px-3 text-body text-grey-500">{d.unitWeight || '-'}</td>
                        <td className="py-2.5 px-3 text-body text-grey-500">{d.totalWeight || '-'}</td>
                      </tr>
                    ))}
                  </tbody>
                </table>
              ) : (
                <table className="w-full">
                  <thead className="sticky top-0 bg-white">
                    <tr className="border-b border-border-color">
                      <th className="text-left py-2.5 px-3 text-caption font-medium text-grey-400 uppercase">物料编码</th>
                      <th className="text-left py-2.5 px-3 text-caption font-medium text-grey-400 uppercase">名称</th>
                      <th className="text-left py-2.5 px-3 text-caption font-medium text-grey-400 uppercase">规格</th>
                      <th className="text-left py-2.5 px-3 text-caption font-medium text-grey-400 uppercase">材质</th>
                      <th className="text-left py-2.5 px-3 text-caption font-medium text-grey-400 uppercase">数量</th>
                      <th className="text-left py-2.5 px-3 text-caption font-medium text-grey-400 uppercase">总重</th>
                      <th className="text-left py-2.5 px-3 text-caption font-medium text-grey-400 uppercase">备注</th>
                    </tr>
                  </thead>
                  <tbody>
                    {matDetails.length === 0 ? (
                      <tr><td colSpan={7} className="py-8 text-center text-body text-grey-400">暂无原料（旧版 BOM 明细默认归入构件）</td></tr>
                    ) : matDetails.map(d => (
                      <tr key={d.id} className="border-b border-border-color">
                        <td className="py-2.5 px-3 text-body text-primary">{d.materialCode || '-'}</td>
                        <td className="py-2.5 px-3 text-body text-text-primary">{d.productName || '-'}</td>
                        <td className="py-2.5 px-3 text-body text-grey-500">{d.specification || '-'}</td>
                        <td className="py-2.5 px-3 text-body text-grey-500">{d.materialType || '-'}</td>
                        <td className="py-2.5 px-3 text-body text-grey-500">{d.requiredQuantity} {d.unit || ''}</td>
                        <td className="py-2.5 px-3 text-body text-grey-500">{d.totalWeight || '-'}</td>
                        <td className="py-2.5 px-3 text-body text-grey-500">{d.remark || '-'}</td>
                      </tr>
                    ))}
                  </tbody>
                </table>
              )}
            </div>
          </div>
        )}
      </Drawer>

      {/* A4 打印层：Portal 到 body，打印时只输出单据 */}
      {printDocs.length > 0 && (
        <PrintDoc>
          {printDocs.map((doc, idx) => (
            <div className="print-sheet" key={doc.id}>
              <BomPrintSheet bom={doc} index={idx + 1} total={printDocs.length} />
            </div>
          ))}
        </PrintDoc>
      )}
    </div>
  );
}
