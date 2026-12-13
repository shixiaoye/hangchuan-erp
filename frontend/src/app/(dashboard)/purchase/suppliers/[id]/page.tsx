'use client';

import React, { useState, useEffect } from 'react';
import { useParams } from 'next/navigation';
import Link from 'next/link';
import { Card, CardContent } from '@/components/ui/Card';
import { Button } from '@/components/ui/Button';
import { Input } from '@/components/ui/Input';
import { Select } from '@/components/ui/Select';
import { Checkbox } from '@/components/ui/Checkbox';
import { Drawer } from '@/components/ui/Drawer';
import { Modal } from '@/components/ui/Modal';
import { Pagination } from '@/components/ui/Pagination';
import { Tooltip } from '@/components/ui/Tooltip';
import { purchaseApi, materialApi, SupplierRow, MaterialSupplierRow, MaterialRow } from '@/lib/api';
import { formatDate } from '@/lib/utils';
import { useBackHref } from '@/hooks/use-list-url-sync';
import { usePermission } from '@/hooks/usePermission';
import { ArrowLeft, Loader2, Plus, Pencil, Trash2, Star, StarOff, Link2, History, RotateCw, KeyRound } from 'lucide-react';

/** 供应商 APP 账号状态（t_supplier.account_status，与供应商端 APP 登录拦截同一口径） */
const ACCOUNT_STATUS: Record<string, { label: string; cls: string }> = {
  '0': { label: '正常', cls: 'bg-success-50 text-success' },
  '1': { label: '已停用', cls: 'bg-grey-100 text-grey-600' },
  '2': { label: '已锁定', cls: 'bg-error-50 text-error' },
  '3': { label: '已注销', cls: 'bg-grey-100 text-grey-400' },
};

export default function PurchaseSupplierDetailPage() {
  // 物料映射维护与供应商档案同属一个维护权限
  const { can } = usePermission();
  const canWrite = can('purchase:supplier:edit');
  // 重置 APP 登录密码单独一个权限位：账号凭据下发比改档案敏感，不能随编辑权一起给
  const canResetPwd = can('purchase:supplier:resetPwd');

  const params = useParams<{ id: string }>();
  const id = Number(params.id);
  // 返回列表时携带进入时的分页/筛选参数
  const backHref = useBackHref('/purchase/suppliers');
  const [supplier, setSupplier] = useState<SupplierRow | null>(null);
  const [loading, setLoading] = useState(true);
  // 映射列表
  const [maps, setMaps] = useState<MaterialSupplierRow[]>([]);
  const [total, setTotal] = useState(0);
  const [pageNum, setPageNum] = useState(1);
  const [pageSize] = useState(10);
  const [mapsLoading, setMapsLoading] = useState(false);
  // 新增/编辑映射
  const [editOpen, setEditOpen] = useState(false);
  const [editing, setEditing] = useState<MaterialSupplierRow | null>(null);
  const [submitting, setSubmitting] = useState(false);
  const [formError, setFormError] = useState('');
  const [materials, setMaterials] = useState<MaterialRow[]>([]);
  const [materialKeyword, setMaterialKeyword] = useState('');
  const [formData, setFormData] = useState({
    materialId: '', purchasePrice: '', minPurchaseQty: '', priceUnit: '', leadTime: '',
    isPreferred: '0', priorityLevel: '5', remark: '',
  });
  const [preferreding, setPreferreding] = useState<number | null>(null);
  // 批量添加映射
  const [batchOpen, setBatchOpen] = useState(false);
  const [batchMaterials, setBatchMaterials] = useState<MaterialRow[]>([]);
  const [batchKeyword, setBatchKeyword] = useState('');
  const [selectedBatch, setSelectedBatch] = useState<Set<number>>(new Set());
  const [mappedMaterialIds, setMappedMaterialIds] = useState<Set<number>>(new Set());
  const [historyLoading, setHistoryLoading] = useState(false);
  const [batchForm, setBatchForm] = useState({ purchasePrice: '', minPurchaseQty: '', priceUnit: '', leadTime: '', isPreferred: '0', priorityLevel: '5', remark: '' });
  const [batchSubmitting, setBatchSubmitting] = useState(false);
  const [batchError, setBatchError] = useState('');
  const [batchResult, setBatchResult] = useState<{ createdCount: number; skippedCount: number } | null>(null);
  // 重置 APP 登录账号密码
  const [pwdOpen, setPwdOpen] = useState(false);
  const [pwdAccount, setPwdAccount] = useState('');
  const [pwdValue, setPwdValue] = useState('');
  const [pwdConfirm, setPwdConfirm] = useState('');
  const [pwdSubmitting, setPwdSubmitting] = useState(false);
  const [pwdError, setPwdError] = useState('');

  const loadSupplier = async () => {
    try {
      const res = await purchaseApi.suppliers.get(id);
      setSupplier(res);
    } catch { /* ignore */ } finally {
      setLoading(false);
    }
  };

  const loadMaps = async () => {
    setMapsLoading(true);
    try {
      const res = await purchaseApi.materialSuppliers.list({ pageNum, pageSize, supplierName: supplier?.supplierName });
      setMaps(res.rows || []);
      setTotal(res.total || 0);
    } catch { /* ignore */ } finally {
      setMapsLoading(false);
    }
  };

  useEffect(() => { loadSupplier(); /* eslint-disable-next-line react-hooks/exhaustive-deps */ }, [id]);

  useEffect(() => {
    if (supplier) loadMaps();
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [id, pageNum, pageSize, supplier?.supplierName]);

  /** 物料下拉（模糊搜索） */
  const loadMaterials = async (keyword = '') => {
    try {
      const res = await materialApi.list({ pageNum: 1, pageSize: 20, keyword });
      setMaterials(res.rows || []);
    } catch { /* ignore */ }
  };

  useEffect(() => { loadMaterials(); }, []);

  const handleMaterialSearch = (keyword: string) => {
    setMaterialKeyword(keyword);
    loadMaterials(keyword);
  };

  const openCreate = () => {
    setEditing(null);
    setFormError('');
    setFormData({ materialId: '', purchasePrice: '', minPurchaseQty: '', priceUnit: '', leadTime: '', isPreferred: '0', priorityLevel: '5', remark: '' });
    setEditOpen(true);
  };

  const openEdit = (m: MaterialSupplierRow) => {
    setEditing(m);
    setFormError('');
    setFormData({
      materialId: String(m.materialId),
      purchasePrice: m.purchasePrice ? String(m.purchasePrice) : '',
      minPurchaseQty: m.minPurchaseQty ? String(m.minPurchaseQty) : '',
      priceUnit: m.priceUnit || '',
      leadTime: m.leadTime ? String(m.leadTime) : '',
      isPreferred: m.isPreferred || '0',
      priorityLevel: m.priorityLevel ? String(m.priorityLevel) : '5',
      remark: m.remark || '',
    });
    setEditOpen(true);
  };

  const handleSave = async () => {
    setFormError('');
    if (!editing && !formData.materialId) { setFormError('请选择物料'); return; }
    setSubmitting(true);
    try {
      const payload = {
        materialId: Number(formData.materialId),
        supplierId: id,
        purchasePrice: formData.purchasePrice ? Number(formData.purchasePrice) : 0,
        minPurchaseQty: formData.minPurchaseQty ? Number(formData.minPurchaseQty) : 0,
        priceUnit: formData.priceUnit || '',
        leadTime: formData.leadTime ? Number(formData.leadTime) : 0,
        isPreferred: formData.isPreferred,
        priorityLevel: formData.priorityLevel ? Number(formData.priorityLevel) : 5,
        remark: formData.remark,
      };
      if (editing) {
        await purchaseApi.materialSuppliers.update(editing.id, payload);
      } else {
        await purchaseApi.materialSuppliers.create(payload);
      }
      setEditOpen(false);
      setPageNum(1);
      loadMaps();
    } catch (err: unknown) {
      setFormError((err as { message?: string })?.message || '保存失败');
    } finally {
      setSubmitting(false);
    }
  };

  const handleSetPreferred = async (m: MaterialSupplierRow) => {
    setPreferreding(m.id);
    try {
      await purchaseApi.materialSuppliers.setPreferred(m.id, m.isPreferred === '1' ? '0' : '1');
      loadMaps();
    } catch { /* ignore */ } finally {
      setPreferreding(null);
    }
  };

  const handleDelete = async (m: MaterialSupplierRow) => {
    if (!window.confirm(`确定删除「${m.materialName}」与该供应商的映射吗？`)) return;
    try {
      await purchaseApi.materialSuppliers.delete(m.id);
      loadMaps();
    } catch { /* ignore */ }
  };

  /** 批量添加：搜索物料（已映射的标记禁用） */
  const loadBatchMaterials = async (keyword = '') => {
    try {
      const res = await materialApi.list({ pageNum: 1, pageSize: 30, keyword });
      setBatchMaterials(res.rows || []);
    } catch { setBatchMaterials([]); }
  };

  /** 批量添加：加载该供应商已映射物料 ID（用于禁用重复勾选） */
  const loadMappedIds = async () => {
    try {
      const res = await purchaseApi.materialSuppliers.list({ pageNum: 1, pageSize: 500, supplierName: supplier?.supplierName });
      setMappedMaterialIds(new Set((res.rows || []).map(m => m.materialId)));
    } catch { setMappedMaterialIds(new Set()); }
  };

  const openBatch = () => {
    setBatchOpen(true);
    setBatchError('');
    setBatchResult(null);
    setSelectedBatch(new Set());
    setBatchForm({ purchasePrice: '', minPurchaseQty: '', priceUnit: '', leadTime: '', isPreferred: '0', priorityLevel: '5', remark: '' });
    setBatchKeyword('');
    loadBatchMaterials();
    loadMappedIds();
  };

  /** 从历史采购订单一键带出物料并勾选 */
  const loadHistoryMaterials = async () => {
    setHistoryLoading(true);
    setBatchKeyword('');
    try {
      const rows = await purchaseApi.materialSuppliers.historyMaterials(id);
      setBatchMaterials(rows.map(r => ({
        id: r.materialId, materialCode: r.materialCode, materialName: r.materialName,
        specification: r.specification, unit: r.unit, stock: 0,
      } as MaterialRow)));
      setSelectedBatch(new Set(rows.filter(r => r.mapped === 0).map(r => r.materialId)));
    } catch { setBatchMaterials([]); } finally {
      setHistoryLoading(false);
    }
  };

  const toggleBatch = (materialId: number) => {
    if (mappedMaterialIds.has(materialId)) return;
    setSelectedBatch(prev => {
      const next = new Set(prev);
      if (next.has(materialId)) next.delete(materialId); else next.add(materialId);
      return next;
    });
  };

  const handleBatchSubmit = async () => {
    if (selectedBatch.size === 0) { setBatchError('请至少选择一个物料'); return; }
    setBatchSubmitting(true);
    setBatchError('');
    setBatchResult(null);
    try {
      const res = await purchaseApi.materialSuppliers.batchCreate({
        supplierId: id,
        materialIds: [...selectedBatch],
        purchasePrice: batchForm.purchasePrice ? Number(batchForm.purchasePrice) : 0,
        minPurchaseQty: batchForm.minPurchaseQty ? Number(batchForm.minPurchaseQty) : 0,
        priceUnit: batchForm.priceUnit || '',
        leadTime: batchForm.leadTime ? Number(batchForm.leadTime) : 0,
        isPreferred: batchForm.isPreferred,
        priorityLevel: batchForm.priorityLevel ? Number(batchForm.priorityLevel) : 5,
        remark: batchForm.remark,
      });
      setBatchResult(res);
      setSelectedBatch(new Set());
      setPageNum(1);
      loadMaps();
      loadMappedIds();
    } catch (err: unknown) {
      setBatchError((err as { message?: string })?.message || '批量添加失败');
    } finally {
      setBatchSubmitting(false);
    }
  };

  // ---------- 重置 APP 登录账号密码 ----------
  const openResetPwd = () => {
    setPwdAccount(supplier?.account || '');
    setPwdValue('');
    setPwdConfirm('');
    setPwdError('');
    setPwdOpen(true);
  };

  // 长度校验与后端保持一致（6~20 位、账号 2~50 位）：不等提交完才回 400，避免“设了个登不上的密码”
  const handleResetPwd = async () => {
    const account = pwdAccount.trim();
    if (account.length < 2 || account.length > 50) {
      setPwdError('登录账号长度需在 2~50 个字符之间');
      return;
    }
    if (pwdValue.length < 6 || pwdValue.length > 20) {
      setPwdError('密码长度需在 6~20 个字符之间');
      return;
    }
    if (pwdValue !== pwdConfirm) {
      setPwdError('两次输入的密码不一致');
      return;
    }
    setPwdSubmitting(true);
    setPwdError('');
    try {
      await purchaseApi.suppliers.resetPassword(id, { account, password: pwdValue });
      setPwdOpen(false);
      await loadSupplier();
    } catch (err: unknown) {
      setPwdError((err as { message?: string })?.message || '重置失败');
    } finally {
      setPwdSubmitting(false);
    }
  };

  if (loading) {
    return <div className="py-20 text-center text-body text-grey-400">加载中...</div>;
  }
  if (!supplier) {
    return <div className="py-20 text-center text-body text-grey-400">供应商不存在</div>;
  }

  return (
    <div className="space-y-6 animate-fade-in">
      <div className="flex items-center justify-between">
        <div className="flex items-center gap-3">
          <Link href={backHref} className="p-2 rounded-md text-grey-400 hover:text-primary hover:bg-primary-50 transition-colors" title="返回列表">
            <ArrowLeft size={18} />
          </Link>
          <div>
            <h2 className="text-h4 text-text-primary">{supplier.supplierName}</h2>
            <p className="text-body text-grey-400 mt-1">{supplier.supplierCode} · 供应商详情与物料映射管理</p>
          </div>
        </div>
        <div className="flex gap-2">
          {canWrite && <Button variant="outlined" onClick={openBatch} title="勾选多个物料一次性绑定本供应商"><Plus size={16} className="mr-1" />批量添加映射</Button>}
          {canWrite && <Button onClick={openCreate} title="新增物料-供应商映射"><Plus size={16} className="mr-1" />新增物料映射</Button>}
        </div>
      </div>

      {/* 基本信息 */}
      <Card>
        <CardContent>
          <div className="grid grid-cols-2 md:grid-cols-4 gap-6">
            <div>
              <p className="text-caption text-grey-400 mb-1">联系人</p>
              <p className="text-body text-text-primary">{supplier.contactPerson || '-'}</p>
            </div>
            <div>
              <p className="text-caption text-grey-400 mb-1">联系电话</p>
              <p className="text-body text-text-primary">{supplier.contactPhone || supplier.contactMobile || '-'}</p>
            </div>
            <div>
              <p className="text-caption text-grey-400 mb-1">邮箱</p>
              <p className="text-body text-text-primary">{supplier.contactEmail || '-'}</p>
            </div>
            <div>
              <p className="text-caption text-grey-400 mb-1">地址</p>
              <p className="text-body text-text-primary">{supplier.contactAddress || '-'}</p>
            </div>
            <div>
              <p className="text-caption text-grey-400 mb-1">主营产品</p>
              <p className="text-body text-text-primary">{supplier.mainProducts || '-'}</p>
            </div>
            <div>
              <p className="text-caption text-grey-400 mb-1">交期 / 结算</p>
              <p className="text-body text-text-primary">{supplier.deliveryCycle ? `${supplier.deliveryCycle} 天` : '-'} {supplier.settlementMethod || ''}</p>
            </div>
            <div>
              <p className="text-caption text-grey-400 mb-1">状态</p>
              <p className="text-body text-text-primary">
                {supplier.status === '1'
                  ? <span className="inline-flex items-center px-2 py-0.5 rounded-full text-caption font-medium bg-success-50 text-success">合作中</span>
                  : <span className="inline-flex items-center px-2 py-0.5 rounded-full text-caption font-medium bg-grey-100 text-grey-600">已停用</span>}
              </p>
            </div>
            <div>
              <p className="text-caption text-grey-400 mb-1">合作日期</p>
              <p className="text-body text-text-primary">
                {supplier.cooperationStartDate ? `${formatDate(supplier.cooperationStartDate, 'date')} ~ ${supplier.cooperationEndDate ? formatDate(supplier.cooperationEndDate, 'date') : ''}` : '-'}
              </p>
            </div>
          </div>
        </CardContent>
      </Card>

      {/* APP 登录账号（供应商端 APP 凭据：以前 PC 只能看档案，账号忘了只能去数据库改） */}
      <Card>
        <CardContent>
          <div className="flex items-center justify-between mb-4">
            <div>
              <h3 className="text-body font-medium text-text-primary flex items-center gap-2"><KeyRound size={16} className="text-primary" />APP 登录账号</h3>
              <p className="text-caption text-grey-400 mt-0.5">供应商端 APP 用该账号登录；重置会同时解除登录失败次数锁定</p>
            </div>
            {canResetPwd && (
              <Button variant="outlined" onClick={openResetPwd} title="重置登录账号与密码（可顺带解锁被锁定的账号）">
                <KeyRound size={16} className="mr-1" />重置密码
              </Button>
            )}
          </div>
          <div className="grid grid-cols-2 md:grid-cols-4 gap-6">
            <div>
              <p className="text-caption text-grey-400 mb-1">登录账号</p>
              <p className="text-body text-text-primary">{supplier.account || <span className="text-grey-400">尚未开通</span>}</p>
            </div>
            <div>
              <p className="text-caption text-grey-400 mb-1">账号状态</p>
              <p className="text-body text-text-primary">
                <span className={`inline-flex items-center px-2 py-0.5 rounded-full text-caption font-medium ${(ACCOUNT_STATUS[supplier.accountStatus] || ACCOUNT_STATUS['0']).cls}`}>
                  {(ACCOUNT_STATUS[supplier.accountStatus] || { label: supplier.accountStatus || '正常' }).label}
                </span>
              </p>
            </div>
            <div>
              <p className="text-caption text-grey-400 mb-1">最后登录</p>
              <p className="text-body text-text-primary">{supplier.lastLoginTime ? formatDate(supplier.lastLoginTime, 'datetime') : '从未登录'}</p>
            </div>
            <div>
              <p className="text-caption text-grey-400 mb-1">密码更新时间</p>
              <p className="text-body text-text-primary">{supplier.pwdUpdateDate ? formatDate(supplier.pwdUpdateDate, 'datetime') : '-'}</p>
            </div>
          </div>
          {!supplier.account && (
            <p className="mt-3 text-caption text-grey-400">该供应商还没有 APP 登录账号，点「重置密码」即可同时设置账号与初始密码。</p>
          )}
          {supplier.accountStatus === '2' && supplier.lockTime && (
            <p className="mt-3 text-caption text-error">账号已于 {formatDate(supplier.lockTime, 'datetime')} 因连续登录失败被锁定，重置密码会自动解锁。</p>
          )}
        </CardContent>
      </Card>

      {/* 物料映射 */}
      <Card>
        <CardContent>
          <div className="flex items-center justify-between mb-4">
            <div>
              <h3 className="text-body font-medium text-text-primary flex items-center gap-2"><Link2 size={16} className="text-primary" />物料-供应商映射</h3>
              <p className="text-caption text-grey-400 mt-0.5">设置采购价/交期与首选标记，拆单时将按首选供应商自动分组生成订单</p>
            </div>
          </div>
          <div className="overflow-x-auto">
            <table className="w-full">
              <thead>
                <tr className="border-b border-border-color">
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">物料</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">采购价</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">交期</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">优先级</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">首选</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">综合评分</th>
                  <th className="text-center py-3 px-3 text-caption font-medium text-grey-400 uppercase">操作</th>
                </tr>
              </thead>
              <tbody>
                {mapsLoading ? (
                  <tr><td colSpan={7} className="py-10 text-center text-body text-grey-400">加载中...</td></tr>
                ) : maps.length === 0 ? (
                  <tr><td colSpan={7} className="py-10 text-center text-body text-grey-400">
                    暂无物料映射。新增映射后，拆单时该物料将自动分配到本供应商。
                  </td></tr>
                ) : maps.map(m => (
                  <tr key={m.id} className="border-b border-border-color hover:bg-hover-color transition-colors">
                    <td className="py-3 px-3 text-body text-text-primary">
                      <p className="font-medium">{m.materialName}</p>
                      <p className="text-caption text-grey-400">{m.materialCode}</p>
                    </td>
                    <td className="py-3 px-3 text-body text-text-primary">¥{m.purchasePrice || '-'} <span className="text-caption text-grey-400">{m.priceUnit || ''}</span></td>
                    <td className="py-3 px-3 text-body text-grey-500">{m.leadTime ? `${m.leadTime} 天` : '-'}</td>
                    <td className="py-3 px-3 text-body text-grey-500">{m.priorityLevel || '-'}</td>
                    <td className="py-3 px-3">
                      {m.isPreferred === '1' ? (
                        <button onClick={() => handleSetPreferred(m)} disabled={preferreding === m.id} title="取消首选" className="text-warning hover:opacity-70">
                          <Star size={18} fill="currentColor" />
                        </button>
                      ) : (
                        <button onClick={() => handleSetPreferred(m)} disabled={preferreding === m.id} title="设为首选" className="text-grey-300 hover:text-warning">
                          <StarOff size={18} />
                        </button>
                      )}
                    </td>
                    <td className="py-3 px-3 text-body text-grey-500">{m.comprehensiveScore || '-'}</td>
                    <td className="py-3 px-3">
                      <div className="flex items-center justify-center gap-1">
                        <Tooltip content="编辑映射"><button onClick={() => openEdit(m)} className="p-1.5 rounded-md text-grey-400 hover:text-info hover:bg-info-50 transition-colors"><Pencil size={15} /></button></Tooltip>
                        <Tooltip content="删除映射"><button onClick={() => handleDelete(m)} className="p-1.5 rounded-md text-grey-400 hover:text-error hover:bg-error-50 transition-colors"><Trash2 size={15} /></button></Tooltip>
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

      {/* 新增/编辑映射抽屉 */}
      <Drawer
        open={editOpen}
        onClose={() => setEditOpen(false)}
        title={editing ? `编辑映射 - ${editing.materialName}` : '新增物料映射'}
        width="max-w-lg"
        footer={<>
          <Button variant="outlined" title="取消" onClick={() => setEditOpen(false)}>取消</Button>
          <Button title="保存" onClick={handleSave} disabled={submitting}>{submitting && <Loader2 size={16} className="mr-1 animate-spin" />}保存</Button>
        </>}
      >
        <div className="space-y-4">
          {!editing && (
            <div>
              <label className="block text-caption text-grey-400 mb-1">选择物料</label>
              <Input placeholder="输入物料名称/编码搜索" value={materialKeyword} onChange={e => handleMaterialSearch(e.target.value)} />
              <div className="mt-2 max-h-40 overflow-y-auto border border-border-color rounded-md">
                {materials.length === 0 ? (
                  <p className="py-3 text-center text-caption text-grey-400">未找到物料</p>
                ) : materials.map(m => (
                  <label key={m.id} className={`flex items-center justify-between px-3 py-2 cursor-pointer hover:bg-hover-color transition-colors ${formData.materialId === String(m.id) ? 'bg-primary-50' : ''}`}>
                    <div className="flex items-center gap-3">
                      <input
                        type="radio"
                        name="material"
                        className="w-4 h-4 accent-primary"
                        checked={formData.materialId === String(m.id)}
                        onChange={() => setFormData({ ...formData, materialId: String(m.id) })}
                      />
                      <div>
                        <p className="text-body text-text-primary">{m.materialName}</p>
                        <p className="text-caption text-grey-400">{m.materialCode} · {m.specification || '-'} · 库存 {m.stock}</p>
                      </div>
                    </div>
                  </label>
                ))}
              </div>
            </div>
          )}
          {editing && (
            <p className="text-body text-text-primary">物料：<span className="font-medium">{editing.materialName}</span>（{editing.materialCode}）</p>
          )}
          <div className="grid grid-cols-2 gap-4">
            <Input label="采购价" type="number" placeholder="0.00" value={formData.purchasePrice} onChange={e => setFormData({ ...formData, purchasePrice: e.target.value })} />
            <Input label="价格单位" placeholder="如：元/件" value={formData.priceUnit} onChange={e => setFormData({ ...formData, priceUnit: e.target.value })} />
          </div>
          <div className="grid grid-cols-3 gap-4">
            <Input label="交期（天）" type="number" placeholder="0" value={formData.leadTime} onChange={e => setFormData({ ...formData, leadTime: e.target.value })} />
            <Input label="最小起订量" type="number" placeholder="0" value={formData.minPurchaseQty} onChange={e => setFormData({ ...formData, minPurchaseQty: e.target.value })} />
            <Select
              label="优先级（1最高）"
              value={formData.priorityLevel}
              options={[1, 2, 3, 4, 5].map(n => ({ label: `级别 ${n}`, value: String(n) }))}
              onChange={v => setFormData({ ...formData, priorityLevel: v })}
            />
          </div>
          <Select
            label="是否首选供应商"
            value={formData.isPreferred}
            options={[{ label: '否', value: '0' }, { label: '是（拆单优先分配）', value: '1' }]}
            onChange={v => setFormData({ ...formData, isPreferred: v })}
          />
          <Input label="备注" placeholder="备注" value={formData.remark} onChange={e => setFormData({ ...formData, remark: e.target.value })} />
          {formError && <div className="px-3 py-2 rounded-md bg-error-50 text-error text-body">{formError}</div>}
        </div>
      </Drawer>

      {/* 批量添加映射抽屉 */}
      <Drawer
        open={batchOpen}
        onClose={() => setBatchOpen(false)}
        title="批量添加物料映射"
        width="max-w-2xl"
        footer={<>
          <Button variant="outlined" title="取消" onClick={() => setBatchOpen(false)}>取消</Button>
          <Button title="批量保存" onClick={handleBatchSubmit} disabled={batchSubmitting || selectedBatch.size === 0}>
            {batchSubmitting ? <Loader2 size={16} className="mr-1 animate-spin" /> : <Plus size={16} className="mr-1" />}
            批量保存{selectedBatch.size > 0 ? `（${selectedBatch.size}）` : ''}
          </Button>
        </>}
      >
        <div className="space-y-4">
          <p className="text-body text-grey-500">勾选多个物料一次性绑定到「{supplier.supplierName}」，统一设置采购价/交期等参数；已映射的物料自动跳过。</p>

          {/* 物料选择区 */}
          <div>
            <div className="flex gap-2">
              <Input placeholder="输入物料名称/编码搜索" value={batchKeyword} onChange={e => { setBatchKeyword(e.target.value); loadBatchMaterials(e.target.value); }} />
              <Button variant="outlined" onClick={loadHistoryMaterials} disabled={historyLoading} title="从该供应商的历史采购订单一键带出物料">
                {historyLoading ? <Loader2 size={16} className="mr-1 animate-spin" /> : <History size={16} className="mr-1" />}从历史采购带出
              </Button>
            </div>
            <div className="mt-2 flex items-center justify-between">
              <p className="text-caption text-grey-400">已勾选 {selectedBatch.size} 项</p>
              <button type="button" className="text-caption text-primary hover:underline" onClick={() => setSelectedBatch(new Set())}>清空勾选</button>
            </div>
            <div className="mt-2 max-h-60 overflow-y-auto border border-border-color rounded-md">
              {batchMaterials.length === 0 ? (
                <p className="py-4 text-center text-caption text-grey-400">
                  {historyLoading ? '加载历史采购物料...' : '未找到物料，可点击「从历史采购带出」'}
                </p>
              ) : batchMaterials.map(m => {
                const mapped = mappedMaterialIds.has(m.id);
                return (
                  <label key={m.id} className={`flex items-center justify-between px-3 py-2 cursor-pointer hover:bg-hover-color transition-colors ${selectedBatch.has(m.id) ? 'bg-primary-50' : ''} ${mapped ? 'opacity-50 cursor-not-allowed' : ''}`}>
                    <div className="flex items-center gap-3">
                      <Checkbox checked={selectedBatch.has(m.id)} onChange={() => toggleBatch(m.id)} disabled={mapped} />
                      <div>
                        <p className="text-body text-text-primary">{m.materialName} <span className="text-caption text-grey-400">{m.specification || ''}</span></p>
                        <p className="text-caption text-grey-400">{m.materialCode}{mapped ? ' · 已映射' : ''}</p>
                      </div>
                    </div>
                  </label>
                );
              })}
            </div>
          </div>

          {/* 统一参数 */}
          <div className="grid grid-cols-2 gap-4">
            <Input label="采购价" type="number" placeholder="0.00" value={batchForm.purchasePrice} onChange={e => setBatchForm({ ...batchForm, purchasePrice: e.target.value })} />
            <Input label="价格单位" placeholder="如：元/件" value={batchForm.priceUnit} onChange={e => setBatchForm({ ...batchForm, priceUnit: e.target.value })} />
          </div>
          <div className="grid grid-cols-3 gap-4">
            <Input label="交期（天）" type="number" placeholder="0" value={batchForm.leadTime} onChange={e => setBatchForm({ ...batchForm, leadTime: e.target.value })} />
            <Input label="最小起订量" type="number" placeholder="0" value={batchForm.minPurchaseQty} onChange={e => setBatchForm({ ...batchForm, minPurchaseQty: e.target.value })} />
            <Select
              label="优先级（1最高）"
              value={batchForm.priorityLevel}
              options={[1, 2, 3, 4, 5].map(n => ({ label: `级别 ${n}`, value: String(n) }))}
              onChange={v => setBatchForm({ ...batchForm, priorityLevel: v })}
            />
          </div>
          <Select
            label="是否首选供应商"
            value={batchForm.isPreferred}
            options={[{ label: '否', value: '0' }, { label: '是（拆单优先分配）', value: '1' }]}
            onChange={v => setBatchForm({ ...batchForm, isPreferred: v })}
          />
          <Input label="备注" placeholder="备注" value={batchForm.remark} onChange={e => setBatchForm({ ...batchForm, remark: e.target.value })} />
          {batchError && <div className="px-3 py-2 rounded-md bg-error-50 text-error text-body">{batchError}</div>}
          {batchResult && (
            <div className="px-3 py-2 rounded-md bg-success-50 text-success text-body">
              批量添加完成：新增 {batchResult.createdCount} 条，跳过 {batchResult.skippedCount} 条（已映射/物料不存在）。
            </div>
          )}
        </div>
      </Drawer>

      {/* 重置 APP 登录密码：后端一次写账号+密码+解锁，所以弹窗里把三件事说清 */}
      <Modal
        open={pwdOpen}
        onClose={() => !pwdSubmitting && setPwdOpen(false)}
        title={`重置 APP 登录密码 - ${supplier.supplierName}`}
        width="max-w-md"
        footer={<>
          <Button variant="outlined" title="取消" onClick={() => setPwdOpen(false)} disabled={pwdSubmitting}>取消</Button>
          <Button variant="error" onClick={handleResetPwd} disabled={pwdSubmitting} title="写入新密码并解锁账号">
            {pwdSubmitting && <Loader2 size={16} className="mr-1 animate-spin" />}确认重置
          </Button>
        </>}
      >
        <div className="space-y-3">
          <p className="text-body text-grey-500">
            新密码将覆盖原密码（原密码不可找回，请直接告知供应商），同时账号会被解锁。
          </p>
          <Input label="登录账号（2~50 位，全库唯一）" placeholder="如 supplier001" value={pwdAccount} onChange={e => setPwdAccount(e.target.value)} />
          <Input label="新密码（6~20 位）" type="password" placeholder="输入新密码" value={pwdValue} onChange={e => setPwdValue(e.target.value)} autoComplete="new-password" />
          <Input label="确认新密码" type="password" placeholder="再次输入新密码" value={pwdConfirm} onChange={e => setPwdConfirm(e.target.value)} autoComplete="new-password" />
          {pwdError && <div className="px-3 py-2 rounded-md bg-error-50 text-error text-body">{pwdError}</div>}
        </div>
      </Modal>
    </div>
  );
}
