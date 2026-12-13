'use client';

import React, { useEffect, useState } from 'react';
import { useRouter } from 'next/navigation';
import { Drawer } from '@/components/ui/Drawer';
import { Modal } from '@/components/ui/Modal';
import { Button } from '@/components/ui/Button';
import { Select } from '@/components/ui/Select';
import { productionApi, BomImportPreview, BomImportResult } from '@/lib/api';
import { cn } from '@/lib/utils';
import {
  Upload, FileSpreadsheet, ArrowLeft, AlertTriangle, CheckCircle2, Loader2,
} from 'lucide-react';

interface BomImportOrder {
  id: number;
  orderNo: string;
  customerName?: string;
}

interface BomImportDrawerProps {
  open: boolean;
  onClose: () => void;
  /**
   * 从生产订单详情进入时锁定订单，隐藏订单下拉。
   * 只传基础字段（而不是对象）避免父组件重渲染时对象引用变化触发重复加载。
   */
  fixedOrderId?: number;
  fixedOrderNo?: string;
  fixedOrderCustomer?: string;
  /** 超级管理员顶栏筛选的目标租户 */
  tenantId?: number;
  /** 导入成功回调（父页面刷新订单/BOM 列表） */
  onImported?: (res: BomImportResult) => void;
  /** 成功弹窗关闭后的跳转地址（生产订单详情页跳 BOM 清单） */
  successRedirect?: string;
}

/**
 * BOM Excel 双文件导入抽屉（构件清单 + 提料单）
 *
 * 同一份 UI 供两处使用：
 * - 生产管理 → BOM 清单：下拉选择未导入 BOM 的订单
 * - 生产订单详情：订单已锁定，直接上传导入，不用再跳去 BOM 清单页
 */
export function BomImportDrawer({
  open, onClose, fixedOrderId, fixedOrderNo, fixedOrderCustomer, tenantId, onImported, successRedirect,
}: BomImportDrawerProps) {
  const router = useRouter();
  const [orders, setOrders] = useState<BomImportOrder[]>([]);
  const [orderId, setOrderId] = useState('');
  const [compFile, setCompFile] = useState<File | null>(null);
  const [matFile, setMatFile] = useState<File | null>(null);
  const [previewing, setPreviewing] = useState(false);
  const [preview, setPreview] = useState<BomImportPreview | null>(null);
  const [previewTab, setPreviewTab] = useState<'component' | 'material'>('component');
  const [confirming, setConfirming] = useState(false);
  const [error, setError] = useState('');
  const [success, setSuccess] = useState<BomImportResult | null>(null);

  // 有固定订单时直接锁定，不再维护下拉值
  const effectiveOrderId = fixedOrderId ? String(fixedOrderId) : orderId;

  // 无固定订单时拉取「未导入 BOM」的订单（仅异步回调里 setState）
  useEffect(() => {
    if (!open || fixedOrderId) return;
    let ignore = false;
    (async () => {
      try {
        const params: Record<string, unknown> = { pageNum: 1, pageSize: 200 };
        if (tenantId) params.tenantId = tenantId;
        const res = await productionApi.orders.list(params);
        if (ignore) return;
        setOrders(
          (res.rows || [])
            // hasBom=2 才算「已有生效 BOM」；草稿/待审核(1) 允许重新导入，新单直接生效
            .filter(o => o.hasBom !== '2')
            .map(o => ({ id: o.id, orderNo: o.orderNo, customerName: o.customerName }))
        );
      } catch {
        if (!ignore) setOrders([]);
      }
    })();
    return () => { ignore = true; };
  }, [open, fixedOrderId, tenantId]);

  // 关闭时清空，下次打开是干净状态（也可避免在 effect 里同步 setState）
  const reset = () => {
    setOrderId('');
    setCompFile(null);
    setMatFile(null);
    setPreview(null);
    setPreviewTab('component');
    setError('');
  };

  const close = () => {
    if (previewing || confirming) return;
    reset();
    onClose();
  };

  const buildImportForm = () => {
    const form = new FormData();
    form.append('orderId', effectiveOrderId);
    if (compFile) form.append('componentFile', compFile);
    if (matFile) form.append('materialFile', matFile);
    return form;
  };

  const handlePreview = async () => {
    if (!effectiveOrderId) { setError('请选择生产订单'); return; }
    if (!compFile) { setError('请上传构件清单文件'); return; }
    if (!matFile) { setError('请上传提料单文件'); return; }
    setError('');
    setPreviewing(true);
    try {
      const res = await productionApi.boms.importPreview(buildImportForm());
      setPreview(res);
    } catch (err: unknown) {
      setError((err as { message?: string })?.message || '预检失败，请检查文件格式');
    } finally {
      setPreviewing(false);
    }
  };

  const handleConfirmImport = async () => {
    setConfirming(true);
    setError('');
    try {
      const res = await productionApi.boms.importConfirm(buildImportForm());
      onImported?.(res);
      reset();
      onClose();
      setSuccess(res);
    } catch (err: unknown) {
      setError((err as { message?: string })?.message || '导入失败');
    } finally {
      setConfirming(false);
    }
  };

  // 订单详情页导入成功后关闭弹窗即跳 BOM 清单；清单页内导入则只关闭弹窗
  const closeSuccess = () => {
    const target = successRedirect;
    setSuccess(null);
    if (target) router.push(target);
  };

  return (
    <>
      <Drawer
        open={open}
        onClose={close}
        title="Excel 导入 BOM（构件清单 + 提料单）"
      width="max-w-4xl"
      footer={!preview ? (
        <>
          <Button variant="outlined" onClick={close}>取消</Button>
          <Button onClick={handlePreview} disabled={previewing}>
            {previewing ? <Loader2 size={16} className="mr-1 animate-spin" /> : <FileSpreadsheet size={16} className="mr-1" />}
            预检解析
          </Button>
        </>
      ) : (
        <>
          <Button variant="outlined" onClick={() => setPreview(null)} disabled={confirming}>
            <ArrowLeft size={16} className="mr-1" />返回修改
          </Button>
          <Button onClick={handleConfirmImport} disabled={confirming || (preview.errorRows?.length || 0) > 0}>
            {confirming ? <Loader2 size={16} className="mr-1 animate-spin" /> : <CheckCircle2 size={16} className="mr-1" />}
            确认导入
          </Button>
        </>
      )}
    >
      {!preview ? (
        <div className="space-y-4">
          {fixedOrderId ? (
            <div className="px-3 py-2.5 rounded-lg bg-primary-50">
              <p className="text-caption text-grey-400">生产订单</p>
              <p className="text-body font-medium text-text-primary">
                {fixedOrderNo || `#${fixedOrderId}`}
                {fixedOrderCustomer ? `（${fixedOrderCustomer}）` : ''}
              </p>
            </div>
          ) : (
            <Select
              label="生产订单（仅展示未导入 BOM 的订单）"
              value={effectiveOrderId}
              options={orders.map(o => ({ label: `${o.orderNo}${o.customerName ? `（${o.customerName}）` : ''}`, value: String(o.id) }))}
              onChange={setOrderId}
              placeholder={orders.length === 0 ? '暂无未导入订单' : '请选择生产订单'}
            />
          )}
          <div className="grid grid-cols-1 sm:grid-cols-2 gap-4">
            <div>
              <p className="mb-1.5 text-body font-medium text-text-primary">构件清单（成品构件）</p>
              <label className="flex flex-col items-center justify-center gap-2 px-4 py-6 border-2 border-dashed border-border-color rounded-lg cursor-pointer hover:border-primary transition-colors">
                <Upload size={20} className="text-grey-400" />
                <span className="text-body text-grey-500 text-center break-all">{compFile ? compFile.name : '点击选择 .xlsx 文件'}</span>
                <input type="file" accept=".xlsx,.xls" className="hidden" onChange={e => setCompFile(e.target.files?.[0] || null)} />
              </label>
            </div>
            <div>
              <p className="mb-1.5 text-body font-medium text-text-primary">提料单（所需物料）</p>
              <label className="flex flex-col items-center justify-center gap-2 px-4 py-6 border-2 border-dashed border-border-color rounded-lg cursor-pointer hover:border-primary transition-colors">
                <Upload size={20} className="text-grey-400" />
                <span className="text-body text-grey-500 text-center break-all">{matFile ? matFile.name : '点击选择 .xlsx 文件'}</span>
                <input type="file" accept=".xlsx,.xls" className="hidden" onChange={e => setMatFile(e.target.files?.[0] || null)} />
              </label>
            </div>
          </div>
          {error && <div className="px-3 py-2 rounded-md bg-error-50 text-error text-body">{error}</div>}
          <p className="text-caption text-grey-400">系统自动识别表头（支持常见列名变体）、按规格+材质匹配物料库，未命中自动建码；预检报告可核对重量平衡后再确认。</p>
        </div>
      ) : (
        <div className="flex-1 min-h-0 flex flex-col space-y-4">
          {/* 头部信息 */}
          <div className="flex flex-wrap items-center gap-x-6 gap-y-2 px-4 py-3 rounded-lg bg-primary-50">
            <div>
              <p className="text-caption text-grey-400">工程名称</p>
              <p className="text-body font-medium text-text-primary">{preview.projectName || '-'}</p>
            </div>
            <div>
              <p className="text-caption text-grey-400">生产订单</p>
              <p className="text-body font-medium text-text-primary">{preview.orderNo}</p>
            </div>
            <div>
              <p className="text-caption text-grey-400">来源文件</p>
              <p className="text-body font-medium text-text-primary">{compFile?.name} / {matFile?.name}</p>
            </div>
          </div>
          {/* 统计卡 */}
          <div className="grid grid-cols-2 sm:grid-cols-3 xl:grid-cols-6 gap-3">
            <div className="px-3 py-2.5 rounded-lg bg-grey-100">
              <p className="text-caption text-grey-400">构件</p>
              <p className="text-h3 font-bold text-text-primary">{preview.componentCount} 项</p>
              <p className="text-caption text-grey-400">{preview.componentWeight.toLocaleString()} kg</p>
            </div>
            <div className="px-3 py-2.5 rounded-lg bg-grey-100">
              <p className="text-caption text-grey-400">原料</p>
              <p className="text-h3 font-bold text-text-primary">{preview.materialCount} 项</p>
              <p className="text-caption text-grey-400">{preview.materialWeight.toLocaleString()} kg</p>
            </div>
            <div className={`px-3 py-2.5 rounded-lg ${Math.abs(preview.weightDiffPercent) < 1 ? 'bg-success-50' : 'bg-warning-50'}`}>
              <p className="text-caption text-grey-400">重量偏差</p>
              <p className={`text-h3 font-bold ${Math.abs(preview.weightDiffPercent) < 1 ? 'text-success' : 'text-warning'}`}>{preview.weightDiffPercent.toFixed(2)}%</p>
              <p className="text-caption text-grey-400">{Math.abs(preview.weightDiff).toLocaleString()} kg</p>
            </div>
            <div className="px-3 py-2.5 rounded-lg bg-grey-100">
              <p className="text-caption text-grey-400">已匹配</p>
              <p className="text-h3 font-bold text-success">{preview.matched.length}</p>
              <p className="text-caption text-grey-400">物料库命中</p>
            </div>
            <div className="px-3 py-2.5 rounded-lg bg-grey-100">
              <p className="text-caption text-grey-400">自动建码</p>
              <p className="text-h3 font-bold text-warning">{preview.autoCreate.length}</p>
              <p className="text-caption text-grey-400">新物料</p>
            </div>
            <div className={`px-3 py-2.5 rounded-lg ${(preview.errorRows?.length || 0) > 0 ? 'bg-error-50' : 'bg-grey-100'}`}>
              <p className="text-caption text-grey-400">错误行</p>
              <p className={`text-h3 font-bold ${(preview.errorRows?.length || 0) > 0 ? 'text-error' : 'text-text-primary'}`}>{preview.errorRows?.length || 0}</p>
              <p className="text-caption text-grey-400">解析失败</p>
            </div>
          </div>
          {/* 错误行警告 */}
          {(preview.errorRows?.length || 0) > 0 && (
            <div className="px-3 py-2 rounded-md bg-error-50 text-error text-body">
              <AlertTriangle size={14} className="inline mr-1" />
              有 {preview.errorRows.length} 行解析失败，请修正 Excel 后重新预检：
              {preview.errorRows.slice(0, 5).map(r => `第${r.lineNo}行（${r.spec || '无规格'}：${(r.errors || []).join('、')}）`).join('；')}
            </div>
          )}
          {/* 明细预览 Tab */}
          <div className="flex gap-2 border-b border-border-color pb-2">
            <button
              type="button"
              onClick={() => setPreviewTab('component')}
              className={cn('px-3 py-1.5 rounded-md text-body transition-colors', previewTab === 'component' ? 'bg-primary-50 text-primary font-medium' : 'text-grey-500 hover:text-primary')}
            >构件（{preview.componentCount}）</button>
            <button
              type="button"
              onClick={() => setPreviewTab('material')}
              className={cn('px-3 py-1.5 rounded-md text-body transition-colors', previewTab === 'material' ? 'bg-primary-50 text-primary font-medium' : 'text-grey-500 hover:text-primary')}
            >原料（{preview.matched.length + preview.autoCreate.length}）</button>
          </div>
          <div className="flex-1 min-h-0 overflow-x-auto overflow-y-auto">
            {previewTab === 'component' ? (
              <table className="w-full">
                <thead className="sticky top-0 bg-white">
                  <tr className="border-b border-border-color">
                    <th className="text-left py-2.5 px-3 text-caption font-medium text-grey-400 uppercase">构件编号</th>
                    <th className="text-left py-2.5 px-3 text-caption font-medium text-grey-400 uppercase">主型材</th>
                    <th className="text-left py-2.5 px-3 text-caption font-medium text-grey-400 uppercase">材质</th>
                    <th className="text-left py-2.5 px-3 text-caption font-medium text-grey-400 uppercase">长度</th>
                    <th className="text-left py-2.5 px-3 text-caption font-medium text-grey-400 uppercase">数量</th>
                    <th className="text-left py-2.5 px-3 text-caption font-medium text-grey-400 uppercase">单重</th>
                    <th className="text-left py-2.5 px-3 text-caption font-medium text-grey-400 uppercase">总重</th>
                  </tr>
                </thead>
                <tbody>
                  {preview.componentPreview.length === 0 ? (
                    <tr><td colSpan={7} className="py-8 text-center text-body text-grey-400">暂无构件数据</td></tr>
                  ) : preview.componentPreview.map(c => (
                    <tr key={c.lineNo} className="border-b border-border-color">
                      <td className="py-2.5 px-3 text-body text-primary">{c.code}</td>
                      <td className="py-2.5 px-3 text-body text-grey-500">{c.spec}</td>
                      <td className="py-2.5 px-3 text-body text-grey-500">{c.material || '-'}</td>
                      <td className="py-2.5 px-3 text-body text-grey-500">{c.length || '-'}</td>
                      <td className="py-2.5 px-3 text-body text-grey-500">{c.qty} {c.unit || ''}</td>
                      <td className="py-2.5 px-3 text-body text-grey-500">{c.unitWeight || '-'}</td>
                      <td className="py-2.5 px-3 text-body text-grey-500">{c.totalWeight || '-'}</td>
                    </tr>
                  ))}
                </tbody>
              </table>
            ) : (
              <table className="w-full">
                <thead className="sticky top-0 bg-white">
                  <tr className="border-b border-border-color">
                    <th className="text-left py-2.5 px-3 text-caption font-medium text-grey-400 uppercase">名称</th>
                    <th className="text-left py-2.5 px-3 text-caption font-medium text-grey-400 uppercase">规格</th>
                    <th className="text-left py-2.5 px-3 text-caption font-medium text-grey-400 uppercase">材质</th>
                    <th className="text-left py-2.5 px-3 text-caption font-medium text-grey-400 uppercase">数量</th>
                    <th className="text-left py-2.5 px-3 text-caption font-medium text-grey-400 uppercase">总重</th>
                    <th className="text-left py-2.5 px-3 text-caption font-medium text-grey-400 uppercase">备注</th>
                    <th className="text-left py-2.5 px-3 text-caption font-medium text-grey-400 uppercase">来源</th>
                  </tr>
                </thead>
                <tbody>
                  {preview.matched.map(m => (
                    <tr key={m.lineNo} className="border-b border-border-color">
                      <td className="py-2.5 px-3 text-body text-text-primary">{m.name || m.code || '-'}</td>
                      <td className="py-2.5 px-3 text-body text-grey-500">{m.spec}</td>
                      <td className="py-2.5 px-3 text-body text-grey-500">{m.material || '-'}</td>
                      <td className="py-2.5 px-3 text-body text-grey-500">{m.qty} {m.unit || ''}</td>
                      <td className="py-2.5 px-3 text-body text-grey-500">{m.totalWeight || '-'}</td>
                      <td className="py-2.5 px-3 text-body text-grey-500">{m.remark || '-'}</td>
                      <td className="py-2.5 px-3"><span className="inline-flex items-center px-2 py-0.5 rounded-full text-caption font-medium bg-success-50 text-success">已匹配</span></td>
                    </tr>
                  ))}
                  {preview.autoCreate.map((a, idx) => (
                    <tr key={`auto-${idx}`} className="border-b border-border-color">
                      <td className="py-2.5 px-3 text-body text-text-primary">{a.name || a.spec}</td>
                      <td className="py-2.5 px-3 text-body text-grey-500">{a.spec}</td>
                      <td className="py-2.5 px-3 text-body text-grey-500">{a.material || '-'}</td>
                      <td className="py-2.5 px-3 text-body text-grey-500">{a.qty} {a.unit || ''}</td>
                      <td className="py-2.5 px-3 text-body text-grey-500">{a.totalWeight || '-'}</td>
                      <td className="py-2.5 px-3 text-body text-grey-500">{a.category || '-'}</td>
                      <td className="py-2.5 px-3"><span className="inline-flex items-center px-2 py-0.5 rounded-full text-caption font-medium bg-warning-50 text-warning">自动建码</span></td>
                    </tr>
                  ))}
                  {preview.matched.length + preview.autoCreate.length === 0 && (
                    <tr><td colSpan={7} className="py-8 text-center text-body text-grey-400">暂无原料数据</td></tr>
                  )}
                </tbody>
              </table>
            )}
          </div>
          {error && <div className="px-3 py-2 rounded-md bg-error-50 text-error text-body">{error}</div>}
        </div>
      )}
      </Drawer>
      {/* 成功结果用项目统一 Modal，替代 window.alert */}
      <Modal
        open={!!success}
        onClose={closeSuccess}
        title="导入成功"
        width="max-w-md"
        footer={successRedirect ? (
          <Button onClick={closeSuccess}>
            <FileSpreadsheet size={16} className="mr-1" />查看 BOM 清单
          </Button>
        ) : (
          <Button onClick={() => setSuccess(null)}>知道了</Button>
        )}
      >
        {success && (
          <div className="space-y-3">
            <div className="flex items-start gap-3 px-4 py-3 rounded-lg bg-success-50">
              <CheckCircle2 size={20} className="text-success mt-0.5 shrink-0" />
              <div>
                <p className="text-body font-medium text-text-primary">BOM 已生成并生效</p>
                <p className="text-body text-grey-500">
                  构件 {success.componentCount} 项 + 原料 {success.materialCount} 项
                  {success.autoCreatedCount > 0 ? `，自动建码 ${success.autoCreatedCount} 个物料` : ''}
                </p>
              </div>
            </div>
            <div className="px-4 py-3 rounded-lg bg-grey-100">
              <p className="text-caption text-grey-400">BOM 单号</p>
              <p className="text-body font-medium text-text-primary">{success.bomNo}</p>
            </div>
            <p className="text-caption text-grey-400">工程名称：{success.projectName || '-'}</p>
          </div>
        )}
      </Modal>
    </>
  );
}