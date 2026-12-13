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
import { systemApi, SysPostData, SysTenantData } from '@/lib/api';
import { usePermission } from '@/hooks/usePermission';
import { useAuthStore } from '@/store/auth-store';
import { useTenantFilterStore } from '@/store/tenant-filter-store';
import { Plus, Search, Edit3, Trash2, RotateCw } from 'lucide-react';

export default function PostsPage() {
  const { isAdmin } = usePermission();
  const { user } = useAuthStore();
  const { selectedTenantId } = useTenantFilterStore();

  const [posts, setPosts] = useState<SysPostData[]>([]);
  const [total, setTotal] = useState(0);
  const [loading, setLoading] = useState(false);
  const [pageNum, setPageNum] = useState(1);
  const [pageSize] = useState(10);
  const [searchName, setSearchName] = useState('');
  const [searchStatus, setSearchStatus] = useState('');
  const [tenants, setTenants] = useState<SysTenantData[]>([]);
  const [modalOpen, setModalOpen] = useState(false);
  const [modalTitle, setModalTitle] = useState('');
  const [editingPost, setEditingPost] = useState<SysPostData | null>(null);
  const [formData, setFormData] = useState({ name: '', code: '', sort: 1, status: '0', tenantId: 0, remark: '' });
  const [formError, setFormError] = useState('');
  const [deleteConfirm, setDeleteConfirm] = useState<number | null>(null);
  const [refreshKey, setRefreshKey] = useState(0);

  useEffect(() => {
    let ignore = false;
    setLoading(true);
    (async () => {
      try {
        const params: Record<string, string | number> = { pageNum, pageSize, name: searchName, status: searchStatus };
        if (selectedTenantId) params.tenantId = selectedTenantId;
        const res = await systemApi.posts.list(params);
        if (!ignore) {
          setPosts(res.rows || []);
          setTotal(res.total || 0);
        }
      } catch { /* ignore */ } finally {
        if (!ignore) setLoading(false);
      }
    })();
    return () => { ignore = true; };
  }, [pageNum, pageSize, searchName, searchStatus, selectedTenantId, refreshKey]);

  // 加载租户列表（管理员需要）
  useEffect(() => {
    if (isAdmin) {
      systemApi.tenants.list({ pageNum: 1, pageSize: 200 }).then(r => setTenants(r.rows || [])).catch(() => {});
    }
  }, [isAdmin]);

  const handleSearch = () => { setPageNum(1); setRefreshKey(k => k + 1); };

  const handleReset = () => { setSearchName(''); setSearchStatus(''); setPageNum(1); setRefreshKey(k => k + 1); };

  const openCreateModal = () => {
    setEditingPost(null);
    // 非超级管理员：默认归属当前租户
    const defaultTenantId = user?.identityFlag !== 'S' ? (user?.tenantId || 0) : 0;
    setFormData({ name: '', code: '', sort: 1, status: '0', tenantId: defaultTenantId, remark: '' });
    setFormError('');
    setModalTitle('新增岗位');
    setModalOpen(true);
  };

  const openEditModal = (post: SysPostData) => {
    setEditingPost(post);
    setFormData({ name: post.name, code: post.code, sort: post.sort, status: post.status, tenantId: post.tenantId || 0, remark: post.remark || '' });
    setFormError('');
    setModalTitle('编辑岗位');
    setModalOpen(true);
  };

  const handleSubmit = async () => {
    setFormError('');
    if (!formData.name) { setFormError('岗位名称不能为空'); return; }
    if (!formData.code) { setFormError('岗位编码不能为空'); return; }
    try {
      if (editingPost) {
        await systemApi.posts.update(editingPost.id, formData);
      } else {
        await systemApi.posts.create(formData);
      }
      setModalOpen(false);
      setRefreshKey(k => k + 1);
    } catch (err: unknown) {
      setFormError((err as { message?: string })?.message || '操作失败');
    }
  };

  const handleDelete = async (id: number) => {
    try {
      await systemApi.posts.delete(id);
      setDeleteConfirm(null);
      setRefreshKey(k => k + 1);
    } catch (err: unknown) {
      alert((err as { message?: string })?.message || '删除失败');
      setDeleteConfirm(null);
    }
  };

  const tenantSelectOptions = [
    { label: '全局岗位', value: '0' },
    ...tenants.filter(t => t.status === '0').map(t => ({ label: t.name, value: String(t.id) })),
  ];

  const colSpan = isAdmin ? 7 : 6;

  return (
    <div className="space-y-6 animate-fade-in">
      <div className="flex items-center justify-between">
        <div>
          <h2 className="text-h4 text-text-primary">岗位管理</h2>
          <p className="text-body text-grey-400 mt-1">管理系统的岗位信息</p>
        </div>
        <Button onClick={openCreateModal} title="新增岗位"><Plus size={16} className="mr-1" />新增岗位</Button>
      </div>

      {/* 搜索栏 */}
      <Card>
        <CardContent>
          <div className="flex flex-wrap items-end gap-4">
            <div className="w-48">
              <Input label="岗位名称" placeholder="请输入" value={searchName} onChange={e => setSearchName(e.target.value)} />
            </div>
            <div className="w-36">
              <Select label="状态" value={searchStatus} options={[{ label: '全部', value: '' }, { label: '正常', value: '0' }, { label: '停用', value: '1' }]} onChange={v => setSearchStatus(v)} />
            </div>
            <div className="flex gap-2 pb-0.5">
              <Button onClick={handleSearch} title="搜索岗位"><Search size={15} className="mr-1" />搜索</Button>
              <Button variant="outlined" onClick={handleReset} title="重置搜索条件"><RotateCw size={15} className="mr-1" />重置</Button>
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
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">岗位名称</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">岗位编码</th>
                  {isAdmin && <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">所属租户</th>}
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">排序</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">状态</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">备注</th>
                  <th className="text-center py-3 px-3 text-caption font-medium text-grey-400 uppercase">操作</th>
                </tr>
              </thead>
              <tbody>
                {loading ? (
                  <tr><td colSpan={colSpan} className="py-12 text-center text-body text-grey-400">加载中...</td></tr>
                ) : posts.length === 0 ? (
                  <tr><td colSpan={colSpan} className="py-12 text-center text-body text-grey-400">暂无数据</td></tr>
                ) : posts.map(post => (
                  <tr key={post.id} className="border-b border-border-color hover:bg-hover-color transition-colors">
                    <td className="py-3 px-3 text-body text-text-primary font-medium">{post.name}</td>
                    <td className="py-3 px-3 text-body text-grey-500">{post.code}</td>
                    {isAdmin && (
                      <td className="py-3 px-3 text-body text-grey-500">
                        {post.tenantId === 0 ? <span className="text-caption text-grey-400">全局</span> : (post.tenantName || '-')}
                      </td>
                    )}
                    <td className="py-3 px-3 text-body text-grey-500">{post.sort}</td>
                    <td className="py-3 px-3">
                      <span className={`inline-flex items-center px-2 py-0.5 rounded-full text-caption font-medium ${post.status === '0' ? 'bg-success-50 text-success' : 'bg-error-50 text-error'}`}>
                        {post.status === '0' ? '正常' : '停用'}
                      </span>
                    </td>
                    <td className="py-3 px-3 text-body text-grey-500 max-w-[200px] truncate">{post.remark || '-'}</td>
                    <td className="py-3 px-3">
                      <div className="flex items-center justify-center gap-1">
                        <Tooltip content="编辑"><button onClick={() => openEditModal(post)} className="p-1.5 rounded-md text-grey-400 hover:text-primary hover:bg-primary-50 transition-colors"><Edit3 size={15} /></button></Tooltip>
                        <Tooltip content="删除"><button onClick={() => setDeleteConfirm(post.id)} className="p-1.5 rounded-md text-grey-400 hover:text-error hover:bg-error-50 transition-colors"><Trash2 size={15} /></button></Tooltip>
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

      {/* 创建/编辑抽屉 */}
      <Drawer open={modalOpen} onClose={() => setModalOpen(false)} title={modalTitle}
        footer={<><Button variant="outlined" title="取消" onClick={() => setModalOpen(false)}>取消</Button><Button title="保存" onClick={handleSubmit}>保存</Button></>}>
        <div className="space-y-4">
          <Input label="岗位名称" placeholder="请输入岗位名称" value={formData.name} onChange={e => setFormData({ ...formData, name: e.target.value })} />
          <Input label="岗位编码" placeholder="如：ceo, manager, staff" value={formData.code} onChange={e => setFormData({ ...formData, code: e.target.value })} disabled={!!editingPost} />
          <Input label="排序" type="number" value={String(formData.sort)} onChange={e => setFormData({ ...formData, sort: parseInt(e.target.value) || 1 })} />
          {/* 所属租户：仅超级管理员显示下拉，租户用户默认归属当前租户 */}
          {isAdmin && user?.identityFlag === 'S' && (
            <Select label="所属租户" value={String(formData.tenantId)} options={tenantSelectOptions} onChange={v => setFormData({ ...formData, tenantId: Number(v) })} />
          )}
          <Select label="状态" value={formData.status} options={[{ label: '正常', value: '0' }, { label: '停用', value: '1' }]} onChange={v => setFormData({ ...formData, status: v })} />
          <Input label="备注" placeholder="请输入备注" value={formData.remark} onChange={e => setFormData({ ...formData, remark: e.target.value })} />
          {formError && <div className="px-3 py-2 rounded-md bg-error-50 text-error text-body">{formError}</div>}
        </div>
      </Drawer>

      {/* 删除确认 */}
      <Modal open={deleteConfirm !== null} onClose={() => setDeleteConfirm(null)} title="确认删除" width="max-w-sm"
        footer={<><Button variant="outlined" title="取消" onClick={() => setDeleteConfirm(null)}>取消</Button><Button variant="error" title="确认删除" onClick={() => deleteConfirm && handleDelete(deleteConfirm)}>确认删除</Button></>}>
        <p className="text-body text-text-primary">确定要删除该岗位吗？</p>
      </Modal>
    </div>
  );
}
