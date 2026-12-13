'use client';

import React, { useState, useEffect } from 'react';
import Link from 'next/link';
import { Card, CardContent } from '@/components/ui/Card';
import { Button } from '@/components/ui/Button';
import { Input } from '@/components/ui/Input';
import { DatePicker } from '@/components/ui/DatePicker';
import { Select } from '@/components/ui/Select';
import { Modal } from '@/components/ui/Modal';
import { Drawer } from '@/components/ui/Drawer';
import { Tooltip } from '@/components/ui/Tooltip';
import { Pagination } from '@/components/ui/Pagination';
import { Checkbox } from '@/components/ui/Checkbox';
import { productionApi, businessApi, ProductionOrder, ContractRow, BomDetailData } from '@/lib/api';
import { formatDate } from '@/lib/utils';
import { useListUrlSync } from '@/hooks/use-list-url-sync';
import { useTenant } from '@/hooks/use-tenant';
import { usePermission } from '@/hooks/usePermission';
import { ProductionOrderPrintSheet } from '@/components/production/ProductionOrderPrintSheet';
import { PrintDoc } from '@/components/PrintDoc';
import {
  Plus, Search, RotateCw, Eye, PlayCircle,
  CheckCheck, XCircle, TrendingUp, ClipboardList, Loader2, Factory, PackageCheck, Printer,
} from 'lucide-react';

/** 订单状态映射（0待传BOM清单 1设计中 2待审核 3已审核 4生产中 5已完成 9已取消） */
const ORDER_STATUS: Record<string, { label: string; cls: string }> = {
  '0': { label: '待传BOM清单', cls: 'bg-grey-100 text-grey-600' },
  '1': { label: '设计中', cls: 'bg-info-50 text-info' },
  '2': { label: '待审核', cls: 'bg-warning-50 text-warning' },
  '3': { label: '已审核', cls: 'bg-primary-50 text-primary' },
  '4': { label: '生产中', cls: 'bg-info-50 text-info' },
  '5': { label: '已完成', cls: 'bg-success-50 text-success' },
  '9': { label: '已取消', cls: 'bg-error-50 text-error' },
};

export default function ProductionOrdersPage() {
  const [orders, setOrders] = useState<ProductionOrder[]>([]);
  const [total, setTotal] = useState(0);
  const [loading, setLoading] = useState(false);
  const [pageNum, setPageNum] = useState(1);
  const [pageSize] = useState(10);
  const [searchKeyword, setSearchKeyword] = useState('');
  const [searchStatus, setSearchStatus] = useState('');
  const [stats, setStats] = useState({ pendingProductionCount: 0, inProgressCount: 0, completedCount: 0, total: 0 });
  const [refreshKey, setRefreshKey] = useState(0);
  // 勾选打印：只打印选中订单（一张一页）；列表接口不带构件清单，打印前逐单取详情
  const [selectedIds, setSelectedIds] = useState<number[]>([]);
  const [printDocs, setPrintDocs] = useState<{ order: ProductionOrder; components: BomDetailData[] }[]>([]);
  const [printing, setPrinting] = useState(false);
  // 租户：S 顶栏筛选 + 列表租户列 + 抽屉所属租户
  const { isAdmin, tenants, selectedTenantId, tenantParams, TenantHeader, tenantCell } = useTenant();
  // 订单建档与状态流转（开始/进度/完成/取消）归同一维护权限
  const { can } = usePermission();
  const canEdit = can('production:order:edit');

  // 查询条件与 URL 同步：跳详情/返回时保持分页筛选
  const { detailHref } = useListUrlSync('/production/orders', { pageNum, keyword: searchKeyword, status: searchStatus, setPageNum, setKeyword: setSearchKeyword, setStatus: setSearchStatus }, { keywordKey: 'searchKeyword', statusKey: 'searchStatus' });
  const [starting, setStarting] = useState<number | null>(null);
  const [completing, setCompleting] = useState<number | null>(null);
  // 进度更新
  const [progressOrder, setProgressOrder] = useState<ProductionOrder | null>(null);
  const [progressValue, setProgressValue] = useState('');
  // 取消
  const [cancelOrder, setCancelOrder] = useState<ProductionOrder | null>(null);
  const [cancelRemark, setCancelRemark] = useState('');
  // 新增/编辑
  const [createOpen, setCreateOpen] = useState(false);
  const [contracts, setContracts] = useState<ContractRow[]>([]);
  const [formError, setFormError] = useState('');
  const [submitting, setSubmitting] = useState(false);
  const [users, setUsers] = useState<{ userId: number; nickName: string }[]>([]);
  const [formData, setFormData] = useState({
    tenantId: 0,
    contractId: '',
    customerName: '',
    productName: '',
    productSpec: '',
    productQuantity: '',
    unit: '吨',
    technicianId: '',
    technicianName: '',
    productionManagerId: '',
    productionManagerName: '',
    planStartDate: '',
    planEndDate: '',
    deliveryDate: '',
    remark: '',
  });

  /** 后端时间转 date 输入框格式（YYYY-MM-DD） */
  const toDateInput = (s?: string | null) => (s ? s.slice(0, 10) : '');
  /** date 输入值转后端 ISO 格式（Go time.Time 需完整 RFC3339，纯日期无法解析） */
  const toIso = (s: string) => (s ? `${s}T00:00:00+08:00` : null);

  /** 加载订单列表 */
  useEffect(() => {
    let ignore = false;
    (async () => {
      setLoading(true);
      try {
        const params: Record<string, unknown> = { pageNum, pageSize };
        if (searchKeyword) params.searchValue = searchKeyword;
        if (searchStatus) params.status = searchStatus;
        tenantParams(params);
        const res = await productionApi.orders.list(params);
        if (!ignore) {
          setOrders(res.rows || []);
          setTotal(res.total || 0);
          // 翻页/筛选/刷新后清空勾选，避免打印到当前页以外的订单
          setSelectedIds([]);
        }
      } catch { /* ignore */ } finally {
        if (!ignore) setLoading(false);
      }
    })();
    return () => { ignore = true; };
  }, [pageNum, pageSize, searchKeyword, searchStatus, selectedTenantId, refreshKey]);

  /** 加载系统用户（技术员/生产负责人下拉） */
  useEffect(() => {
    let ignore = false;
    (async () => {
      try {
        const res = await businessApi.users();
        if (!ignore) setUsers(res || []);
      } catch { /* ignore */ }
    })();
    return () => { ignore = true; };
  }, []);

  /** 加载统计 */
  useEffect(() => {
    productionApi.orders.statistics(tenantParams({})).then(setStats).catch(() => {});
  }, [selectedTenantId, refreshKey]);

  /** 加载合同下拉 */
  useEffect(() => {
    businessApi.contracts(tenantParams({ pageNum: 1, pageSize: 200 })).then(setContracts).catch(() => setContracts([]));
  }, [selectedTenantId]);

  const handleSearch = () => { setPageNum(1); setRefreshKey(k => k + 1); };
  const handleReset = () => { setSearchKeyword(''); setSearchStatus(''); setPageNum(1); setRefreshKey(k => k + 1); };

  /** 按统计卡筛选状态 */
  const handleStatFilter = (status: string) => {
    setSearchStatus(status);
    setPageNum(1);
    setRefreshKey(k => k + 1);
  };

  // ===== 状态操作 =====

  const handleStart = async (id: number) => {
    setStarting(id);
    try { await productionApi.orders.start(id); setRefreshKey(k => k + 1); } catch { /* ignore */ } finally { setStarting(null); }
  };

  const handleComplete = async (id: number) => {
    setCompleting(id);
    try { await productionApi.orders.complete(id); setRefreshKey(k => k + 1); } catch { /* ignore */ } finally { setCompleting(null); }
  };

  const handleSaveProgress = async () => {
    if (!progressOrder) return;
    const qty = Number(progressValue);
    if (!progressValue || qty < 0) { setFormError('请输入有效的完成数量'); return; }
    if (qty > progressOrder.productQuantity) { setFormError(`完成数量不能超过生产数量 ${progressOrder.productQuantity}`); return; }
    try {
      await productionApi.orders.progress(progressOrder.id, qty);
      setProgressOrder(null);
      setFormError('');
      setRefreshKey(k => k + 1);
    } catch (err: unknown) {
      setFormError((err as { message?: string })?.message || '更新失败');
    }
  };

  const handleCancel = async () => {
    if (!cancelOrder) return;
    try {
      await productionApi.orders.cancel(cancelOrder.id, cancelRemark);
      setCancelOrder(null);
      setCancelRemark('');
      setRefreshKey(k => k + 1);
    } catch { /* ignore */ }
  };

  // ===== 打印 =====

  const allSelected = orders.length > 0 && orders.every(o => selectedIds.includes(o.id));

  const toggleSelectAll = (checked: boolean) => {
    setSelectedIds(checked ? orders.map(o => o.id) : []);
  };

  const toggleSelect = (id: number) => {
    setSelectedIds(prev => prev.includes(id) ? prev.filter(x => x !== id) : [...prev, id]);
  };

  /** 按 id 逐单取详情+构件清单，按传入顺序渲染 A4 打印层 */
  const handlePrint = async (ids: number[]) => {
    if (!ids.length || printing) return;
    setPrinting(true);
    try {
      const docs = await Promise.all(ids.map(async id => {
        const [order, components] = await Promise.all([
          productionApi.orders.get(id),
          productionApi.orders.components(id, { statusFilter: 'ALL' }),
        ]);
        return { order, components: components || [] };
      }));
      setPrintDocs(docs);
    } catch (err) {
      alert((err as { message?: string })?.message || '获取生产订单失败');
    } finally {
      setPrinting(false);
    }
  };

  const handlePrintSelected = () => {
    handlePrint(orders.filter(o => selectedIds.includes(o.id)).map(o => o.id));
  };

  // 打印层渲染完成后调起打印；关闭打印窗口时清理，避免下次进入页面误打印
  React.useEffect(() => {
    if (!printDocs.length) return;
    const timer = setTimeout(() => window.print(), 120);
    return () => clearTimeout(timer);
  }, [printDocs]);

  React.useEffect(() => {
    const clear = () => setPrintDocs([]);
    window.addEventListener('afterprint', clear);
    return () => window.removeEventListener('afterprint', clear);
  }, []);

  // ===== 新增订单 =====

  const openCreateModal = async () => {
    setFormError('');
    setFormData({
      tenantId: 0,
      contractId: '', customerName: '', productName: '', productSpec: '',
      productQuantity: '', unit: '吨', technicianId: '', technicianName: '', productionManagerId: '', productionManagerName: '',
      planStartDate: '', planEndDate: '', deliveryDate: '', remark: '',
    });
    setCreateOpen(true);
  };

  /** 选择合同后自动带入客户名称与合同相关日期 */
  const handleSelectContract = (id: string) => {
    const c = contracts.find(x => String(x.id) === id);
    setFormData(prev => ({
      ...prev,
      contractId: id,
      customerName: c?.customerName || prev.customerName,
      planStartDate: c?.startDate ? toDateInput(c.startDate) : prev.planStartDate,
      planEndDate: c?.endDate ? toDateInput(c.endDate) : prev.planEndDate,
      deliveryDate: c?.deliveryDate ? toDateInput(c.deliveryDate) : prev.deliveryDate,
    }));
  };

  const handleCreate = async () => {
    setFormError('');
    const contractId = Number(formData.contractId);
    if (!contractId) { setFormError('请选择关联合同'); return; }
    if (!formData.productName.trim()) { setFormError('产品名称不能为空'); return; }
    if (!formData.productQuantity || Number(formData.productQuantity) <= 0) { setFormError('生产数量无效'); return; }
    setSubmitting(true);
    try {
      await productionApi.orders.create({
        tenantId: formData.tenantId,
        contractId,
        contractNo: contracts.find(c => c.id === contractId)?.contractNo || '',
        customerName: formData.customerName,
        productName: formData.productName.trim(),
        productSpec: formData.productSpec,
        productQuantity: Number(formData.productQuantity),
        unit: formData.unit || '件',
        technicianId: Number(formData.technicianId) || undefined,
        technicianName: formData.technicianName,
        productionManagerId: Number(formData.productionManagerId) || undefined,
        productionManagerName: formData.productionManagerName,
        planStartDate: toIso(formData.planStartDate),
        planEndDate: toIso(formData.planEndDate),
        deliveryDate: toIso(formData.deliveryDate),
        remark: formData.remark,
      });
      setCreateOpen(false);
      setPageNum(1);
      setRefreshKey(k => k + 1);
    } catch (err: unknown) {
      setFormError((err as { message?: string })?.message || '创建失败');
    } finally {
      setSubmitting(false);
    }
  };

  // ===== 渲染 =====

  const statCards = [
    { key: '', label: '全部订单', value: stats.total, icon: ClipboardList, bg: 'bg-primary-50', color: 'text-primary' },
    { key: '0', label: '待生产', value: stats.pendingProductionCount, icon: Factory, bg: 'bg-warning-50', color: 'text-warning' },
    { key: '4', label: '生产中', value: stats.inProgressCount, icon: Loader2, bg: 'bg-info-50', color: 'text-info' },
    { key: '5', label: '已完成', value: stats.completedCount, icon: PackageCheck, bg: 'bg-success-50', color: 'text-success' },
  ];

  const statusOptions = [
    { label: '全部', value: '' },
    { label: '待传BOM清单', value: '0' },
    { label: '设计中', value: '1' },
    { label: '待审核', value: '2' },
    { label: '已审核', value: '3' },
    { label: '生产中', value: '4' },
    { label: '已完成', value: '5' },
    { label: '已取消', value: '9' },
  ];

  return (
    <div className="space-y-6 animate-fade-in">
      <div className="flex items-center justify-between">
        <div>
          <h2 className="text-h4 text-text-primary">生产订单</h2>
          <p className="text-body text-grey-400 mt-1">生产订单管理、状态流转与生产进度跟踪</p>
        </div>
        {canEdit && (
          <Button onClick={openCreateModal} title="新建生产订单"><Plus size={16} className="mr-1" />新建订单</Button>
        )}
      </div>

      {/* 统计卡 */}
      <div className="grid grid-cols-1 sm:grid-cols-2 xl:grid-cols-4 gap-6">
        {statCards.map(item => {
          const Icon = item.icon;
          const active = searchStatus === item.key;
          return (
            <Card key={item.key || 'all'} bordered={false} hover onClick={() => handleStatFilter(item.key)}>
              <div className={`flex items-center gap-4 ${active ? 'opacity-100' : ''}`}>
                <div className={`w-12 h-12 rounded-lg ${item.bg} ${item.color} flex items-center justify-center flex-shrink-0`}>
                  <Icon size={24} />
                </div>
                <div>
                  <p className="text-caption text-grey-400 mb-0.5">{item.label}</p>
                  <p className="text-h3 text-text-primary font-bold leading-none">{item.value}</p>
                </div>
              </div>
            </Card>
          );
        })}
      </div>

      {/* 搜索区 */}
      <Card>
        <CardContent>
          <div className="flex flex-wrap items-end gap-4">
            <div className="w-64">
              <Input label="关键字" placeholder="订单号/产品/客户" value={searchKeyword} onChange={e => setSearchKeyword(e.target.value)} onKeyDown={e => e.key === 'Enter' && handleSearch()} />
            </div>
            <div className="w-36">
              <Select label="状态" value={searchStatus} options={statusOptions} onChange={setSearchStatus} />
            </div>
            <div className="flex gap-2">
              <Button variant="outlined" onClick={handleSearch} title="搜索订单"><Search size={16} className="mr-1" />搜索</Button>
              <Button variant="text" onClick={handleReset} title="重置搜索条件"><RotateCw size={16} className="mr-1" />重置</Button>
            </div>
          </div>
        </CardContent>
      </Card>

      {/* 订单列表 */}
      <Card>
        <CardContent>
          <div className="mb-3 flex flex-wrap items-center justify-between gap-3">
            <p className="text-caption text-grey-400">勾选订单可一次打印多张（每张单独一页），也可点击行末打印图标单张打印</p>
            <div className="flex items-center gap-2">
              {selectedIds.length > 0 && <span className="text-caption text-grey-400">已选 {selectedIds.length} 张</span>}
              <Button size="sm" variant="outlined" disabled={!selectedIds.length} loading={printing} onClick={handlePrintSelected} title="打印勾选的生产订单">
                {!printing && <Printer size={14} className="mr-1" />}打印选中
              </Button>
            </div>
          </div>
          <div className="overflow-x-auto">
            <table className="w-full">
              <thead>
                <tr className="border-b border-border-color">
                  <th className="w-10 py-3 pl-3 pr-0">
                    <Checkbox checked={allSelected} onChange={toggleSelectAll} disabled={orders.length === 0} />
                  </th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">订单号</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">客户</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">产品</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">数量</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">技术员</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">生产负责人</th>
                  {TenantHeader}
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">状态</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">进度</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">创建时间</th>
                  <th className="text-center py-3 px-3 text-caption font-medium text-grey-400 uppercase">操作</th>
                </tr>
              </thead>
              <tbody>
                {loading ? (
                  <tr><td colSpan={isAdmin ? 12 : 11} className="py-12 text-center text-body text-grey-400">加载中...</td></tr>
                ) : orders.length === 0 ? (
                  <tr><td colSpan={isAdmin ? 12 : 11} className="py-12 text-center text-body text-grey-400">暂无数据</td></tr>
                ) : orders.map(order => {
                  const st = ORDER_STATUS[order.status] || { label: order.status, cls: 'bg-grey-100 text-grey-600' };
                  return (
                    <tr key={order.id} className="border-b border-border-color hover:bg-hover-color transition-colors">
                      <td className="py-3 pl-3 pr-0">
                        <Checkbox checked={selectedIds.includes(order.id)} onChange={() => toggleSelect(order.id)} />
                      </td>
                      <td className="py-3 px-3">
                        <Link href={detailHref(order.id)} className="text-primary font-medium hover:underline">{order.orderNo}</Link>
                      </td>
                      <td className="py-3 px-3 text-body text-grey-500">{order.customerName || '-'}</td>
                      <td className="py-3 px-3 text-body text-text-primary">
                        <p className="font-medium">{order.productName || '-'}</p>
                        {order.productSpec && <p className="text-caption text-grey-400">{order.productSpec}</p>}
                      </td>
                      <td className="py-3 px-3 text-body text-grey-500">{order.productQuantity} {order.unit || ''}</td>
                      <td className="py-3 px-3 text-body text-grey-500">{order.technicianDisplayName || order.technicianName || '-'}</td>
                      <td className="py-3 px-3 text-body text-grey-500">{order.productionManagerDisplayName || order.productionManagerName || '-'}</td>
                      {tenantCell(order.tenantId)}
                      <td className="py-3 px-3">
                        <span className={`inline-flex items-center px-2 py-0.5 rounded-full text-caption font-medium ${st.cls}`}>{st.label}</span>
                      </td>
                      <td className="py-3 px-3">
                        <div className="flex items-center gap-2 min-w-24">
                          <div className="flex-1 h-1.5 rounded-full bg-grey-100 overflow-hidden">
                            <div
                              className="h-full rounded-full bg-primary transition-all"
                              style={{ width: `${Math.min(order.completionRate || 0, 100)}%` }}
                            />
                          </div>
                          <span className="text-caption text-grey-500 w-9 text-right">{Math.round(order.completionRate || 0)}%</span>
                        </div>
                      </td>
                      <td className="py-3 px-3 text-body text-grey-500 text-sm">{order.createTime ? formatDate(order.createTime) : '-'}</td>
                      <td className="py-3 px-3">
                        <div className="flex items-center justify-center gap-1 flex-wrap">
                          {order.status === '3' && canEdit && (
                            <Tooltip content="开始生产"><button
                              onClick={() => handleStart(order.id)}
                              disabled={starting === order.id}
                              className="p-1.5 rounded-md text-grey-400 hover:text-info hover:bg-info-50 transition-colors"
                            >{starting === order.id ? <Loader2 size={15} className="animate-spin" /> : <PlayCircle size={15} />}</button></Tooltip>
                          )}
                          {order.status === '4' && canEdit && (
                            <>
                              <Tooltip content="更新进度"><button onClick={() => { setProgressOrder(order); setProgressValue(String(order.completedQuantity || 0)); setFormError(''); }} className="p-1.5 rounded-md text-grey-400 hover:text-primary hover:bg-primary-50 transition-colors"><TrendingUp size={15} /></button></Tooltip>
                              <Tooltip content="完成生产"><button
                                onClick={() => handleComplete(order.id)}
                                disabled={completing === order.id}
                                className="p-1.5 rounded-md text-grey-400 hover:text-success hover:bg-success-50 transition-colors"
                              >{completing === order.id ? <Loader2 size={15} className="animate-spin" /> : <CheckCheck size={15} />}</button></Tooltip>
                            </>
                          )}
                          {(order.status !== '5' && order.status !== '9') && canEdit && (
                            <Tooltip content="取消订单"><button onClick={() => { setCancelOrder(order); setCancelRemark(''); }} className="p-1.5 rounded-md text-grey-400 hover:text-error hover:bg-error-50 transition-colors"><XCircle size={15} /></button></Tooltip>
                          )}
                          <Tooltip content="打印订单"><button onClick={() => handlePrint([order.id])} disabled={printing} className="p-1.5 rounded-md text-grey-400 hover:text-primary hover:bg-primary-50 transition-colors disabled:opacity-40"><Printer size={15} /></button></Tooltip>
                          <Tooltip content="查看详情"><Link href={detailHref(order.id)} className="p-1.5 rounded-md text-grey-400 hover:text-primary hover:bg-primary-50 transition-colors"><Eye size={15} /></Link></Tooltip>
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

      {/* 新增订单 */}
      <Drawer
        open={createOpen}
        onClose={() => setCreateOpen(false)}
        title="新建生产订单"
        width="max-w-xl"
        footer={<>
          <Button variant="outlined" title="取消" onClick={() => setCreateOpen(false)}>取消</Button>
          <Button title="创建订单" onClick={handleCreate} disabled={submitting}>{submitting && <Loader2 size={16} className="mr-1 animate-spin" />}创建订单</Button>
        </>}
      >
        <div className="space-y-4">
          {/* 所属租户：仅超级管理员显示下拉，租户用户归属当前租户 */}
          {isAdmin && (
            <Select label="所属租户" value={String(formData.tenantId)} options={[{ label: '请选择租户', value: '0' }, ...tenants.filter(t => t.status === '0').map(t => ({ label: t.name, value: String(t.id) }))]} onChange={v => setFormData({ ...formData, tenantId: Number(v) })} />
          )}
          <Select
            label="关联合同"
            value={formData.contractId}
            options={[{ label: '请选择合同', value: '' }, ...contracts.map(c => ({ label: `${c.contractNo} - ${c.contractName || c.customerName}`, value: String(c.id) }))]}
            onChange={handleSelectContract}
          />
          <Input label="客户名称" value={formData.customerName} onChange={e => setFormData({ ...formData, customerName: e.target.value })} placeholder="选择合同后自动带出" />
          <div className="grid grid-cols-2 gap-4">
            <Input label="产品名称" placeholder="请输入产品名称" value={formData.productName} onChange={e => setFormData({ ...formData, productName: e.target.value })} />
            <Input label="产品规格" placeholder="请输入产品规格" value={formData.productSpec} onChange={e => setFormData({ ...formData, productSpec: e.target.value })} />
          </div>
          <div className="grid grid-cols-2 gap-4">
            <Input label="生产数量" type="number" placeholder="请输入数量" value={formData.productQuantity} onChange={e => setFormData({ ...formData, productQuantity: e.target.value })} />
            <Select label="单位" value={formData.unit} options={[{ label: '吨', value: '吨' }, { label: '件', value: '件' }, { label: '根', value: '根' }, { label: '套', value: '套' }]} onChange={v => setFormData({ ...formData, unit: v })} />
          </div>
          <div className="grid grid-cols-2 gap-4">
            <Select label="技术员" value={formData.technicianId} options={[{ label: '请选择技术员', value: '' }, ...users.map(u => ({ label: u.nickName, value: String(u.userId) }))]} onChange={v => { const u = users.find(x => String(x.userId) === v); setFormData({ ...formData, technicianId: v, technicianName: u?.nickName || '' }); }} />
            <Select label="生产负责人" value={formData.productionManagerId} options={[{ label: '请选择生产负责人', value: '' }, ...users.map(u => ({ label: u.nickName, value: String(u.userId) }))]} onChange={v => { const u = users.find(x => String(x.userId) === v); setFormData({ ...formData, productionManagerId: v, productionManagerName: u?.nickName || '' }); }} />
          </div>
          <div className="grid grid-cols-3 gap-4">
            <DatePicker label="计划开始" value={formData.planStartDate} onChange={v => setFormData({ ...formData, planStartDate: v })} />
            <DatePicker label="计划完成" value={formData.planEndDate} onChange={v => setFormData({ ...formData, planEndDate: v })} />
            <DatePicker label="交付日期" value={formData.deliveryDate} onChange={v => setFormData({ ...formData, deliveryDate: v })} />
          </div>
          <Input label="备注" placeholder="订单备注" value={formData.remark} onChange={e => setFormData({ ...formData, remark: e.target.value })} />
          {formError && <div className="px-3 py-2 rounded-md bg-error-50 text-error text-body">{formError}</div>}
        </div>
      </Drawer>

      {/* 更新进度 */}
      <Modal open={progressOrder !== null} onClose={() => setProgressOrder(null)} title={`更新进度 - ${progressOrder?.orderNo || ''}`} width="max-w-sm" footer={<><Button variant="outlined" title="取消" onClick={() => setProgressOrder(null)}>取消</Button><Button title="保存" onClick={handleSaveProgress}>保存</Button></>}>
        <div className="space-y-3">
          <p className="text-body text-grey-500">生产数量：<span className="text-text-primary font-medium">{progressOrder?.productQuantity} {progressOrder?.unit}</span>，当前完成：<span className="text-text-primary font-medium">{progressOrder?.completedQuantity || 0}</span></p>
          <Input label="已完成数量" type="number" placeholder="请输入完成数量" value={progressValue} onChange={e => setProgressValue(e.target.value)} />
          {formError && <div className="px-3 py-2 rounded-md bg-error-50 text-error text-body">{formError}</div>}
        </div>
      </Modal>

      {/* 取消订单 */}
      <Modal open={cancelOrder !== null} onClose={() => setCancelOrder(null)} title={`取消订单 - ${cancelOrder?.orderNo || ''}`} width="max-w-sm" footer={<><Button variant="outlined" title="返回" onClick={() => setCancelOrder(null)}>返回</Button><Button variant="error" title="确认取消" onClick={handleCancel}>确认取消</Button></>}>
        <div className="space-y-3">
          <p className="text-body text-text-primary">确定要取消该订单吗？取消后订单不可恢复。</p>
          <Input label="取消原因" placeholder="请填写取消原因" value={cancelRemark} onChange={e => setCancelRemark(e.target.value)} />
        </div>
      </Modal>

      {/* A4 打印层：Portal 到 body，一张订单一个 .print-sheet */}
      {printDocs.length > 0 && (
        <PrintDoc>
          {printDocs.map((doc, idx) => (
            <div className="print-sheet" key={doc.order.id}>
              <ProductionOrderPrintSheet order={doc.order} components={doc.components} index={idx + 1} total={printDocs.length} />
            </div>
          ))}
        </PrintDoc>
      )}
    </div>
  );
}
