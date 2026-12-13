'use client';

import React, { useState, useEffect, useCallback, useRef } from 'react';
import { Card, CardContent } from '@/components/ui/Card';
import { Button } from '@/components/ui/Button';
import { Input } from '@/components/ui/Input';
import { Select } from '@/components/ui/Select';
import { Modal } from '@/components/ui/Modal';
import { Drawer } from '@/components/ui/Drawer';
import { Tooltip } from '@/components/ui/Tooltip';
import { systemApi, MenuItem } from '@/lib/api';
import { TreeNode } from '@/types/menu';
import { useAuthStore } from '@/store/auth-store';
import { filterMenuTree, SUPER_ADMIN_ONLY_MENU_IDS } from '@/lib/utils';
import {
  Plus, Edit3, Trash2, ChevronRight, ChevronDown,
  Settings, LayoutDashboard, Users,
  Shield, Menu as MenuIcon, Building2, Briefcase, Sliders,
} from 'lucide-react';

const iconMap: Record<string, React.ReactNode> = {
  LayoutDashboard: <LayoutDashboard size={16} />,
  Users: <Users size={16} />,
  Settings: <Settings size={16} />,
  Shield: <Shield size={16} />,
  Menu: <MenuIcon size={16} />,
  Building2: <Building2 size={16} />,
  Briefcase: <Briefcase size={16} />,
  Sliders: <Sliders size={16} />,
};

const typeOptions = [
  { label: '目录(M)', value: 'M' },
  { label: '菜单(C)', value: 'C' },
  { label: '按钮(F)', value: 'F' },
];

const statusOptions = [
  { label: '正常', value: '0' },
  { label: '停用', value: '1' },
];

const frameOptions = [
  { label: '内部链接', value: '0' },
  { label: '外部链接', value: '1' },
];

/** 将 MenuItem 树转换为 TreeNode 树（用于 parent 下拉树） */
function toTreeNodes(items: MenuItem[]): TreeNode[] {
  return items.map(m => ({
    id: m.id,
    label: m.title,
    children: m.children ? toTreeNodes(m.children) : undefined,
  }));
}

/** 展平 TreeNode 树为 SelectOption 数组（含缩进） */
function flattenTreeToOptions(nodes: TreeNode[], depth = 0): { label: string; value: string }[] {
  return nodes.flatMap(n => [
    { label: '\u00A0'.repeat(depth * 4) + n.label, value: String(n.id) },
    ...(n.children ? flattenTreeToOptions(n.children, depth + 1) : []),
  ]);
}

export default function MenusPage() {
  const [menus, setMenus] = useState<MenuItem[]>([]);
  const [loading, setLoading] = useState(false);
  const [expandedIds, setExpandedIds] = useState<Set<number>>(new Set());
  const [modalOpen, setModalOpen] = useState(false);
  const [modalTitle, setModalTitle] = useState('');
  const [editing, setEditing] = useState<MenuItem | null>(null);
  const [deleteId, setDeleteId] = useState<number | null>(null);
  const [formError, setFormError] = useState('');

  const blankForm = {
    title: '', parentId: 0, icon: '', path: '', component: '',
    sort: 1, type: 'M', visible: true, status: '0',
    perms: '', isFrame: '0', isCache: '0', remark: '', roles: [] as string[],
  };
  const [form, setForm] = useState(blankForm);

  const [treeNodes, setTreeNodes] = useState<TreeNode[]>([]);
  const [iconPickerOpen, setIconPickerOpen] = useState(false);
  const iconPickerRef = useRef<HTMLDivElement>(null);

  const fetchData = useCallback(async () => {
    setLoading(true);
    try {
      const raw = await systemApi.menus.list();
      // 非超级管理员隐藏平台级菜单（租户管理）
      const data = useAuthStore.getState().isIdentity('S')
        ? raw
        : filterMenuTree(raw || [], SUPER_ADMIN_ONLY_MENU_IDS);
      setMenus(data || []);
      const allIds = new Set<number>();
      const collect = (items: MenuItem[]) =>
        items.forEach(m => { allIds.add(m.id); if (m.children) collect(m.children); });
      collect(data || []);
      setExpandedIds(allIds);
      // Build tree nodes for parent select
      setTreeNodes(toTreeNodes(data || []));
    } catch { /* ignore */ } finally { setLoading(false); }
  }, []);

  const parentOptions = React.useMemo(() => [
    { label: '根目录(顶级菜单)', value: '0' },
    ...flattenTreeToOptions(treeNodes),
  ], [treeNodes]);

  useEffect(() => { fetchData(); }, [fetchData]);

  useEffect(() => {
    const handleClickOutside = (e: MouseEvent) => {
      if (iconPickerRef.current && !iconPickerRef.current.contains(e.target as Node)) {
        setIconPickerOpen(false);
      }
    };
    document.addEventListener('mousedown', handleClickOutside);
    return () => document.removeEventListener('mousedown', handleClickOutside);
  }, []);

  const hasChildren = (item: MenuItem) => item.children && item.children.length > 0;
  const toggleExpand = (id: number) => {
    setExpandedIds(prev => {
      const next = new Set(prev);
      next.has(id) ? next.delete(id) : next.add(id);
      return next;
    });
  };

  const openCreate = () => {
    setEditing(null);
    setForm(blankForm);
    setFormError('');
    setModalTitle('新增菜单');
    setModalOpen(true);
  };

  const openEdit = (item: MenuItem) => {
    setEditing(item);
    setForm({
      title: item.title, parentId: item.parentId, icon: item.icon || '',
      path: item.path || '', component: item.component || '',
      sort: item.sort, type: item.type, visible: item.visible,
      status: item.status, perms: item.perms || '',
      isFrame: item.isFrame || '0', isCache: item.isCache || '0',
      remark: item.remark || '', roles: item.roles || [],
    });
    setFormError('');
    setModalTitle('编辑菜单');
    setModalOpen(true);
  };

  const handleSubmit = async () => {
    setFormError('');
    if (!form.title) { setFormError('菜单名称不能为空'); return; }
    try {
      if (editing) {
        await systemApi.menus.update(editing.id, form);
      } else {
        await systemApi.menus.create(form);
      }
      setModalOpen(false);
      fetchData();
    } catch (err: unknown) {
      setFormError((err as { message?: string })?.message || '操作失败');
    }
  };

  const handleDelete = async () => {
    if (deleteId === null) return;
    try {
      await systemApi.menus.delete(deleteId);
      setDeleteId(null);
      fetchData();
    } catch (err: unknown) {
      alert((err as { message?: string })?.message || '删除失败');
      setDeleteId(null);
    }
  };

  const renderNode = (items: MenuItem[], depth = 0): React.ReactNode =>
    items.map(item => (
      <React.Fragment key={item.id}>
        <tr className="border-b border-border-color hover:bg-hover-color transition-colors">
          <td className="py-3 px-3">
            <div className="flex items-center gap-1" style={{ paddingLeft: depth * 24 }}>
              {hasChildren(item) ? (
                <Tooltip content="展开/收起子菜单">
                <button onClick={() => toggleExpand(item.id)} className="p-0.5 text-grey-400 hover:text-text-primary">
                  {expandedIds.has(item.id) ? <ChevronDown size={15} /> : <ChevronRight size={15} />}
                </button>
                </Tooltip>
              ) : <span className="w-5 inline-block" />}
              <span className="flex-shrink-0 w-4 h-4 flex items-center justify-center text-grey-400 mr-1.5">
                {item.icon ? iconMap[item.icon] : null}
              </span>
              <span className="text-body text-text-primary font-medium">{item.title}</span>
            </div>
          </td>
          <td className="py-3 px-3">{item.icon && iconMap[item.icon] ? <span className="inline-flex">{iconMap[item.icon]}</span> : '-'}</td>
          <td className="py-3 px-3 text-body text-grey-500">{item.sort}</td>
          <td className="py-3 px-3"><code className="px-1.5 py-0.5 rounded bg-bg-muted text-caption font-mono text-grey-500">{item.path || '-'}</code></td>
          <td className="py-3 px-3">{item.perms ? <code className="px-1.5 py-0.5 rounded bg-bg-muted text-caption font-mono text-grey-500">{item.perms}</code> : '-'}</td>
          <td className="py-3 px-3">
            <span className={`inline-flex items-center px-2 py-0.5 rounded-full text-caption font-medium ${
              item.type === 'M' ? 'bg-primary-50 text-primary' :
              item.type === 'C' ? 'bg-warning-50 text-warning' : 'bg-info-50 text-info'
            }`}>{item.type === 'M' ? '目录' : item.type === 'C' ? '菜单' : '按钮'}</span>
          </td>
          <td className="py-3 px-3">
            <span className={`inline-flex items-center px-2 py-0.5 rounded-full text-caption font-medium ${
              item.status === '0' ? 'bg-success-50 text-success' : 'bg-error-50 text-error'
            }`}>{item.status === '0' ? '正常' : '停用'}</span>
          </td>
          <td className="py-3 px-3">
            <div className="flex items-center gap-1">
              <Tooltip content="编辑"><button onClick={() => openEdit(item)} className="p-1.5 rounded-md text-grey-400 hover:text-info hover:bg-info-50"><Edit3 size={15} /></button></Tooltip>
              <Tooltip content="删除"><button onClick={() => setDeleteId(item.id)} className="p-1.5 rounded-md text-grey-400 hover:text-error hover:bg-error-50"><Trash2 size={15} /></button></Tooltip>
            </div>
          </td>
        </tr>
        {item.children && item.children.length > 0 && expandedIds.has(item.id) && renderNode(item.children, depth + 1)}
      </React.Fragment>
    ));

  return (
    <div className="space-y-6 animate-fade-in">
      <div className="flex items-center justify-between">
        <div>
          <h2 className="text-h4 text-text-primary">菜单管理</h2>
          <p className="text-body text-grey-400 mt-1">管理系统菜单和按钮权限</p>
        </div>
        <Button onClick={openCreate} title="新增菜单"><Plus size={16} className="mr-1" />新增菜单</Button>
      </div>

      <Card>
        <CardContent>
          <div className="overflow-x-auto">
            <table className="w-full">
              <thead>
                <tr className="border-b border-border-color">
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">菜单名称</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">图标</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">排序</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">路由地址</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">权限标识</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">类型</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">状态</th>
                  <th className="text-center py-3 px-3 text-caption font-medium text-grey-400 uppercase">操作</th>
                </tr>
              </thead>
              <tbody>
                {loading ? (
                  <tr><td colSpan={8} className="py-12 text-center text-body text-grey-400">加载中...</td></tr>
                ) : menus.length === 0 ? (
                  <tr><td colSpan={8} className="py-12 text-center text-body text-grey-400">暂无数据</td></tr>
                ) : renderNode(menus)}
              </tbody>
            </table>
          </div>
        </CardContent>
      </Card>

      {/* 新增/编辑抽屉 */}
      <Drawer open={modalOpen} onClose={() => setModalOpen(false)} title={modalTitle}
        width="max-w-2xl"
        footer={<><Button variant="outlined" title="取消" onClick={() => setModalOpen(false)}>取消</Button><Button title="保存" onClick={handleSubmit}>保存</Button></>}>
        <div className="space-y-4 pr-2">
          <Select label="上级菜单" value={String(form.parentId)}
            options={parentOptions}
            onChange={v => setForm({ ...form, parentId: parseInt(v) })} />

          <div className="grid grid-cols-2 gap-4">
            <Input label="菜单名称" placeholder="请输入菜单名称" value={form.title}
              onChange={e => setForm({ ...form, title: e.target.value })} />
            <Input label="排序号" type="number" value={String(form.sort)}
              onChange={e => setForm({ ...form, sort: parseInt(e.target.value) || 1 })} />
          </div>

          <div className="grid grid-cols-2 gap-4">
            <Select label="菜单类型" value={form.type} options={typeOptions}
              onChange={v => setForm({ ...form, type: v })} />
            <Select label="链接类型" value={form.isFrame} options={frameOptions}
              onChange={v => setForm({ ...form, isFrame: v })} />
          </div>

          <Input label="路由地址" placeholder="以 / 开头，例如 /system/users" value={form.path}
            onChange={e => setForm({ ...form, path: e.target.value })} />
          <Input label="组件路径" placeholder="例如 system/user/index" value={form.component}
            onChange={e => setForm({ ...form, component: e.target.value })} />

          <div className="grid grid-cols-2 gap-4">
            <Input label="权限标识" placeholder="例如 system:user:list" value={form.perms}
              onChange={e => setForm({ ...form, perms: e.target.value })} />
            <Select label="状态" value={form.status} options={statusOptions}
              onChange={v => setForm({ ...form, status: v })} />
          </div>

          <div>
            <label className="block mb-1.5 text-body font-medium text-text-primary">图标</label>
            <div className="relative" ref={iconPickerRef}>
              <button
                type="button"
                onClick={() => setIconPickerOpen(!iconPickerOpen)}
                className="w-full px-3 py-2.5 text-body rounded-md border border-input-border outline-none transition-colors duration-200 text-left flex items-center justify-between bg-[rgba(0,0,0,0.025)] focus:border-primary focus:shadow-[0_0_0_2px_var(--color-primary-light)]"
              >
                {form.icon && iconMap[form.icon] ? (
                  <span className="flex items-center gap-2">
                    <span className="text-primary flex-shrink-0 w-5 h-5 flex items-center justify-center">{iconMap[form.icon]}</span>
                    <span>{form.icon}</span>
                  </span>
                ) : (
                  <span className="text-grey-400">无图标</span>
                )}
                <ChevronDown size={14} className="text-grey-400 transition-transform" />
              </button>
              {iconPickerOpen && (
                <div className="absolute z-50 mt-1 w-full bg-white border border-border-color rounded-md shadow-lg max-h-60 overflow-y-auto">
                  <button
                    type="button"
                    onClick={() => { setForm({ ...form, icon: '' }); setIconPickerOpen(false); }}
                    className="w-full px-3 py-2 text-body text-left hover:bg-hover-color transition-colors flex items-center gap-2 text-text-primary"
                  >
                    <span className="w-5 h-5" />
                    <span>无图标</span>
                  </button>
                  {Object.entries(iconMap).map(([iconName, iconEl]) => (
                    <button
                      key={iconName}
                      type="button"
                      onClick={() => { setForm({ ...form, icon: iconName }); setIconPickerOpen(false); }}
                      className={`w-full px-3 py-2 text-body text-left hover:bg-hover-color transition-colors flex items-center gap-2 ${
                        form.icon === iconName ? 'text-primary font-medium bg-primary-50' : 'text-text-primary'
                      }`}
                    >
                      <span className="flex-shrink-0 w-5 h-5 flex items-center justify-center text-primary">{iconEl}</span>
                      <span>{iconName}</span>
                    </button>
                  ))}
                </div>
              )}
            </div>
          </div>

          <Input label="备注" placeholder="备注信息" value={form.remark}
            onChange={e => setForm({ ...form, remark: e.target.value })} />

          {formError && <div className="px-3 py-2 rounded-md bg-error-50 text-error text-body">{formError}</div>}
        </div>
      </Drawer>

      {/* 删除确认 */}
      <Modal open={deleteId !== null} onClose={() => setDeleteId(null)} title="确认删除" width="max-w-sm"
        footer={<><Button variant="outlined" title="取消" onClick={() => setDeleteId(null)}>取消</Button><Button variant="error" title="确认删除" onClick={handleDelete}>确认删除</Button></>}>
        <p className="text-body text-text-primary">确定要删除该菜单吗？如果有子菜单或已被角色分配，将无法删除。</p>
      </Modal>
    </div>
  );
}
