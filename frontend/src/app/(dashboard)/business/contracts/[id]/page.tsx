'use client';

import React, { useState, useEffect, useCallback } from 'react';
import { useParams } from 'next/navigation';
import { usePermission } from '@/hooks/usePermission';
import Link from 'next/link';
import { Card, CardContent } from '@/components/ui/Card';
import { Button } from '@/components/ui/Button';
import { Input } from '@/components/ui/Input';
import { Modal } from '@/components/ui/Modal';
import { PrintDoc } from '@/components/PrintDoc';
import { ContractPrintSheet } from '@/components/business/ContractPrintSheet';
import { businessApi, warehouseApi, ContractDetailData, ProductionOrder, ContractPaymentRow, ContractProgressRow, ContractProgressComponentRow } from '@/lib/api';
import { formatDate } from '@/lib/utils';
import { useBackHref } from '@/hooks/use-list-url-sync';
import { ArrowLeft, FileText, Paperclip, Factory, CalendarClock, CheckCircle2, XCircle, Truck, AlertTriangle, Upload, Loader2, Printer } from 'lucide-react';

// 构件交付进度：状态文案与进度条颜色（主账为支数，吨为派生校验量）
const progressLabel: Record<string, string> = {
  '0': '未发货', '1': '装车中', '2': '已发完', '3': '超发', '4': '未导入清单',
};
const progressTone: Record<string, string> = {
  '0': 'bg-grey-300', '1': 'bg-warning', '2': 'bg-success', '3': 'bg-error', '4': 'bg-grey-300',
};

// 状态展示配置
const statusBadge: Record<number, { label: string; cls: string }> = {
  0: { label: '待审核', cls: 'bg-warning-50 text-warning' },
  1: { label: '已生效', cls: 'bg-success-50 text-success' },
  2: { label: '已驳回', cls: 'bg-danger-50 text-danger' },
  3: { label: '失败签约', cls: 'bg-grey-100 text-grey-500' },
};

export default function BusinessContractDetailPage() {
  const params = useParams<{ id: string }>();
  const id = Number(params.id);
  // 审核与建档/收款登记分开授权（原先只看身份位，租户管理员看得到审核入口）
  const { can } = usePermission();
  const canReview = can('business:contract:review');
  const canWrite = can('business:contract:edit');
  // 附件上传单独一个权限位：补附件不必拿到“修改合同”的权限
  const canFile = can('business:contract:file');
  const [row, setRow] = useState<ContractDetailData | null>(null);
  const [loading, setLoading] = useState(true);
  const [reviewing, setReviewing] = useState(false);
  const [reviewOpen, setReviewOpen] = useState(false);
  const [reviewAction, setReviewAction] = useState<'approve' | 'reject'>('approve');
  const [reviewRemark, setReviewRemark] = useState('');
  const [reviewError, setReviewError] = useState('');
  const [productionOrders, setProductionOrders] = useState<ProductionOrder[]>([]);
  const [payments, setPayments] = useState<ContractPaymentRow[]>([]);
  // 构件交付进度（仓库域只读聚合）
  const [progress, setProgress] = useState<ContractProgressRow | null>(null);
  const [openCompCount, setOpenCompCount] = useState(0);
  // 登记收款弹窗
  const [payOpen, setPayOpen] = useState(false);
  const [payAmount, setPayAmount] = useState('');
  const [payDate, setPayDate] = useState(new Date().toISOString().slice(0, 10));
  const [payMethod, setPayMethod] = useState('1');
  const [payRemark, setPayRemark] = useState('');
  const [payError, setPayError] = useState('');
  const [paying, setPaying] = useState(false);
  // 合同附件上传（两步：传对象存储 → 绑定合同）
  const [fileUploading, setFileUploading] = useState(false);
  const [fileError, setFileError] = useState('');
  // 打印单据（合同正文 + 已加载的收款流水）
  const [printDoc, setPrintDoc] = useState<{ contract: ContractDetailData; payments: ContractPaymentRow[] } | null>(null);
  // 返回列表时携带进入时的分页/筛选参数
  const backHref = useBackHref('/business/contracts');

  const load = useCallback(async () => {
    try {
      const c = await businessApi.contractDetail(id);
      setRow(c);
      // 构件交付进度（失败不影响详情主内容）
      try {
        const p = await warehouseApi.progress.components(id);
        setProgress(p?.summary || null);
        setOpenCompCount((p?.details || []).filter((d: ContractProgressComponentRow) => d.status !== '2' && d.status !== '4').length);
      } catch { /* ignore */ }
      // 关联生产订单
      try {
        const { productionApi } = await import('@/lib/api');
        const res = await productionApi.orders.list({ contractId: id, pageNum: 1, pageSize: 20 });
        setProductionOrders(res.rows || []);
        // 收款流水
        setPayments(await businessApi.contractPayments(id));
      } catch { /* ignore */ }
    } catch { /* ignore */ } finally {
      setLoading(false);
    }
  }, [id]);

  useEffect(() => {
    load();
  }, [load]);

  // 打印层渲染完成后调起打印；关闭打印窗口时清理，避免下次进入页面误打印
  useEffect(() => {
    if (!printDoc) return;
    const timer = setTimeout(() => window.print(), 120);
    return () => clearTimeout(timer);
  }, [printDoc]);

  useEffect(() => {
    const clear = () => setPrintDoc(null);
    window.addEventListener('afterprint', clear);
    return () => window.removeEventListener('afterprint', clear);
  }, []);

  // 打开审核弹窗（通过/驳回）
  const openReview = (action: 'approve' | 'reject') => {
    setReviewAction(action);
    setReviewRemark('');
    setReviewError('');
    setReviewOpen(true);
  };

  // 提交审核：通过 → 已生效；驳回 → 已驳回（原因必填）
  const handleReview = async () => {
    if (reviewAction === 'reject' && !reviewRemark.trim()) {
      setReviewError('驳回必须填写原因');
      return;
    }
    setReviewing(true);
    try {
      await businessApi.reviewContract(id, reviewAction, reviewRemark.trim());
      setReviewError('');
      setReviewOpen(false);
      setLoading(true);
      await load();
    } catch (err: unknown) {
      setReviewError((err as { message?: string })?.message || '操作失败');
    } finally {
      setReviewing(false);
    }
  };

  // 提交登记收款
  const handleCreatePayment = async () => {
    const amount = Number(payAmount);
    if (!payAmount.trim() || !Number.isFinite(amount) || amount <= 0) {
      setPayError('请输入大于 0 的收款金额');
      return;
    }
    setPaying(true);
    try {
      await businessApi.createContractPayment(id, {
        amount,
        payDate,
        payMethod,
        remark: payRemark.trim(),
      });
      setPayError('');
      setPayOpen(false);
      setPayAmount('');
      setPayRemark('');
      setLoading(true);
      await load();
    } catch (err: unknown) {
      setPayError((err as { message?: string })?.message || '登记失败');
    } finally {
      setPaying(false);
    }
  };
  
  // 上传合同附件：与业务端 APP 同一两步（网关 /api/upload/image 拿 URL → contracts/:id/files 绑定）
  const handleUploadFile = async (file: File) => {
    setFileUploading(true);
    setFileError('');
    try {
      const url = await businessApi.uploadAttachment(file);
      if (!url) throw new Error('上传未返回文件地址，请重试');
      await businessApi.createContractFile(id, { fileName: file.name, filePath: url });
      await load();
    } catch (err: unknown) {
      setFileError((err as { message?: string })?.message || '附件上传失败');
    } finally {
      setFileUploading(false);
    }
  };

  // 删除收款记录
  const handleDeletePayment = async (p: ContractPaymentRow) => {
    if (!window.confirm(`确定删除 ¥${(p.amount ?? 0).toLocaleString()} 这笔收款吗？删除后合同已收金额将同步重算。`)) return;
    try {
      await businessApi.deleteContractPayment(p.id);
      setLoading(true);
      await load();
    } catch (err: unknown) {
      window.alert((err as { message?: string })?.message || '删除失败');
    }
  };
  
  // 收款方式中文
  const payMethodLabel = (m?: string) => {
    switch (m) {
      case '1': return '对公转账';
      case '2': return '现金';
      case '3': return '承兑汇票';
      case '4': return '其他';
      default: return m || '未注明';
    }
  };
  
  if (loading) {
    return <div className="py-20 text-center text-body text-grey-400">加载中...</div>;
  }
  if (!row) {
    return <div className="py-20 text-center text-body text-grey-400">合同不存在</div>;
  }

  const badge = statusBadge[row.status];

  return (
    <div className="space-y-6 animate-fade-in">
      <div className="flex items-center justify-between">
        <div className="flex items-center gap-3">
          <Link href={backHref} className="p-2 rounded-md text-grey-400 hover:text-primary hover:bg-primary-50 transition-colors" title="返回列表">
            <ArrowLeft size={18} />
          </Link>
          <div>
            <h2 className="text-h4 text-text-primary flex items-center gap-2">
              {row.contractNo}
              {badge && (
                <span className={`inline-flex items-center px-2 py-0.5 rounded-full text-caption font-medium ${badge.cls}`}>{badge.label}</span>
              )}
            </h2>
            <p className="text-body text-grey-400 mt-1">{row.contractName} · 合同详情</p>
          </div>
        </div>
        {row.followTitle && (
          <div className="max-w-sm">
            <p className="text-caption text-grey-400 mb-1">跟进主题</p>
            <p className="text-body text-text-primary truncate">{row.followTitle}</p>
          </div>
        )}
        <div className="flex items-center gap-2">
          <Button variant="outlined" onClick={() => setPrintDoc({ contract: row, payments })} title="打印合同信息（A4）">
            <Printer size={16} className="mr-1" />打印
          </Button>
          {canReview && row.status === 0 && (
            <>
              <Button variant="success" onClick={() => openReview('approve')} title="审核通过后合同生效">
                <CheckCircle2 size={16} className="mr-1" />审核通过
              </Button>
              <Button variant="error" onClick={() => openReview('reject')} title="驳回后业务员可修改再提交">
                <XCircle size={16} className="mr-1" />驳回
              </Button>
            </>
          )}
        </div>
      </div>

      {/* 基本信息 */}
      <Card>
        <CardContent>
          <div className="grid grid-cols-2 md:grid-cols-4 gap-6">
            <div>
              <p className="text-caption text-grey-400 mb-1">客户</p>
              {row.customerId ? (
                <Link href={`/business/customers/${row.customerId}`} className="text-primary text-body hover:underline">{row.customerName || row.companyName || '-'}</Link>
              ) : <p className="text-body text-text-primary">{row.companyName || '-'}</p>}
            </div>
            <div>
              <p className="text-caption text-grey-400 mb-1">合同金额</p>
              <p className="text-body text-text-primary font-medium">¥{(row.amount ?? 0).toLocaleString()}</p>
            </div>
            <div>
              <p className="text-caption text-grey-400 mb-1">已收 / 未收</p>
              <p className="text-body text-success">¥{(row.paidAmount ?? 0).toLocaleString()}</p>
              <p className="text-body text-warning">¥{(row.unpaidAmount ?? 0).toLocaleString()}</p>
            </div>
            <div>
              <p className="text-caption text-grey-400 mb-1">签订日期</p>
              <p className="text-body text-text-primary">{row.contractDate ? formatDate(row.contractDate, 'date') : '-'}</p>
            </div>
            <div>
              <p className="text-caption text-grey-400 mb-1">联系人</p>
              <p className="text-body text-text-primary">{row.contactName || '-'} {row.contactMobile && <span className="text-caption text-grey-400">· {row.contactMobile}</span>}</p>
            </div>
            <div>
              <p className="text-caption text-grey-400 mb-1">跟进人</p>
              <p className="text-body text-text-primary">{row.followUserName || '-'}</p>
            </div>
            <div>
              <p className="text-caption text-grey-400 mb-1">创建时间</p>
              <p className="text-body text-text-primary">{row.createTime ? formatDate(row.createTime, 'datetime') : '-'}</p>
            </div>
            {row.isLocked === 1 && (
              <div>
                <p className="text-caption text-grey-400 mb-1">锁定状态</p>
                <p className="text-body text-error">已锁定（不可修改）</p>
              </div>
            )}
          </div>
          {row.remark && (
            <div className="mt-6 pt-6 border-t border-border-color">
              <p className="text-caption text-grey-400 mb-1">备注</p>
              <p className="text-body text-text-primary">{row.remark}</p>
            </div>
          )}
          {row.status === 2 && row.reviewRemark && (
            <div className="mt-6 pt-6 border-t border-border-color">
              <p className="text-caption text-grey-400 mb-1">驳回原因</p>
              <p className="text-body text-error">{row.reviewRemark}</p>
            </div>
          )}
        </CardContent>
      </Card>

      {/* 构件交付进度（以构件支数为主账，吨为清单理论重推算的校验量） */}
      {progress && (
        <Card>
          <CardContent>
            <div className="flex items-center justify-between mb-4">
              <h3 className="text-body font-medium text-text-primary flex items-center gap-2">
                <Truck size={16} className="text-primary" />构件交付进度
                <span className="inline-flex items-center px-2 py-0.5 rounded-full text-caption font-medium bg-grey-100 text-grey-500">
                  {progressLabel[progress.status] || progress.status}
                </span>
                {progress.bomCount > 1 && (
                  <span className="inline-flex items-center px-1.5 py-0.5 rounded-full bg-warning-50 text-warning text-caption" title={`该合同共有 ${progress.bomCount} 份构件清单，需求只按生效清单统计`}>
                    {progress.bomCount} 份清单
                  </span>
                )}
              </h3>
              <Link href={`/warehouse/contract-progress?keyword=${encodeURIComponent(row.contractNo || '')}`} className="text-caption text-primary hover:underline">
                查看构件级明细
              </Link>
            </div>

            {progress.status === '4' ? (
              <p className="text-body text-grey-400 py-2">该合同尚未导入已审核的构件清单，无法按支数判定是否交付完成。</p>
            ) : (
              <>
                <div className="flex items-center gap-3 mb-5">
                  <div className="flex-1 h-2 rounded-full bg-grey-100 overflow-hidden">
                    <div className={`h-2 rounded-full ${progressTone[progress.status] || 'bg-grey-300'}`} style={{ width: `${Math.min(progress.progressPct || 0, 100)}%` }} />
                  </div>
                  <span className="text-h5 text-text-primary font-medium">{(progress.progressPct || 0).toFixed(2)}%</span>
                  {progress.rawProgressPct > 100 && (
                    <span className="text-caption text-error" title="已发支数超过清单需求支数">实际 {progress.rawProgressPct.toFixed(2)}%</span>
                  )}
                </div>
                <div className="grid grid-cols-2 md:grid-cols-4 gap-6">
                  <div>
                    <p className="text-caption text-grey-400 mb-1">需求支数<span className="text-grey-400">（生效清单 {progress.effectiveBomNo || '-'}）</span></p>
                    <p className="text-body text-text-primary font-medium">{(progress.requiredQty || 0).toLocaleString('zh-CN', { maximumFractionDigits: 0 })} 支</p>
                  </div>
                  <div>
                    <p className="text-caption text-grey-400 mb-1">已发支数</p>
                    <p className="text-body text-success font-medium">{(progress.shippedQty || 0).toLocaleString('zh-CN', { maximumFractionDigits: 0 })} 支</p>
                  </div>
                  <div>
                    <p className="text-caption text-grey-400 mb-1">剩余支数</p>
                    <p className="text-body text-warning font-medium">{(progress.remainQty || 0).toLocaleString('zh-CN', { maximumFractionDigits: 0 })} 支</p>
                  </div>
                  <div>
                    <p className="text-caption text-grey-400 mb-1">未发完构件</p>
                    <p className="text-body text-text-primary">{openCompCount} 项</p>
                  </div>
                  <div>
                    <p className="text-caption text-grey-400 mb-1">基准吨</p>
                    <p className="text-body text-text-primary">{(progress.baseTon || 0).toFixed(3)} 吨</p>
                  </div>
                  <div>
                    <p className="text-caption text-grey-400 mb-1">已发吨<span className="text-grey-400">（报甲方口径）</span></p>
                    <p className="text-body text-text-primary">{(progress.shippedTon || 0).toFixed(3)} 吨</p>
                  </div>
                  <div>
                    <p className="text-caption text-grey-400 mb-1">生产入库吨<span className="text-grey-400">（仅参考）</span></p>
                    <p className="text-body text-grey-500">{(progress.inboundTon || 0).toFixed(3)} 吨</p>
                  </div>
                  <div>
                    <p className="text-caption text-grey-400 mb-1">口径漂移</p>
                    <p className={`text-body font-medium ${Math.abs(progress.driftTon || 0) > 0.01 ? 'text-error' : 'text-grey-500'}`}>
                      {(progress.driftTon || 0).toFixed(3)} 吨
                    </p>
                  </div>
                </div>
              </>
            )}

            {(progress.warnings?.length ?? 0) > 0 && (
              <div className="mt-5 pt-5 border-t border-border-color space-y-1">
                {progress.warnings.map((w, i) => (
                  <p key={i} className="text-caption text-warning flex items-start gap-2">
                    <AlertTriangle size={14} className="flex-shrink-0 mt-0.5" />{w}
                  </p>
                ))}
              </div>
            )}
          </CardContent>
        </Card>
      )}

      {/* 收款记录 */}
      <Card>
        <CardContent>
          <div className="flex items-center justify-between mb-4">
            <h3 className="text-body font-medium text-text-primary flex items-center gap-2"><CheckCircle2 size={16} className="text-success" />收款记录</h3>
            {row.status === 1 && (row.amount ?? 0) > 0 && canWrite && (
              <Button size="sm" onClick={() => { setPayError(''); setPayOpen(true); }}>
                + 登记收款
              </Button>
            )}
          </div>
          <div className="flex items-center gap-6 mb-4 text-body">
            <span>已收：<span className="text-success font-medium">¥{(row.paidAmount ?? 0).toLocaleString()}</span></span>
            <span>未收：<span className="text-warning font-medium">¥{(row.unpaidAmount ?? 0).toLocaleString()}</span></span>
          </div>
          {payments.length === 0 ? (
            <p className="text-body text-grey-400 py-4 text-center">暂无收款记录</p>
          ) : (
            <div className="space-y-2">
              {payments.map(p => (
                <div key={p.id} className="flex items-center justify-between px-4 py-3 rounded-lg bg-success-50/40 border border-success-50">
                  <div>
                    <p className="text-body text-text-primary font-medium">¥{(p.amount ?? 0).toLocaleString()}</p>
                    <p className="text-caption text-grey-400 mt-0.5">
                      {p.payDate ? formatDate(p.payDate, 'date') : '-'} · {payMethodLabel(p.payMethod)}{p.remark ? ` · ${p.remark}` : ''}
                    </p>
                  </div>
                  {row.status === 1 && (
                    <button
                      onClick={() => handleDeletePayment(p)}
                      className="text-caption text-error hover:underline flex items-center gap-1"
                    >
                      <XCircle size={14} />删除
                    </button>
                  )}
                </div>
              ))}
            </div>
          )}
        </CardContent>
      </Card>
      
      {/* 合同文件 */}
      <Card>
        <CardContent>
          <div className="flex items-center justify-between mb-4">
            <h3 className="text-body font-medium text-text-primary flex items-center gap-2"><Paperclip size={16} className="text-primary" />合同文件</h3>
            {canFile && (
              <label className="inline-flex items-center px-3 py-1.5 rounded-md border border-border-color text-body text-grey-500 hover:border-primary hover:text-primary cursor-pointer transition-colors">
                {fileUploading
                  ? <Loader2 size={16} className="mr-1 animate-spin" />
                  : <Upload size={16} className="mr-1" />}
                {fileUploading ? '上传中…' : '上传附件'}
                <input
                  type="file"
                  className="hidden"
                  disabled={fileUploading}
                  accept=".pdf,.doc,.docx,.xls,.xlsx,.png,.jpg,.jpeg"
                  onChange={e => {
                    const f = e.target.files?.[0];
                    // 清空 input value：选同一个文件重试时 change 不会触发（浏览器认为值未变）
                    e.target.value = '';
                    if (f) void handleUploadFile(f);
                  }}
                />
              </label>
            )}
          </div>
          {!row.files?.length ? (
            <p className="text-body text-grey-400 py-4 text-center">{canFile ? '暂无附件，右上角可直接上传扫描件或电子合同' : '暂无附件'}</p>
          ) : (
            <div className="grid grid-cols-1 md:grid-cols-2 gap-3">
              {row.files.map(f => (
                <a
                  key={f.id}
                  href={f.filePath}
                  target="_blank"
                  rel="noreferrer"
                  className="flex items-center gap-3 px-4 py-3 rounded-lg border border-border-color hover:border-primary hover:bg-primary-50/40 transition-colors"
                >
                  <FileText size={18} className="text-primary flex-shrink-0" />
                  <span className="text-body text-text-primary truncate">{f.fileName}</span>
                </a>
              ))}
            </div>
          )}
          {fileError && <div className="mt-3 px-3 py-2 rounded-md bg-error-50 text-error text-body">{fileError}</div>}
        </CardContent>
      </Card>

      {/* 关联生产订单 */}
      <Card>
        <CardContent>
          <h3 className="text-body font-medium text-text-primary mb-4 flex items-center gap-2"><Factory size={16} className="text-primary" />关联生产订单</h3>
          <div className="overflow-x-auto">
            <table className="w-full">
              <thead>
                <tr className="border-b border-border-color">
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">订单号</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">产品</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">数量</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">计划交期</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">完成进度</th>
                </tr>
              </thead>
              <tbody>
                {productionOrders.length === 0 ? (
                  <tr><td colSpan={5} className="py-8 text-center text-body text-grey-400">
                    暂无生产订单。合同审核生效后会自动生成待传BOM清单的订单，也可在 <Link href="/production/orders" className="text-primary hover:underline">生产订单</Link> 中新建。
                  </td></tr>
                ) : productionOrders.map(o => (
                  <tr key={o.id} className="border-b border-border-color hover:bg-hover-color transition-colors">
                    <td className="py-3 px-3">
                      <Link href={`/production/orders/${o.id}`} className="text-primary text-body hover:underline font-medium">{o.orderNo}</Link>
                    </td>
                    <td className="py-3 px-3 text-body text-text-primary">{o.productName}</td>
                    <td className="py-3 px-3 text-body text-text-primary">{o.productQuantity} <span className="text-caption text-grey-400">{o.unit || ''}</span></td>
                    <td className="py-3 px-3 text-body text-grey-500">{o.deliveryDate ? formatDate(o.deliveryDate, 'date') : '-'}</td>
                    <td className="py-3 px-3">
                      <div className="flex items-center gap-2">
                        <div className="w-24 h-1.5 rounded-full bg-grey-100 overflow-hidden">
                          <div className="h-full rounded-full bg-primary" style={{ width: `${Math.min(o.completionRate ?? 0, 100)}%` }} />
                        </div>
                        <span className="text-caption text-grey-500">{o.completionRate ?? 0}%</span>
                      </div>
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        </CardContent>
      </Card>

      {/* 审核弹窗（通过 / 驳回） */}
      <Modal
        open={reviewOpen}
        onClose={() => setReviewOpen(false)}
        title={reviewAction === 'approve' ? `审核通过 - ${row.contractNo}` : `驳回 - ${row.contractNo}`}
        width="max-w-sm"
        footer={<>
          <Button variant="outlined" onClick={() => setReviewOpen(false)} disabled={reviewing}>取消</Button>
          {reviewAction === 'approve'
            ? <Button onClick={handleReview} disabled={reviewing} loading={reviewing}><CheckCircle2 size={16} className="mr-1" />确认通过</Button>
            : <Button variant="error" onClick={handleReview} disabled={reviewing} loading={reviewing}>确认驳回</Button>}
        </>}
      >
        <div className="space-y-3">
          <p className="text-body text-text-primary">
            {reviewAction === 'approve'
              ? `确定通过合同「${row.contractName}」的审核吗？通过后合同生效。`
              : `确定驳回合同「${row.contractName}」吗？驳回后业务员需修改后重新提交。`}
          </p>
          <Input label={reviewAction === 'approve' ? '审核意见（可选）' : '驳回原因（必填）'} placeholder={reviewAction === 'approve' ? '请输入审核意见' : '请填写驳回原因'} value={reviewRemark} onChange={e => setReviewRemark(e.target.value)} />
          {reviewError && <div className="px-3 py-2 rounded-md bg-error-50 text-error text-body">{reviewError}</div>}
        </div>
      </Modal>
      {/* 登记收款弹窗 */}
      <Modal
        open={payOpen}
        onClose={() => setPayOpen(false)}
        title={`登记收款 - ${row.contractNo}`}
        width="max-w-sm"
        footer={<>
          <Button variant="outlined" onClick={() => setPayOpen(false)} disabled={paying}>取消</Button>
          <Button onClick={handleCreatePayment} disabled={paying} loading={paying}><CheckCircle2 size={16} className="mr-1" />确认登记</Button>
        </>}
      >
        <div className="space-y-3">
          <Input label="收款金额（元）" placeholder="请输入本次收款金额" value={payAmount} onChange={e => setPayAmount(e.target.value)} />
          <Input label="收款日期" type="date" value={payDate} onChange={e => setPayDate(e.target.value)} />
          <div>
            <p className="text-caption text-grey-400 mb-1.5">收款方式</p>
            <div className="flex gap-2">
              {[['1', '对公转账'], ['2', '现金'], ['3', '承兑汇票'], ['4', '其他']].map(([v, label]) => (
                <button
                  key={v}
                  type="button"
                  onClick={() => setPayMethod(v)}
                  className={`px-3 py-1.5 rounded-lg border text-body transition-colors ${payMethod === v ? 'border-primary bg-primary-50 text-primary font-medium' : 'border-border-color text-grey-500 hover:border-primary'}`}
                >
                  {label}
                </button>
              ))}
            </div>
          </div>
          <Input label="备注（选填）" placeholder="如：首付款、进度款" value={payRemark} onChange={e => setPayRemark(e.target.value)} />
          {payError && <div className="px-3 py-2 rounded-md bg-error-50 text-error text-body">{payError}</div>}
        </div>
      </Modal>

      {/* 合同打印层：屏幕隐藏，window.print() 时按 A4 输出 */}
      {printDoc && (
        <PrintDoc>
          <div className="print-sheet">
            <ContractPrintSheet contract={printDoc.contract} payments={printDoc.payments} />
          </div>
        </PrintDoc>
      )}
    </div>
  );
}
