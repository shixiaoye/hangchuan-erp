'use client';

import React, { useState, useEffect, useMemo } from 'react';
import { Card, CardContent } from '@/components/ui/Card';
import { Button } from '@/components/ui/Button';
import { Input } from '@/components/ui/Input';
import { Select } from '@/components/ui/Select';
import { Drawer } from '@/components/ui/Drawer';
import { Tooltip } from '@/components/ui/Tooltip';
import { materialApi, MaterialCategoryRow } from '@/lib/api';
import { usePermission } from '@/hooks/usePermission';
import { RotateCw, Plus, Pencil, Trash2, Loader2, Tags, ArrowUpDown } from 'lucide-react';

/**
 * 状态筛选（前端本地过滤）：
 * 请求固定带 status=all，让已停用的分类也能列出来 —— 否则分类一旦停用就从列表消失，
 * PC 端再也点不到它、没法重新启用（后端的启用就是把这个字段写回 0）。
 * 上级分类名也依赖这份全量数据才能解析（父级可能已停用）。
 */
const statusFilters = [
  { label: '正常', value: '' },
  { label: '停用', value: '1' },
  { label: '全部', value: 'all' },
];

const emptyForm = {
  categoryCode: '', categoryName: '', parentId: 0, sortOrder: '0', status: '0', remark: '',
};

export default function MaterialCategoriesPage() {
  const [all, setAll] = useState<MaterialCategoryRow[]>([]);
  const [loading, setLoading] = useState(false);
  const [keyword, setKeyword] = useState('');
  const [status, setStatus] = useState('');
  const [refreshKey, setRefreshKey] = useState(0);
  const { can } = usePermission();
  const canWrite = can('material:category:edit');

  const [editOpen, setEditOpen] = useState(false);
  const [editing, setEditing] = useState<MaterialCategoryRow | null>(null);
  const [submitting, setSubmitting] = useState(false);
  const [formError, setFormError] = useState('');
  const [formData, setFormData] = useState(emptyForm);

  const nameMap = useMemo(() => new Map(all.map(c => [c.id, c.categoryName])), [all]);

  const rows = useMemo(() => all.filter(c => {
    if (status !== 'all' && c.status !== (status || '0')) return false;
    if (keyword) {
      const k = keyword.trim().toLowerCase();
      if (!`${c.categoryName}${c.categoryCode}`.toLowerCase().includes(k)) return false;
    }
    return true;
  }), [all, status, keyword]);

  /** 上级候选：只用正常分类，且排除自己（后端也会拒，这里先不给选） */
  const parentOptions = useMemo(
    () => [
      { label: '顶级分类', value: '0' },
      ...all.filter(c => c.status === '0' && c.id !== editing?.id).map(c => ({ label: c.categoryName, value: String(c.id) })),
    ],
    [all, editing],
  );

  useEffect(() => {
    let ignore = false;
    setLoading(true);
    materialApi.categories.list({ status: 'all' })
      .then(res => { if (!ignore) setAll(res || []); })
      .catch(() => { /* ignore */ })
      .finally(() => { if (!ignore) setLoading(false); });
    return () => { ignore = true; };
  }, [refreshKey]);

  const handleReset = () => { setKeyword(''); setStatus(''); };

  const openCreate = () => {
    setEditing(null);
    setFormError('');
    // 排序默认接在当前最大排序后面，省得每次手填（后端按 sort_order 升序返回）
    const next = all.reduce((max, c) => Math.max(max, c.sortOrder || 0), 0) + 1;
    setFormData({ ...emptyForm, parentId: 0, sortOrder: String(next) });
    setEditOpen(true);
  };

  const openEdit = (c: MaterialCategoryRow) => {
    setEditing(c);
    setFormError('');
    setFormData({
      categoryCode: c.categoryCode || '',
      categoryName: c.categoryName || '',
      parentId: c.parentId || 0,
      sortOrder: c.sortOrder != null ? String(c.sortOrder) : '0',
      status: c.status || '0',
      remark: c.remark || '',
    });
    setEditOpen(true);
  };

  const handleSave = async () => {
    setFormError('');
    if (!formData.categoryName.trim()) { setFormError('分类名称不能为空'); return; }
    if (!editing && !formData.categoryCode.trim()) { setFormError('分类编码不能为空'); return; }
    setSubmitting(true);
    try {
      const payload = {
        categoryCode: formData.categoryCode,
        categoryName: formData.categoryName,
        parentId: formData.parentId,
        sortOrder: Number(formData.sortOrder) || 0,
        status: formData.status,
        remark: formData.remark,
      };
      if (editing) {
        await materialApi.categories.update(editing.id, payload);
      } else {
        await materialApi.categories.create(payload);
      }
      setEditOpen(false);
      setRefreshKey(k => k + 1);
    } catch (err: unknown) {
      setFormError((err as { message?: string })?.message || '保存失败');
    } finally {
      setSubmitting(false);
    }
  };

  const handleDelete = async (c: MaterialCategoryRow) => {
    if (!window.confirm(`确定删除分类「${c.categoryName}」吗？\n分类下有物料时后端会拒绝删除。`)) return;
    try {
      await materialApi.categories.remove(c.id);
      setRefreshKey(k => k + 1);
    } catch { /* ignore */ }
  };

  return (
    <div className="space-y-6 animate-fade-in">
      <div className="flex items-center justify-between">
        <div>
          <h2 className="text-h4 text-text-primary">物料分类</h2>
          <p className="text-body text-grey-400 mt-1">分类为全局主数据（各租户共用）· 物料档案按分类归集，也用于库存与采购口径统计</p>
        </div>
        {canWrite && (
          <Button onClick={openCreate} title="新增分类"><Plus size={16} className="mr-1" />新增分类</Button>
        )}
      </div>

      <Card>
        <CardContent>
          <div className="flex flex-wrap items-end gap-4">
            <div className="w-64">
              <Input label="关键字" placeholder="名称 / 编码" value={keyword} onChange={e => setKeyword(e.target.value)} />
            </div>
            <div className="w-32">
              <Select label="状态" value={status} options={statusFilters} onChange={setStatus} />
            </div>
            <div className="flex gap-2">
              <Button variant="text" onClick={handleReset} title="重置搜索条件"><RotateCw size={16} className="mr-1" />重置</Button>
            </div>
          </div>
        </CardContent>
      </Card>

      <Card>
        <CardContent>
          <div className="overflow-x-auto">
            <table className="w-full">
              <thead>
                <tr className="border-b border-border-color">
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">分类</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">编码</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">上级分类</th>
                  <th className="text-center py-3 px-3 text-caption font-medium text-grey-400 uppercase">排序</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">状态</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">备注</th>
                  <th className="text-center py-3 px-3 text-caption font-medium text-grey-400 uppercase">操作</th>
                </tr>
              </thead>
              <tbody>
                {loading ? (
                  <tr><td colSpan={7} className="py-12 text-center text-body text-grey-400">加载中...</td></tr>
                ) : rows.length === 0 ? (
                  <tr><td colSpan={7} className="py-12 text-center text-body text-grey-400">暂无数据</td></tr>
                ) : rows.map(c => (
                  <tr key={c.id} className="border-b border-border-color hover:bg-hover-color transition-colors">
                    <td className="py-3 px-3">
                      <span className="inline-flex items-center gap-2 text-body text-text-primary font-medium">
                        <Tags size={14} className="text-grey-400" />{c.categoryName}
                      </span>
                    </td>
                    <td className="py-3 px-3 text-caption text-grey-400">{c.categoryCode}</td>
                    <td className="py-3 px-3 text-body text-grey-500">{c.parentId ? nameMap.get(c.parentId) || '-' : '顶级'}</td>
                    <td className="py-3 px-3 text-center text-body text-grey-500">{c.sortOrder}</td>
                    <td className="py-3 px-3">
                      {c.status === '0' ? (
                        <span className="inline-flex items-center px-2 py-0.5 rounded-full text-caption font-medium bg-success-50 text-success">正常</span>
                      ) : (
                        <span className="inline-flex items-center px-2 py-0.5 rounded-full text-caption font-medium bg-grey-100 text-grey-600">已停用</span>
                      )}
                    </td>
                    <td className="py-3 px-3 text-body text-grey-500 max-w-56">{c.remark || '-'}</td>
                    <td className="py-3 px-3">
                      <div className="flex items-center justify-center gap-1">
                        {canWrite && <Tooltip content="编辑"><button onClick={() => openEdit(c)} className="p-1.5 rounded-md text-grey-400 hover:text-info hover:bg-info-50 transition-colors"><Pencil size={15} /></button></Tooltip>}
                        {canWrite && <Tooltip content="删除"><button onClick={() => handleDelete(c)} className="p-1.5 rounded-md text-grey-400 hover:text-error hover:bg-error-50 transition-colors"><Trash2 size={15} /></button></Tooltip>}
                      </div>
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        </CardContent>
      </Card>

      <Drawer
        open={editOpen}
        onClose={() => setEditOpen(false)}
        title={editing ? `编辑分类 - ${editing.categoryName}` : '新增分类'}
        width="max-w-lg"
        footer={<>
          <Button variant="outlined" title="取消" onClick={() => setEditOpen(false)}>取消</Button>
          <Button title="保存" onClick={handleSave} disabled={submitting}>{submitting && <Loader2 size={16} className="mr-1 animate-spin" />}保存</Button>
        </>}
      >
        <div className="space-y-4">
          <Input
            label="分类编码"
            placeholder="唯一，如 CAT-STEEL"
            value={formData.categoryCode}
            onChange={e => setFormData({ ...formData, categoryCode: e.target.value })}
            // 后端更新不含 category_code（唯一键且被历史物料引用），编辑时改了也不生效
            disabled={!!editing}
          />
          <Input label="分类名称" placeholder="请输入分类名称" value={formData.categoryName} onChange={e => setFormData({ ...formData, categoryName: e.target.value })} />
          <div className="grid grid-cols-2 gap-4">
            <Select label="上级分类" value={String(formData.parentId)} options={parentOptions} onChange={v => setFormData({ ...formData, parentId: Number(v) || 0 })} />
            <Select
              label="状态"
              value={formData.status}
              options={[{ label: '正常', value: '0' }, { label: '停用', value: '1' }]}
              onChange={v => setFormData({ ...formData, status: v })}
            />
          </div>
          <Input label="排序" type="number" value={formData.sortOrder} onChange={e => setFormData({ ...formData, sortOrder: e.target.value })} icon={<ArrowUpDown size={15} />} />
          <Input label="备注" placeholder="备注" value={formData.remark} onChange={e => setFormData({ ...formData, remark: e.target.value })} />
          {formError && <div className="px-3 py-2 rounded-md bg-error-50 text-error text-body">{formError}</div>}
        </div>
      </Drawer>
    </div>
  );
}
