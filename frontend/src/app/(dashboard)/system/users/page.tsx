'use client';

import React, { useState, useEffect } from 'react';
import { Card, CardContent } from '@/components/ui/Card';
import { Button } from '@/components/ui/Button';
import { Input } from '@/components/ui/Input';
import { Select } from '@/components/ui/Select';
import { Modal } from '@/components/ui/Modal';
import { Drawer } from '@/components/ui/Drawer';
import { Tooltip } from '@/components/ui/Tooltip';
import { Pagination } from '@/components/ui/Pagination';
import { authApi, systemApi, SysUserData, SysRoleData, SysTenantData, SysDeptData } from '@/lib/api';
import { formatDate } from '@/lib/utils';
import { useTenantFilterStore } from '@/store/tenant-filter-store';
import { usePermission } from '@/hooks/usePermission';
import { useAuthStore } from '@/store/auth-store';
import { Plus, Search, Edit3, Trash2, Shield, RotateCw, Briefcase, Factory, ShoppingCart, Warehouse, ShieldCheck, Check } from 'lucide-react';

// 可登录 APP 选项（与后端 allowed_apps 端标识一致，admin=桁川管理 APP；供应商端仅 t_supplier 账号可登录，不在此列）
const APP_OPTIONS = [
  { value: 'business', label: '业务端', icon: Briefcase },
  { value: 'production', label: '生产端', icon: Factory },
  { value: 'purchase', label: '采购端', icon: ShoppingCart },
  { value: 'warehouse', label: '仓库端', icon: Warehouse },
  { value: 'admin', label: '管理端', icon: ShieldCheck },
];
const appLabel = (v: string) => APP_OPTIONS.find(o => o.value === v)?.label || v;

export default function UsersPage() {
  const { user } = useAuthStore();
  // 行内 map 回调变量名也是 user，此处另存引用用于身份判断
  const currentUser = user;
  const colSpan = currentUser?.identityFlag === 'S' ? 11 : 10;
  const { selectedTenantId } = useTenantFilterStore();
  const [users, setUsers] = useState<SysUserData[]>([]);
  const [total, setTotal] = useState(0);
  const [loading, setLoading] = useState(false);
  const [pageNum, setPageNum] = useState(1);
  const [pageSize] = useState(10);
  const [searchUsername, setSearchUsername] = useState('');
  const [searchStatus, setSearchStatus] = useState('');
  const [tenants, setTenants] = useState<SysTenantData[]>([]);
  const [depts, setDepts] = useState<SysDeptData[]>([]);
  const [modalOpen, setModalOpen] = useState(false);
  const [modalTitle, setModalTitle] = useState('');
  const [editingUser, setEditingUser] = useState<SysUserData | null>(null);
  const [formData, setFormData] = useState({ username: '', nickName: '', password: '', email: '', phone: '', status: '0', tenantId: 0, deptId: 0, roleIds: [] as number[], roles: [] as string[], allowedApps: [] as string[] });
  const [formError, setFormError] = useState('');
  const [roleModalOpen, setRoleModalOpen] = useState(false);
  const [roleUser, setRoleUser] = useState<SysUserData | null>(null);
  const [roles, setRoles] = useState<SysRoleData[]>([]);
  const [selectedRoleIds, setSelectedRoleIds] = useState<number[]>([]);
  const [searchRoleKeyword, setSearchRoleKeyword] = useState('');
  const [deleteConfirm, setDeleteConfirm] = useState<number | null>(null);
  const [refreshKey, setRefreshKey] = useState(0);

  useEffect(() => {
    let ignore = false;
    setLoading(true);
    (async () => {
      try {
        const params: Record<string, unknown> = { pageNum, pageSize };
        if (searchUsername) params.username = searchUsername;
        if (searchStatus) params.status = searchStatus;
        if (selectedTenantId) params.tenantId = selectedTenantId;
        const res = await authApi.users.list(params);
        if (!ignore) {
          // 非超级管理员：隐藏超级管理员账号
          const rows = (res.rows || []).filter(u =>
            currentUser?.identityFlag === 'S' || !(u.roleIds || []).includes(1)
          );
          setUsers(rows);
          setTotal(res.total || 0);
        }
      } catch { /* ignore */ } finally {
        if (!ignore) setLoading(false);
      }
    })();
    return () => { ignore = true; };
  }, [pageNum, pageSize, searchUsername, searchStatus, selectedTenantId, refreshKey]);
  useEffect(() => { systemApi.tenants.list({ pageNum: 1, pageSize: 200 }).then(r => setTenants(r.rows || [])).catch(() => {}); }, []);
  useEffect(() => { systemApi.depts.tree().then(setDepts).catch(() => {}); }, []);

  /** 部门树扁平化为下拉选项（含缩进） */
  const flattenDeptOptions = (nodes: SysDeptData[], depth = 0): { label: string; value: string }[] =>
    nodes.flatMap(n => [
      { label: '\u00A0'.repeat(depth * 4) + n.name, value: String(n.id) },
      ...(n.children ? flattenDeptOptions(n.children, depth + 1) : []),
    ]);
  const deptOptions = flattenDeptOptions(depts);

  const handleSearch = () => { setPageNum(1); setRefreshKey(k => k + 1); };
  const handleReset = () => { setSearchUsername(''); setSearchStatus(''); setPageNum(1); setRefreshKey(k => k + 1); };

  const openCreateModal = () => {
    setEditingUser(null);
    // 非超级管理员：默认归属当前租户
    const defaultTenantId = user?.identityFlag !== 'S' ? (user?.tenantId || 0) : 0;
    setFormData({ username: '', nickName: '', password: '', email: '', phone: '', status: '0', tenantId: defaultTenantId, deptId: 0, roleIds: [], roles: [], allowedApps: [] });
    setFormError('');
    setModalTitle('新增用户');
    setModalOpen(true);
  };

  const openEditModal = (user: SysUserData) => {
    setEditingUser(user);
    setFormData({ username: user.username, nickName: user.nickName || '', password: '', email: user.email || '', phone: user.phone || '', status: user.status, tenantId: user.tenantId || 0, deptId: user.deptId || 0, roleIds: user.roleIds || [], roles: user.roles || [], allowedApps: user.allowedApps || [] });
    setFormError('');
    setModalTitle('编辑用户');
    setModalOpen(true);
  };

  const handleSubmit = async () => {
    setFormError('');
    if (!formData.username) { setFormError('用户名不能为空'); return; }
    if (!editingUser && !formData.password) { setFormError('密码不能为空'); return; }
    try {
      const submitData = { ...formData };
      if (editingUser) {
        await authApi.users.update(editingUser.id, submitData);
      } else {
        await authApi.users.create(submitData as SysUserData & { password: string });
      }
      setModalOpen(false);
      setRefreshKey(k => k + 1);
    } catch (err: unknown) {
      setFormError((err as { message?: string })?.message || '操作失败');
    }
  };

  const handleDelete = async (id: number) => {
    try { await authApi.users.delete(id); setDeleteConfirm(null); setRefreshKey(k => k + 1); } catch { /* ignore */ }
  };

  const openRoleModal = async (user: SysUserData) => {
    setRoleUser(user); setSelectedRoleIds(user.roleIds || []); setSearchRoleKeyword(''); setRoleModalOpen(true);
    try {
      const res = await systemApi.roles.list({ pageNum: 1, pageSize: 100 });
      // 非超级管理员：角色列表中不显示超级管理员角色
      const rows = (res.rows || []).filter(r => currentUser?.identityFlag === 'S' || r.id !== 1);
      setRoles(rows);
    } catch { setRoles([]); }
  };

  const toggleRole = (roleId: number) => setSelectedRoleIds(prev => prev.includes(roleId) ? prev.filter(id => id !== roleId) : [...prev, roleId]);

  const handleSaveRoles = async () => {
    if (!roleUser) return;
    try { await authApi.users.updateRoles(roleUser.id, selectedRoleIds); setRoleModalOpen(false); setRefreshKey(k => k + 1); } catch { /* ignore */ }
  };

  const toggleApp = (app: string) => setFormData(prev => prev.allowedApps.includes(app) ? { ...prev, allowedApps: prev.allowedApps.filter(a => a !== app) } : { ...prev, allowedApps: [...prev.allowedApps, app] });

  const statusOptions = [{ label: '全部', value: '' }, { label: '正常', value: '0' }, { label: '停用', value: '1' }];

  return (
    <div className="space-y-6 animate-fade-in">
      <div className="flex items-center justify-between">
        <div>
          <h2 className="text-h4 text-text-primary">用户管理</h2>
          <p className="text-body text-grey-400 mt-1">管理系统用户和权限分配</p>
        </div>
        <Button onClick={openCreateModal} title="新增用户"><Plus size={16} className="mr-1" />新增用户</Button>
      </div>

      <Card>
        <CardContent>
          <div className="flex flex-wrap items-end gap-4">
            <div className="w-48">
              <Input label="用户名" placeholder="请输入用户名" value={searchUsername} onChange={e => setSearchUsername(e.target.value)} onKeyDown={e => e.key === 'Enter' && handleSearch()} />
            </div>
            <div className="w-36">
              <Select label="状态" value={searchStatus} options={statusOptions} onChange={setSearchStatus} />
            </div>

            <div className="flex gap-2">
              <Button variant="outlined" onClick={handleSearch} title="搜索用户"><Search size={16} className="mr-1" />搜索</Button>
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
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">用户名</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">昵称</th>
                  {currentUser?.identityFlag === 'S' && <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">所属租户</th>}
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">部门</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">手机号</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">邮箱</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">状态</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">角色</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">可登录APP</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">创建时间</th>
                  <th className="text-center py-3 px-3 text-caption font-medium text-grey-400 uppercase">操作</th>
                </tr>
              </thead>
              <tbody>
                {loading ? (
                  <tr><td colSpan={colSpan} className="py-12 text-center text-body text-grey-400">加载中...</td></tr>
                ) : users.length === 0 ? (
                  <tr><td colSpan={colSpan} className="py-12 text-center text-body text-grey-400">暂无数据</td></tr>
                ) : users.map(user => (
                  <tr key={user.id} className="border-b border-border-color hover:bg-hover-color transition-colors">
                    <td className="py-3 px-3 text-body text-text-primary font-medium">{user.username}</td>
                    <td className="py-3 px-3 text-body text-grey-500 max-w-[90px] truncate" title={user.nickName || ''}>{user.nickName || '-'}</td>
                    {currentUser?.identityFlag === 'S' && <td className="py-3 px-3 text-body text-grey-500 max-w-[130px] truncate" title={user.tenantName || ''}>{user.tenantName || '-'}</td>}
                    <td className="py-3 px-3 text-body text-grey-500 max-w-[130px] truncate" title={user.deptName || ''}>{user.deptName || '-'}</td>
                    <td className="py-3 px-3 text-body text-grey-500">{user.phone || '-'}</td>
                    <td className="py-3 px-3 text-body text-grey-500 max-w-[160px] truncate" title={user.email || ''}>{user.email || '-'}</td>
                    <td className="py-3 px-3">
                      <span className={`inline-flex items-center px-2 py-0.5 rounded-full text-caption font-medium ${user.status === '0' ? 'bg-success-50 text-success' : 'bg-error-50 text-error'}`}>
                        {user.status === '0' ? '正常' : '停用'}
                      </span>
                    </td>
                    <td className="py-3 px-3">
                      <div className="flex flex-wrap gap-1">
                        {(user.roles || []).map(role => (
                          <span key={role} title={role} className="inline-flex items-center max-w-[150px] px-2 py-0.5 rounded-full bg-primary-50 text-primary text-caption font-medium"><span className="truncate min-w-0">{role}</span></span>
                        ))}
                        {(!user.roles || user.roles.length === 0) && <span className="text-caption text-grey-400">-</span>}
                      </div>
                    </td>
                    <td className="py-3 px-3">
                      <div className="flex flex-wrap gap-1">
                        {(user.allowedApps || []).map(app => (
                          <span key={app} className="inline-flex items-center px-2 py-0.5 rounded-full bg-info-50 text-info text-caption font-medium">{appLabel(app)}</span>
                        ))}
                        {(!user.allowedApps || user.allowedApps.length === 0) && <span className="text-caption text-grey-400">-</span>}
                      </div>
                    </td>
                    <td className="py-3 px-3 text-body text-grey-500 text-sm">{user.createTime ? formatDate(user.createTime, 'datetime') : '-'}</td>
                    <td className="py-3 px-3">
                      <div className="flex items-center justify-center gap-1">
                        <Tooltip content="编辑"><button onClick={() => openEditModal(user)} className="p-1.5 rounded-md text-grey-400 hover:text-primary hover:bg-primary-50 transition-colors"><Edit3 size={15} /></button></Tooltip>
                        <Tooltip content="分配角色"><button onClick={() => openRoleModal(user)} className="p-1.5 rounded-md text-grey-400 hover:text-info hover:bg-info-50 transition-colors"><Shield size={15} /></button></Tooltip>
                        <Tooltip content="删除"><button onClick={() => setDeleteConfirm(user.id)} className="p-1.5 rounded-md text-grey-400 hover:text-error hover:bg-error-50 transition-colors"><Trash2 size={15} /></button></Tooltip>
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

      <Drawer open={modalOpen} onClose={() => setModalOpen(false)} title={modalTitle} footer={<><Button variant="outlined" title="取消" onClick={() => setModalOpen(false)}>取消</Button><Button title="保存" onClick={handleSubmit}>保存</Button></>}>
        <div className="space-y-4">
          <Input label="用户名" placeholder="请输入用户名" value={formData.username} onChange={e => setFormData({ ...formData, username: e.target.value })} />
          <Input label="昵称" placeholder="请输入昵称" value={formData.nickName} onChange={e => setFormData({ ...formData, nickName: e.target.value })} />
          <Input label={editingUser ? '新密码（留空不修改）' : '密码'} type="password" placeholder={editingUser ? '留空则不修改密码' : '请输入密码'} value={formData.password} onChange={e => setFormData({ ...formData, password: e.target.value })} />
          <Input label="手机号" placeholder="请输入手机号" value={formData.phone} onChange={e => setFormData({ ...formData, phone: e.target.value })} />
          <Input label="邮箱" placeholder="请输入邮箱" value={formData.email} onChange={e => setFormData({ ...formData, email: e.target.value })} />
          {/* 所属租户：仅超级管理员显示下拉，租户用户默认归属当前租户 */}
          {user?.identityFlag === 'S' && (
            <Select label="所属租户" value={String(formData.tenantId)} options={[{ label: '请选择租户', value: '0' }, ...tenants.filter(t => t.status === '0').map(t => ({ label: t.name, value: String(t.id) }))]} onChange={v => setFormData({ ...formData, tenantId: Number(v) })} />
          )}
          <Select label="部门" value={String(formData.deptId)} options={[{ label: '请选择部门', value: '0' }, ...deptOptions]} onChange={v => setFormData({ ...formData, deptId: Number(v) })} />
          <Select label="状态" value={formData.status} options={[{ label: '正常', value: '0' }, { label: '停用', value: '1' }]} onChange={v => setFormData({ ...formData, status: v })} />
          <div>
            <label className="block mb-2 text-body font-medium text-text-primary">可登录APP</label>
            <div className="grid grid-cols-2 gap-2.5">
              {APP_OPTIONS.map(opt => {
                const Icon = opt.icon;
                const selected = formData.allowedApps.includes(opt.value);
                return (
                  <button
                    key={opt.value}
                    type="button"
                    onClick={() => toggleApp(opt.value)}
                    aria-pressed={selected}
                    className={`relative flex items-center gap-2.5 px-3 py-2.5 rounded-xl border transition-all duration-200 select-none text-left ${selected ? 'border-primary bg-primary-50' : 'border-border-color bg-white hover:border-primary-200 hover:bg-hover-color'}`}
                  >
                    <span className={`flex items-center justify-center w-9 h-9 rounded-lg shrink-0 transition-colors ${selected ? 'bg-primary text-white' : 'bg-grey-100 text-grey-500'}`}>
                      <Icon size={18} />
                    </span>
                    <span className={`flex-1 text-body font-medium transition-colors ${selected ? 'text-primary' : 'text-text-primary'}`}>{opt.label}</span>
                    {selected && (
                      <span className="absolute top-1.5 right-1.5 flex items-center justify-center w-5 h-5 rounded-full bg-primary text-white">
                        <Check size={11} strokeWidth={3.5} />
                      </span>
                    )}
                  </button>
                );
              })}
            </div>
            <p className="text-caption text-grey-400 mt-2">用户只能登录勾选的 APP，未勾选任何 APP 时所有 APP 均无法登录</p>
          </div>
          {formError && <div className="px-3 py-2 rounded-md bg-error-50 text-error text-body">{formError}</div>}
        </div>
      </Drawer>

      <Drawer open={roleModalOpen} onClose={() => setRoleModalOpen(false)} title={`分配角色 - ${roleUser?.username || ''}`} width="max-w-md" footer={<><Button variant="outlined" title="取消" onClick={() => setRoleModalOpen(false)}>取消</Button><Button title="保存" onClick={handleSaveRoles}>保存</Button></>}>
        <div className="space-y-3">
          <Input label="搜索角色" placeholder="输入角色名称搜索..." value={searchRoleKeyword} onChange={e => setSearchRoleKeyword(e.target.value)} />
          <div className="max-h-72 overflow-y-auto border border-border-color rounded-md p-2 space-y-1">
            {roles
              .filter(r => !searchRoleKeyword || r.name.includes(searchRoleKeyword) || (r.key || '').includes(searchRoleKeyword))
              .length === 0 ? (
              <p className="text-body text-grey-400 py-4 text-center">暂无角色数据</p>
            ) : roles
              .filter(r => !searchRoleKeyword || r.name.includes(searchRoleKeyword) || (r.key || '').includes(searchRoleKeyword))
              .map(role => (
              <label key={role.id} className="flex items-center gap-3 px-3 py-2.5 rounded-md hover:bg-hover-color cursor-pointer transition-colors">
                <input type="checkbox" checked={selectedRoleIds.includes(role.id)} onChange={() => toggleRole(role.id)} className="w-4 h-4 rounded border-border-color text-primary focus:ring-primary" />
                <div className="flex-1"><p className="text-body font-medium text-text-primary">{role.name}</p><p className="text-caption text-grey-400">{role.remark || role.key}</p></div>
              </label>
            ))}
          </div>
        </div>
      </Drawer>

      <Modal open={deleteConfirm !== null} onClose={() => setDeleteConfirm(null)} title="确认删除" width="max-w-sm" footer={<><Button variant="outlined" title="取消" onClick={() => setDeleteConfirm(null)}>取消</Button><Button variant="error" title="确认删除" onClick={() => deleteConfirm && handleDelete(deleteConfirm)}>确认删除</Button></>}>
        <p className="text-body text-text-primary">确定要删除该用户吗？此操作不可撤销。</p>
      </Modal>
    </div>
  );
}
