'use client';

import React, { useState, useEffect } from 'react';
import Link from 'next/link';
import { Card, CardContent } from '@/components/ui/Card';
import { Button } from '@/components/ui/Button';
import { Input } from '@/components/ui/Input';
import { Select } from '@/components/ui/Select';
import { Pagination } from '@/components/ui/Pagination';
import { Drawer } from '@/components/ui/Drawer';
import { DatePicker } from '@/components/ui/DatePicker';
import { Tooltip } from '@/components/ui/Tooltip';
import { businessApi, IntentRow, CustomerRow } from '@/lib/api';
import { formatDate } from '@/lib/utils';
import { useListUrlSync } from '@/hooks/use-list-url-sync';
import { useTenant } from '@/hooks/use-tenant';
import { usePermission } from '@/hooks/usePermission';
import { Search, RotateCw, Target, FileText, Plus, Pencil, Loader2 } from 'lucide-react';
import { useAuthStore } from '@/store/auth-store';

/** 意向状态（0待报价 1已报价 2已成交 3已流失） */
const INTENT_STATUS: Record<string, { label: string; cls: string }> = {
  '0': { label: '待报价', cls: 'bg-warning-50 text-warning' },
  '1': { label: '已报价', cls: 'bg-info-50 text-info' },
  '2': { label: '已成交', cls: 'bg-success-50 text-success' },
  '3': { label: '已流失', cls: 'bg-grey-100 text-grey-600' },
};

const statusOptions = [
  { label: '全部', value: '' },
  { label: '待报价', value: '0' },
  { label: '已报价', value: '1' },
  { label: '已成交', value: '2' },
  { label: '已流失', value: '3' },
];

const intentStatusOptions = statusOptions.slice(1);

/**
 * 日期字段用 YYYY-MM-DD（DatePicker 口径），提交时转 RFC3339：
 * 后端 expected_date / deadline 映射为 time.Time，纯日期会让 json 解析失败，
 * 口径与业务端 APP 的 intent_edit_page、合同页一致。
 */
const emptyIntentForm = {
  tenantId: 0,
  customerId: 0,
  customerName: '',
  productName: '',
  expectedDate: '',
  deadline: '',
  status: '0',
  remark: '',
};

export default function BusinessIntentsPage() {
  const [rows, setRows] = useState<IntentRow[]>([]);
  const [total, setTotal] = useState(0);
  const [loading, setLoading] = useState(false);
  const [pageNum, setPageNum] = useState(1);
  const [pageSize] = useState(10);
  const [keyword, setKeyword] = useState('');
  const [status, setStatus] = useState('');
  const [refreshKey, setRefreshKey] = useState(0);
  const [pendingCount, setPendingCount] = useState(0);
  // 租户：S 顶栏筛选 + 列表租户列
  const { isAdmin, selectedTenantId, tenantParams, tenants, TenantHeader, tenantCell } = useTenant();
  // PC 代录意向：业务员不装 APP 也能建档（意向无审核环节，建完即可转合同）
  const { can } = usePermission();
  const canWrite = can('business:intent:edit');
  const nickName = useAuthStore(s => s.loginResponse?.nickName || s.loginResponse?.userName || '');
  const [formOpen, setFormOpen] = useState(false);
  const [editId, setEditId] = useState<number | null>(null);
  const [customers, setCustomers] = useState<CustomerRow[]>([]);
  const [formData, setFormData] = useState(emptyIntentForm);
  const [formError, setFormError] = useState('');
  const [saving, setSaving] = useState(false);

  // 查询条件与 URL 同步：跳详情/返回时保持分页筛选
  const { detailHref } = useListUrlSync('/business/intents', { pageNum, keyword, status, setPageNum, setKeyword, setStatus });

  useEffect(() => {
    let ignore = false;
    setLoading(true);
    (async () => {
      try {
        const params: Record<string, unknown> = { pageNum, pageSize };
        if (keyword) params.keyword = keyword;
        if (status) params.status = status;
        tenantParams(params);
        const res = await businessApi.intents(params);
        if (!ignore) {
          setRows(res.rows || []);
          setTotal(res.total || 0);
        }
      } catch { /* ignore */ } finally {
        if (!ignore) setLoading(false);
      }
    })();
    return () => { ignore = true; };
  }, [pageNum, pageSize, keyword, status, selectedTenantId, refreshKey]);

  useEffect(() => {
    businessApi.intentPendingCount(tenantParams({})).then(res => setPendingCount(res ?? 0)).catch(() => {});
  }, [selectedTenantId, refreshKey]);

  const handleSearch = () => { setPageNum(1); setRefreshKey(k => k + 1); };
  const handleReset = () => { setKeyword(''); setStatus(''); setPageNum(1); setRefreshKey(k => k + 1); };

  // ===== 意向录入 =====

  /** date 输入值转后端 ISO（意向日期列是 time.Time，纯日期无法解析） */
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
    // 租户默认跟随顶栏当前选中值：留 0 时超管漏选就会把意向建到默认租户 1 的空账上
    setFormData({ ...emptyIntentForm, tenantId: selectedTenantId || 0 });
    setFormOpen(true);
    loadCustomers();
  };

  // 客户是按租户隔离的主数据，先定租户再选客户，否则选了别家客户必然对不上账
  const customerChoices = formData.tenantId
    ? customers.filter(c => !c.tenantId || c.tenantId === formData.tenantId)
    : customers;

  // 修改：意向列表字段已齐全，直接用行数据回填（详情接口字段名一致，不额外拉取）
  const openEdit = (row: IntentRow) => {
    setFormError('');
    setFormData({
      tenantId: row.tenantId || 0,
      customerId: row.customerId || 0,
      customerName: row.customerName || '',
      productName: row.productName || '',
      expectedDate: toDateInput(row.expectedDate),
      deadline: toDateInput(row.deadline),
      status: row.status || '0',
      remark: row.remark || '',
    });
    setEditId(row.id);
    setFormOpen(true);
    loadCustomers();
  };

  const pickCustomer = (v: string) => {
    const c = customers.find(x => String(x.id) === v);
    setFormData(prev => ({ ...prev, customerId: c ? c.id : 0, customerName: c?.customerName || '' }));
  };

  const handleSubmit = async () => {
    setFormError('');
    if (!editId && isAdmin && !formData.tenantId) { setFormError('请选择归属租户'); return; }
    if (!editId && !formData.customerId) { setFormError('请选择客户'); return; }
    if (!formData.productName.trim()) { setFormError('产品名称不能为空'); return; }
    setSaving(true);
    try {
      if (editId) {
        // 后端 PUT 逐字段判空：客户与归属不可改，只提交可编辑字段
        await businessApi.updateIntent(editId, {
          productName: formData.productName.trim(),
          expectedDate: toIso(formData.expectedDate),
          deadline: toIso(formData.deadline),
          status: formData.status,
          remark: formData.remark,
        });
      } else {
        await businessApi.createIntent({
          tenantId: formData.tenantId || undefined,
          customerId: formData.customerId,
          customerName: formData.customerName,
          productName: formData.productName.trim(),
          expectedDate: toIso(formData.expectedDate),
          deadline: toIso(formData.deadline),
          status: formData.status,
          remark: formData.remark,
          // 后端 CreatorName 不参与自动填充（列表「跟进人」取此列），代录时留操作人
          handler: nickName || undefined,
        });
      }
      setFormOpen(false);
      setPageNum(1);
      setRefreshKey(k => k + 1);
    } catch (err: unknown) {
      setFormError((err as { message?: string })?.message || '保存失败');
    } finally {
      setSaving(false);
    }
  };

  const statCards = [
    { key: '', label: '意向总数', value: rows.length ? total : 0, icon: Target, bg: 'bg-primary-50', color: 'text-primary' },
    { key: '0', label: '待报价', value: status === '0' ? total : pendingCount, icon: Target, bg: 'bg-warning-50', color: 'text-warning' },
    { key: '2', label: '已成交', value: status === '2' ? total : 0, icon: FileText, bg: 'bg-success-50', color: 'text-success' },
  ];

  return (
    <div className="space-y-6 animate-fade-in">
      <div className="flex items-center justify-between">
        <div>
          <h2 className="text-h4 text-text-primary">销售意向</h2>
          <p className="text-body text-grey-400 mt-1">意向记录客户报价需求，成交后可直接生成合同进入生产（APP 与 PC 均可录入）</p>
        </div>
        <div className="flex items-center gap-3">
          {pendingCount > 0 && (
            <span className="inline-flex items-center px-3 py-1.5 rounded-full text-body font-medium bg-warning-50 text-warning">
              {pendingCount} 条待报价意向
            </span>
          )}
          {canWrite && (
            <Button onClick={openCreate} title="新建意向"><Plus size={16} className="mr-1" />新建意向</Button>
          )}
        </div>
      </div>

      {/* 统计卡 */}
      <div className="grid grid-cols-1 sm:grid-cols-3 gap-6">
        {statCards.map(item => {
          const Icon = item.icon;
          return (
            <Card key={item.key || 'all'} bordered={false} className="!shadow-none">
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
              <Input label="产品/客户" placeholder="输入搜索" value={keyword} onChange={e => setKeyword(e.target.value)} onKeyDown={e => e.key === 'Enter' && handleSearch()} />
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
          <div className="overflow-x-auto">
            <table className="w-full">
              <thead>
                <tr className="border-b border-border-color">
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">意向单号</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">客户</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">产品</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">期望交付</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">跟进人</th>
                  {TenantHeader}
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">状态</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">创建时间</th>
                  {canWrite && <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">操作</th>}
                </tr>
              </thead>
              <tbody>
                {loading ? (
                  <tr><td colSpan={canWrite ? 9 : 8} className="py-12 text-center text-body text-grey-400">加载中...</td></tr>
                ) : rows.length === 0 ? (
                  <tr><td colSpan={canWrite ? 9 : 8} className="py-12 text-center text-body text-grey-400">暂无销售意向</td></tr>
                ) : rows.map(row => {
                  const st = INTENT_STATUS[row.status] || { label: row.status, cls: 'bg-grey-100 text-grey-600' };
                  return (
                    <tr key={row.id} className="border-b border-border-color hover:bg-hover-color transition-colors">
                      <td className="py-3 px-3">
                        <Link href={detailHref(row.id)} className="text-primary text-body hover:underline font-medium">{row.intentNo || `#${row.id}`}</Link>
                      </td>
                      <td className="py-3 px-3 text-body text-text-primary">{row.customerName || '-'}</td>
                      <td className="py-3 px-3 text-body text-text-primary">{row.productName}</td>
                      <td className="py-3 px-3 text-body text-grey-500">{row.expectedDate ? formatDate(row.expectedDate, 'date') : '-'}</td>
                      <td className="py-3 px-3 text-body text-grey-500">{row.handler || '-'}</td>
                      {tenantCell(row.tenantId)}
                      <td className="py-3 px-3"><span className={`inline-flex items-center px-2 py-0.5 rounded-full text-caption font-medium ${st.cls}`}>{st.label}</span></td>
                      <td className="py-3 px-3 text-body text-grey-500 text-sm">{row.createTime ? formatDate(row.createTime, 'date') : '-'}</td>
                      {/* 已转合同的意向不允许再改，避免与合同数据不一致 */}
                      {canWrite && (
                        <td className="py-3 px-3">
                          {row.contractId ? (
                            <span className="text-caption text-grey-400">已转合同</span>
                          ) : (
                            <Tooltip content="修改意向">
                              <button onClick={() => openEdit(row)} className="p-1.5 rounded-md text-grey-400 hover:text-primary hover:bg-primary-50 transition-colors">
                                <Pencil size={14} />
                              </button>
                            </Tooltip>
                          )}
                        </td>
                      )}
                    </tr>
                  );
                })}
              </tbody>
            </table>
          </div>
          <Pagination current={pageNum} pageSize={pageSize} total={total} onChange={setPageNum} />
        </CardContent>
      </Card>

      {/* 新建 / 修改意向 */}
      <Drawer
        open={formOpen}
        onClose={() => setFormOpen(false)}
        title={editId ? `修改意向 - ${formData.productName || editId}` : '新建意向'}
        width="max-w-xl"
        footer={<>
          <Button variant="outlined" title="取消" onClick={() => setFormOpen(false)}>取消</Button>
          <Button title={editId ? '保存修改' : '提交意向'} onClick={handleSubmit} disabled={saving}>
            {saving && <Loader2 size={16} className="mr-1 animate-spin" />}{editId ? '保存修改' : '提交意向'}
          </Button>
        </>}
      >
        <div className="space-y-4">
          <p className="text-caption text-grey-400">
            {editId
              ? '意向单号、客户与归属租户不可修改；已转合同的意向需从合同侧修改。'
              : '意向无审核环节，提交后即为待报价；成交后在详情页转合同。'}
          </p>
          {/* 所属租户：仅新建且超级管理员可选，其他情况后端强制当前租户 */}
          {isAdmin && !editId && (
            <Select label="所属租户" value={String(formData.tenantId)}
              options={[{ label: '请选择租户', value: '0' }, ...tenants.filter(t => t.status === '0').map(t => ({ label: t.name, value: String(t.id) }))]}
              onChange={v => setFormData({ ...formData, tenantId: Number(v), customerId: 0, customerName: '' })} />
          )}
          {editId ? (
            <Input label="客户" value={formData.customerName} disabled />
          ) : (
            <Select label="客户" value={formData.customerId ? String(formData.customerId) : ''}
              options={[{ label: '请选择客户', value: '' }, ...customerChoices.map(c => ({ label: c.customerName, value: String(c.id) }))]}
              onChange={pickCustomer} />
          )}
          <Input label="产品名称" placeholder="请输入产品名称" value={formData.productName}
            onChange={e => setFormData({ ...formData, productName: e.target.value })} />
          <Select label="状态" value={formData.status} options={intentStatusOptions}
            onChange={v => setFormData({ ...formData, status: v })} />
          <div className="grid grid-cols-2 gap-4">
            <DatePicker label="预计交付" value={formData.expectedDate} onChange={v => setFormData({ ...formData, expectedDate: v })} />
            <DatePicker label="合同截止" value={formData.deadline} onChange={v => setFormData({ ...formData, deadline: v })} />
          </div>
          <Input label="备注" placeholder="选填" value={formData.remark}
            onChange={e => setFormData({ ...formData, remark: e.target.value })} />
          {formError && <div className="px-3 py-2 rounded-md bg-error-50 text-error text-body">{formError}</div>}
        </div>
      </Drawer>
    </div>
  );
}
