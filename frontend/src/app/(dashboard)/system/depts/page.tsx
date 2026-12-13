'use client';

import React, { useState, useEffect } from 'react';
import { Card, CardContent } from '@/components/ui/Card';
import { Button } from '@/components/ui/Button';
import { Input } from '@/components/ui/Input';
import { Select } from '@/components/ui/Select';
import { Modal } from '@/components/ui/Modal';
import { Drawer } from '@/components/ui/Drawer';
import { Tooltip } from '@/components/ui/Tooltip';
import { systemApi, SysDeptData, SysTenantData } from '@/lib/api';
import { usePermission } from '@/hooks/usePermission';
import { useAuthStore } from '@/store/auth-store';
import { useTenantFilterStore } from '@/store/tenant-filter-store';
import { Plus, Edit3, Trash2, ChevronRight, ChevronDown, Building2 } from 'lucide-react';

export default function DeptsPage() {
  const { isAdmin } = usePermission();
  const { user } = useAuthStore();
  const { selectedTenantId } = useTenantFilterStore();

  const [depts, setDepts] = useState<SysDeptData[]>([]);
  const [loading, setLoading] = useState(false);
  const [expandedIds, setExpandedIds] = useState<Set<number>>(new Set());
  const [tenants, setTenants] = useState<SysTenantData[]>([]);

  const [modalOpen, setModalOpen] = useState(false);
  const [modalTitle, setModalTitle] = useState('');
  const [editingDept, setEditingDept] = useState<SysDeptData | null>(null);
  const [parentId, setParentId] = useState<number>(0);
  const [formData, setFormData] = useState({ name: '', parentId: 0, sort: 1, status: '0', tenantId: 0, leader: '', phone: '', email: '' });
  const [formError, setFormError] = useState('');
  const [deleteConfirm, setDeleteConfirm] = useState<number | null>(null);
  const [refreshKey, setRefreshKey] = useState(0);

  useEffect(() => {
    let ignore = false;
    setLoading(true);
    (async () => {
      try {
        const params: Record<string, unknown> = {};
        if (selectedTenantId) params.tenantId = selectedTenantId;
        const data = await systemApi.depts.tree(params);
        if (!ignore) {
          setDepts(data || []);
          const allIds = new Set<number>();
          const collect = (items: SysDeptData[]) => items.forEach(d => { allIds.add(d.id); if (d.children) collect(d.children); });
          collect(data || []);
          setExpandedIds(allIds);
        }
      } catch { /* ignore */ } finally {
        if (!ignore) setLoading(false);
      }
    })();
    return () => { ignore = true; };
  }, [selectedTenantId, refreshKey]);

  // 加载租户列表（仅超级管理员表单选择需要）
  useEffect(() => {
    if (user?.identityFlag !== 'S') return;
    systemApi.tenants.list({ pageNum: 1, pageSize: 200 }).then(r => setTenants(r.rows || [])).catch(() => {});
  }, [user?.identityFlag]);

  const openCreateRoot = () => {
    setEditingDept(null);
    setParentId(0);
    // 非超级管理员：默认归属当前租户
    const defaultTenantId = user?.identityFlag !== 'S' ? (user?.tenantId || 0) : 0;
    setFormData({ name: '', parentId: 0, sort: 1, status: '0', tenantId: defaultTenantId, leader: '', phone: '', email: '' });
    setFormError('');
    setModalTitle('新增部门');
    setModalOpen(true);
  };

  const openCreateChild = (parent: SysDeptData) => {
    setEditingDept(null);
    setParentId(parent.id);
    setFormData({ name: '', parentId: parent.id, sort: 1, status: '0', tenantId: parent.tenantId || 0, leader: '', phone: '', email: '' });
    setFormError('');
    setModalTitle(`新增子部门 - ${parent.name}`);
    setModalOpen(true);
  };

  const openEditModal = (dept: SysDeptData) => {
    setEditingDept(dept);
    setParentId(dept.parentId);
    setFormData({
      name: dept.name, parentId: dept.parentId, sort: dept.sort,
      status: dept.status, tenantId: dept.tenantId || 0,
      leader: dept.leader || '', phone: dept.phone || '', email: dept.email || '',
    });
    setFormError('');
    setModalTitle('编辑部门');
    setModalOpen(true);
  };

  const handleSubmit = async () => {
    setFormError('');
    if (!formData.name) { setFormError('部门名称不能为空'); return; }
    try {
      if (editingDept) {
        await systemApi.depts.update(editingDept.id, { ...formData, parentId });
      } else {
        await systemApi.depts.create({ ...formData, parentId });
      }
      setModalOpen(false);
      setRefreshKey(k => k + 1);
    } catch (err: unknown) {
      setFormError((err as { message?: string })?.message || '操作失败');
    }
  };

  const handleDelete = async (id: number) => {
    try {
      await systemApi.depts.delete(id);
      setDeleteConfirm(null);
      setRefreshKey(k => k + 1);
    } catch (err: unknown) {
      alert((err as { message?: string })?.message || '删除失败');
      setDeleteConfirm(null);
    }
  };

  const toggleExpand = (id: number) => {
    setExpandedIds(prev => {
      const next = new Set(prev);
      next.has(id) ? next.delete(id) : next.add(id);
      return next;
    });
  };

  const hasChildren = (item: SysDeptData) => item.children && item.children.length > 0;

  // 递归渲染树节点
  const renderNode = (items: SysDeptData[], depth = 0) => (
    items.map(item => (
      <React.Fragment key={item.id}>
        <tr className="border-b border-border-color hover:bg-hover-color transition-colors">
          <td className="py-3 px-3">
            <div className="flex items-center gap-1" style={{ paddingLeft: depth * 24 }}>
              {hasChildren(item) ? (
                <Tooltip content="展开/收起子部门">
                <button onClick={() => toggleExpand(item.id)} className="p-0.5 text-grey-400 hover:text-text-primary">
                  {expandedIds.has(item.id) ? <ChevronDown size={15} /> : <ChevronRight size={15} />}
                </button>
                </Tooltip>
              ) : (
                <span className="w-5 inline-block" />
              )}
              <Building2 size={15} className="text-grey-400 mr-1.5" />
              <span className="text-body text-text-primary font-medium">{item.name}</span>
            </div>
          </td>
          {isAdmin && (
            <td className="py-3 px-3 text-body text-grey-500">
              {item.tenantId === 0 ? <span className="text-caption text-grey-400">全局</span> : (item.tenantName || '-')}
            </td>
          )}
          <td className="py-3 px-3 text-body text-grey-500">{item.sort}</td>
          <td className="py-3 px-3 text-body text-grey-500">{item.leader || '-'}</td>
          <td className="py-3 px-3 text-body text-grey-500">{item.phone || '-'}</td>
          <td className="py-3 px-3">
            <span className={`inline-flex items-center px-2 py-0.5 rounded-full text-caption font-medium ${item.status === '0' ? 'bg-success-50 text-success' : 'bg-error-50 text-error'}`}>
              {item.status === '0' ? '正常' : '停用'}
            </span>
          </td>
          <td className="py-3 px-3">
            <div className="flex items-center gap-1">
              <Tooltip content="新增子部门"><button onClick={() => openCreateChild(item)} className="p-1.5 rounded-md text-grey-400 hover:text-primary hover:bg-primary-50 transition-colors"><Plus size={15} /></button></Tooltip>
              <Tooltip content="编辑"><button onClick={() => openEditModal(item)} className="p-1.5 rounded-md text-grey-400 hover:text-info hover:bg-info-50 transition-colors"><Edit3 size={15} /></button></Tooltip>
              <Tooltip content="删除"><button onClick={() => setDeleteConfirm(item.id)} className="p-1.5 rounded-md text-grey-400 hover:text-error hover:bg-error-50 transition-colors"><Trash2 size={15} /></button></Tooltip>
            </div>
          </td>
        </tr>
        {item.children && item.children.length > 0 && expandedIds.has(item.id) && renderNode(item.children, depth + 1)}
      </React.Fragment>
    ))
  );

  const tenantSelectOptions = [
    { label: '全局部门', value: '0' },
    ...tenants.filter(t => t.status === '0').map(t => ({ label: t.name, value: String(t.id) })),
  ];

  const colSpan = isAdmin ? 7 : 6;

  return (
    <div className="space-y-6 animate-fade-in">
      <div className="flex items-center justify-between">
        <div>
          <h2 className="text-h4 text-text-primary">部门管理</h2>
          <p className="text-body text-grey-400 mt-1">管理组织架构和部门信息</p>
        </div>
        <Button onClick={openCreateRoot} title="新增部门"><Plus size={16} className="mr-1" />新增部门</Button>
      </div>

      <Card>
        <CardContent>
          <div className="overflow-x-auto">
            <table className="w-full">
              <thead>
                <tr className="border-b border-border-color">
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">部门名称</th>
                  {isAdmin && <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">所属租户</th>}
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">排序</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">负责人</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">联系电话</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">状态</th>
                  <th className="text-center py-3 px-3 text-caption font-medium text-grey-400 uppercase">操作</th>
                </tr>
              </thead>
              <tbody>
                {loading ? (
                  <tr><td colSpan={colSpan} className="py-12 text-center text-body text-grey-400">加载中...</td></tr>
                ) : depts.length === 0 ? (
                  <tr><td colSpan={colSpan} className="py-12 text-center text-body text-grey-400">暂无数据</td></tr>
                ) : renderNode(depts)}
              </tbody>
            </table>
          </div>
        </CardContent>
      </Card>

      {/* 创建/编辑抽屉 */}
      <Drawer open={modalOpen} onClose={() => setModalOpen(false)} title={modalTitle}
        footer={<><Button variant="outlined" title="取消" onClick={() => setModalOpen(false)}>取消</Button><Button title="保存" onClick={handleSubmit}>保存</Button></>}>
        <div className="space-y-4">
          <Input label="部门名称" placeholder="请输入部门名称" value={formData.name} onChange={e => setFormData({ ...formData, name: e.target.value })} />
          <Input label="排序" type="number" value={String(formData.sort)} onChange={e => setFormData({ ...formData, sort: parseInt(e.target.value) || 1 })} />
          {/* 所属租户：仅超级管理员显示下拉，租户用户默认归属当前租户 */}
          {isAdmin && user?.identityFlag === 'S' && (
            <Select label="所属租户" value={String(formData.tenantId)} options={tenantSelectOptions} onChange={v => setFormData({ ...formData, tenantId: Number(v) })} />
          )}
          <Select label="状态" value={formData.status}
            options={[{ label: '正常', value: '0' }, { label: '停用', value: '1' }]}
            onChange={v => setFormData({ ...formData, status: v })} />
          <Input label="负责人" placeholder="请输入负责人" value={formData.leader} onChange={e => setFormData({ ...formData, leader: e.target.value })} />
          <Input label="联系电话" placeholder="请输入联系电话" value={formData.phone} onChange={e => setFormData({ ...formData, phone: e.target.value })} />
          <Input label="邮箱" placeholder="请输入邮箱" value={formData.email} onChange={e => setFormData({ ...formData, email: e.target.value })} />
          {formError && <div className="px-3 py-2 rounded-md bg-error-50 text-error text-body">{formError}</div>}
        </div>
      </Drawer>

      {/* 删除确认 */}
      <Modal open={deleteConfirm !== null} onClose={() => setDeleteConfirm(null)} title="确认删除" width="max-w-sm"
        footer={<><Button variant="outlined" title="取消" onClick={() => setDeleteConfirm(null)}>取消</Button><Button variant="error" title="确认删除" onClick={() => deleteConfirm && handleDelete(deleteConfirm)}>确认删除</Button></>}>
        <p className="text-body text-text-primary">确定要删除该部门吗？如果部门下有子部门，将无法删除。</p>
      </Modal>
    </div>
  );
}

