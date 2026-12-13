'use client';

import React, { useState, useEffect } from 'react';
import Link from 'next/link';
import { Card, CardContent } from '@/components/ui/Card';
import { Button } from '@/components/ui/Button';
import { Input } from '@/components/ui/Input';
import { Select } from '@/components/ui/Select';
import { Drawer } from '@/components/ui/Drawer';
import { Tooltip } from '@/components/ui/Tooltip';
import { Pagination } from '@/components/ui/Pagination';
import { purchaseApi, SupplierRow } from '@/lib/api';
import { formatDate } from '@/lib/utils';
import { useListUrlSync } from '@/hooks/use-list-url-sync';
import { useTenant } from '@/hooks/use-tenant';
import { usePermission } from '@/hooks/usePermission';
import { Search, RotateCw, Plus, Eye, Loader2, Pencil, Trash2, Building2, BadgeCheck, Users, CircleOff } from 'lucide-react';

export default function PurchaseSuppliersPage() {
  const [suppliers, setSuppliers] = useState<SupplierRow[]>([]);
  const [total, setTotal] = useState(0);
  const [loading, setLoading] = useState(false);
  const [pageNum, setPageNum] = useState(1);
  const [pageSize] = useState(10);
  const [searchKeyword, setSearchKeyword] = useState('');
  const [searchStatus, setSearchStatus] = useState('');
  const [stats, setStats] = useState({ total: 0, active: 0, inactive: 0 });
  const [refreshKey, setRefreshKey] = useState(0);
  // 租户：S 顶栏筛选 + 列表租户列 + 抽屉所属租户
  const { isAdmin, tenants, selectedTenantId, tenantParams, TenantHeader, tenantCell } = useTenant();
  // 供应商档案的新增/编辑/删除归一个维护权限
  const { can } = usePermission();
  const canWrite = can('purchase:supplier:edit');

  // 查询条件与 URL 同步：跳详情/返回时保持分页筛选
  const { detailHref } = useListUrlSync('/purchase/suppliers', { pageNum, keyword: searchKeyword, status: searchStatus, setPageNum, setKeyword: setSearchKeyword, setStatus: setSearchStatus }, { keywordKey: 'searchKeyword', statusKey: 'searchStatus' });
  // 新增/编辑
  const [editOpen, setEditOpen] = useState(false);
  const [editing, setEditing] = useState<SupplierRow | null>(null);
  const [submitting, setSubmitting] = useState(false);
  const [formError, setFormError] = useState('');
  const [formData, setFormData] = useState({
    tenantId: 0,
    supplierName: '', contactPerson: '', contactPhone: '', contactMobile: '', contactEmail: '',
    contactAddress: '', province: '', city: '', mainProducts: '', paymentTerms: '',
    deliveryCycle: '', settlementMethod: '', remark: '', status: '1',
  });
  const [deleting, setDeleting] = useState(false);

  /** 加载供应商列表 */
  useEffect(() => {
    let ignore = false;
    setLoading(true);
    (async () => {
      try {
        const params: Record<string, unknown> = { pageNum, pageSize };
        if (searchKeyword) params.searchValue = searchKeyword;
        if (searchStatus) params.status = searchStatus;
        tenantParams(params);
        const res = await purchaseApi.suppliers.list(params);
        if (!ignore) {
          setSuppliers(res.rows || []);
          setTotal(res.total || 0);
        }
      } catch { /* ignore */ } finally {
        if (!ignore) setLoading(false);
      }
    })();
    return () => { ignore = true; };
  }, [pageNum, pageSize, searchKeyword, searchStatus, selectedTenantId, refreshKey]);

  /** 加载统计 */
  useEffect(() => {
    purchaseApi.suppliers.statistics(tenantParams({})).then(setStats).catch(() => {});
  }, [selectedTenantId, refreshKey]);

  const handleSearch = () => { setPageNum(1); setRefreshKey(k => k + 1); };
  const handleReset = () => { setSearchKeyword(''); setSearchStatus(''); setPageNum(1); setRefreshKey(k => k + 1); };
  const handleStatFilter = (status: string) => { setSearchStatus(status); setPageNum(1); setRefreshKey(k => k + 1); };

  const openCreate = () => {
    setEditing(null);
    setFormError('');
    setFormData({
      tenantId: 0,
      supplierName: '', contactPerson: '', contactPhone: '', contactMobile: '', contactEmail: '',
      contactAddress: '', province: '', city: '', mainProducts: '', paymentTerms: '',
      deliveryCycle: '', settlementMethod: '', remark: '', status: '1',
    });
    setEditOpen(true);
  };

  const openEdit = (s: SupplierRow) => {
    setEditing(s);
    setFormError('');
    setFormData({
      tenantId: s.tenantId || 0,
      supplierName: s.supplierName || '', contactPerson: s.contactPerson || '', contactPhone: s.contactPhone || '',
      contactMobile: s.contactMobile || '', contactEmail: s.contactEmail || '',
      contactAddress: s.contactAddress || '', province: s.province || '', city: s.city || '',
      mainProducts: s.mainProducts || '', paymentTerms: s.paymentTerms || '',
      deliveryCycle: s.deliveryCycle != null ? String(s.deliveryCycle) : '', settlementMethod: s.settlementMethod || '',
      remark: s.remark || '', status: s.status || '1',
    });
    setEditOpen(true);
  };

  const handleSave = async () => {
    setFormError('');
    if (!formData.supplierName.trim()) { setFormError('供应商名称不能为空'); return; }
    setSubmitting(true);
    try {
      const payload = {
        ...formData,
        deliveryCycle: formData.deliveryCycle ? Number(formData.deliveryCycle) : undefined,
      };
      if (editing) {
        await purchaseApi.suppliers.update(editing.id, payload);
      } else {
        await purchaseApi.suppliers.create(payload);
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

  const handleDelete = async (s: SupplierRow) => {
    if (!window.confirm(`确定删除供应商「${s.supplierName}」吗？`)) return;
    setDeleting(true);
    try {
      await purchaseApi.suppliers.delete(s.id);
      setRefreshKey(k => k + 1);
    } catch { /* ignore */ } finally {
      setDeleting(false);
    }
  };

  const statCards = [
    { key: '', label: '供应商总数', value: stats.total, icon: Building2, bg: 'bg-primary-50', color: 'text-primary' },
    { key: '1', label: '合作中', value: stats.active, icon: BadgeCheck, bg: 'bg-success-50', color: 'text-success' },
    { key: '0', label: '已停用', value: stats.inactive, icon: CircleOff, bg: 'bg-grey-100', color: 'text-grey-600' },
  ];

  const statusOptions = [
    { label: '全部', value: '' },
    { label: '合作中', value: '1' },
    { label: '已停用', value: '0' },
  ];

  return (
    <div className="space-y-6 animate-fade-in">
      <div className="flex items-center justify-between">
        <div>
          <h2 className="text-h4 text-text-primary">供应商管理</h2>
          <p className="text-body text-grey-400 mt-1">供应商档案维护 · 物料-供应商映射决定拆单自动分配结果</p>
        </div>
        {canWrite && (
          <Button onClick={openCreate} title="新增供应商"><Plus size={16} className="mr-1" />新增供应商</Button>
        )}
      </div>

      {/* 统计卡 */}
      <div className="grid grid-cols-1 sm:grid-cols-2 xl:grid-cols-3 gap-6">
        {statCards.map(item => {
          const Icon = item.icon;
          const active = searchStatus === item.key;
          return (
            <Card key={item.key || 'all'} bordered={false} hover onClick={() => handleStatFilter(item.key)}>
              <div className={`flex items-center gap-4 ${active ? 'opacity-100' : ''}`}>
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
              <Input label="关键字" placeholder="名称/联系人/电话" value={searchKeyword} onChange={e => setSearchKeyword(e.target.value)} onKeyDown={e => e.key === 'Enter' && handleSearch()} />
            </div>
            <div className="w-36">
              <Select label="状态" value={searchStatus} options={statusOptions} onChange={setSearchStatus} />
            </div>
            <div className="flex gap-2">
              <Button variant="outlined" onClick={handleSearch} title="搜索"><Search size={16} className="mr-1" />搜索</Button>
              <Button variant="text" onClick={handleReset} title="重置搜索条件"><RotateCw size={16} className="mr-1" />重置</Button>
            </div>
          </div>
        </CardContent>
      </Card>

      {/* 供应商列表 */}
      <Card>
        <CardContent>
          <div className="overflow-x-auto">
            <table className="w-full">
              <thead>
                <tr className="border-b border-border-color">
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">供应商</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">联系人</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">主营产品</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">交期/结算</th>
                  {TenantHeader}
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">状态</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">创建时间</th>
                  <th className="text-center py-3 px-3 text-caption font-medium text-grey-400 uppercase">操作</th>
                </tr>
              </thead>
              <tbody>
                {loading ? (
                  <tr><td colSpan={isAdmin ? 8 : 7} className="py-12 text-center text-body text-grey-400">加载中...</td></tr>
                ) : suppliers.length === 0 ? (
                  <tr><td colSpan={isAdmin ? 8 : 7} className="py-12 text-center text-body text-grey-400">暂无数据</td></tr>
                ) : suppliers.map(s => (
                  <tr key={s.id} className="border-b border-border-color hover:bg-hover-color transition-colors">
                    <td className="py-3 px-3">
                      <Link href={detailHref(s.id)} className="text-primary font-medium hover:underline">{s.supplierName}</Link>
                      <p className="text-caption text-grey-400">{s.supplierCode}</p>
                    </td>
                    <td className="py-3 px-3 text-body text-grey-500">
                      <p>{s.contactPerson || '-'}</p>
                      <p className="text-caption text-grey-400">{s.contactPhone || s.contactMobile || ''}</p>
                    </td>
                    <td className="py-3 px-3 text-body text-grey-500 max-w-56">{s.mainProducts || '-'}</td>
                    <td className="py-3 px-3 text-body text-grey-500">
                      <p>{s.deliveryCycle ? `${s.deliveryCycle} 天` : '-'}</p>
                      <p className="text-caption text-grey-400">{s.settlementMethod || ''}</p>
                    </td>
                    {tenantCell(s.tenantId)}
                    <td className="py-3 px-3">
                      {s.status === '1' ? (
                        <span className="inline-flex items-center px-2 py-0.5 rounded-full text-caption font-medium bg-success-50 text-success">合作中</span>
                      ) : (
                        <span className="inline-flex items-center px-2 py-0.5 rounded-full text-caption font-medium bg-grey-100 text-grey-600">已停用</span>
                      )}
                    </td>
                    <td className="py-3 px-3 text-body text-grey-500 text-sm">{s.createTime ? formatDate(s.createTime, 'date') : '-'}</td>
                    <td className="py-3 px-3">
                      <div className="flex items-center justify-center gap-1">
                        <Tooltip content="查看详情/物料映射"><Link href={detailHref(s.id)} className="p-1.5 rounded-md text-grey-400 hover:text-primary hover:bg-primary-50 transition-colors"><Eye size={15} /></Link></Tooltip>
                        {canWrite && <Tooltip content="编辑"><button onClick={() => openEdit(s)} className="p-1.5 rounded-md text-grey-400 hover:text-info hover:bg-info-50 transition-colors"><Pencil size={15} /></button></Tooltip>}
                        {canWrite && <Tooltip content="删除"><button onClick={() => handleDelete(s)} disabled={deleting} className="p-1.5 rounded-md text-grey-400 hover:text-error hover:bg-error-50 transition-colors"><Trash2 size={15} /></button></Tooltip>}
                      </div>
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
          <Pagination current={pageNum} pageSize={pageSize} total={total} onChange={setPageNum} />
        </CardContent>
      </Card>

      {/* 新增/编辑 */}
      <Drawer
        open={editOpen}
        onClose={() => setEditOpen(false)}
        title={editing ? `编辑供应商 - ${editing.supplierName}` : '新增供应商'}
        width="max-w-xl"
        footer={<>
          <Button variant="outlined" title="取消" onClick={() => setEditOpen(false)}>取消</Button>
          <Button title="保存" onClick={handleSave} disabled={submitting}>{submitting && <Loader2 size={16} className="mr-1 animate-spin" />}保存</Button>
        </>}
      >
        <div className="space-y-4">
          {/* 所属租户：仅超级管理员显示下拉，租户用户归属当前租户 */}
          {isAdmin && (
            <Select label="所属租户" value={String(formData.tenantId)} options={[{ label: '请选择租户', value: '0' }, ...tenants.filter(t => t.status === '0').map(t => ({ label: t.name, value: String(t.id) }))]} onChange={v => setFormData({ ...formData, tenantId: Number(v) })} />
          )}
          <div className="grid grid-cols-2 gap-4">
            <Input label="供应商名称" placeholder="请输入供应商名称" value={formData.supplierName} onChange={e => setFormData({ ...formData, supplierName: e.target.value })} />
            <Select
              label="状态"
              value={formData.status}
              options={[{ label: '合作中', value: '1' }, { label: '已停用', value: '0' }]}
              onChange={v => setFormData({ ...formData, status: v })}
            />
          </div>
          <div className="grid grid-cols-2 gap-4">
            <Input label="联系人" placeholder="联系人姓名" value={formData.contactPerson} onChange={e => setFormData({ ...formData, contactPerson: e.target.value })} />
            <Input label="联系电话" placeholder="联系电话" value={formData.contactPhone} onChange={e => setFormData({ ...formData, contactPhone: e.target.value })} />
          </div>
          <div className="grid grid-cols-2 gap-4">
            <Input label="手机号" placeholder="手机号" value={formData.contactMobile} onChange={e => setFormData({ ...formData, contactMobile: e.target.value })} />
            <Input label="邮箱" placeholder="邮箱" value={formData.contactEmail} onChange={e => setFormData({ ...formData, contactEmail: e.target.value })} />
          </div>
          <div className="grid grid-cols-3 gap-4">
            <Input label="省份" placeholder="省份" value={formData.province} onChange={e => setFormData({ ...formData, province: e.target.value })} />
            <Input label="城市" placeholder="城市" value={formData.city} onChange={e => setFormData({ ...formData, city: e.target.value })} />
            <Input label="交期（天）" type="number" placeholder="默认交期" value={formData.deliveryCycle} onChange={e => setFormData({ ...formData, deliveryCycle: e.target.value })} />
          </div>
          <Input label="联系地址" placeholder="详细地址" value={formData.contactAddress} onChange={e => setFormData({ ...formData, contactAddress: e.target.value })} />
          <Input label="主营产品" placeholder="主营产品，逗号分隔" value={formData.mainProducts} onChange={e => setFormData({ ...formData, mainProducts: e.target.value })} />
          <div className="grid grid-cols-2 gap-4">
            <Input label="付款条件" placeholder="如：月结30天" value={formData.paymentTerms} onChange={e => setFormData({ ...formData, paymentTerms: e.target.value })} />
            <Input label="结算方式" placeholder="如：银行转账" value={formData.settlementMethod} onChange={e => setFormData({ ...formData, settlementMethod: e.target.value })} />
          </div>
          <Input label="备注" placeholder="备注" value={formData.remark} onChange={e => setFormData({ ...formData, remark: e.target.value })} />
          {formError && <div className="px-3 py-2 rounded-md bg-error-50 text-error text-body">{formError}</div>}
        </div>
      </Drawer>
    </div>
  );
}
