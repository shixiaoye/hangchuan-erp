'use client';

import React, { useState, useEffect, useMemo } from 'react';
import { Card, CardContent } from '@/components/ui/Card';
import { Button } from '@/components/ui/Button';
import { Input } from '@/components/ui/Input';
import { Select } from '@/components/ui/Select';
import { Drawer } from '@/components/ui/Drawer';
import { Tooltip } from '@/components/ui/Tooltip';
import { Pagination } from '@/components/ui/Pagination';
import { materialApi, MaterialRow, MaterialCategoryRow } from '@/lib/api';
import { formatDate } from '@/lib/utils';
import { useTenant } from '@/hooks/use-tenant';
import { usePermission } from '@/hooks/usePermission';
import {
  Search, RotateCw, Plus, Pencil, Trash2, Loader2, Package, BadgeCheck, TriangleAlert, Wand2,
} from 'lucide-react';

/** 状态口径：物料是 char(1)，0=正常 1=停用；后端"删除"就是把 status 写成 1（软删） */
const statusOptions = [
  { label: '正常', value: '' },
  { label: '停用', value: '1' },
  { label: '全部', value: 'all' },
];

/** 与后端 generateMaterialCode 同口径：WL + yyyyMMdd + 6 位毫秒尾数 */
const genMaterialCode = () => {
  const d = new Date();
  const ymd = `${d.getFullYear()}${String(d.getMonth() + 1).padStart(2, '0')}${String(d.getDate()).padStart(2, '0')}`;
  return `WL${ymd}${String(Date.now() % 1000000).padStart(6, '0')}`;
};

const emptyForm = {
  tenantId: 0, materialCode: '', materialName: '', categoryId: 0, categoryName: '',
  specification: '', length: '', materialType: '', unit: '', barcode: '', alias: '',
  minStock: '0', maxStock: '0', remark: '', status: '0',
};

export default function MaterialItemsPage() {
  const [rows, setRows] = useState<MaterialRow[]>([]);
  const [total, setTotal] = useState(0);
  const [loading, setLoading] = useState(false);
  const [pageNum, setPageNum] = useState(1);
  const [pageSize] = useState(10);
  const [keyword, setKeyword] = useState('');
  const [categoryId, setCategoryId] = useState('');
  const [status, setStatus] = useState('');
  const [refreshKey, setRefreshKey] = useState(0);
  const [categories, setCategories] = useState<MaterialCategoryRow[]>([]);

  // 租户：S 顶栏筛选 + 列表租户列 + 抽屉所属租户
  const { isAdmin, tenants, selectedTenantId, tenantParams, TenantHeader, tenantCell } = useTenant();
  // 档案的新增/编辑/停用/启用归一个维护权限
  const { can } = usePermission();
  const canWrite = can('material:info:edit');

  const [editOpen, setEditOpen] = useState(false);
  const [editing, setEditing] = useState<MaterialRow | null>(null);
  const [submitting, setSubmitting] = useState(false);
  const [formError, setFormError] = useState('');
  const [formData, setFormData] = useState(emptyForm);
  const [deleting, setDeleting] = useState(false);

  const categoryMap = useMemo(
    () => new Map(categories.map(c => [c.id, c.categoryName])),
    [categories],
  );
  const categoryOptions = useMemo(
    () => [{ label: '全部分类', value: '' }, ...categories.map(c => ({ label: c.categoryName, value: String(c.id) }))],
    [categories],
  );

  /** 分类下拉：物料档案与分类页是两张表，这里只取正常状态的分类供选择 */
  useEffect(() => {
    materialApi.categories.list().then(res => setCategories(res || [])).catch(() => {});
  }, []);

  useEffect(() => {
    let ignore = false;
    setLoading(true);
    (async () => {
      try {
        const params: Record<string, unknown> = { pageNum, pageSize };
        if (keyword) params.keyword = keyword;
        if (categoryId) params.categoryId = categoryId;
        // 不传 = 后端默认只看正常；停用/全部要显式传，否则筛"停用"会拿到空列表
        if (status) params.status = status;
        tenantParams(params);
        const res = await materialApi.list(params);
        if (!ignore) {
          setRows(res.rows || []);
          setTotal(res.total || 0);
        }
      } catch { /* ignore */ } finally {
        if (!ignore) setLoading(false);
      }
    })();
    return () => { ignore = true; };
  }, [pageNum, pageSize, keyword, categoryId, status, selectedTenantId, refreshKey]);

  const handleSearch = () => { setPageNum(1); setRefreshKey(k => k + 1); };
  const handleReset = () => { setKeyword(''); setCategoryId(''); setStatus(''); setPageNum(1); setRefreshKey(k => k + 1); };

  /** 选分类要同时落 categoryId 与 categoryName：后端直接把请求体写库，不会回查分类名 */
  const pickCategory = (v: string) => {
    const id = Number(v) || 0;
    setFormData(prev => ({ ...prev, categoryId: id, categoryName: id ? categoryMap.get(id) || '' : '' }));
  };

  const openCreate = () => {
    setEditing(null);
    setFormError('');
    setFormData({
      ...emptyForm,
      tenantId: isAdmin ? (selectedTenantId || 0) : 0,
      materialCode: genMaterialCode(),
    });
    setEditOpen(true);
  };

  const openEdit = (m: MaterialRow) => {
    setEditing(m);
    setFormError('');
    setFormData({
      tenantId: m.tenantId || 0,
      materialCode: m.materialCode || '',
      materialName: m.materialName || '',
      categoryId: m.categoryId || 0,
      categoryName: m.categoryName || categoryMap.get(m.categoryId) || '',
      specification: m.specification || '',
      length: m.length || '',
      materialType: m.materialType || '',
      unit: m.unit || '',
      barcode: m.barcode || '',
      alias: m.alias || '',
      minStock: m.minStock != null ? String(m.minStock) : '0',
      maxStock: m.maxStock != null ? String(m.maxStock) : '0',
      remark: m.remark || '',
      status: m.status || '0',
    });
    setEditOpen(true);
  };

  const handleSave = async () => {
    setFormError('');
    if (!formData.materialCode.trim()) { setFormError('物料编码不能为空'); return; }
    if (!formData.materialName.trim()) { setFormError('物料名称不能为空'); return; }
    if (isAdmin && !formData.tenantId) { setFormError('请选择所属租户'); return; }
    setSubmitting(true);
    try {
      const payload = {
        ...formData,
        minStock: Number(formData.minStock) || 0,
        maxStock: Number(formData.maxStock) || 0,
      };
      if (editing) {
        // 后端可改列不含 material_code / tenant_id，传了也不生效，这里仍按整表提交保持一致
        await materialApi.update(editing.id, payload);
      } else {
        await materialApi.create(payload);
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

  /** 停用（后端软删：status=1，历史单据仍引用得到这行物料） */
  const handleDelete = async (m: MaterialRow) => {
    if (!window.confirm(`确定删除物料「${m.materialName}」吗？\n删除是停用（软删），历史单据仍保留引用；可在状态筛选选「停用」后重新启用。`)) return;
    setDeleting(true);
    try {
      await materialApi.remove(m.id);
      setRefreshKey(k => k + 1);
    } catch { /* ignore */ } finally {
      setDeleting(false);
    }
  };

  /** 启用：走更新接口把 status 写回 0（后端没有独立的启用端点） */
  const handleEnable = async (m: MaterialRow) => {
    try {
      await materialApi.update(m.id, { ...m, status: '0' });
      setRefreshKey(k => k + 1);
    } catch { /* ignore */ }
  };

  return (
    <div className="space-y-6 animate-fade-in">
      <div className="flex items-center justify-between">
        <div>
          <h2 className="text-h4 text-text-primary">物料档案</h2>
          <p className="text-body text-grey-400 mt-1">物料主数据 · 提料、采购、入库、生产领用都引用这张表</p>
        </div>
        {canWrite && (
          <Button onClick={openCreate} title="新增物料"><Plus size={16} className="mr-1" />新增物料</Button>
        )}
      </div>

      {/* 搜索区 */}
      <Card>
        <CardContent>
          <div className="flex flex-wrap items-end gap-4">
            <div className="w-64">
              <Input label="关键字" placeholder="编码 / 名称" value={keyword} onChange={e => setKeyword(e.target.value)} onKeyDown={e => e.key === 'Enter' && handleSearch()} />
            </div>
            <div className="w-44">
              <Select label="物料分类" value={categoryId} options={categoryOptions} onChange={setCategoryId} />
            </div>
            <div className="w-32">
              <Select label="状态" value={status} options={statusOptions} onChange={setStatus} />
            </div>
            <div className="flex gap-2">
              <Button variant="outlined" onClick={handleSearch} title="搜索"><Search size={16} className="mr-1" />搜索</Button>
              <Button variant="text" onClick={handleReset} title="重置搜索条件"><RotateCw size={16} className="mr-1" />重置</Button>
            </div>
          </div>
        </CardContent>
      </Card>

      {/* 物料列表 */}
      <Card>
        <CardContent>
          <div className="overflow-x-auto">
            <table className="w-full">
              <thead>
                <tr className="border-b border-border-color">
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">物料</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">分类</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">规格 / 长度 / 材质</th>
                  <th className="text-right py-3 px-3 text-caption font-medium text-grey-400 uppercase">库存</th>
                  <th className="text-right py-3 px-3 text-caption font-medium text-grey-400 uppercase">安全库存</th>
                  {TenantHeader}
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">状态</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">更新时间</th>
                  <th className="text-center py-3 px-3 text-caption font-medium text-grey-400 uppercase">操作</th>
                </tr>
              </thead>
              <tbody>
                {loading ? (
                  <tr><td colSpan={isAdmin ? 9 : 8} className="py-12 text-center text-body text-grey-400">加载中...</td></tr>
                ) : rows.length === 0 ? (
                  <tr><td colSpan={isAdmin ? 9 : 8} className="py-12 text-center text-body text-grey-400">暂无数据</td></tr>
                ) : rows.map(m => {
                  // 库存/安全库存来自后端聚合（t_material_stock 求和），预警口径与库存总览一致
                  const warning = m.minStock > 0 && (m.stock ?? 0) < m.minStock;
                  return (
                    <tr key={m.id} className="border-b border-border-color hover:bg-hover-color transition-colors">
                      <td className="py-3 px-3">
                        <p className="text-body text-text-primary font-medium">{m.materialName}</p>
                        <p className="text-caption text-grey-400">{m.materialCode}</p>
                      </td>
                      <td className="py-3 px-3 text-body text-grey-500">{m.categoryName || categoryMap.get(m.categoryId) || '-'}</td>
                      <td className="py-3 px-3 text-body text-grey-500 max-w-56">
                        <p>{m.specification || '-'}</p>
                        <p className="text-caption text-grey-400">{[m.length, m.materialType].filter(Boolean).join(' · ')}</p>
                      </td>
                      <td className="py-3 px-3 text-right">
                        <span className={warning ? 'inline-flex items-center gap-1 text-body font-medium text-error' : 'text-body text-text-primary'}>
                          {warning && <TriangleAlert size={14} />}
                          {m.stock ?? 0}{m.unit ? ` ${m.unit}` : ''}
                        </span>
                      </td>
                      <td className="py-3 px-3 text-right text-caption text-grey-400">
                        {m.minStock ?? 0} ~ {m.maxStock ?? 0}
                      </td>
                      {tenantCell(m.tenantId)}
                      <td className="py-3 px-3">
                        {m.status === '0' ? (
                          <span className="inline-flex items-center px-2 py-0.5 rounded-full text-caption font-medium bg-success-50 text-success">正常</span>
                        ) : (
                          <span className="inline-flex items-center px-2 py-0.5 rounded-full text-caption font-medium bg-grey-100 text-grey-600">已停用</span>
                        )}
                      </td>
                      <td className="py-3 px-3 text-body text-grey-500 text-sm">{m.updateTime ? formatDate(m.updateTime) : '-'}</td>
                      <td className="py-3 px-3">
                        <div className="flex items-center justify-center gap-1">
                          {canWrite && <Tooltip content="编辑"><button onClick={() => openEdit(m)} className="p-1.5 rounded-md text-grey-400 hover:text-info hover:bg-info-50 transition-colors"><Pencil size={15} /></button></Tooltip>}
                          {canWrite && m.status === '0' && (
                            <Tooltip content="删除（停用）"><button onClick={() => handleDelete(m)} disabled={deleting} className="p-1.5 rounded-md text-grey-400 hover:text-error hover:bg-error-50 transition-colors"><Trash2 size={15} /></button></Tooltip>
                          )}
                          {canWrite && m.status !== '0' && (
                            <Tooltip content="重新启用"><button onClick={() => handleEnable(m)} className="p-1.5 rounded-md text-grey-400 hover:text-success hover:bg-success-50 transition-colors"><BadgeCheck size={15} /></button></Tooltip>
                          )}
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

      {/* 新增/编辑 */}
      <Drawer
        open={editOpen}
        onClose={() => setEditOpen(false)}
        title={editing ? `编辑物料 - ${editing.materialName}` : '新增物料'}
        width="max-w-xl"
        footer={<>
          <Button variant="outlined" title="取消" onClick={() => setEditOpen(false)}>取消</Button>
          <Button title="保存" onClick={handleSave} disabled={submitting}>{submitting && <Loader2 size={16} className="mr-1 animate-spin" />}保存</Button>
        </>}
      >
        <div className="space-y-4">
          {/* 所属租户：仅超级管理员显示下拉，租户用户归属当前租户（后端强制） */}
          {isAdmin && (
            <Select label="所属租户" value={String(formData.tenantId)} options={[{ label: '请选择租户', value: '0' }, ...tenants.filter(t => t.status === '0').map(t => ({ label: t.name, value: String(t.id) }))]} onChange={v => setFormData({ ...formData, tenantId: Number(v) })} />
          )}
          <div className="grid grid-cols-2 gap-4">
            <Input
              label="物料编码"
              placeholder="唯一，如 WL20260101000123"
              value={formData.materialCode}
              onChange={e => setFormData({ ...formData, materialCode: e.target.value })}
              // 后端更新接口不含 material_code，编辑时改了也不生效，所以直接锁住避免误解
              disabled={!!editing}
              suffix={!editing ? (
                <Tooltip content="按后端同口径生成编码">
                  <button type="button" onClick={() => setFormData({ ...formData, materialCode: genMaterialCode() })} className="text-grey-400 hover:text-primary"><Wand2 size={15} /></button>
                </Tooltip>
              ) : undefined}
            />
            <Input label="物料名称" placeholder="请输入物料名称" value={formData.materialName} onChange={e => setFormData({ ...formData, materialName: e.target.value })} />
          </div>
          <div className="grid grid-cols-2 gap-4">
            <Select label="物料分类" value={String(formData.categoryId)} options={[{ label: '未分类', value: '0' }, ...categories.map(c => ({ label: c.categoryName, value: String(c.id) }))]} onChange={pickCategory} />
            <Select
              label="状态"
              value={formData.status}
              options={[{ label: '正常', value: '0' }, { label: '停用', value: '1' }]}
              onChange={v => setFormData({ ...formData, status: v })}
            />
          </div>
          <div className="grid grid-cols-3 gap-4">
            <Input label="规格" placeholder="如 100x50" value={formData.specification} onChange={e => setFormData({ ...formData, specification: e.target.value })} />
            <Input label="长度" placeholder="如 6000mm" value={formData.length} onChange={e => setFormData({ ...formData, length: e.target.value })} />
            <Input label="材质" placeholder="如 Q235B / 6063-T5" value={formData.materialType} onChange={e => setFormData({ ...formData, materialType: e.target.value })} />
          </div>
          <div className="grid grid-cols-3 gap-4">
            <Input label="单位" placeholder="如 根/吨/个" value={formData.unit} onChange={e => setFormData({ ...formData, unit: e.target.value })} />
            <Input label="条码" placeholder="选填" value={formData.barcode} onChange={e => setFormData({ ...formData, barcode: e.target.value })} />
            <Input label="别名" placeholder="选填，多个用逗号分隔" value={formData.alias} onChange={e => setFormData({ ...formData, alias: e.target.value })} />
          </div>
          <div className="grid grid-cols-2 gap-4">
            <Input label="最低库存" type="number" placeholder="用于库存预警" value={formData.minStock} onChange={e => setFormData({ ...formData, minStock: e.target.value })} />
            <Input label="最高库存" type="number" placeholder="用于补货参考" value={formData.maxStock} onChange={e => setFormData({ ...formData, maxStock: e.target.value })} />
          </div>
          <Input label="备注" placeholder="备注" value={formData.remark} onChange={e => setFormData({ ...formData, remark: e.target.value })} />
          {!editing && (
            <p className="text-caption text-grey-400 flex items-start gap-1">
              <Package size={13} className="mt-0.5 flex-shrink-0" />
              同租户下「名称+规格+长度+材质」不允许重复，重复提交会提示物料已存在。
            </p>
          )}
          {formError && <div className="px-3 py-2 rounded-md bg-error-50 text-error text-body">{formError}</div>}
        </div>
      </Drawer>
    </div>
  );
}
