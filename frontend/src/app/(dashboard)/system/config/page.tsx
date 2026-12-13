'use client';

import React, { useState, useEffect, useCallback } from 'react';
import { Card, CardContent } from '@/components/ui/Card';
import { Button } from '@/components/ui/Button';
import { Input } from '@/components/ui/Input';
import { Select } from '@/components/ui/Select';
import { Modal } from '@/components/ui/Modal';
import { Drawer } from '@/components/ui/Drawer';
import { Tooltip } from '@/components/ui/Tooltip';
import { Pagination } from '@/components/ui/Pagination';
import { systemApi, SysConfigData } from '@/lib/api';
import { Plus, Search, Edit3, Trash2, RotateCw, Lock } from 'lucide-react';

export default function ConfigPage() {
  const [configs, setConfigs] = useState<SysConfigData[]>([]);
  const [total, setTotal] = useState(0);
  const [loading, setLoading] = useState(false);
  const [pageNum, setPageNum] = useState(1);
  const [pageSize] = useState(10);
  const [searchName, setSearchName] = useState('');
  const [searchKey, setSearchKey] = useState('');
  const [modalOpen, setModalOpen] = useState(false);
  const [modalTitle, setModalTitle] = useState('');
  const [editingConfig, setEditingConfig] = useState<SysConfigData | null>(null);
  const [formData, setFormData] = useState({ name: '', configKey: '', configValue: '', type: 'N', status: '0', remark: '' });
  const [formError, setFormError] = useState('');
  const [deleteConfirm, setDeleteConfirm] = useState<number | null>(null);

  const fetchConfigs = useCallback(async () => {
    setLoading(true);
    try {
      const res = await systemApi.configs.list({ pageNum, pageSize, name: searchName, configKey: searchKey });
      setConfigs(res.rows || []);
      setTotal(res.total || 0);
    } catch { /* ignore */ } finally { setLoading(false); }
  }, [pageNum, pageSize, searchName, searchKey]);

  useEffect(() => { fetchConfigs(); }, [fetchConfigs]);

  const handleSearch = () => { setPageNum(1); fetchConfigs(); };

  const openCreateModal = () => {
    setEditingConfig(null);
    setFormData({ name: '', configKey: '', configValue: '', type: 'N', status: '0', remark: '' });
    setFormError('');
    setModalTitle('新增参数');
    setModalOpen(true);
  };

  const openEditModal = (cfg: SysConfigData) => {
    setEditingConfig(cfg);
    setFormData({
      name: cfg.name, configKey: cfg.configKey, configValue: cfg.configValue,
      type: cfg.type, status: cfg.status, remark: cfg.remark || ''
    });
    setFormError('');
    setModalTitle('编辑参数');
    setModalOpen(true);
  };

  const handleSubmit = async () => {
    setFormError('');
    if (!formData.name) { setFormError('参数名称不能为空'); return; }
    if (!formData.configKey) { setFormError('参数键名不能为空'); return; }
    if (!formData.configValue) { setFormError('参数键值不能为空'); return; }
    try {
      if (editingConfig) {
        await systemApi.configs.update(editingConfig.id, formData);
      } else {
        await systemApi.configs.create(formData);
      }
      setModalOpen(false);
      fetchConfigs();
    } catch (err: unknown) {
      setFormError((err as { message?: string })?.message || '操作失败');
    }
  };

  const handleDelete = async (id: number) => {
    try {
      await systemApi.configs.delete(id);
      setDeleteConfirm(null);
      fetchConfigs();
    } catch (err: unknown) {
      alert((err as { message?: string })?.message || '删除失败');
      setDeleteConfirm(null);
    }
  };

  return (
    <div className="space-y-6 animate-fade-in">
      <div className="flex items-center justify-between">
        <div>
          <h2 className="text-h4 text-text-primary">参数设置</h2>
          <p className="text-body text-grey-400 mt-1">管理系统参数配置</p>
        </div>
        <Button onClick={openCreateModal} title="新增参数"><Plus size={16} className="mr-1" />新增参数</Button>
      </div>

      {/* 搜索栏 */}
      <Card>
        <CardContent>
          <div className="flex flex-wrap items-end gap-4">
            <div className="w-48">
              <Input label="参数名称" placeholder="请输入" value={searchName} onChange={e => setSearchName(e.target.value)} />
            </div>
            <div className="w-48">
              <Input label="参数键名" placeholder="请输入" value={searchKey} onChange={e => setSearchKey(e.target.value)} />
            </div>
            <div className="flex gap-2 pb-0.5">
              <Button onClick={handleSearch} title="搜索参数"><Search size={15} className="mr-1" />搜索</Button>
              <Button variant="outlined" onClick={() => { setSearchName(''); setSearchKey(''); setPageNum(1); setTimeout(fetchConfigs, 0); }} title="重置搜索条件"><RotateCw size={15} className="mr-1" />重置</Button>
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
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">参数名称</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">参数键名</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">参数键值</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">内置</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">状态</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">备注</th>
                  <th className="text-center py-3 px-3 text-caption font-medium text-grey-400 uppercase">操作</th>
                </tr>
              </thead>
              <tbody>
                {loading ? (
                  <tr><td colSpan={7} className="py-12 text-center text-body text-grey-400">加载中...</td></tr>
                ) : configs.length === 0 ? (
                  <tr><td colSpan={7} className="py-12 text-center text-body text-grey-400">暂无数据</td></tr>
                ) : configs.map(cfg => (
                  <tr key={cfg.id} className="border-b border-border-color hover:bg-hover-color transition-colors">
                    <td className="py-3 px-3 text-body text-text-primary font-medium">{cfg.name}</td>
                    <td className="py-3 px-3 text-body text-grey-500 font-mono text-xs">{cfg.configKey}</td>
                    <td className="py-3 px-3 text-body text-grey-500 max-w-[200px] truncate">{cfg.configValue}</td>
                    <td className="py-3 px-3">
                      {cfg.type === 'Y' ? <span title="系统内置"><Lock size={14} className="text-grey-400" /></span> : <span className="text-caption text-grey-400">-</span>}
                    </td>
                    <td className="py-3 px-3">
                      <span className={`inline-flex items-center px-2 py-0.5 rounded-full text-caption font-medium ${cfg.status === '0' ? 'bg-success-50 text-success' : 'bg-error-50 text-error'}`}>
                        {cfg.status === '0' ? '正常' : '停用'}
                      </span>
                    </td>
                    <td className="py-3 px-3 text-body text-grey-500 max-w-[150px] truncate">{cfg.remark || '-'}</td>
                    <td className="py-3 px-3">
                      <div className="flex items-center justify-center gap-1">
                        <Tooltip content="编辑"><button onClick={() => openEditModal(cfg)} className="p-1.5 rounded-md text-grey-400 hover:text-primary hover:bg-primary-50 transition-colors"><Edit3 size={15} /></button></Tooltip>
                        <Tooltip content={cfg.type === 'Y' ? '系统内置参数不可删除' : '删除'}><button onClick={() => setDeleteConfirm(cfg.id)} className={`p-1.5 rounded-md transition-colors ${cfg.type === 'Y' ? 'text-grey-200 cursor-not-allowed' : 'text-grey-400 hover:text-error hover:bg-error-50'}`} disabled={cfg.type === 'Y'}><Trash2 size={15} /></button></Tooltip>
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
          <Input label="参数名称" placeholder="请输入参数名称" value={formData.name} onChange={e => setFormData({ ...formData, name: e.target.value })} />
          <Input label="参数键名" placeholder="如：sys.site.name" value={formData.configKey} onChange={e => setFormData({ ...formData, configKey: e.target.value })} disabled={editingConfig?.type === 'Y'} />
          <Input label="参数键值" placeholder="请输入参数值" value={formData.configValue} onChange={e => setFormData({ ...formData, configValue: e.target.value })} />
          <Select label="状态" value={formData.status} options={[{ label: '正常', value: '0' }, { label: '停用', value: '1' }]} onChange={v => setFormData({ ...formData, status: v })} />
          <Input label="备注" placeholder="请输入备注" value={formData.remark} onChange={e => setFormData({ ...formData, remark: e.target.value })} />
          {formError && <div className="px-3 py-2 rounded-md bg-error-50 text-error text-body">{formError}</div>}
        </div>
      </Drawer>

      {/* 删除确认 */}
      <Modal open={deleteConfirm !== null} onClose={() => setDeleteConfirm(null)} title="确认删除" width="max-w-sm"
        footer={<><Button variant="outlined" title="取消" onClick={() => setDeleteConfirm(null)}>取消</Button><Button variant="error" title="确认删除" onClick={() => deleteConfirm && handleDelete(deleteConfirm)}>确认删除</Button></>}>
        <p className="text-body text-text-primary">确定要删除该参数配置吗？系统内置参数不可删除。</p>
      </Modal>
    </div>
  );
}
