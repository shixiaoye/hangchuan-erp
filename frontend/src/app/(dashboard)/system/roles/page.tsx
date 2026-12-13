'use client';

import React, { useState, useEffect } from 'react';
import { Card, CardContent } from '@/components/ui/Card';
import { Button } from '@/components/ui/Button';
import { Input } from '@/components/ui/Input';
import { Select } from '@/components/ui/Select';
import { Modal } from '@/components/ui/Modal';
import { Drawer } from '@/components/ui/Drawer';
import { Tooltip } from '@/components/ui/Tooltip';
import { authApi, systemApi, SysRoleData, SysTenantData, MenuItem, SysUserData } from '@/lib/api';
import { usePermission } from '@/hooks/usePermission';
import { useAuthStore } from '@/store/auth-store';
import { useTenantFilterStore } from '@/store/tenant-filter-store';
import { filterMenuTree, SUPER_ADMIN_ONLY_MENU_IDS } from '@/lib/utils';
import { Plus, Edit3, Trash2, Shield, Search, RotateCw, Save, Users } from 'lucide-react';

const DATA_SCOPE_OPTIONS = [
  { label: '全部数据权限', value: '1' },
  { label: '自定义数据权限', value: '2' },
  { label: '本部门数据权限', value: '3' },
  { label: '本部门及以下数据权限', value: '4' },
  { label: '仅本人数据权限', value: '5' },
];

export default function RolesPage() {
  const { isAdmin } = usePermission();
  const { user } = useAuthStore();
  const { selectedTenantId } = useTenantFilterStore();

  const [roles, setRoles] = useState<SysRoleData[]>([]);
  const [loading, setLoading] = useState(false);
  const [searchRoleName, setSearchRoleName] = useState('');
  const [tenants, setTenants] = useState<SysTenantData[]>([]);

  const [modalOpen, setModalOpen] = useState(false);
  const [modalTitle, setModalTitle] = useState('');
  const [editingRole, setEditingRole] = useState<SysRoleData | null>(null);
  const [formData, setFormData] = useState({ name: '', key: '', sort: 1, status: '0', dataScope: '3', remark: '', tenantId: 0 });
  const [formError, setFormError] = useState('');
  const [deleteConfirm, setDeleteConfirm] = useState<number | null>(null);
  const [permModalOpen, setPermModalOpen] = useState(false);
  const [permRole, setPermRole] = useState<SysRoleData | null>(null);
  const [menuTree, setMenuTree] = useState<MenuItem[]>([]);
  const [selectedMenuIds, setSelectedMenuIds] = useState<number[]>([]);
  const [expandedNodes, setExpandedNodes] = useState<Set<number>>(new Set());
  const [userModalOpen, setUserModalOpen] = useState(false);
  const [userRole, setUserRole] = useState<SysRoleData | null>(null);
  const [roleUsers, setRoleUsers] = useState<SysUserData[]>([]);
  const [allUsers, setAllUsers] = useState<SysUserData[]>([]);
  const [selectedUserIds, setSelectedUserIds] = useState<number[]>([]);
  const [searchUserName, setSearchUserName] = useState('');
  const [refreshKey, setRefreshKey] = useState(0);
  const [toast, setToast] = useState<{ type: 'success' | 'error'; text: string } | null>(null);

  useEffect(() => {
    if (!toast) return;
    const t = setTimeout(() => setToast(null), 2500);
    return () => clearTimeout(t);
  }, [toast]);

  useEffect(() => {
    let ignore = false;
    setLoading(true);
    (async () => {
      try {
        const params: Record<string, unknown> = { pageNum: 1, pageSize: 100 };
        if (searchRoleName) params.name = searchRoleName;
        if (selectedTenantId) params.tenantId = selectedTenantId;
        const res = await systemApi.roles.list(params);
        if (!ignore) {
          // 超级管理员角色仅超级管理员可见
          const rows = (res.rows || []).filter(r => user?.identityFlag === 'S' || r.id !== 1);
          setRoles(rows);
        }
      } catch { /* ignore */ } finally {
        if (!ignore) setLoading(false);
      }
    })();
    return () => { ignore = true; };
  }, [searchRoleName, selectedTenantId, refreshKey]);

  // 加载租户列表（管理员需要）
  useEffect(() => {
    if (isAdmin) {
      systemApi.tenants.list({ pageNum: 1, pageSize: 200 }).then(r => setTenants(r.rows || [])).catch(() => {});
    }
  }, [isAdmin]);

  const handleSearch = () => { setRefreshKey(k => k + 1); };
  const handleReset = () => { setSearchRoleName(''); setRefreshKey(k => k + 1); };

  const openCreateModal = () => {
    setEditingRole(null);
    // 非超级管理员：默认归属当前租户
    const defaultTenantId = user?.identityFlag !== 'S' ? (user?.tenantId || 0) : 0;
    setFormData({ name: '', key: '', sort: 1, status: '0', dataScope: '3', remark: '', tenantId: defaultTenantId });
    setFormError('');
    setModalTitle('新增角色');
    setModalOpen(true);
  };

  const openEditModal = (role: SysRoleData) => {
    setEditingRole(role);
    setFormData({
      name: role.name, key: role.key, sort: role.sort,
      status: role.status, dataScope: role.dataScope,
      remark: role.remark || '', tenantId: role.tenantId || 0,
    });
    setFormError('');
    setModalTitle('编辑角色');
    setModalOpen(true);
  };

  const handleSubmit = async () => {
    setFormError('');
    if (!formData.name) { setFormError('角色名称不能为空'); return; }
    if (!formData.key) { setFormError('角色标识不能为空'); return; }
    try {
      if (editingRole) {
        await systemApi.roles.update(editingRole.id, formData);
      } else {
        await systemApi.roles.create(formData);
      }
      setModalOpen(false);
      setRefreshKey(k => k + 1);
    } catch (err: unknown) {
      setFormError((err as { message?: string })?.message || '操作失败');
    }
  };

  const handleDelete = async (id: number) => {
    try {
      await systemApi.roles.delete(id);
      setDeleteConfirm(null);
      setRefreshKey(k => k + 1);
    } catch (err: unknown) {
      alert((err as { message?: string })?.message || '删除失败');
      setDeleteConfirm(null);
    }
  };

  // 打开权限分配弹窗
  const openPermModal = async (role: SysRoleData) => {
    setPermRole(role);
    setSelectedMenuIds(role.menuIds || []);
    setPermModalOpen(true);
    try {
      const raw = await systemApi.menus.all();
      // 非超级管理员隐藏平台级菜单（租户管理）
      const menus = useAuthStore.getState().isIdentity('S')
        ? raw
        : filterMenuTree(raw || [], SUPER_ADMIN_ONLY_MENU_IDS);
      setMenuTree(menus || []);
      const allIds = new Set<number>();
      const collect = (items: MenuItem[]) => items.forEach(m => { allIds.add(m.id); if (m.children) collect(m.children); });
      collect(menus || []);
      setExpandedNodes(allIds);
    } catch { setMenuTree([]); }
  };

  const toggleMenuNode = (id: number) => {
    setExpandedNodes(prev => {
      const next = new Set(prev);
      next.has(id) ? next.delete(id) : next.add(id);
      return next;
    });
  };

  const toggleMenuItem = (id: number, children?: MenuItem[]) => {
    setSelectedMenuIds(prev => {
      const allIds = [id];
      const collect = (items?: MenuItem[]) => { items?.forEach(m => { allIds.push(m.id); if (m.children) collect(m.children); }); };
      collect(children);
      const allSelected = allIds.every(i => prev.includes(i));
      if (allSelected) return prev.filter(i => !allIds.includes(i));
      return [...new Set([...prev, ...allIds])];
    });
  };

  const handleSavePerms = async () => {
    if (!permRole) return;
    try {
      await systemApi.roles.updateMenus(permRole.id, selectedMenuIds);
      setPermModalOpen(false);
      setRefreshKey(k => k + 1);
      setToast({ type: 'success', text: '菜单权限保存成功' });
    } catch (err: unknown) {
      setToast({ type: 'error', text: (err as { message?: string })?.message || '菜单权限保存失败' });
    }
  };

  const openUserModal = async (role: SysRoleData) => {
    setUserRole(role);
    setUserModalOpen(true);
    setSearchUserName('');
    try {
      const [usersRes, roleUsersData] = await Promise.all([
        authApi.users.list({ pageNum: 1, pageSize: 200 }),
        systemApi.roles.getUsers(role.id),
      ]);
      setAllUsers(usersRes.rows || []);
      setRoleUsers(roleUsersData || []);
      setSelectedUserIds((roleUsersData || []).map(u => u.id));
    } catch { /* ignore */ }
  };

  const toggleUserSelection = (userId: number) => {
    setSelectedUserIds(prev => prev.includes(userId) ? prev.filter(id => id !== userId) : [...prev, userId]);
  };

  const handleSaveUsers = async () => {
    if (!userRole) return;
    try {
      await systemApi.roles.setUsers(userRole.id, selectedUserIds);
      setUserModalOpen(false);
      setRefreshKey(k => k + 1);
      setToast({ type: 'success', text: '用户分配保存成功' });
    } catch (err: unknown) {
      setToast({ type: 'error', text: (err as { message?: string })?.message || '用户分配保存失败' });
    }
  };

  const renderMenuNode = (items: MenuItem[], depth = 0) => (
    <div style={{ marginLeft: depth * 20 }}>
      {items.map(item => (
        <div key={item.id} className="py-0.5">
          <label className="flex items-center gap-2 py-1 px-2 rounded-md hover:bg-hover-color cursor-pointer transition-colors">
            <input
              type="checkbox"
              checked={selectedMenuIds.includes(item.id)}
              onChange={() => toggleMenuItem(item.id, item.children)}
              className="w-4 h-4 rounded border-border-color text-primary focus:ring-primary"
            />
            {item.children && item.children.length > 0 && (
              <Tooltip content="展开/收起子菜单">
              <button
                type="button"
                onClick={(e) => { e.preventDefault(); toggleMenuNode(item.id); }}
                className="p-0.5 text-grey-400 hover:text-text-primary"
              >
                <span className={`inline-block transition-transform ${expandedNodes.has(item.id) ? 'rotate-90' : ''}`}>▶</span>
              </button>
              </Tooltip>
            )}
            <span className="text-body text-text-primary">{item.title}</span>
            {item.perms && <span className="text-caption text-grey-400 ml-1">({item.perms})</span>}
          </label>
          {item.children && item.children.length > 0 && expandedNodes.has(item.id) && renderMenuNode(item.children, depth + 1)}
        </div>
      ))}
    </div>
  );

  const dataScopeLabel = (v: string) => DATA_SCOPE_OPTIONS.find(o => o.value === v)?.label || v;

  const tenantSelectOptions = [
    { label: '全局角色', value: '0' },
    ...tenants.filter(t => t.status === '0').map(t => ({ label: t.name, value: String(t.id) })),
  ];

  const adminColSpan = isAdmin ? 7 : 6;

  return (
    <div className="space-y-6 animate-fade-in">
      {/* 操作结果提示 */}
      {toast && (
        <div className={`fixed top-5 left-1/2 -translate-x-1/2 z-[100] px-4 py-2 rounded-lg text-white text-body shadow-lg animate-fade-in ${toast.type === 'success' ? 'bg-success' : 'bg-error'}`}>
          {toast.text}
        </div>
      )}
      <div className="flex items-center justify-between">
        <div>
          <h2 className="text-h4 text-text-primary">角色管理</h2>
          <p className="text-body text-grey-400 mt-1">管理角色和权限配置</p>
        </div>
        <Button onClick={openCreateModal} title="新增角色"><Plus size={16} className="mr-1" />新增角色</Button>
      </div>

      {/* 搜索栏 */}
      <Card>
        <CardContent>
          <div className="flex flex-wrap items-end gap-4">
            <div className="w-48">
              <Input label="角色名称" placeholder="请输入角色名称" value={searchRoleName} onChange={e => setSearchRoleName(e.target.value)} onKeyDown={e => e.key === 'Enter' && handleSearch()} />
            </div>
            <div className="flex gap-2">
              <Button variant="outlined" onClick={handleSearch} title="搜索角色"><Search size={16} className="mr-1" />搜索</Button>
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
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">角色名称</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">角色标识</th>
                  {isAdmin && <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">所属租户</th>}
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">排序</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">数据权限</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">状态</th>
                  <th className="text-center py-3 px-3 text-caption font-medium text-grey-400 uppercase">操作</th>
                </tr>
              </thead>
              <tbody>
                {loading ? (
                  <tr><td colSpan={adminColSpan} className="py-12 text-center text-body text-grey-400">加载中...</td></tr>
                ) : roles.length === 0 ? (
                  <tr><td colSpan={adminColSpan} className="py-12 text-center text-body text-grey-400">暂无数据</td></tr>
                ) : roles.map(role => (
                  <tr key={role.id} className="border-b border-border-color hover:bg-hover-color transition-colors">
                    <td className="py-3 px-3 text-body text-text-primary font-medium">{role.name}</td>
                    <td className="py-3 px-3 text-body text-grey-500">{role.key}</td>
                    {isAdmin && (
                      <td className="py-3 px-3 text-body text-grey-500">
                        {role.tenantId === 0 ? <span className="text-caption text-grey-400">全局</span> : (role.tenantName || '-')}
                      </td>
                    )}
                    <td className="py-3 px-3 text-body text-grey-500">{role.sort}</td>
                    <td className="py-3 px-3 text-body text-grey-500">{dataScopeLabel(role.dataScope)}</td>
                    <td className="py-3 px-3">
                      <span className={`inline-flex items-center px-2 py-0.5 rounded-full text-caption font-medium ${role.status === '0' ? 'bg-success-50 text-success' : 'bg-error-50 text-error'}`}>
                        {role.status === '0' ? '正常' : '停用'}
                      </span>
                    </td>
                    <td className="py-3 px-3">
                      <div className="flex items-center justify-center gap-1">
                        <Tooltip content="编辑"><button onClick={() => openEditModal(role)} className="p-1.5 rounded-md text-grey-400 hover:text-primary hover:bg-primary-50 transition-colors"><Edit3 size={15} /></button></Tooltip>
                        <Tooltip content="分配用户"><button onClick={() => openUserModal(role)} className="p-1.5 rounded-md text-grey-400 hover:text-info hover:bg-info-50 transition-colors"><Users size={15} /></button></Tooltip>
                        <Tooltip content="菜单权限"><button onClick={() => openPermModal(role)} className="p-1.5 rounded-md text-grey-400 hover:text-info hover:bg-info-50 transition-colors"><Shield size={15} /></button></Tooltip>
                        <Tooltip content="删除"><button onClick={() => setDeleteConfirm(role.id)} className="p-1.5 rounded-md text-grey-400 hover:text-error hover:bg-error-50 transition-colors"><Trash2 size={15} /></button></Tooltip>
                      </div>
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        </CardContent>
      </Card>

      {/* 创建/编辑抽屉 */}
      <Drawer open={modalOpen} onClose={() => setModalOpen(false)} title={modalTitle} footer={<><Button variant="outlined" title="取消" onClick={() => setModalOpen(false)}>取消</Button><Button title="保存" onClick={handleSubmit}>保存</Button></>}>
        <div className="space-y-4">
          <Input label="角色名称" placeholder="请输入角色名称" value={formData.name} onChange={e => setFormData({ ...formData, name: e.target.value })} />
          <Input label="角色标识" placeholder="如：admin, common" value={formData.key} onChange={e => setFormData({ ...formData, key: e.target.value })} disabled={!!editingRole} />
          <Input label="排序" type="number" value={String(formData.sort)} onChange={e => setFormData({ ...formData, sort: parseInt(e.target.value) || 1 })} />
          {/* 所属租户：仅超级管理员显示下拉，租户用户默认归属当前租户 */}
          {isAdmin && user?.identityFlag === 'S' && (
            <Select label="所属租户" value={String(formData.tenantId)} options={tenantSelectOptions} onChange={v => setFormData({ ...formData, tenantId: Number(v) })} />
          )}
          <Select label="数据权限" value={formData.dataScope} options={DATA_SCOPE_OPTIONS} onChange={v => setFormData({ ...formData, dataScope: v })} />
          <Select label="状态" value={formData.status} options={[{ label: '正常', value: '0' }, { label: '停用', value: '1' }]} onChange={v => setFormData({ ...formData, status: v })} />
          <Input label="备注" placeholder="请输入备注" value={formData.remark} onChange={e => setFormData({ ...formData, remark: e.target.value })} />
          {formError && <div className="px-3 py-2 rounded-md bg-error-50 text-error text-body">{formError}</div>}
        </div>
      </Drawer>

      {/* 菜单权限抽屉 */}
      <Drawer open={permModalOpen} onClose={() => setPermModalOpen(false)} title={`菜单权限 - ${permRole?.name || ''}`} width="max-w-md" footer={<><Button variant="outlined" title="取消" onClick={() => setPermModalOpen(false)}>取消</Button><Button title="保存权限" onClick={handleSavePerms}><Save size={14} className="mr-1" />保存权限</Button></>}>
        <div className="border border-border-color rounded-md p-3">
          {menuTree.length === 0 ? <p className="text-body text-grey-400 text-center py-4">暂无菜单数据</p> : renderMenuNode(menuTree)}
        </div>
      </Drawer>

      {/* 分配用户抽屉 */}
      <Drawer open={userModalOpen} onClose={() => setUserModalOpen(false)} title={`分配用户 - ${userRole?.name || ''}`} width="max-w-2xl" footer={<><Button variant="outlined" title="取消" onClick={() => setUserModalOpen(false)}>取消</Button><Button title="保存" onClick={handleSaveUsers}><Save size={14} className="mr-1" />保存</Button></>}>
        <div className="space-y-3">
          <Input label="搜索用户" placeholder="输入用户名或昵称搜索..." value={searchUserName} onChange={e => setSearchUserName(e.target.value)} />
          <div className="max-h-80 overflow-y-auto border border-border-color rounded-md">
            <table className="w-full">
              <thead>
                <tr className="border-b border-border-color bg-bg-muted">
                  <th className="text-left py-2.5 px-3 text-caption font-medium text-grey-400 w-10"></th>
                  <th className="text-left py-2.5 px-3 text-caption font-medium text-grey-400">用户名</th>
                  <th className="text-left py-2.5 px-3 text-caption font-medium text-grey-400">昵称</th>
                  {isAdmin && <th className="text-left py-2.5 px-3 text-caption font-medium text-grey-400">所属租户</th>}
                  <th className="text-left py-2.5 px-3 text-caption font-medium text-grey-400">状态</th>
                </tr>
              </thead>
              <tbody>
                {allUsers
                  .filter(u => !searchUserName || u.username.includes(searchUserName) || (u.nickName || '').includes(searchUserName))
                  .length === 0 ? (
                  <tr><td colSpan={isAdmin ? 5 : 4} className="py-12 text-center text-body text-grey-400">暂无用户数据</td></tr>
                ) : allUsers
                  .filter(u => !searchUserName || u.username.includes(searchUserName) || (u.nickName || '').includes(searchUserName))
                  .map(user => (
                  <tr key={user.id} className="border-b border-border-color hover:bg-hover-color transition-colors">
                    <td className="py-2.5 px-3">
                      <input type="checkbox" checked={selectedUserIds.includes(user.id)} onChange={() => toggleUserSelection(user.id)} className="w-4 h-4 rounded border-border-color text-primary focus:ring-primary" />
                    </td>
                    <td className="py-2.5 px-3 text-body text-text-primary">{user.username}</td>
                    <td className="py-2.5 px-3 text-body text-grey-500">{user.nickName || '-'}</td>
                    {isAdmin && <td className="py-2.5 px-3 text-body text-grey-500">{user.tenantName || '-'}</td>}
                    <td className="py-2.5 px-3">
                      <span className={`inline-flex items-center px-2 py-0.5 rounded-full text-caption font-medium ${user.status === '0' ? 'bg-success-50 text-success' : 'bg-error-50 text-error'}`}>
                        {user.status === '0' ? '正常' : '停用'}
                      </span>
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        </div>
      </Drawer>

      {/* 删除确认 */}
      <Modal open={deleteConfirm !== null} onClose={() => setDeleteConfirm(null)} title="确认删除" width="max-w-sm" footer={<><Button variant="outlined" title="取消" onClick={() => setDeleteConfirm(null)}>取消</Button><Button variant="error" title="确认删除" onClick={() => deleteConfirm && handleDelete(deleteConfirm)}>确认删除</Button></>}>
        <p className="text-body text-text-primary">确定要删除该角色吗？如果角色已被用户使用，将无法删除。</p>
      </Modal>
    </div>
  );
}

