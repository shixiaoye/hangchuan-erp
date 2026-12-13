'use client';

import React, { useState, useEffect, useRef } from 'react';
import Link from 'next/link';
import { Card, CardContent } from '@/components/ui/Card';
import { Button } from '@/components/ui/Button';
import { Input } from '@/components/ui/Input';
import { Drawer } from '@/components/ui/Drawer';
import { Select } from '@/components/ui/Select';
import { Pagination } from '@/components/ui/Pagination';
import { businessApi, CustomerRow } from '@/lib/api';
import { formatDate, parseTagField, birthdayInfo } from '@/lib/utils';
import { useListUrlSync } from '@/hooks/use-list-url-sync';
import { useTenant } from '@/hooks/use-tenant';
import { usePermission } from '@/hooks/usePermission';
import { Search, RotateCw, Plus, Loader2, Building2, Users, Pencil } from 'lucide-react';

/** 标签胶囊输入：回车/逗号添加，点击 × 删除 */
function TagInput({ label, value, onChange, tone }: {
  label: string;
  value: string[];
  onChange: (v: string[]) => void;
  /** info=兴趣爱好（浅蓝），primary=标签（主色），与详情页胶囊配色一致 */
  tone: 'info' | 'primary';
}) {
  const [draft, setDraft] = useState('');
  const inputRef = useRef<HTMLInputElement>(null);

  const add = () => {
    const t = draft.trim();
    if (t && !value.includes(t)) onChange([...value, t]);
    setDraft('');
  };

  const chipCls = tone === 'info' ? 'bg-info-50 text-info' : 'bg-primary-50 text-primary';

  return (
    <div>
      <p className="block mb-1.5 text-body font-medium text-text-primary">{label}</p>
      <div
        onClick={() => inputRef.current?.focus()}
        className="min-h-[42px] w-full px-2 py-1.5 text-body rounded-md border border-input-border bg-[rgba(0,0,0,0.025)] focus-within:border-primary focus-within:shadow-[0_0_0_2px_var(--color-primary-light)] outline-none transition-colors duration-200 flex flex-wrap items-center gap-1.5 cursor-text"
      >
        {value.map(v => (
          <span key={v} className={`inline-flex items-center gap-1 px-2 py-0.5 rounded-full ${chipCls} text-caption whitespace-nowrap`}>
            {v}
            <button
              type="button"
              onClick={(e) => { e.stopPropagation(); onChange(value.filter(x => x !== v)); }}
              className="hover:text-error leading-none"
              title="删除"
            >×</button>
          </span>
        ))}
        <input
          ref={inputRef}
          value={draft}
          onChange={e => setDraft(e.target.value)}
          onKeyDown={e => { if (e.key === 'Enter' || e.key === ',' || e.key === '，') { e.preventDefault(); add(); } }}
          onBlur={add}
          placeholder={value.length ? '' : '输入后回车添加'}
          className="flex-1 min-w-[90px] bg-transparent outline-none text-body placeholder:text-grey-300"
        />
      </div>
    </div>
  );
}

const emptyForm = {
  tenantId: 0,
  customerName: '', contact: '', phone: '', address: '', companyEmail: '',
  contactBirthday: '', contactHobby: [] as string[], contactTags: [] as string[],
  invoiceCompany: '', invoiceNumber: '', invoiceBank: '', invoiceBankNum: '', invoiceMobile: '', invoiceAddress: '',
  receivingPerson: '', receivingMobile: '', receivingAddress: '',
  financialPerson: '', financialMobile: '',
};

export default function BusinessCustomersPage() {
  const [rows, setRows] = useState<CustomerRow[]>([]);
  const [total, setTotal] = useState(0);
  const [loading, setLoading] = useState(false);
  const [pageNum, setPageNum] = useState(1);
  const [pageSize] = useState(10);
  const [keyword, setKeyword] = useState('');
  const [refreshKey, setRefreshKey] = useState(0);
  // 编辑
  const [editOpen, setEditOpen] = useState(false);
  const [editing, setEditing] = useState<CustomerRow | null>(null);
  const [form, setForm] = useState({ ...emptyForm });
  const [submitting, setSubmitting] = useState(false);
  const [formError, setFormError] = useState('');
  // 租户：S 顶栏筛选 + 列表租户列 + 抽屉所属租户下拉
  const { isAdmin, tenants, selectedTenantId, tenantParams, TenantHeader, tenantCell } = useTenant();
  // 客户主数据维护（新增/编辑）受按钮权限控制，详情为只读不拦
  const { can } = usePermission();
  const canWrite = can('business:customer:edit');

  // 查询条件与 URL 同步：跳详情/返回时保持分页筛选（客户列表无状态筛选）
  const { detailHref } = useListUrlSync('/business/customers', { pageNum, keyword, setPageNum, setKeyword }, { statusKey: null });

  useEffect(() => {
    let ignore = false;
    setLoading(true);
    (async () => {
      try {
        const params: Record<string, unknown> = { pageNum, pageSize };
        if (keyword) params.keyword = keyword;
        tenantParams(params);
        const res = await businessApi.customers(params);
        if (!ignore) {
          setRows(res.rows || []);
          setTotal(res.total || 0);
        }
      } catch { /* ignore */ } finally {
        if (!ignore) setLoading(false);
      }
    })();
    return () => { ignore = true; };
  }, [pageNum, pageSize, keyword, selectedTenantId, refreshKey]);

  const handleSearch = () => { setPageNum(1); setRefreshKey(k => k + 1); };
  const handleReset = () => { setKeyword(''); setPageNum(1); setRefreshKey(k => k + 1); };

  const openCreate = () => {
    setEditing(null);
    setForm({ ...emptyForm });
    setFormError('');
    setEditOpen(true);
  };

  const openEdit = (c: CustomerRow) => {
    setEditing(c);
    setForm({
      tenantId: c.tenantId || 0,
      customerName: c.customerName || '', contact: c.contact || '', phone: c.phone || '', address: c.address || '', companyEmail: c.companyEmail || '',
      contactBirthday: c.contactBirthday || '', contactHobby: parseTagField(c.contactHobby || ''), contactTags: parseTagField(c.contactTags || ''),
      invoiceCompany: c.invoiceCompany || '', invoiceNumber: c.invoiceNumber || '', invoiceBank: c.invoiceBank || '', invoiceBankNum: c.invoiceBankNum || '', invoiceMobile: c.invoiceMobile || '', invoiceAddress: c.invoiceAddress || '',
      receivingPerson: c.receivingPerson || '', receivingMobile: c.receivingMobile || '', receivingAddress: c.receivingAddress || '',
      financialPerson: c.financialPerson || '', financialMobile: c.financialMobile || '',
    });
    setFormError('');
    setEditOpen(true);
  };

  const handleSave = async () => {
    setFormError('');
    if (!form.customerName) { setFormError('请填写客户名称'); return; }
    setSubmitting(true);
    try {
      // 标签字段以 JSON 数组字符串存储（与现有数据格式一致）
      const payload = {
        ...form,
        contactHobby: JSON.stringify(form.contactHobby),
        contactTags: JSON.stringify(form.contactTags),
      };
      if (editing) {
        await businessApi.updateCustomer(editing.id, payload);
      } else {
        await businessApi.createCustomer(payload);
      }
      setEditOpen(false);
      setPageNum(1);
      setRefreshKey(k => k + 1);
    } catch (err: unknown) {
      setFormError((err as { message?: string })?.message || '保存失败');
    } finally {
      setSubmitting(false);
    }
  };

  const set = (k: keyof typeof emptyForm) => (e: React.ChangeEvent<HTMLInputElement>) =>
    setForm(prev => ({ ...prev, [k]: e.target.value }));

  return (
    <div className="space-y-6 animate-fade-in">
      <div className="flex items-center justify-between">
        <div>
          <h2 className="text-h4 text-text-primary">客户管理</h2>
          <p className="text-body text-grey-400 mt-1">客户档案统一维护，业务员 APP 端跟进，意向→合同→生产订单全链路追溯</p>
        </div>
        {canWrite && (
          <Button onClick={openCreate} title="新增客户"><Plus size={16} className="mr-1" />新增客户</Button>
        )}
      </div>

      {/* 搜索区 */}
      <Card>
        <CardContent>
          <div className="flex flex-wrap items-end gap-4">
            <div className="w-64">
              <Input label="客户名称/联系人/电话" placeholder="输入搜索" value={keyword} onChange={e => setKeyword(e.target.value)} onKeyDown={e => e.key === 'Enter' && handleSearch()} />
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
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">客户</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">联系人/电话</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">生日</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">发票信息</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">收货信息</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">财务信息</th>
                  {TenantHeader}
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">创建时间</th>
                  <th className="text-center py-3 px-3 text-caption font-medium text-grey-400 uppercase">操作</th>
                </tr>
              </thead>
              <tbody>
                {loading ? (
                  <tr><td colSpan={isAdmin ? 8 : 7} className="py-12 text-center text-body text-grey-400">加载中...</td></tr>
                ) : rows.length === 0 ? (
                  <tr><td colSpan={isAdmin ? 8 : 7} className="py-12 text-center text-body text-grey-400">暂无客户</td></tr>
                ) : rows.map(row => {
                  const tags = parseTagField(row.contactTags || '');
                  const bd = birthdayInfo(row.contactBirthday);
                  return (
                  <tr key={row.id} className="border-b border-border-color hover:bg-hover-color transition-colors">
                    <td className="py-3 px-3 min-w-[150px]">
                      <Link href={detailHref(row.id)} className="text-primary text-body hover:underline font-medium">{row.customerName}</Link>
                      <p className="text-caption text-grey-400">{row.companyType === 2 ? '重点客户' : '普通客户'}</p>
                      {tags.length > 0 && (
                        <div className="flex flex-wrap gap-1 mt-1">
                          {tags.slice(0, 3).map(t => (
                            <span key={t} className="px-1.5 py-0.5 rounded-full bg-primary-50 text-primary text-caption whitespace-nowrap">{t}</span>
                          ))}
                          {tags.length > 3 && (
                            <span className="px-1.5 py-0.5 rounded-full bg-grey-100 text-grey-500 text-caption">+{tags.length - 3}</span>
                          )}
                        </div>
                      )}
                    </td>
                    <td className="py-3 px-3 min-w-[100px]">
                      <p className="text-body text-text-primary">{row.contact || '-'}</p>
                      <p className="text-caption text-grey-500">{row.phone || ''}</p>
                    </td>
                    {/* 生日：今天/临近（7 天内）高亮展示 */}
                    <td className="py-3 px-3 min-w-[86px]">
                      {bd ? (
                        <div>
                          <p className={`text-body font-medium ${bd.days === 0 ? 'text-error' : bd.days <= 7 ? 'text-warning' : 'text-grey-600'}`}>{bd.mmdd}</p>
                          {bd.days === 0 ? (
                            <span className="inline-flex px-1.5 py-0.5 rounded-full bg-error-50 text-error text-caption mt-0.5 whitespace-nowrap">今天生日</span>
                          ) : bd.days <= 7 ? (
                            <span className="inline-flex px-1.5 py-0.5 rounded-full bg-warning-50 text-warning text-caption mt-0.5 whitespace-nowrap">{bd.days === 1 ? '明天生日' : `${bd.days} 天后`}</span>
                          ) : null}
                        </div>
                      ) : (
                        <span className="text-body text-grey-300">-</span>
                      )}
                    </td>
                    <td className="py-3 px-3 max-w-[200px] min-w-[140px]">
                      <p className="text-body text-grey-600 truncate">{row.invoiceCompany || '-'}</p>
                      <p className="text-caption text-grey-400 truncate">{row.invoiceNumber ? `税号 ${row.invoiceNumber}` : ''}</p>
                    </td>
                    <td className="py-3 px-3 max-w-[200px] min-w-[140px]">
                      <p className="text-body text-grey-600 truncate">{row.receivingPerson ? `${row.receivingPerson}${row.receivingMobile ? ` ${row.receivingMobile}` : ''}` : '-'}</p>
                      <p className="text-caption text-grey-400 truncate">{row.receivingAddress || ''}</p>
                    </td>
                    <td className="py-3 px-3 min-w-[110px]">
                      <p className="text-body text-grey-600">{row.financialPerson || '-'}</p>
                      <p className="text-caption text-grey-400">{row.financialMobile || ''}</p>
                    </td>
                    {tenantCell(row.tenantId)}
                    <td className="py-3 px-3 text-body text-grey-500 text-sm whitespace-nowrap">{row.createTime ? formatDate(row.createTime, 'date') : '-'}</td>
                    <td className="py-3 px-3">
                      <div className="flex items-center justify-center gap-1">
                        {canWrite && <button onClick={() => openEdit(row)} className="p-1.5 rounded-md text-grey-400 hover:text-info hover:bg-info-50 transition-colors" title="编辑客户"><Pencil size={15} /></button>}
                        <Link href={detailHref(row.id)}><Button size="sm" variant="text" title="查看详情">详情</Button></Link>
                      </div>
                    </td>
                  </tr>
                  );
                })}
              </tbody>
            </table>
          </div>
          <Pagination current={pageNum} pageSize={pageSize} total={total} onChange={setPageNum} />
        </CardContent>
      </Card>

      {/* 新增/编辑抽屉 */}
      <Drawer
        open={editOpen}
        onClose={() => !submitting && setEditOpen(false)}
        title={editing ? `编辑客户 - ${editing.customerName}` : '新增客户'}
        width="max-w-2xl"
        footer={<>
          <Button variant="outlined" title="取消" onClick={() => setEditOpen(false)} disabled={submitting}>取消</Button>
          <Button title="保存" onClick={handleSave} disabled={submitting}>{submitting && <Loader2 size={16} className="mr-1 animate-spin" />}保存</Button>
        </>}
      >
        <div className="space-y-4 pr-2">
          {/* 所属租户：仅超级管理员显示下拉，租户用户归属当前租户 */}
          {isAdmin && (
            <Select label="所属租户" value={String(form.tenantId)} options={[{ label: '请选择租户', value: '0' }, ...tenants.filter(t => t.status === '0').map(t => ({ label: t.name, value: String(t.id) }))]} onChange={v => setForm(prev => ({ ...prev, tenantId: Number(v) }))} />
          )}
          <div className="grid grid-cols-2 gap-4">
            <Input label="客户名称 *" value={form.customerName} onChange={set('customerName')} />
            <Input label="联系人" value={form.contact} onChange={set('contact')} />
            <Input label="联系电话" value={form.phone} onChange={set('phone')} />
            <Input label="公司邮箱" value={form.companyEmail} onChange={set('companyEmail')} />
          </div>
          <Input label="地址" value={form.address} onChange={set('address')} />
          <div className="grid grid-cols-3 gap-4">
            <Input label="联系人生日" value={form.contactBirthday} onChange={set('contactBirthday')} />
            <TagInput label="兴趣爱好" value={form.contactHobby} onChange={v => setForm(prev => ({ ...prev, contactHobby: v }))} tone="info" />
            <TagInput label="客户标签" value={form.contactTags} onChange={v => setForm(prev => ({ ...prev, contactTags: v }))} tone="primary" />
          </div>
          <p className="text-caption text-grey-400 border-t border-border-color pt-3">发票信息</p>
          <div className="grid grid-cols-2 gap-4">
            <Input label="发票抬头" value={form.invoiceCompany} onChange={set('invoiceCompany')} />
            <Input label="税号" value={form.invoiceNumber} onChange={set('invoiceNumber')} />
            <Input label="开户行" value={form.invoiceBank} onChange={set('invoiceBank')} />
            <Input label="银行账号" value={form.invoiceBankNum} onChange={set('invoiceBankNum')} />
            <Input label="发票电话" value={form.invoiceMobile} onChange={set('invoiceMobile')} />
            <Input label="发票地址" value={form.invoiceAddress} onChange={set('invoiceAddress')} />
          </div>
          <p className="text-caption text-grey-400 border-t border-border-color pt-3">收货信息</p>
          <div className="grid grid-cols-2 gap-4">
            <Input label="收货人" value={form.receivingPerson} onChange={set('receivingPerson')} />
            <Input label="收货电话" value={form.receivingMobile} onChange={set('receivingMobile')} />
          </div>
          <Input label="收货地址" value={form.receivingAddress} onChange={set('receivingAddress')} />
          <p className="text-caption text-grey-400 border-t border-border-color pt-3">财务信息</p>
          <div className="grid grid-cols-2 gap-4">
            <Input label="财务联系人" value={form.financialPerson} onChange={set('financialPerson')} />
            <Input label="财务电话" value={form.financialMobile} onChange={set('financialMobile')} />
          </div>
          {formError && <div className="px-3 py-2 rounded-md bg-error-50 text-error text-body">{formError}</div>}
        </div>
      </Drawer>
    </div>
  );
}
