'use client';

import React, { useState, useEffect } from 'react';
import Link from 'next/link';
import { Card, CardContent } from '@/components/ui/Card';
import { Button } from '@/components/ui/Button';
import { Input } from '@/components/ui/Input';
import { Select } from '@/components/ui/Select';
import { Pagination } from '@/components/ui/Pagination';
import { Modal } from '@/components/ui/Modal';
import { Drawer } from '@/components/ui/Drawer';
import { DatePicker } from '@/components/ui/DatePicker';
import { Tooltip } from '@/components/ui/Tooltip';
import { Checkbox } from '@/components/ui/Checkbox';
import { PrintDoc } from '@/components/PrintDoc';
import { ContractPrintSheet } from '@/components/business/ContractPrintSheet';
import { businessApi, warehouseApi, ContractRow, ContractProgressRow, ContractForm, CustomerRow, ContractDetailData, ContractPaymentRow } from '@/lib/api';
import { formatDate } from '@/lib/utils';
import { useListUrlSync } from '@/hooks/use-list-url-sync';
import { useTenant } from '@/hooks/use-tenant';
import { usePermission } from '@/hooks/usePermission';
import { Search, RotateCw, FileText, Clock, CheckCircle2, XCircle, CheckCheck, AlertTriangle, Plus, Pencil, Loader2, Printer } from 'lucide-react';

const statusOptions = [
  { label: '全部状态', value: '' },
  { label: '待审核', value: '0' },
  { label: '已生效', value: '1' },
  { label: '已驳回', value: '2' },
  { label: '失败签约', value: '3' },
];

// 状态展示配置
const statusBadge: Record<number, { label: string; cls: string }> = {
  0: { label: '待审核', cls: 'bg-warning-50 text-warning' },
  1: { label: '已生效', cls: 'bg-success-50 text-success' },
  2: { label: '已驳回', cls: 'bg-danger-50 text-danger' },
  3: { label: '失败签约', cls: 'bg-grey-100 text-grey-500' },
};

// 构件交付状态色（主账为支数，吨为派生值）
const progressTone: Record<string, string> = {
  '0': 'bg-grey-300', '1': 'bg-warning', '2': 'bg-success', '3': 'bg-error', '4': 'bg-grey-300',
};

/** 表单里的日期一律用 YYYY-MM-DD（DatePicker 口径），提交时再转 RFC3339 */
const emptyContractForm = {
  tenantId: 0,
  contractName: '',
  customerId: 0,
  customerName: '',
  amount: '',
  contractDate: '',
  startDate: '',
  endDate: '',
  deliveryDate: '',
  deliveryAddress: '',
  contactName: '',
  contactMobile: '',
  companyName: '',
  remark: '',
};

export default function BusinessContractsPage() {
  const [rows, setRows] = useState<ContractRow[]>([]);
  const [total, setTotal] = useState(0);
  // 构件交付进度（来自仓库域聚合接口，按 contractId 关联补列）
  const [progressMap, setProgressMap] = useState<Record<number, ContractProgressRow>>({});
  const [loading, setLoading] = useState(false);
  const [pageNum, setPageNum] = useState(1);
  const [pageSize] = useState(10);
  const [keyword, setKeyword] = useState('');
  const [status, setStatus] = useState('');
  const [refreshKey, setRefreshKey] = useState(0);
  // 勾选打印：一份合同一页；列表接口不带收款流水，打印前逐份取详情
  const [selectedIds, setSelectedIds] = useState<number[]>([]);
  const [printDocs, setPrintDocs] = useState<{ contract: ContractDetailData; payments: ContractPaymentRow[] }[]>([]);
  const [printing, setPrinting] = useState(false);
  // 审核弹窗状态
  const [reviewTarget, setReviewTarget] = useState<ContractRow | null>(null);
  const [reviewAction, setReviewAction] = useState<'approve' | 'reject'>('approve');
  const [reviewRemark, setReviewRemark] = useState('');
  const [reviewError, setReviewError] = useState('');
  const [submitting, setSubmitting] = useState(false);
  // 租户：S 顶栏筛选 + 列表租户列；仅超级管理员可审核合同
  const { isAdmin, selectedTenantId, tenantParams, tenants, TenantHeader, tenantCell } = useTenant();
  // PC 代录：业务员不装 APP 也能建档/改合同（后端同一接口，提交后仍走审核）
  const { can } = usePermission();
  const canWrite = can('business:contract:edit');
  const canReview = can('business:contract:review');
  const [formOpen, setFormOpen] = useState(false);
  const [editId, setEditId] = useState<number | null>(null);
  const [customers, setCustomers] = useState<CustomerRow[]>([]);
  const [formData, setFormData] = useState(emptyContractForm);
  const [formError, setFormError] = useState('');
  const [saving, setSaving] = useState(false);

  // 查询条件与 URL 同步：跳详情/返回时保持分页筛选
  const { detailHref } = useListUrlSync('/business/contracts', { pageNum, keyword, status, setPageNum, setKeyword, setStatus });

  useEffect(() => {
    let ignore = false;
    setLoading(true);
    (async () => {
      try {
        const params: Record<string, unknown> = { pageNum, pageSize };
        if (keyword) params.query = keyword;
        if (status) params.status = status;
        tenantParams(params);
        const res = await businessApi.contractsPage(params);
        if (!ignore) {
          setRows(res.rows || []);
          setTotal(res.total || 0);
          // 翻页/筛选/刷新后清空勾选，避免打印到当前页以外的合同
          setSelectedIds([]);
        }
      } catch { /* ignore */ } finally {
        if (!ignore) setLoading(false);
      }
    })();
    return () => { ignore = true; };
  }, [pageNum, pageSize, keyword, status, selectedTenantId, refreshKey]);

  // 交付进度全量拉取（接口按合同返回，与本页分页无关，切换租户/刷新时重取）
  useEffect(() => {
    let ignore = false;
    (async () => {
      try {
        const params: Record<string, unknown> = {};
        tenantParams(params);
        const list = await warehouseApi.progress.list(params);
        if (!ignore) {
          const map: Record<number, ContractProgressRow> = {};
          (list || []).forEach(p => { map[p.contractId] = p; });
          setProgressMap(map);
        }
      } catch { /* 进度缺失不影响合同列表 */ }
    })();
    return () => { ignore = true; };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [selectedTenantId, refreshKey]);

  const handleSearch = () => { setPageNum(1); setRefreshKey(k => k + 1); };
  const handleReset = () => { setKeyword(''); setStatus(''); setPageNum(1); setRefreshKey(k => k + 1); };

  // ===== 打印 =====

  const allSelected = rows.length > 0 && rows.every(r => selectedIds.includes(r.id));

  const toggleSelectAll = (checked: boolean) => {
    setSelectedIds(checked ? rows.map(r => r.id) : []);
  };

  const toggleSelect = (id: number) => {
    setSelectedIds(prev => prev.includes(id) ? prev.filter(x => x !== id) : [...prev, id]);
  };

  /** 按 id 逐份取详情+收款流水，按传入顺序渲染 A4 打印层 */
  const handlePrint = async (ids: number[]) => {
    if (!ids.length || printing) return;
    setPrinting(true);
    try {
      const docs = await Promise.all(ids.map(async contractId => {
        const [contract, payments] = await Promise.all([
          businessApi.contractDetail(contractId),
          // 收款流水失败不影响合同正文打印
          businessApi.contractPayments(contractId).catch(() => [] as ContractPaymentRow[]),
        ]);
        return { contract, payments: payments || [] };
      }));
      setPrintDocs(docs);
    } catch (err: unknown) {
      alert((err as { message?: string })?.message || '获取合同详情失败');
    } finally {
      setPrinting(false);
    }
  };

  const handlePrintSelected = () => {
    handlePrint(rows.filter(r => selectedIds.includes(r.id)).map(r => r.id));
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

  // 打开审核弹窗（通过/驳回）
  const openReview = (row: ContractRow, action: 'approve' | 'reject') => {
    setReviewTarget(row);
    setReviewAction(action);
    setReviewRemark('');
    setReviewError('');
  };

  // 提交审核：通过 → 已生效；驳回 → 已驳回（原因必填）
  const handleReview = async () => {
    if (!reviewTarget) return;
    if (reviewAction === 'reject' && !reviewRemark.trim()) {
      setReviewError('驳回必须填写原因');
      return;
    }
    setSubmitting(true);
    try {
      await businessApi.reviewContract(reviewTarget.id, reviewAction, reviewRemark.trim());
      setReviewTarget(null);
      setRefreshKey(k => k + 1);
    } catch (err: unknown) {
      setReviewError((err as { message?: string })?.message || '操作失败');
    } finally {
      setSubmitting(false);
    }
  };

  // ===== 合同录入 =====

  /** date 输入值转后端 ISO（Go 侧 contract_date 是 time.Time，纯日期无法解析） */
  const toIso = (s: string) => (s ? `${s}T00:00:00+08:00` : undefined);
  /** 后端时间转 date 输入框格式 */
  const toDateInput = (s?: string | null) => (s ? s.slice(0, 10) : '');

  const loadCustomers = () => {
    if (customers.length > 0) return;
    businessApi.allCustomers().then(setCustomers).catch(() => { /* 下拉拉不到不阻塞填写 */ });
  };

  const openCreate = () => {
    setEditId(null);
    setFormError('');
    // 租户默认跟随顶栏当前选中值：留 0 时超管漏选就会把合同建到默认租户 1 的空账上
    setFormData({ ...emptyContractForm, tenantId: selectedTenantId || 0 });
    setFormOpen(true);
    loadCustomers();
  };

  // 客户是按租户隔离的主数据，先定租户再选客户，否则选了别家客户必然对不上账
  const customerChoices = formData.tenantId
    ? customers.filter(c => !c.tenantId || c.tenantId === formData.tenantId)
    : customers;

  // 修改：后端 PUT 只回写已传字段，故先取详情把联系人/备注等列表没带的字段补齐，避免存空值
  const openEdit = async (row: ContractRow) => {
    setFormError('');
    setFormData({
      tenantId: row.tenantId || 0,
      contractName: row.contractName || '',
      customerId: row.customerId || 0,
      customerName: row.customerName || '',
      amount: row.amount != null ? String(row.amount) : '',
      contractDate: toDateInput(row.contractDate),
      startDate: toDateInput(row.startDate),
      endDate: toDateInput(row.endDate),
      deliveryDate: toDateInput(row.deliveryDate),
      deliveryAddress: '',
      contactName: '',
      contactMobile: '',
      companyName: row.companyName || '',
      remark: '',
    });
    setEditId(row.id);
    setFormOpen(true);
    loadCustomers();
    try {
      const d = await businessApi.contractDetail(row.id);
      setFormData(prev => ({
        ...prev,
        contactName: d.contactName || '',
        contactMobile: d.contactMobile || '',
        companyName: d.companyName || prev.companyName,
        remark: d.remark || '',
      }));
    } catch { /* 详情缺失时仍可保存列表已带的字段 */ }
  };

  const pickCustomer = (v: string) => {
    const c = customers.find(x => String(x.id) === v);
    setFormData(prev => ({
      ...prev,
      customerId: c ? c.id : 0,
      customerName: c?.customerName || '',
      contactName: prev.contactName || c?.contact || '',
      contactMobile: prev.contactMobile || c?.phone || '',
      deliveryAddress: prev.deliveryAddress || c?.address || '',
    }));
  };

  const handleSubmit = async () => {
    setFormError('');
    if (!editId && isAdmin && !formData.tenantId) { setFormError('请选择归属租户'); return; }
    if (!formData.contractName.trim()) { setFormError('合同名称不能为空'); return; }
    if (!formData.customerId) { setFormError('请选择客户'); return; }
    if (!formData.contractDate) { setFormError('请选择签订日期'); return; }
    const amount = Number(formData.amount);
    if (!(amount > 0)) { setFormError('合同金额必须大于 0'); return; }
    const payload: ContractForm = {
      contractName: formData.contractName.trim(),
      customerId: formData.customerId,
      customerName: formData.customerName,
      amount,
      contractDate: toIso(formData.contractDate) as string,
      startDate: toIso(formData.startDate),
      endDate: toIso(formData.endDate),
      deliveryDate: toIso(formData.deliveryDate),
      deliveryAddress: formData.deliveryAddress || undefined,
      contactName: formData.contactName || undefined,
      contactMobile: formData.contactMobile || undefined,
      companyName: formData.companyName || undefined,
      remark: formData.remark || undefined,
    };
    // 仅新建时传租户：修改不改归属（后端 UpdateContract 不写 tenant_id）
    if (!editId && formData.tenantId) payload.tenantId = formData.tenantId;
    setSaving(true);
    try {
      if (editId) await businessApi.updateContract(editId, payload);
      else await businessApi.createContract(payload);
      setFormOpen(false);
      setPageNum(1);
      setRefreshKey(k => k + 1);
    } catch (err: unknown) {
      setFormError((err as { message?: string })?.message || '保存失败');
    } finally {
      setSaving(false);
    }
  };

  const pendingCount = rows.filter(r => r.status === 0).length;
  const statCards = [
    { key: '', label: '合同总数', value: total, icon: FileText, bg: 'bg-primary-50', color: 'text-primary' },
    { key: '0', label: '待审核', value: status === '0' ? total : pendingCount, icon: Clock, bg: 'bg-warning-50', color: 'text-warning' },
    { key: '1', label: '已生效', value: status === '1' ? total : rows.filter(r => r.status === 1).length, icon: CheckCircle2, bg: 'bg-success-50', color: 'text-success' },
  ];

  return (
    <div className="space-y-6 animate-fade-in">
      <div className="flex items-center justify-between">
        <div>
          <h2 className="text-h4 text-text-primary">合同管理</h2>
          <p className="text-body text-grey-400 mt-1">业务员创建合同后需管理员审核，审核生效后可转生产订单</p>
        </div>
        {canWrite && (
          <Button onClick={openCreate} title="新建合同"><Plus size={16} className="mr-1" />新建合同</Button>
        )}
      </div>

      {/* 统计卡（纯展示） */}
      <div className="grid grid-cols-1 sm:grid-cols-3 gap-6">
        {statCards.map(item => {
          const Icon = item.icon;
          return (
            <Card key={item.key || 'all'} bordered={false}>
              <div className="flex items-center gap-4">
                <div className={`w-12 h-12 rounded-lg ${item.bg} ${item.color} flex items-center justify-center flex-shrink-0`}>
                  <Icon size={24} />
                </div>
                <div>
                  <p className="text-caption text-grey-400 mb-0.5">{item.label}</p>
                  <p className="text-h3 text-text-primary font-bold leading-none">{item.value}</p>
                </div>
              </div>
            </Card>
          );
        })}
      </div>

      {/* 搜索区 */}
      <Card>
        <CardContent>
          <div className="flex flex-wrap items-end gap-4">
            <div className="w-64">
              <Input label="合同名称/编号/联系人" placeholder="输入搜索" value={keyword} onChange={e => setKeyword(e.target.value)} onKeyDown={e => e.key === 'Enter' && handleSearch()} />
            </div>
            <div className="w-36">
              <Select label="状态" value={status} options={statusOptions} onChange={v => { setStatus(v); setPageNum(1); setRefreshKey(k => k + 1); }} />
            </div>
            <div className="flex gap-2">
              <Button variant="outlined" onClick={handleSearch} title="搜索"><Search size={16} className="mr-1" />搜索</Button>
              <Button variant="text" onClick={handleReset} title="重置"><RotateCw size={16} className="mr-1" />重置</Button>
            </div>
          </div>
        </CardContent>
      </Card>

      {/* 列表 */}
      <Card>
        <CardContent>
          <div className="mb-3 flex flex-wrap items-center justify-between gap-3">
            <p className="text-caption text-grey-400">勾选合同可一次打印多张（每张单独一页），也可点击合同编号前的打印图标单张打印</p>
            <div className="flex items-center gap-2">
              {selectedIds.length > 0 && <span className="text-caption text-grey-400">已选 {selectedIds.length} 张</span>}
              <Button size="sm" variant="outlined" disabled={selectedIds.length === 0 || printing} loading={printing} onClick={handlePrintSelected} title="打印勾选的合同">
                {!printing && <Printer size={14} className="mr-1" />}打印选中
              </Button>
            </div>
          </div>
          <div className="overflow-x-auto">
            <table className="w-full">
              <thead>
                <tr className="border-b border-border-color">
                  <th className="w-10 py-3 pl-3 pr-0">
                    <Checkbox checked={allSelected} onChange={toggleSelectAll} disabled={rows.length === 0} />
                  </th>
                  <th className="w-10 py-3 px-1" />
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">合同编号</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">合同名称</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">客户</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">金额</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">签订日期</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">跟进人</th>
                  {TenantHeader}
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">构件交付进度</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">状态</th>
                  {canReview && <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">审核</th>}
                </tr>
              </thead>
              <tbody>
                {loading ? (
                  <tr><td colSpan={10 + (isAdmin ? 1 : 0) + (canReview ? 1 : 0)} className="py-12 text-center text-body text-grey-400">加载中...</td></tr>
                ) : rows.length === 0 ? (
                  <tr><td colSpan={10 + (isAdmin ? 1 : 0) + (canReview ? 1 : 0)} className="py-12 text-center text-body text-grey-400">暂无合同</td></tr>
                ) : rows.map(row => (
                  <tr key={row.id} className="border-b border-border-color hover:bg-hover-color transition-colors">
                    <td className="py-3 pl-3 pr-0">
                      <Checkbox checked={selectedIds.includes(row.id)} onChange={() => toggleSelect(row.id)} />
                    </td>
                    <td className="py-3 px-1">
                      <Tooltip content="打印合同">
                        <button onClick={() => handlePrint([row.id])} disabled={printing} className="p-1.5 rounded-md text-grey-400 hover:text-primary hover:bg-primary-50 transition-colors disabled:opacity-40">
                          <Printer size={15} />
                        </button>
                      </Tooltip>
                    </td>
                    <td className="py-3 px-3">
                      <Link href={detailHref(row.id)} className="text-primary text-body hover:underline font-medium">{row.contractNo}</Link>
                    </td>
                    <td className="py-3 px-3 text-body text-text-primary max-w-[260px] truncate">{row.contractName}</td>
                    <td className="py-3 px-3 text-body text-grey-500">{row.customerName || row.companyName || '-'}</td>
                    <td className="py-3 px-3 text-body text-text-primary">¥{(row.amount ?? 0).toLocaleString()}</td>
                    <td className="py-3 px-3 text-body text-grey-500">{row.contractDate ? formatDate(row.contractDate, 'date') : '-'}</td>
                    <td className="py-3 px-3 text-body text-grey-500">{row.followUserName || '-'}</td>
                    {tenantCell(row.tenantId)}
                    <td className="py-3 px-3">
                      {(() => {
                        const p = progressMap[row.id];
                        if (!p) return <span className="text-caption text-grey-400">-</span>;
                        if (p.status === '4') return <span className="text-caption text-grey-400">未导入构件清单</span>;
                        const bar = progressTone[p.status] || 'bg-grey-300';
                        return (
                          <Link
                            href={`/warehouse/contract-progress?keyword=${encodeURIComponent(row.contractNo || '')}`}
                            className="block w-40 group"
                            title={`需求 ${p.requiredQty} 支 / 已发 ${p.shippedQty} 支，基准 ${p.baseTon} 吨`}
                          >
                            <div className="flex items-center gap-2">
                              <div className="flex-1 h-1.5 rounded-full bg-grey-100 overflow-hidden">
                                <div className={`h-1.5 rounded-full ${bar}`} style={{ width: `${Math.min(p.progressPct || 0, 100)}%` }} />
                              </div>
                              <span className="text-caption text-grey-500 w-11 text-right group-hover:text-primary">{(p.progressPct || 0).toFixed(0)}%</span>
                            </div>
                            <p className="text-caption text-grey-400 mt-0.5">
                              {p.shippedQty}/{p.requiredQty} 支
                              <span className="text-grey-400"> · {p.shippedTon.toFixed(1)}/{p.baseTon.toFixed(1)} 吨</span>
                              {(p.warnings?.length ?? 0) > 0 && (
                                <span className="ml-1 text-error" title={p.warnings.join('\n')}><AlertTriangle size={12} className="inline" /></span>
                              )}
                            </p>
                          </Link>
                        );
                      })()}
                    </td>
                    <td className="py-3 px-3">
                      <div className="flex items-center gap-1">
                        {(() => {
                          const badge = statusBadge[row.status];
                          return badge ? (
                            <span className={`inline-flex items-center px-2 py-0.5 rounded-full text-caption font-medium ${badge.cls}`}>{badge.label}</span>
                          ) : (
                            <span className="inline-flex items-center px-2 py-0.5 rounded-full text-caption font-medium bg-grey-100 text-grey-500">未知</span>
                          );
                        })()}
                        {/* 已生效合同不在 PC 改（避免绕过审核变更已定稿数据） */}
                        {canWrite && (row.status === 0 || row.status === 2) ? (
                          <Tooltip content="修改合同">
                            <button onClick={() => openEdit(row)} className="p-1.5 rounded-md text-grey-400 hover:text-primary hover:bg-primary-50 transition-colors">
                              <Pencil size={14} />
                            </button>
                          </Tooltip>
                        ) : null}
                      </div>
                    </td>
                    {canReview && (
                      <td className="py-3 px-3">
                        {row.status === 0 ? (
                          <div className="flex items-center gap-1">
                            <Tooltip content="审核通过"><button onClick={() => openReview(row, 'approve')} className="p-1.5 rounded-md text-grey-400 hover:text-success hover:bg-success-50 transition-colors"><CheckCheck size={15} /></button></Tooltip>
                            <Tooltip content="驳回"><button onClick={() => openReview(row, 'reject')} className="p-1.5 rounded-md text-grey-400 hover:text-error hover:bg-error-50 transition-colors"><XCircle size={15} /></button></Tooltip>
                          </div>
                        ) : (
                          <span className="text-caption text-grey-400">-</span>
                        )}
                      </td>
                    )}
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
          <Pagination current={pageNum} pageSize={pageSize} total={total} onChange={setPageNum} />
        </CardContent>
      </Card>

      {/* 审核弹窗（通过 / 驳回） */}
      <Modal
        open={reviewTarget !== null}
        onClose={() => setReviewTarget(null)}
        title={reviewAction === 'approve' ? `审核通过 - ${reviewTarget?.contractNo || ''}` : `驳回 - ${reviewTarget?.contractNo || ''}`}
        width="max-w-sm"
        footer={<>
          <Button variant="outlined" onClick={() => setReviewTarget(null)} disabled={submitting}>取消</Button>
          {reviewAction === 'approve'
            ? <Button onClick={handleReview} disabled={submitting} loading={submitting}><CheckCircle2 size={16} className="mr-1" />确认通过</Button>
            : <Button variant="error" onClick={handleReview} disabled={submitting} loading={submitting}>确认驳回</Button>}
        </>}
      >
        <div className="space-y-3">
          <p className="text-body text-text-primary">
            {reviewAction === 'approve'
              ? `确定通过合同「${reviewTarget?.contractName || reviewTarget?.contractNo}」的审核吗？通过后合同生效。`
              : `确定驳回合同「${reviewTarget?.contractName || reviewTarget?.contractNo}」吗？驳回后业务员需修改后重新提交。`}
          </p>
          <Input label={reviewAction === 'approve' ? '审核意见（可选）' : '驳回原因（必填）'} placeholder={reviewAction === 'approve' ? '请输入审核意见' : '请填写驳回原因'} value={reviewRemark} onChange={e => setReviewRemark(e.target.value)} />
          {reviewError && <div className="px-3 py-2 rounded-md bg-error-50 text-error text-body">{reviewError}</div>}
        </div>
      </Modal>

      {/* 新建 / 修改合同 */}
      <Drawer
        open={formOpen}
        onClose={() => setFormOpen(false)}
        title={editId ? `修改合同 - ${formData.contractName || editId}` : '新建合同'}
        width="max-w-xl"
        footer={<>
          <Button variant="outlined" title="取消" onClick={() => setFormOpen(false)}>取消</Button>
          <Button title={editId ? '保存修改' : '提交合同'} onClick={handleSubmit} disabled={saving}>
            {saving && <Loader2 size={16} className="mr-1 animate-spin" />}{editId ? '保存修改' : '提交合同'}
          </Button>
        </>}
      >
        <div className="space-y-4">
          <p className="text-caption text-grey-400">
            {editId ? '合同编号与归属租户不可修改；保存后仍为待审核，需管理员审核生效。' : '提交后为待审核状态，需管理员审核生效；合同编号由后端生成。'}
          </p>
          {/* 所属租户：仅新建且超级管理员可选，其他情况后端强制当前租户 */}
          {isAdmin && !editId && (
            <Select label="所属租户" value={String(formData.tenantId)}
              options={[{ label: '请选择租户', value: '0' }, ...tenants.filter(t => t.status === '0').map(t => ({ label: t.name, value: String(t.id) }))]}
              onChange={v => setFormData({ ...formData, tenantId: Number(v), customerId: 0, customerName: '' })} />
          )}
          <Input label="合同名称" placeholder="请输入合同名称" value={formData.contractName}
            onChange={e => setFormData({ ...formData, contractName: e.target.value })} />
          <div className="grid grid-cols-2 gap-4">
            <Select label="客户" value={formData.customerId ? String(formData.customerId) : ''}
              options={[{ label: '请选择客户', value: '' }, ...customerChoices.map(c => ({ label: c.customerName, value: String(c.id) }))]}
              onChange={pickCustomer} />
            <Input label="合同金额（元）" type="number" placeholder="0.00" value={formData.amount}
              onChange={e => setFormData({ ...formData, amount: e.target.value })} />
          </div>
          <div className="grid grid-cols-3 gap-4">
            <DatePicker label="签订日期" value={formData.contractDate} onChange={v => setFormData({ ...formData, contractDate: v })} />
            <DatePicker label="开始日期" value={formData.startDate} onChange={v => setFormData({ ...formData, startDate: v })} />
            <DatePicker label="结束日期" value={formData.endDate} onChange={v => setFormData({ ...formData, endDate: v })} />
          </div>
          <div className="grid grid-cols-2 gap-4">
            <DatePicker label="交付日期" value={formData.deliveryDate} onChange={v => setFormData({ ...formData, deliveryDate: v })} />
            <Input label="乙方公司" placeholder="选填" value={formData.companyName}
              onChange={e => setFormData({ ...formData, companyName: e.target.value })} />
          </div>
          <div className="grid grid-cols-2 gap-4">
            <Input label="联系人" placeholder="选填，默认取客户联系人" value={formData.contactName}
              onChange={e => setFormData({ ...formData, contactName: e.target.value })} />
            <Input label="联系电话" placeholder="选填" value={formData.contactMobile}
              onChange={e => setFormData({ ...formData, contactMobile: e.target.value })} />
          </div>
          <Input label="交付地址" placeholder="选填，默认取客户地址" value={formData.deliveryAddress}
            onChange={e => setFormData({ ...formData, deliveryAddress: e.target.value })} />
          <Input label="备注" placeholder="选填" value={formData.remark}
            onChange={e => setFormData({ ...formData, remark: e.target.value })} />
          {formError && <div className="px-3 py-2 rounded-md bg-error-50 text-error text-body">{formError}</div>}
        </div>
      </Drawer>

      {/* 合同打印层：屏幕隐藏，window.print() 时按 A4 输出 */}
      {printDocs.length > 0 && (
        <PrintDoc>
          {printDocs.map((doc, idx) => (
            <div className="print-sheet" key={doc.contract.id}>
              <ContractPrintSheet contract={doc.contract} payments={doc.payments} index={idx + 1} total={printDocs.length} />
            </div>
          ))}
        </PrintDoc>
      )}
    </div>
  );
}
