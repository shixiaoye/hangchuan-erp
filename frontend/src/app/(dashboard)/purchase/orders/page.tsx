'use client';

import React, { useState, useEffect } from 'react';
import Link from 'next/link';
import { Card, CardContent } from '@/components/ui/Card';
import { Button } from '@/components/ui/Button';
import { Input } from '@/components/ui/Input';
import { Select } from '@/components/ui/Select';
import { Modal } from '@/components/ui/Modal';
import { Tooltip } from '@/components/ui/Tooltip';
import { Pagination } from '@/components/ui/Pagination';
import { Checkbox } from '@/components/ui/Checkbox';
import { PrintDoc } from '@/components/PrintDoc';
import { PurchaseOrderPrintSheet } from '@/components/purchase/PurchaseOrderPrintSheet';
import { purchaseApi, PurchaseOrder } from '@/lib/api';
import { formatDate } from '@/lib/utils';
import { useListUrlSync } from '@/hooks/use-list-url-sync';
import { useTenant } from '@/hooks/use-tenant';
import { usePermission } from '@/hooks/usePermission';
import { Search, RotateCw, Eye, Loader2, CheckCircle2, XCircle, PlayCircle, Ban, ClipboardList, PackageCheck, Truck, FileClock, Plus, Printer } from 'lucide-react';

/** 订单状态映射（0待审核 1已审核 2已驳回 3执行中 4部分到货 5全部到货 6已完成 9已取消） */
const ORDER_STATUS: Record<string, { label: string; cls: string }> = {
  '0': { label: '待审核', cls: 'bg-warning-50 text-warning' },
  '1': { label: '已审核', cls: 'bg-primary-50 text-primary' },
  '2': { label: '已驳回', cls: 'bg-error-50 text-error' },
  '3': { label: '执行中', cls: 'bg-info-50 text-info' },
  '4': { label: '部分到货', cls: 'bg-info-50 text-info' },
  '5': { label: '全部到货', cls: 'bg-success-50 text-success' },
  '6': { label: '已完成', cls: 'bg-success-50 text-success' },
  '9': { label: '已取消', cls: 'bg-grey-100 text-grey-600' },
};

export default function PurchaseOrdersPage() {
  const [orders, setOrders] = useState<PurchaseOrder[]>([]);
  const [total, setTotal] = useState(0);
  const [loading, setLoading] = useState(false);
  const [pageNum, setPageNum] = useState(1);
  const [pageSize] = useState(10);
  const [searchKeyword, setSearchKeyword] = useState('');
  const [searchStatus, setSearchStatus] = useState('');
  const [stats, setStats] = useState({ total: 0, pending: 0, approved: 0, rejected: 0, processing: 0, partialReceived: 0, completed: 0, cancelled: 0 });
  const [refreshKey, setRefreshKey] = useState(0);
  // 勾选打印：一张订单一页；列表接口不带明细，打印前逐份取详情
  const [selectedIds, setSelectedIds] = useState<number[]>([]);
  const [printDocs, setPrintDocs] = useState<PurchaseOrder[]>([]);
  const [printing, setPrinting] = useState(false);
  // 租户：S 顶栏筛选 + 列表租户列
  const { isAdmin, selectedTenantId, tenantParams, TenantHeader, tenantCell } = useTenant();

  // 查询条件与 URL 同步：跳详情/返回时保持分页筛选
  const { detailHref } = useListUrlSync('/purchase/orders', { pageNum, keyword: searchKeyword, status: searchStatus, setPageNum, setKeyword: setSearchKeyword, setStatus: setSearchStatus }, { keywordKey: 'searchKeyword', statusKey: 'searchStatus' });
  // 代录/审核权限：按 /user/perms 下发的按钮权限判定
  const { can } = usePermission();
  const canWrite = can('purchase:order:edit');
  const canReview = can('purchase:order:review');
  // 操作
  const [operating, setOperating] = useState<number | null>(null);
  const [rejectTarget, setRejectTarget] = useState<PurchaseOrder | null>(null);
  const [rejectRemark, setRejectRemark] = useState('');
  const [cancelTarget, setCancelTarget] = useState<PurchaseOrder | null>(null);
  const [cancelReason, setCancelReason] = useState('');
  const [opError, setOpError] = useState('');

  /** 加载订单列表 */
  useEffect(() => {
    let ignore = false;
    setLoading(true);
    (async () => {
      try {
        const params: Record<string, unknown> = { pageNum, pageSize };
        if (searchKeyword) params.searchValue = searchKeyword;
        if (searchStatus) params.status = searchStatus;
        tenantParams(params);
        const res = await purchaseApi.orders.list(params);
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

  /** 加载统计 */
  useEffect(() => {
    purchaseApi.orders.statistics(tenantParams({})).then(setStats).catch(() => {});
  }, [selectedTenantId, refreshKey]);

  const handleSearch = () => { setPageNum(1); setRefreshKey(k => k + 1); };
  const handleReset = () => { setSearchKeyword(''); setSearchStatus(''); setPageNum(1); setRefreshKey(k => k + 1); };
  const handleStatFilter = (status: string) => { setSearchStatus(status); setPageNum(1); setRefreshKey(k => k + 1); };

  // ===== 打印 =====

  const allSelected = orders.length > 0 && orders.every(o => selectedIds.includes(o.id));

  const toggleSelectAll = (checked: boolean) => {
    setSelectedIds(checked ? orders.map(o => o.id) : []);
  };

  const toggleSelect = (id: number) => {
    setSelectedIds(prev => prev.includes(id) ? prev.filter(x => x !== id) : [...prev, id]);
  };

  /** 按 id 逐份取详情（含明细），按传入顺序渲染 A4 打印层 */
  const handlePrint = async (ids: number[]) => {
    if (!ids.length || printing) return;
    setPrinting(true);
    try {
      const docs = await Promise.all(ids.map(orderId => purchaseApi.orders.get(orderId)));
      setPrintDocs(docs);
    } catch (err: unknown) {
      alert((err as { message?: string })?.message || '获取采购订单详情失败');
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

  /** 执行状态操作（审核通过/确认执行/取消） */
  const runAction = async (fn: () => Promise<void>) => {
    setOpError('');
    try { await fn(); setRefreshKey(k => k + 1); } catch (err: unknown) {
      setOpError((err as { message?: string })?.message || '操作失败');
    }
  };

  const handleApprove = (id: number) => runAction(async () => {
    setOperating(id);
    try { await purchaseApi.orders.approve(id); } finally { setOperating(null); }
  });

  const handleConfirm = (id: number) => runAction(async () => {
    setOperating(id);
    try { await purchaseApi.orders.confirm(id); } finally { setOperating(null); }
  });

  const handleReject = async () => {
    if (!rejectTarget) return;
    setOpError('');
    try {
      await purchaseApi.orders.reject(rejectTarget.id, rejectRemark);
      setRejectTarget(null);
      setRejectRemark('');
      setRefreshKey(k => k + 1);
    } catch (err: unknown) {
      setOpError((err as { message?: string })?.message || '操作失败');
    }
  };

  const handleCancel = async () => {
    if (!cancelTarget) return;
    setOpError('');
    try {
      await purchaseApi.orders.cancel(cancelTarget.id, cancelReason);
      setCancelTarget(null);
      setCancelReason('');
      setRefreshKey(k => k + 1);
    } catch (err: unknown) {
      setOpError((err as { message?: string })?.message || '操作失败');
    }
  };

  const statCards = [
    { key: '', label: '全部订单', value: stats.total, icon: ClipboardList, bg: 'bg-primary-50', color: 'text-primary' },
    { key: '0', label: '待审核', value: stats.pending, icon: FileClock, bg: 'bg-warning-50', color: 'text-warning' },
    { key: '3', label: '执行中', value: stats.processing, icon: Truck, bg: 'bg-info-50', color: 'text-info' },
    { key: '6', label: '已完成', value: stats.completed, icon: PackageCheck, bg: 'bg-success-50', color: 'text-success' },
  ];

  const statusOptions = [
    { label: '全部', value: '' },
    { label: '待审核', value: '0' },
    { label: '已审核', value: '1' },
    { label: '已驳回', value: '2' },
    { label: '执行中', value: '3' },
    { label: '部分到货', value: '4' },
    { label: '全部到货', value: '5' },
    { label: '已完成', value: '6' },
    { label: '已取消', value: '9' },
  ];

  return (
    <div className="space-y-6 animate-fade-in">
      <div className="flex items-center justify-between">
        <div>
          <h2 className="text-h4 text-text-primary">采购订单</h2>
          <p className="text-body text-grey-400 mt-1">拆单生成的订单自动下发供应商，PC 端负责审核、驳回与执行跟进</p>
        </div>
        {canWrite && (
          <Link href="/purchase/orders/create">
            <Button title="直接新建采购订单（建后仍为待审核）"><Plus size={16} className="mr-1" />新建采购订单</Button>
          </Link>
        )}
      </div>

      {opError && <div className="px-4 py-3 rounded-md bg-error-50 text-error text-body">{opError}</div>}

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
              <Input label="关键字" placeholder="订单号/供应商" value={searchKeyword} onChange={e => setSearchKeyword(e.target.value)} onKeyDown={e => e.key === 'Enter' && handleSearch()} />
            </div>
            <div className="w-36">
              <Select label="状态" value={searchStatus} options={statusOptions} onChange={setSearchStatus} />
            </div>
            <div className="flex gap-2">
              <Button variant="outlined" onClick={handleSearch} title="搜索"><Search size={16} className="mr-1" />搜索</Button>
              <Button variant="text" onClick={handleReset} title="重置搜索条件"><RotateCw size={16} className="mr-1" />重置</Button>
            </div>
          </div>
        </CardContent>
      </Card>

      {/* 订单列表 */}
      <Card>
        <CardContent>
          <div className="mb-3 flex flex-wrap items-center justify-between gap-3">
            <p className="text-caption text-grey-400">勾选订单可一次打印多张（每张单独一页），也可点击订单号前的打印图标单张打印</p>
            <div className="flex items-center gap-2">
              {selectedIds.length > 0 && <span className="text-caption text-grey-400">已选 {selectedIds.length} 张</span>}
              <Button size="sm" variant="outlined" disabled={selectedIds.length === 0 || printing} loading={printing} onClick={handlePrintSelected} title="打印勾选的采购订单">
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
                  <th className="w-10 py-3 px-1" />
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">订单号</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">供应商</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">金额</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">预计交期</th>
                  {TenantHeader}
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">状态</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">创建时间</th>
                  <th className="text-center py-3 px-3 text-caption font-medium text-grey-400 uppercase">操作</th>
                </tr>
              </thead>
              <tbody>
                {loading ? (
                  <tr><td colSpan={isAdmin ? 10 : 9} className="py-12 text-center text-body text-grey-400">加载中...</td></tr>
                ) : orders.length === 0 ? (
                  <tr><td colSpan={isAdmin ? 10 : 9} className="py-12 text-center text-body text-grey-400">暂无数据</td></tr>
                ) : orders.map(order => {
                  const st = ORDER_STATUS[order.status] || { label: order.status, cls: 'bg-grey-100 text-grey-600' };
                  return (
                    <tr key={order.id} className="border-b border-border-color hover:bg-hover-color transition-colors">
                      <td className="py-3 pl-3 pr-0">
                        <Checkbox checked={selectedIds.includes(order.id)} onChange={() => toggleSelect(order.id)} />
                      </td>
                      <td className="py-3 px-1">
                        <Tooltip content="打印采购订单">
                          <button onClick={() => handlePrint([order.id])} disabled={printing} className="p-1.5 rounded-md text-grey-400 hover:text-primary hover:bg-primary-50 transition-colors disabled:opacity-40">
                            <Printer size={15} />
                          </button>
                        </Tooltip>
                      </td>
                      <td className="py-3 px-3">
                        <Link href={detailHref(order.id)} className="text-primary font-medium hover:underline">{order.orderNo}</Link>
                        {order.purchaseRequestId && (
                          <Link href={`/purchase/requests/${order.purchaseRequestId}`} className="block text-caption text-grey-400 hover:underline">来源申请</Link>
                        )}
                      </td>
                      <td className="py-3 px-3 text-body text-text-primary">
                        <p className="font-medium">{order.supplierName || '-'}</p>
                        {order.contactPerson && <p className="text-caption text-grey-400">{order.contactPerson} {order.contactPhone || ''}</p>}
                      </td>
                      <td className="py-3 px-3 text-body text-text-primary font-medium">¥{order.totalAmount?.toLocaleString() ?? '-'}</td>
                      <td className="py-3 px-3 text-body text-grey-500">{order.expectedDeliveryDate ? formatDate(order.expectedDeliveryDate, 'date') : '-'}</td>
                      {tenantCell(order.tenantId)}
                      <td className="py-3 px-3">
                        <span className={`inline-flex items-center px-2 py-0.5 rounded-full text-caption font-medium ${st.cls}`}>{st.label}</span>
                      </td>
                      <td className="py-3 px-3 text-body text-grey-500 text-sm">{order.createTime ? formatDate(order.createTime) : '-'}</td>
                      <td className="py-3 px-3">
                        <div className="flex items-center justify-center gap-1 flex-wrap">
                          {order.status === '0' && canReview && (
                            <>
                              <Tooltip content="审核通过（下发供应商）"><button
                                onClick={() => handleApprove(order.id)}
                                disabled={operating === order.id}
                                className="p-1.5 rounded-md text-grey-400 hover:text-success hover:bg-success-50 transition-colors"
                              >{operating === order.id ? <Loader2 size={15} className="animate-spin" /> : <CheckCircle2 size={15} />}</button></Tooltip>
                              <Tooltip content="驳回"><button
                                onClick={() => { setRejectTarget(order); setRejectRemark(''); setOpError(''); }}
                                className="p-1.5 rounded-md text-grey-400 hover:text-error hover:bg-error-50 transition-colors"
                              ><XCircle size={15} /></button></Tooltip>
                            </>
                          )}
                          {/* 仅已审核可进入执行中；部分/全部到货已是入库推进后的状态，不能再回退 */}
                          {order.status === '1' && canReview && (
                            <Tooltip content="确认执行"><button
                              onClick={() => handleConfirm(order.id)}
                              disabled={operating === order.id}
                              className="p-1.5 rounded-md text-grey-400 hover:text-info hover:bg-info-50 transition-colors"
                            >{operating === order.id ? <Loader2 size={15} className="animate-spin" /> : <PlayCircle size={15} />}</button></Tooltip>
                          )}
                          {/* 仅未进入到货流程的状态可取消；4 部分到货 / 5 全部到货已有入库数据，6/9 为终态 */}
                          {['0', '1', '3'].includes(order.status) && (canWrite || canReview) && (
                            <Tooltip content="取消订单"><button
                              onClick={() => { setCancelTarget(order); setCancelReason(''); setOpError(''); }}
                              className="p-1.5 rounded-md text-grey-400 hover:text-error hover:bg-error-50 transition-colors"
                            ><Ban size={15} /></button></Tooltip>
                          )}
                          <Tooltip content="查看详情"><Link href={`/purchase/orders/${order.id}`} className="p-1.5 rounded-md text-grey-400 hover:text-primary hover:bg-primary-50 transition-colors"><Eye size={15} /></Link></Tooltip>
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

      {/* 驳回 */}
      <Modal
        open={rejectTarget !== null}
        onClose={() => setRejectTarget(null)}
        title={`驳回订单 - ${rejectTarget?.orderNo || ''}`}
        width="max-w-sm"
        footer={<>
          <Button variant="outlined" title="取消" onClick={() => setRejectTarget(null)}>取消</Button>
          <Button variant="error" title="确认驳回" onClick={handleReject}>确认驳回</Button>
        </>}
      >
        <div className="space-y-3">
          <p className="text-body text-text-primary">驳回后订单回到「已驳回」状态，供应商端不可见。</p>
          <Input label="驳回原因" placeholder="请填写驳回原因" value={rejectRemark} onChange={e => setRejectRemark(e.target.value)} />
        </div>
      </Modal>

      {/* 取消 */}
      <Modal
        open={cancelTarget !== null}
        onClose={() => setCancelTarget(null)}
        title={`取消订单 - ${cancelTarget?.orderNo || ''}`}
        width="max-w-sm"
        footer={<>
          <Button variant="outlined" title="返回" onClick={() => setCancelTarget(null)}>返回</Button>
          <Button variant="error" title="确认取消" onClick={handleCancel}>确认取消</Button>
        </>}
      >
        <div className="space-y-3">
          <p className="text-body text-text-primary">确定要取消该订单吗？取消后不可恢复。</p>
          <Input label="取消原因" placeholder="请填写取消原因" value={cancelReason} onChange={e => setCancelReason(e.target.value)} />
        </div>
      </Modal>

      {/* 采购订单打印层：屏幕隐藏，window.print() 时按 A4 输出 */}
      {printDocs.length > 0 && (
        <PrintDoc>
          {printDocs.map((doc, idx) => (
            <div className="print-sheet" key={doc.id}>
              <PurchaseOrderPrintSheet order={doc} index={idx + 1} total={printDocs.length} />
            </div>
          ))}
        </PrintDoc>
      )}
    </div>
  );
}
