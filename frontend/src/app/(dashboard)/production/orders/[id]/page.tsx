'use client';

import React, { useState, useEffect } from 'react';
import Link from 'next/link';
import { useParams } from 'next/navigation';
import { Card, CardContent, CardHeader, CardTitle } from '@/components/ui/Card';
import { Button } from '@/components/ui/Button';
import { Input } from '@/components/ui/Input';
import { Modal } from '@/components/ui/Modal';
import { Tooltip } from '@/components/ui/Tooltip';
import { productionApi, warehouseApi, ProductionOrder, BomDetailData, WarehouseRow } from '@/lib/api';
import { formatDate, amountToChinese, cn } from '@/lib/utils';
import { useBackHref } from '@/hooks/use-list-url-sync';
import { usePermission } from '@/hooks/usePermission';
import { BomImportDrawer } from '@/components/production/BomImportDrawer';
import { ProductionOrderPrintSheet } from '@/components/production/ProductionOrderPrintSheet';
import { PrintDoc } from '@/components/PrintDoc';
import {
  ArrowLeft, PlayCircle, CheckCheck, TrendingUp, XCircle, Loader2,
  RefreshCw, PackageSearch, FileSpreadsheet, Printer,
} from 'lucide-react';

/** 订单状态映射 */
const ORDER_STATUS: Record<string, { label: string; cls: string }> = {
  '0': { label: '待传BOM清单', cls: 'bg-grey-100 text-grey-600' },
  '1': { label: '设计中', cls: 'bg-info-50 text-info' },
  '2': { label: '待审核', cls: 'bg-warning-50 text-warning' },
  '3': { label: '已审核', cls: 'bg-primary-50 text-primary' },
  '4': { label: '生产中', cls: 'bg-info-50 text-info' },
  '5': { label: '已完成', cls: 'bg-success-50 text-success' },
  '9': { label: '已取消', cls: 'bg-error-50 text-error' },
};

export default function ProductionOrderDetailPage() {
  const params = useParams<{ id: string }>();
  const orderId = Number(params?.id || 0);

  // 返回列表时携带进入时的分页/筛选参数
  const backHref = useBackHref('/production/orders');

  const [order, setOrder] = useState<ProductionOrder | null>(null);
  const [components, setComponents] = useState<BomDetailData[]>([]);
  // BOM 原料行（Excel 提料单导入数据），与构件页签配套展示
  const [materials, setMaterials] = useState<BomDetailData[]>([]);
  const [bomTab, setBomTab] = useState<'component' | 'material'>('component');
  const [loading, setLoading] = useState(true);
  const [keyword, setKeyword] = useState('');
  const [refreshKey, setRefreshKey] = useState(0);
  const [acting, setActing] = useState(false);
  // 进度
  const [progressOpen, setProgressOpen] = useState(false);
  const [progressValue, setProgressValue] = useState('');
  const [formError, setFormError] = useState('');
  // 取消
  const [cancelOpen, setCancelOpen] = useState(false);
  const [cancelRemark, setCancelRemark] = useState('');
  // 一键提料（PC 代生产端工人）：选领料仓库后按生效份 BOM 汇总原料行建提料单
  const { can } = usePermission();
  const canRequisition = can('production:order:requisition');
  const canEdit = can('production:order:edit');
  const canImportBom = can('production:bom:import');
  // 订单内直接导入 BOM（不用再跳 BOM 清单页选订单）
  const [bomImportOpen, setBomImportOpen] = useState(false);
  const [reqOpen, setReqOpen] = useState(false);
  const [warehouses, setWarehouses] = useState<WarehouseRow[]>([]);
  const [reqWhId, setReqWhId] = useState(0);
  const [reqResult, setReqResult] = useState<{ requisitionId: number; requisitionNo: string; totalItems: number; shortageCount: number; purchaseRequestId: number } | null>(null);

  useEffect(() => {
    let ignore = false;
    (async () => {
      try {
        const [orderRes, compRes, matRes] = await Promise.all([
          productionApi.orders.get(orderId),
          // 一次拉全量（含已出库/返工）：顶部总重量必须按整份 BOM 汇总，不能随筛选变化
          productionApi.orders.components(orderId, { statusFilter: 'ALL' }),
          productionApi.orders.bomMaterials(orderId),
        ]);
        if (!ignore) {
          setOrder(orderRes);
          setComponents(compRes || []);
          setMaterials(matRes || []);
        }
      } catch { /* ignore */ } finally {
        if (!ignore) setLoading(false);
      }
    })();
    return () => { ignore = true; };
  }, [orderId, refreshKey]);

  // ===== 订单操作 =====

  const runAction = async (action: () => Promise<unknown>) => {
    setActing(true);
    try {
      await action();
      setRefreshKey(k => k + 1);
    } catch { /* ignore */ } finally {
      setActing(false);
    }
  };

  const handleSaveProgress = async () => {
    if (!order) return;
    const qty = Number(progressValue);
    if (!progressValue || qty < 0 || qty > order.productQuantity) {
      setFormError(`完成数量需在 0 ~ ${order.productQuantity} 之间`);
      return;
    }
    try {
      await productionApi.orders.progress(order.id, qty);
      setProgressOpen(false);
      setFormError('');
      setRefreshKey(k => k + 1);
    } catch (err: unknown) {
      setFormError((err as { message?: string })?.message || '更新失败');
    }
  };

  const handleCancel = async () => {
    if (!order) return;
    try {
      await productionApi.orders.cancel(order.id, cancelRemark);
      setCancelOpen(false);
      setCancelRemark('');
      setRefreshKey(k => k + 1);
    } catch { /* ignore */ }
  };

  // ===== 一键提料 =====

  // 仓库下拉延迟到弹窗打开时拉（详情页经常只是看进度，不必多一个请求）
  const openRequisition = async () => {
    setReqResult(null);
    setFormError('');
    setReqWhId(0);
    setReqOpen(true);
    if (warehouses.length === 0) {
      try {
        const res = await warehouseApi.warehouses.list();
        setWarehouses(res || []);
      } catch { /* 拉不到仓库列表时弹窗为空，提交会被后端拦住 */ }
    }
  };

  const handleGenerateRequisition = async () => {
    if (!order) return;
    if (!reqWhId) { setFormError('请选择领料仓库'); return; }
    setActing(true);
    setFormError('');
    try {
      const res = await productionApi.boms.generateRequisition(order.id, reqWhId);
      setReqResult(res);
    } catch (err: unknown) {
      setFormError((err as { message?: string })?.message || '提料失败');
    } finally {
      setActing(false);
    }
  };

  if (loading) {
    return <div className="py-20 text-center text-body text-grey-400">加载中...</div>;
  }
  if (!order) {
    return (
      <div className="py-20 text-center space-y-4">
        <p className="text-body text-grey-400">订单不存在或已删除</p>
        <Link href={backHref}><Button variant="outlined"><ArrowLeft size={16} className="mr-1" />返回列表</Button></Link>
      </div>
    );
  }

  const st = ORDER_STATUS[order.status] || { label: order.status, cls: 'bg-grey-100 text-grey-600' };

  // 关键字只影响表格显示；总重量始终按整份 BOM 汇总（导入文件无金额列，不展示 BOM 金额）
  const kw = keyword.trim().toLowerCase();
  const matchesKeyword = (d: BomDetailData) => !kw ||
    [d.materialCode, d.productName, d.specification, d.materialType]
      .some(v => (v || '').toLowerCase().includes(kw));
  const visibleComponents = kw ? components.filter(matchesKeyword) : components;
  const visibleMaterials = kw ? materials.filter(matchesKeyword) : materials;
  // 总重量取构件行（不含原料行，避免与提料单重复计量），与 BOM 清单页口径一致
  const totalWeight = components.reduce((sum, d) => sum + (d.totalWeight || 0), 0);
  const totalWeightTon = totalWeight / 1000;

  const infoRows: [string, string][] = [
    ['客户名称', order.customerName || '-'],
    ['产品名称', order.productName || '-'],
    ['产品规格', order.productSpec || '-'],
    // 生产数量由 BOM 导入时按构件理论总重（吨）回写，见后端 syncOrderBomState
    ['生产数量', `${order.productQuantity} ${order.unit || ''}`],
    ['技术员', order.technicianDisplayName || order.technicianName || '-'],
    ['生产负责人', order.productionManagerDisplayName || order.productionManagerName || '-'],
    ['合同号', order.contractNo || '-'],
    ['合同金额', order.contractAmount ? `¥${order.contractAmount.toLocaleString()}` : '-'],
    ['合同金额大写', order.contractAmount ? amountToChinese(order.contractAmount) : '-'],
    ['计划开始', order.planStartDate ? formatDate(order.planStartDate, 'date') : '-'],
    ['计划完成', order.planEndDate ? formatDate(order.planEndDate, 'date') : '-'],
    ['交付日期', order.deliveryDate ? formatDate(order.deliveryDate, 'date') : '-'],
    ['实际开始', order.actualStartDate ? formatDate(order.actualStartDate, 'datetime') : '-'],
    ['实际完成', order.actualEndDate ? formatDate(order.actualEndDate, 'datetime') : '-'],
    ['审核人', order.reviewerDisplayName || order.reviewerName || '-'],
    ['创建人', order.createByName || order.createBy || '-'],
    ['创建时间', order.createTime ? formatDate(order.createTime, 'datetime') : '-'],
    ['备注', order.remark || '-'],
  ];

  return (
    <div className="space-y-6 animate-fade-in">
      {/* 头部 */}
      <div className="flex items-center justify-between">
        <div className="flex items-center gap-3">
          <Link href={backHref} className="p-2 rounded-md text-grey-400 hover:text-primary hover:bg-hover-color transition-colors" title="返回列表">
            <ArrowLeft size={18} />
          </Link>
          <div>
            <div className="flex items-center gap-3">
              <h2 className="text-h4 text-text-primary">{order.orderNo}</h2>
              <span className={`inline-flex items-center px-2 py-0.5 rounded-full text-caption font-medium ${st.cls}`}>{st.label}</span>
            </div>
            <p className="text-body text-grey-400 mt-1">生产订单详情</p>
          </div>
        </div>
        <div className="flex items-center gap-2">
          <Tooltip content="刷新"><button onClick={() => setRefreshKey(k => k + 1)} className="p-2 rounded-md text-grey-400 hover:text-primary hover:bg-hover-color transition-colors"><RefreshCw size={16} /></button></Tooltip>
          <Button variant="outlined" onClick={() => window.print()} title="打印生产订单（A4）"><Printer size={16} className="mr-1" />打印</Button>
          {/* 一键提料：仅已审核/生产中可提；已完成、已取消订单不再生成提料单 */}
          {canRequisition && (order.status === '3' || order.status === '4') && (
            <Button variant="outlined" onClick={openRequisition} title="按构件清单原料行汇总生成提料单"><PackageSearch size={16} className="mr-1" />一键提料</Button>
          )}
          {order.status === '3' && canEdit && (
            <Button onClick={() => runAction(() => productionApi.orders.start(order.id))} disabled={acting} title="开始生产"><PlayCircle size={16} className="mr-1" />开始生产</Button>
          )}
          {order.status === '4' && canEdit && (
            <>
              <Button variant="outlined" onClick={() => { setProgressOpen(true); setProgressValue(String(order.completedQuantity || 0)); setFormError(''); }} title="更新生产进度"><TrendingUp size={16} className="mr-1" />更新进度</Button>
              <Button onClick={() => runAction(() => productionApi.orders.complete(order.id))} disabled={acting} title="完成生产"><CheckCheck size={16} className="mr-1" />完成生产</Button>
            </>
          )}
          {(order.status !== '5' && order.status !== '9') && canEdit && (
            <Button variant="error" onClick={() => { setCancelOpen(true); setCancelRemark(''); }} title="取消订单"><XCircle size={16} className="mr-1" />取消</Button>
          )}
        </div>
      </div>

      {/* 进度条 */}
      <Card>
        <CardContent>
          <div className="flex items-center gap-4">
            <div className="flex-1 h-2.5 rounded-full bg-grey-100 overflow-hidden">
              <div className="h-full rounded-full bg-primary transition-all" style={{ width: `${Math.min(order.completionRate || 0, 100)}%` }} />
            </div>
            <span className="text-body font-medium text-text-primary">{Math.round(order.completionRate || 0)}%</span>
            <span className="text-caption text-grey-400">已完成 {order.completedQuantity || 0} / {order.productQuantity} {order.unit || ''}</span>
          </div>
        </CardContent>
      </Card>

      {/* 基本信息 */}
      <Card>
        <CardHeader><CardTitle>订单信息</CardTitle></CardHeader>
        <CardContent>
          <div className="grid grid-cols-1 sm:grid-cols-2 xl:grid-cols-4 gap-x-6 gap-y-3">
            {infoRows.map(([label, value]) => (
              <div key={label}>
                <p className="text-caption text-grey-400 mb-0.5">{label}</p>
                <p className="text-body text-text-primary break-words">{value}</p>
              </div>
            ))}
          </div>
        </CardContent>
      </Card>

      {/* BOM清单：直接展示 Excel 导入的构件清单 + 提料单数据 */}
      <Card>
        <CardHeader>
          <div className="flex items-center justify-between flex-wrap gap-3">
            <div>
              <CardTitle>BOM清单</CardTitle>
              <p className="text-caption text-grey-400 mt-1">
                导入数据：构件 {components.length} 行 / 原料 {materials.length} 行
              </p>
              <div className="flex flex-wrap items-start gap-x-8 gap-y-2 mt-2">
                <span className="text-body text-text-primary">
                  总重量 <span className="font-semibold">{totalWeight.toLocaleString()} kg</span>
                  <span className="text-caption text-grey-400 ml-1">（{totalWeightTon.toFixed(2)} 吨，构件）</span>
                </span>
              </div>
            </div>
            <div className="flex items-end gap-3">
              {/* 导入即生效：只有已存在生效 BOM(hasBom=2) 才禁止重复导入 */}
              {canImportBom && order.hasBom !== '2' && (
                <Button variant="outlined" onClick={() => setBomImportOpen(true)} title="上传构件清单与提料单，直接为本订单生成 BOM">
                  <FileSpreadsheet size={16} className="mr-1" />导入 BOM
                </Button>
              )}
              <div className="w-56">
                <Input placeholder="搜索构件/原料编码、名称或规格" value={keyword} onChange={e => setKeyword(e.target.value)} />
              </div>
            </div>
          </div>
          {/* 页签：构件清单 / 原料清单（均来自 BOM 导入） */}
          <div className="flex items-center gap-1 mt-4 border-b border-border-color">
            <button
              type="button"
              onClick={() => setBomTab('component')}
              className={`px-4 py-2 text-body -mb-px border-b-2 transition-colors ${bomTab === 'component' ? 'border-primary text-primary font-medium' : 'border-transparent text-grey-500 hover:text-text-primary'}`}
            >
              构件清单 <span className="text-caption text-grey-400">({components.length})</span>
            </button>
            <button
              type="button"
              onClick={() => setBomTab('material')}
              className={`px-4 py-2 text-body -mb-px border-b-2 transition-colors ${bomTab === 'material' ? 'border-primary text-primary font-medium' : 'border-transparent text-grey-500 hover:text-text-primary'}`}
            >
              原料清单 <span className="text-caption text-grey-400">({materials.length})</span>
            </button>
          </div>
        </CardHeader>
        <CardContent>
          {bomTab === 'component' ? (
            <div className="overflow-x-auto">
              <table className="w-full">
                <thead>
                  <tr className="border-b border-border-color">
                    <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">构件编号</th>
                    <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">构件名称</th>
                    <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">规格</th>
                    <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">材质</th>
                    <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">长度</th>
                    <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">数量</th>
                    <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">单重</th>
                    <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">总重</th>
                  </tr>
                </thead>
                <tbody>
                  {visibleComponents.length === 0 ? (
                    <tr><td colSpan={8} className="py-12 text-center text-body text-grey-400">
                      {components.length === 0 ? '暂无 BOM 数据，请点击右上角「导入 BOM」上传构件清单与提料单' : '暂无符合条件的构件'}
                    </td></tr>
                  ) : visibleComponents.map(c => (
                    <tr key={c.id} className="border-b border-border-color hover:bg-hover-color transition-colors">
                      <td className="py-3 px-3 text-body text-primary font-medium">{c.materialCode || '-'}</td>
                      <td className="py-3 px-3 text-body text-text-primary font-medium">{c.productName || '-'}</td>
                      <td className="py-3 px-3 text-body text-grey-500">{c.specification || '-'}</td>
                      <td className="py-3 px-3 text-body text-grey-500">{c.materialType || '-'}</td>
                      <td className="py-3 px-3 text-body text-grey-500">{c.length || '-'}</td>
                      <td className="py-3 px-3 text-body text-grey-500">{c.requiredQuantity} {c.unit || ''}</td>
                      <td className="py-3 px-3 text-body text-grey-500">{c.unitWeight ? `${c.unitWeight} kg` : '-'}</td>
                      <td className="py-3 px-3 text-body text-grey-500">{c.totalWeight ? `${c.totalWeight.toLocaleString()} kg` : '-'}</td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
          ) : (
            <div className="overflow-x-auto">
              <table className="w-full">
                <thead>
                  <tr className="border-b border-border-color">
                    <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">物料编码</th>
                    <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">物料名称</th>
                    <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">规格</th>
                    <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">材质</th>
                    <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">长度</th>
                    <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">数量</th>
                    <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">单位</th>
                    <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">总重</th>
                    <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">备注</th>
                  </tr>
                </thead>
                <tbody>
                  {visibleMaterials.length === 0 ? (
                    <tr><td colSpan={9} className="py-12 text-center text-body text-grey-400">
                      {materials.length === 0 ? '暂无 BOM 数据，请点击右上角「导入 BOM」上传构件清单与提料单' : '暂无符合条件的原料'}
                    </td></tr>
                  ) : visibleMaterials.map(m => (
                    <tr key={m.id} className="border-b border-border-color hover:bg-hover-color transition-colors">
                      <td className="py-3 px-3 text-body text-primary font-medium">{m.materialCode || '-'}</td>
                      <td className="py-3 px-3 text-body text-text-primary font-medium">{m.productName || '-'}</td>
                      <td className="py-3 px-3 text-body text-grey-500">{m.specification || '-'}</td>
                      <td className="py-3 px-3 text-body text-grey-500">{m.materialType || '-'}</td>
                      <td className="py-3 px-3 text-body text-grey-500">{m.length || '-'}</td>
                      <td className="py-3 px-3 text-body text-grey-500">{m.requiredQuantity}</td>
                      <td className="py-3 px-3 text-body text-grey-500">{m.unit || '-'}</td>
                      <td className="py-3 px-3 text-body text-grey-500">{m.totalWeight ? `${m.totalWeight.toLocaleString()} kg` : '-'}</td>
                      <td className="py-3 px-3 text-body text-grey-500">{m.remark || '-'}</td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
          )}
        </CardContent>
      </Card>

      {/* 更新进度 */}
      <Modal open={progressOpen} onClose={() => setProgressOpen(false)} title={`更新进度 - ${order.orderNo}`} width="max-w-sm" footer={<><Button variant="outlined" title="取消" onClick={() => setProgressOpen(false)}>取消</Button><Button title="保存" onClick={handleSaveProgress}>保存</Button></>}>
        <div className="space-y-3">
          <p className="text-body text-grey-500">生产数量：<span className="text-text-primary font-medium">{order.productQuantity} {order.unit}</span></p>
          <Input label="已完成数量" type="number" placeholder="请输入完成数量" value={progressValue} onChange={e => setProgressValue(e.target.value)} />
          {formError && <div className="px-3 py-2 rounded-md bg-error-50 text-error text-body">{formError}</div>}
        </div>
      </Modal>

      {/* 取消订单 */}
      <Modal open={cancelOpen} onClose={() => setCancelOpen(false)} title={`取消订单 - ${order.orderNo}`} width="max-w-sm" footer={<><Button variant="outlined" title="返回" onClick={() => setCancelOpen(false)}>返回</Button><Button variant="error" title="确认取消" onClick={handleCancel}>确认取消</Button></>}>
        <div className="space-y-3">
          <p className="text-body text-text-primary">确定要取消该订单吗？取消后订单不可恢复。</p>
          <Input label="取消原因" placeholder="请填写取消原因" value={cancelRemark} onChange={e => setCancelRemark(e.target.value)} />
        </div>
      </Modal>

      {/* 一键提料 */}
      <Modal
        open={reqOpen}
        onClose={() => setReqOpen(false)}
        title={`一键提料 - ${order.orderNo}`}
        width="max-w-md"
        footer={reqResult ? (
          <>
            <Button variant="outlined" onClick={() => setReqOpen(false)}>关闭</Button>
            <Link href={`/warehouse/requisitions/${reqResult.requisitionId}`}><Button title="查看刚生成的提料单">查看提料单</Button></Link>
          </>
        ) : (
          <>
            <Button variant="outlined" onClick={() => setReqOpen(false)}>取消</Button>
            <Button onClick={handleGenerateRequisition} disabled={acting} title="确认生成提料单">{acting && <Loader2 size={16} className="mr-1 animate-spin" />}确认提料</Button>
          </>
        )}
      >
        {reqResult ? (
          <div className="space-y-3">
            <p className="text-body text-success font-medium">提料单已生成</p>
            <div className="px-3 py-2.5 rounded-md bg-grey-50 space-y-1.5">
              <p className="text-body text-text-primary">单号：<span className="font-medium">{reqResult.requisitionNo}</span></p>
              <p className="text-caption text-grey-500">合并原料 {reqResult.totalItems} 项</p>
              {reqResult.shortageCount > 0 ? (
                <>
                  <p className="text-caption text-warning">{reqResult.shortageCount} 项库存不足，已加入缺料池</p>
                  {reqResult.purchaseRequestId > 0 && (
                    <p className="text-caption text-grey-500">已自动生成采购申请草稿 #{reqResult.purchaseRequestId}，可在
                      <Link href="/purchase/requests" className="text-primary hover:underline mx-1">采购申请</Link>里拆分下单
                    </p>
                  )}
                </>
              ) : (
                <p className="text-caption text-grey-500">库存充足，可直接领料</p>
              )}
            </div>
            <p className="text-caption text-grey-400">提料只建单不扣库存，实际扣减在仓库确认领料时执行。</p>
          </div>
        ) : (
          <div className="space-y-3">
            <p className="text-body text-grey-500">
              按生效份构件清单的原料行汇总需求量，校验所选仓库库存，缺料自动进缺料池并生成采购申请草稿。
            </p>
            <div>
              <label className="block mb-1.5 text-body font-medium text-text-primary">领料仓库</label>
              {warehouses.length === 0 ? (
                <p className="text-body text-grey-400">暂无可用仓库</p>
              ) : (
                <div className="grid grid-cols-2 gap-2">
                  {warehouses.map(w => {
                    const selected = reqWhId === w.id;
                    return (
                      <button
                        key={w.id}
                        type="button"
                        onClick={() => setReqWhId(w.id)}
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
            </div>
            <p className="text-caption text-grey-400">重复点击会再生成一张提料单，同一订单请勿多次提料。</p>
            {formError && <div className="px-3 py-2 rounded-md bg-error-50 text-error text-body">{formError}</div>}
          </div>
        )}
      </Modal>
      {/* 订单内直接导入 BOM：订单已锁定，免去跳转 BOM 清单再选订单 */}
      {order && (
        <BomImportDrawer
          open={bomImportOpen}
          onClose={() => setBomImportOpen(false)}
          fixedOrderId={order.id}
          fixedOrderNo={order.orderNo}
          fixedOrderCustomer={order.customerName}
          onImported={() => setRefreshKey(k => k + 1)}
          successRedirect="/production/boms"
        />
      )}

      {/* A4 打印层：Portal 到 body，打印时只输出单据 */}
      <PrintDoc>
        <div className="print-sheet">
          <ProductionOrderPrintSheet order={order} components={components} />
        </div>
      </PrintDoc>
    </div>
  );
}
