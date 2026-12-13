'use client';

import React, { useState, useEffect, useCallback } from 'react';
import { Card, CardContent } from '@/components/ui/Card';
import { Button } from '@/components/ui/Button';
import { Input } from '@/components/ui/Input';
import { Modal } from '@/components/ui/Modal';
import { Drawer } from '@/components/ui/Drawer';
import { Checkbox } from '@/components/ui/Checkbox';
import { Pagination } from '@/components/ui/Pagination';
import { Tooltip } from '@/components/ui/Tooltip';
import { systemApi, SysTenantData, MenuItem } from '@/lib/api';
import { formatDate } from '@/lib/utils';
import { Plus, Search, Edit3, Trash2, Settings, RotateCw, CheckCircle, XCircle } from 'lucide-react';

/** 递归渲染菜单树 Checkbox */
function renderMenuCheckboxes(
  items: MenuItem[],
  selectedIds: Set<number>,
  toggleId: (id: number) => void,
  depth = 0,
): React.ReactNode {
  return items.map(item => (
    <div key={item.id} className="py-0.5">
      <div style={{ paddingLeft: depth * 24 }}>
        <Checkbox
          label={item.title}
          checked={selectedIds.has(item.id)}
          onChange={() => toggleId(item.id)}
        />
      </div>
      {item.children && item.children.length > 0 &&
        renderMenuCheckboxes(item.children, selectedIds, toggleId, depth + 1)}
    </div>
  ));
}

/** 收集所有菜单 ID（递归） */
function collectAllIds(items: MenuItem[]): number[] {
  return items.flatMap(item => [
    item.id,
    ...(item.children ? collectAllIds(item.children) : []),
  ]);
}

export default function TenantsPage() {
  const [tenants, setTenants] = useState<SysTenantData[]>([]);
  const [total, setTotal] = useState(0);
  const [loading, setLoading] = useState(false);
  const [pageNum, setPageNum] = useState(1);
  const [pageSize] = useState(10);
  const [searchName, setSearchName] = useState('');

  // CRUD modal
  const [modalOpen, setModalOpen] = useState(false);
  const [modalTitle, setModalTitle] = useState('');
  const [editingTenant, setEditingTenant] = useState<SysTenantData | null>(null);
  const [formData, setFormData] = useState({ name: '', description: '', status: '0' });
  const [formError, setFormError] = useState('');

  // Menu config modal
  const [configTenantId, setConfigTenantId] = useState<number | null>(null);
  const [configTenantName, setConfigTenantName] = useState('');
  const [menuTree, setMenuTree] = useState<MenuItem[]>([]);
  const [selectedMenuIds, setSelectedMenuIds] = useState<Set<number>>(new Set());
  const [savingMenu, setSavingMenu] = useState(false);
  const [selectAll, setSelectAll] = useState(false);

  // Delete confirm
  const [deleteConfirm, setDeleteConfirm] = useState<number | null>(null);

  const fetchTenants = useCallback(async () => {
    setLoading(true);
    try {
      const params: Record<string, unknown> = { pageNum, pageSize };
      if (searchName) params.name = searchName;
      const res = await systemApi.tenants.list(params);
      setTenants(res.rows || []);
      setTotal(res.total || 0);
    } catch { /* ignore */ } finally { setLoading(false); }
  }, [pageNum, pageSize, searchName]);

  useEffect(() => { fetchTenants(); }, [fetchTenants]);

  const handleSearch = () => { setPageNum(1); fetchTenants(); };
  const handleReset = () => { setSearchName(''); setPageNum(1); };

  // ---- Create/Edit ----
  const openCreateModal = () => {
    setEditingTenant(null);
    setFormData({ name: '', description: '', status: '0' });
    setFormError('');
    setModalTitle('新增租户');
    setModalOpen(true);
  };

  const openEditModal = (tenant: SysTenantData) => {
    setEditingTenant(tenant);
    setFormData({
      name: tenant.name,
      description: tenant.description || '',
      status: tenant.status,
    });
    setFormError('');
    setModalTitle('编辑租户');
    setModalOpen(true);
  };

  const handleSubmit = async () => {
    setFormError('');
    if (!formData.name) { setFormError('租户名称不能为空'); return; }
    try {
      if (editingTenant) {
        await systemApi.tenants.update(editingTenant.id, formData);
      } else {
        await systemApi.tenants.create(formData);
      }
      setModalOpen(false);
      fetchTenants();
    } catch (err: unknown) {
      setFormError((err as { message?: string })?.message || '操作失败');
    }
  };

  // ---- Delete ----
  const handleDelete = async (id: number) => {
    try { await systemApi.tenants.delete(id); setDeleteConfirm(null); fetchTenants(); } catch { /* ignore */ }
  };

  // ---- Status Toggle ----
  const handleToggleStatus = async (tenant: SysTenantData) => {
    const newStatus = tenant.status === '0' ? '1' : '0';
    try {
      await systemApi.tenants.toggleStatus(tenant.id, newStatus);
      fetchTenants();
    } catch { /* ignore */ }
  };

  // ---- Menu Config ----
  const openMenuConfig = async (tenantId: number, tenantName: string) => {
    setConfigTenantId(tenantId);
    setConfigTenantName(tenantName);
    try {
      const [menus, menuIds] = await Promise.all([
        systemApi.menus.all(),
        systemApi.tenantMenus.get(tenantId),
      ]);
      setMenuTree(menus || []);
      const ids = new Set<number>(menuIds || []);
      setSelectedMenuIds(ids);
      setSelectAll(ids.size > 0);
    } catch { /* ignore */ }
  };

  const toggleMenuId = (id: number) => {
    setSelectedMenuIds(prev => {
      const next = new Set(prev);
      next.has(id) ? next.delete(id) : next.add(id);
      return next;
    });
  };

  const handleSelectAll = () => {
    if (selectAll) {
      setSelectedMenuIds(new Set());
    } else {
      const allIds = collectAllIds(menuTree);
      setSelectedMenuIds(new Set(allIds));
    }
    setSelectAll(!selectAll);
  };

  const saveMenuConfig = async () => {
    if (configTenantId === null) return;
    setSavingMenu(true);
    try {
      await systemApi.tenantMenus.set(configTenantId, Array.from(selectedMenuIds));
      setConfigTenantId(null);
    } catch (err: unknown) {
      alert((err as { message?: string })?.message || '保存失败');
    } finally { setSavingMenu(false); }
  };

  return (
    <div className="space-y-6 animate-fade-in">
      <div className="flex items-center justify-between">
        <div>
          <h2 className="text-h4 text-text-primary">租户管理</h2>
          <p className="text-body text-grey-400 mt-1">管理多租户信息和配置菜单可见范围</p>
        </div>
        <Button onClick={openCreateModal} title="新增租户"><Plus size={16} className="mr-1" />新增租户</Button>
      </div>

      {/* 搜索栏 */}
      <Card>
        <CardContent>
          <div className="flex flex-wrap items-end gap-4">
            <div className="w-48">
              <Input label="租户名称" placeholder="请输入租户名称" value={searchName} onChange={e => setSearchName(e.target.value)} onKeyDown={e => e.key === 'Enter' && handleSearch()} />
            </div>
            <div className="flex gap-2">
              <Button variant="outlined" onClick={handleSearch} title="搜索租户"><Search size={16} className="mr-1" />搜索</Button>
              <Button variant="text" onClick={handleReset} title="重置搜索条件"><RotateCw size={16} className="mr-1" />重置</Button>
            </div>
          </div>
        </CardContent>
      </Card>

      {/* 表格 */}
      <Card>
        <CardContent>
          <div className="overflow-x-auto">
            <table className="w-full">
              <thead>
                <tr className="border-b border-border-color">
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">租户名称</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">描述</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">状态</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">创建时间</th>
                  <th className="text-center py-3 px-3 text-caption font-medium text-grey-400 uppercase">操作</th>
                </tr>
              </thead>
              <tbody>
                {loading ? (
                  <tr><td colSpan={5} className="py-12 text-center text-body text-grey-400">加载中...</td></tr>
                ) : tenants.length === 0 ? (
                  <tr><td colSpan={5} className="py-12 text-center text-body text-grey-400">暂无数据</td></tr>
                ) : tenants.map(tenant => (
                  <tr key={tenant.id} className="border-b border-border-color hover:bg-hover-color transition-colors">
                    <td className="py-3 px-3 text-body text-text-primary font-medium">{tenant.name}</td>
                    <td className="py-3 px-3 text-body text-grey-500 max-w-[200px] truncate">{tenant.description || '-'}</td>
                    <td className="py-3 px-3">
                      <span className={`inline-flex items-center px-2 py-0.5 rounded-full text-caption font-medium ${
                        tenant.status === '0' ? 'bg-success-50 text-success' : 'bg-error-50 text-error'
                      }`}>{tenant.status === '0' ? '正常' : '停用'}</span>
                    </td>
                    <td className="py-3 px-3 text-body text-grey-500 text-sm">{tenant.createTime ? formatDate(tenant.createTime, 'datetime') : '-'}</td>
                    <td className="py-3 px-3">
                      <div className="flex items-center justify-center gap-1">
                        <Tooltip content="编辑"><button onClick={() => openEditModal(tenant)} className="p-1.5 rounded-md text-grey-400 hover:text-primary hover:bg-primary-50 transition-colors"><Edit3 size={15} /></button></Tooltip>
                        <Tooltip content="配置菜单"><button onClick={() => openMenuConfig(tenant.id, tenant.name)} className="p-1.5 rounded-md text-grey-400 hover:text-info hover:bg-info-50 transition-colors"><Settings size={15} /></button></Tooltip>
                        <Tooltip content={tenant.status === '0' ? '停用' : '启用'}><button onClick={() => handleToggleStatus(tenant)} className={`p-1.5 rounded-md transition-colors ${
                          tenant.status === '0' ? 'text-grey-400 hover:text-warning hover:bg-warning-50' : 'text-grey-400 hover:text-success hover:bg-success-50'
                        }`}>
                          {tenant.status === '0' ? <XCircle size={15} /> : <CheckCircle size={15} />}
                        </button></Tooltip>
                        <Tooltip content="删除"><button onClick={() => setDeleteConfirm(tenant.id)} className="p-1.5 rounded-md text-grey-400 hover:text-error hover:bg-error-50 transition-colors"><Trash2 size={15} /></button></Tooltip>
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

      {/* 新增/编辑抽屉 */}
      <Drawer open={modalOpen} onClose={() => setModalOpen(false)} title={modalTitle} footer={<><Button variant="outlined" title="取消" onClick={() => setModalOpen(false)}>取消</Button><Button title="保存" onClick={handleSubmit}>保存</Button></>}>
        <div className="space-y-4">
          <Input label="租户名称" placeholder="请输入租户名称" value={formData.name} onChange={e => setFormData({ ...formData, name: e.target.value })} />
          <Input label="描述" placeholder="请输入租户描述" value={formData.description} onChange={e => setFormData({ ...formData, description: e.target.value })} />
          <div className="space-y-1.5">
            <label className="text-caption font-medium text-grey-400 uppercase tracking-wider">状态</label>
            <div className="flex gap-4">
              <label className="flex items-center gap-2 cursor-pointer">
                <input type="radio" name="status" value="0" checked={formData.status === '0'} onChange={() => setFormData({ ...formData, status: '0' })} className="w-4 h-4 text-primary" />
                <span className="text-body text-text-primary">正常</span>
              </label>
              <label className="flex items-center gap-2 cursor-pointer">
                <input type="radio" name="status" value="1" checked={formData.status === '1'} onChange={() => setFormData({ ...formData, status: '1' })} className="w-4 h-4 text-primary" />
                <span className="text-body text-text-primary">停用</span>
              </label>
            </div>
          </div>
          {formError && <div className="px-3 py-2 rounded-md bg-error-50 text-error text-body">{formError}</div>}
        </div>
      </Drawer>

      {/* 菜单配置抽屉 */}
      <Drawer
        open={configTenantId !== null}
        onClose={() => setConfigTenantId(null)}
        title={`菜单配置 - ${configTenantName}`}
        width="max-w-lg"
        footer={
          <>
            <Button variant="outlined" title="取消" onClick={() => setConfigTenantId(null)}>取消</Button>
            <Button title="保存" onClick={saveMenuConfig} loading={savingMenu}>保存</Button>
          </>
        }
      >
        <div className="space-y-3">
          <div className="flex items-center justify-between pb-2 border-b border-border-color">
            <span className="text-body font-medium text-text-primary">选择租户可见菜单</span>
            <button
              onClick={handleSelectAll}
              className="text-caption text-primary hover:text-primary-dark transition-colors"
              title="全选或取消全选所有菜单"
            >
              {selectAll ? '取消全选' : '全选'}
            </button>
          </div>
          <div className="max-h-80 overflow-y-auto">
            {menuTree.length > 0 ? (
              renderMenuCheckboxes(menuTree, selectedMenuIds, toggleMenuId)
            ) : (
              <p className="text-body text-grey-400 py-4 text-center">暂无菜单数据</p>
            )}
          </div>
          <div className="text-caption text-grey-400 pt-1">
            已选择 {selectedMenuIds.size} 个菜单
          </div>
        </div>
      </Drawer>

      {/* 删除确认弹窗 */}
      <Modal open={deleteConfirm !== null} onClose={() => setDeleteConfirm(null)} title="确认删除" width="max-w-sm" footer={<><Button variant="outlined" title="取消" onClick={() => setDeleteConfirm(null)}>取消</Button><Button variant="error" title="确认删除" onClick={() => deleteConfirm && handleDelete(deleteConfirm)}>确认删除</Button></>}>
        <p className="text-body text-text-primary">确定要删除该租户吗？此操作将同时删除该租户的菜单配置，不可撤销。</p>
        <p className="text-body text-grey-400 mt-2">提示：如果有用户属于该租户，将无法删除。</p>
      </Modal>
    </div>
  );
}
