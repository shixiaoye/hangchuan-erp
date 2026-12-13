'use client';

import React, { useState, useEffect } from 'react';
import Link from 'next/link';
import { Card, CardContent } from '@/components/ui/Card';
import { Button } from '@/components/ui/Button';
import { Input } from '@/components/ui/Input';
import { Select } from '@/components/ui/Select';
import { Checkbox } from '@/components/ui/Checkbox';
import { Modal } from '@/components/ui/Modal';
import { Pagination } from '@/components/ui/Pagination';
import { warehouseApi, ShippingRow, OrderStats } from '@/lib/api';
import { ShippingPrintSheet } from '@/components/warehouse/ShippingPrintSheet';
import { PrintDoc } from '@/components/PrintDoc';
import { formatDate } from '@/lib/utils';
import { useListUrlSync } from '@/hooks/use-list-url-sync';
import { useTenant } from '@/hooks/use-tenant';
import { usePermission } from '@/hooks/usePermission';
import { Search, RotateCw, Truck, Clock, CheckCircle2, Loader2, XCircle, PackagePlus, Printer } from 'lucide-react';

/** 发货单状态（0待发货 1已发货 9已取消） */
const SHIPPING_STATUS: Record<string, { label: string; cls: string }> = {
  '0': { label: '待发货', cls: 'bg-warning-50 text-warning' },
  '1': { label: '已发货', cls: 'bg-success-50 text-success' },
  '9': { label: '已取消', cls: 'bg-grey-100 text-grey-600' },
};

const statusOptions = [
  { label: '全部', value: '' },
  { label: '待发货', value: '0' },
  { label: '已发货', value: '1' },
  { label: '已取消', value: '9' },
];

export default function WarehouseShippingPage() {
  const [rows, setRows] = useState<ShippingRow[]>([]);
  const [total, setTotal] = useState(0);
  const [loading, setLoading] = useState(false);
  const [pageNum, setPageNum] = useState(1);
  const [pageSize] = useState(10);
  const [keyword, setKeyword] = useState('');
  const [status, setStatus] = useState('');
  const [stats, setStats] = useState<OrderStats>({ total: 0, pendingCount: 0, doneCount: 0, approvedCount: 0 });
  const [refreshKey, setRefreshKey] = useState(0);

  const { isAdmin, selectedTenantId, tenantParams, TenantHeader, tenantCell } = useTenant();
  // 按钮权限：建单与确认发货分开（确认发货是发货主管的动作）
  const { can } = usePermission();
  const canWrite = can('warehouse:shipping:edit');
  const canConfirm = can('warehouse:shipping:confirm');
  const { detailHref } = useListUrlSync('/warehouse/shipping', { pageNum, keyword, status, setPageNum, setKeyword, setStatus });
  const [actionRow, setActionRow] = useState<ShippingRow | null>(null);
  const [actionType, setActionType] = useState<'confirm' | 'cancel' | null>(null);
  const [remark, setRemark] = useState('');
  const [submitting, setSubmitting] = useState(false);
  const [error, setError] = useState('');
  // 勾选打印：只打印选中的发货单（一张一页），不按订单整单打印
  const [printRows, setPrintRows] = useState<ShippingRow[]>([]);
  const [selectedIds, setSelectedIds] = useState<number[]>([]);
  const [printing, setPrinting] = useState(false);

  useEffect(() => {
    let ignore = false;
    setLoading(true);
    (async () => {
      try {
        const params: Record<string, unknown> = { pageNum, pageSize };
        if (keyword) params.keyword = keyword;
        if (status) params.status = status;
        tenantParams(params);
        const res = await warehouseApi.shippings.list(params);
        if (!ignore) {
          setRows(res.rows || []);
          setTotal(res.total || 0);
          // 翻页/筛选/刷新后清空勾选，避免打印到当前页以外的单
          setSelectedIds([]);
        }
      } catch { /* ignore */ } finally {
        if (!ignore) setLoading(false);
      }
    })();
    return () => { ignore = true; };
  }, [pageNum, pageSize, keyword, status, selectedTenantId, refreshKey]);

  useEffect(() => {
    warehouseApi.shippings.stats(tenantParams({})).then(setStats).catch(() => {});
  }, [selectedTenantId, refreshKey]);

  // 打印层渲染完成后再调起打印窗口，避免打印到空内容
  useEffect(() => {
    if (!printRows.length) return;
    const timer = setTimeout(() => window.print(), 120);
    return () => clearTimeout(timer);
  }, [printRows]);

  // 关闭打印窗口后清理打印层，避免下一次打印重复输出
  useEffect(() => {
    const clear = () => setPrintRows([]);
    window.addEventListener('afterprint', clear);
    return () => window.removeEventListener('afterprint', clear);
  }, []);

  const handleSearch = () => { setPageNum(1); setRefreshKey(k => k + 1); };
  const handleReset = () => { setKeyword(''); setStatus(''); setPageNum(1); setRefreshKey(k => k + 1); };

  const allSelected = rows.length > 0 && rows.every(r => selectedIds.includes(r.id));

  const toggleSelectAll = (checked: boolean) => {
    setSelectedIds(checked ? rows.map(r => r.id) : []);
  };

  const toggleSelect = (id: number) => {
    setSelectedIds(prev => prev.includes(id) ? prev.filter(x => x !== id) : [...prev, id]);
  };

  // 只打印勾选的发货单：列表接口不带明细，按当前展示顺序逐张取详情后渲染 A4 打印层
  const handlePrintSelected = async () => {
    if (!selectedIds.length || printing) return;
    setPrinting(true);
    try {
      const ids = rows.filter(r => selectedIds.includes(r.id)).map(r => r.id);
      const list = await Promise.all(ids.map(id => warehouseApi.shippings.get(id)));
      if (!list.length) return;
      setPrintRows(list);
    } catch (err) {
      alert((err as { message?: string })?.message || '获取发货单失败');
    } finally {
      setPrinting(false);
    }
  };

  const openAction = (row: ShippingRow, type: 'confirm' | 'cancel') => {
    setActionRow(row);
    setActionType(type);
    setRemark('');
    setError('');
  };

  const handleAction = async () => {
    if (!actionRow) return;
    setSubmitting(true);
    setError('');
    try {
      if (actionType === 'confirm') await warehouseApi.shippings.confirm(actionRow.id);
      else await warehouseApi.shippings.cancel(actionRow.id, remark);
      setActionRow(null);
      setRefreshKey(k => k + 1);
    } catch (err: unknown) {
      setError((err as { message?: string })?.message || '操作失败');
    } finally {
      setSubmitting(false);
    }
  };

  const statCards = [
    { key: '', label: '发货单总数', value: stats.total ?? 0, icon: Truck, bg: 'bg-primary-50', color: 'text-primary' },
    { key: '0', label: '待发货', value: stats.pendingCount ?? 0, icon: Clock, bg: 'bg-warning-50', color: 'text-warning' },
    { key: '1', label: '已发货', value: stats.doneCount ?? 0, icon: CheckCircle2, bg: 'bg-success-50', color: 'text-success' },
  ];

  // 按生产订单分组：一组 = 一张订单及其名下多张发货单。
  // 不再用 rowSpan 纵向合并（订单跨度大时会出现大片空洞），改为浅色分组标题行 + 发货单子行。
  // 后端已按 production_order_id 分组排序，保证同订单的行相邻。
  const orderGroups = React.useMemo(() => {
    type Group = {
      key: string;
      orderId: number;
      orderNo?: string;
      projectName?: string;
      customerName?: string;
      rows: ShippingRow[];
    };
    const groups: Group[] = [];
    rows.forEach(row => {
      const key = row.productionOrderId ? `order-${row.productionOrderId}` : `row-${row.id}`;
      const last = groups[groups.length - 1];
      if (last && last.key === key) {
        last.rows.push(row);
      } else {
        groups.push({
          key,
          orderId: row.productionOrderId ?? 0,
          orderNo: row.productionOrderNo,
          projectName: row.projectName,
          customerName: row.customerName,
          rows: [row],
        });
      }
    });
    return groups;
  }, [rows]);

  const renderShippingRow = (row: ShippingRow) => {
    const st = SHIPPING_STATUS[row.status] || { label: row.status, cls: 'bg-grey-100 text-grey-600' };
    return (
      <tr key={row.id} className="border-b border-border-color hover:bg-hover-color transition-colors">
        <td className="py-3 pl-3 pr-0">
          <Checkbox checked={selectedIds.includes(row.id)} onChange={() => toggleSelect(row.id)} />
        </td>
        <td className="py-3 pl-4 pr-3">
          <div className="flex items-center gap-2">
            <span className="h-3.5 w-0.5 rounded-full bg-primary-100" />
            <Link href={detailHref(row.id)} className="text-primary text-body hover:underline font-medium">{row.shippingNo}</Link>
          </div>
        </td>
        <td className="py-3 px-3 text-body text-grey-500">{row.licensePlate || '-'}<span className="text-grey-400">{row.driverName ? ` · ${row.driverName}` : ''}</span></td>
        <td className="py-3 px-3 text-body text-text-primary">{row.totalQuantity ?? '-'} 件<span className="text-grey-400"> / {(row.totalWeightTon ?? 0).toFixed(2)} 吨</span></td>
        <td className="py-3 px-3">
          <span className={`inline-flex items-center px-2 py-0.5 rounded-full text-caption font-medium ${st.cls}`}>{st.label}</span>
        </td>
        {tenantCell(row.tenantId)}
        <td className="py-3 px-3 text-body text-grey-500 text-sm">{row.createTime ? formatDate(row.createTime, 'date') : '-'}</td>
        <td className="py-3 px-3">
          <div className="flex items-center justify-center gap-1">
            {row.status === '0' && canConfirm && (
              <>
                <Button size="sm" variant="success" title="确认发货" onClick={() => openAction(row, 'confirm')}><CheckCircle2 size={14} className="mr-1" />确认发货</Button>
                <Button size="sm" variant="outlined" title="取消" onClick={() => openAction(row, 'cancel')}><XCircle size={14} className="mr-1" />取消</Button>
              </>
            )}
            <Link href={detailHref(row.id)}><Button size="sm" variant="text" title="查看详情/打印">详情</Button></Link>
          </div>
        </td>
      </tr>
    );
  };

  return (
    <>
      <div className="space-y-6 animate-fade-in print:hidden">
      <div className="flex items-center justify-between">
        <div>
          <h2 className="text-h4 text-text-primary">发货单</h2>
          <p className="text-body text-grey-400 mt-1">发货人员按构件登记车辆发货，PC 端同步展示并支持打印</p>
        </div>
        <div className="flex items-center gap-2">
          {canWrite && (
            <Link href="/warehouse/shipping/create">
              <Button title="选订单按构件新建发货单"><PackagePlus size={16} className="mr-1" />新建发货单</Button>
            </Link>
          )}
        </div>
      </div>

      {/* 统计卡 */}
      <div className="grid grid-cols-1 sm:grid-cols-2 xl:grid-cols-3 gap-6">
        {statCards.map(item => {
          const Icon = item.icon;
          return (
            <Card key={item.key || 'all'} bordered={false} className="!shadow-none">
              <div className="flex items-center gap-4">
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
              <Input label="单号/订单号/车牌/客户" placeholder="输入搜索" value={keyword} onChange={e => setKeyword(e.target.value)} onKeyDown={e => e.key === 'Enter' && handleSearch()} />
            </div>
            <div className="w-36">
              <Select label="状态" value={status} options={statusOptions} onChange={setStatus} />
            </div>
            <div className="flex gap-2">
              <Button variant="outlined" onClick={handleSearch} title="搜索"><Search size={16} className="mr-1" />搜索</Button>
              <Button variant="text" onClick={handleReset} title="重置"><RotateCw size={16} className="mr-1" />重置</Button>
            </div>
          </div>
        </CardContent>
      </Card>

      {/* 列表 */}
      <Card>
        <CardContent>
          <div className="mb-3 flex flex-wrap items-center justify-between gap-3">
            <p className="text-caption text-grey-400">勾选需要打印的发货单，可一次打印多张（每张单独一页）</p>
            <div className="flex items-center gap-2">
              {selectedIds.length > 0 && <span className="text-caption text-grey-400">已选 {selectedIds.length} 张</span>}
              <Button size="sm" variant="outlined" disabled={!selectedIds.length} loading={printing} onClick={handlePrintSelected} title="打印勾选的发货单">
                {!printing && <Printer size={14} className="mr-1" />}打印选中
              </Button>
            </div>
          </div>
          <div className="overflow-x-auto">
            <table className="w-full">
              <thead>
                <tr className="border-b border-border-color">
                  <th className="w-10 py-3 pl-3 pr-0">
                    <Checkbox checked={allSelected} onChange={toggleSelectAll} disabled={rows.length === 0} />
                  </th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">发货单号</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">车辆</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">件数/重量</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">状态</th>
                  {TenantHeader}
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">创建时间</th>
                  <th className="text-center py-3 px-3 text-caption font-medium text-grey-400 uppercase">操作</th>
                </tr>
              </thead>
              <tbody>
                {loading ? (
                  <tr><td colSpan={isAdmin ? 8 : 7} className="py-12 text-center text-body text-grey-400">加载中...</td></tr>
                ) : rows.length === 0 ? (
                  <tr><td colSpan={isAdmin ? 8 : 7} className="py-12 text-center text-body text-grey-400">暂无发货单</td></tr>
                ) : orderGroups.map(group => (
                  group.orderId > 0 ? (
                    <React.Fragment key={group.key}>
                      {/* 订单分组标题：订单/项目/客户只在这里出现一次 */}
                      <tr className="border-b border-border-color bg-grey-100/70">
                        <td colSpan={isAdmin ? 8 : 7} className="py-2.5 px-3">
                          <div className="flex flex-wrap items-center gap-x-3 gap-y-0.5">
                            <span className="flex items-center gap-2 text-body font-semibold text-text-primary">
                              <span className="h-3.5 w-1 rounded-full bg-primary" />
                              {group.orderNo || '-'}
                            </span>
                            {group.projectName && <span className="text-body text-grey-500">{group.projectName}</span>}
                            {group.customerName && <span className="text-caption text-grey-400">{group.customerName}</span>}
                          </div>
                        </td>
                      </tr>
                      {group.rows.map(renderShippingRow)}
                    </React.Fragment>
                  ) : (
                    <React.Fragment key={group.key}>{group.rows.map(renderShippingRow)}</React.Fragment>
                  )
                ))}
              </tbody>
            </table>
          </div>
          <Pagination current={pageNum} pageSize={pageSize} total={total} onChange={setPageNum} />
        </CardContent>
      </Card>

      {/* 确认发货/取消 */}
      <Modal
        open={actionRow !== null}
        onClose={() => !submitting && setActionRow(null)}
        title={{ confirm: '确认发货', cancel: '取消发货单' }[actionType || 'confirm']}
        width="max-w-md"
        footer={<>
          <Button variant="outlined" title="取消" onClick={() => setActionRow(null)} disabled={submitting}>取消</Button>
          <Button title="确定" onClick={handleAction} disabled={submitting} variant={actionType === 'cancel' ? 'error' : 'success'}>
            {submitting && <Loader2 size={16} className="mr-1 animate-spin" />}确定
          </Button>
        </>}
      >
        <div className="space-y-3">
          <p className="text-body text-text-primary">
            {actionType === 'confirm' && '确认后将记录发货人与发货时间，完成本次装车发货？'}
            {actionType === 'cancel' && '取消后该发货单作废？'}
          </p>
          {actionRow && (
            <p className="text-body text-grey-500">发货单 <span className="text-primary font-medium">{actionRow.shippingNo}</span> · {actionRow.licensePlate || '未填车牌'}</p>
          )}
          {actionType === 'cancel' && <Input label="取消原因" placeholder="填写取消原因（可选）" value={remark} onChange={e => setRemark(e.target.value)} />}
          {error && <div className="px-3 py-2 rounded-md bg-error-50 text-error text-body">{error}</div>}
        </div>
      </Modal>
      </div>

      {/* 勾选打印：Portal 到 body，一张发货单一个 .print-sheet，每张另起一页 */}
      {printRows.length > 0 && (
        <PrintDoc>
          {printRows.map((row, idx) => (
            <div className="print-sheet" key={row.id}>
              <ShippingPrintSheet row={row} index={idx + 1} total={printRows.length} />
            </div>
          ))}
        </PrintDoc>
      )}
    </>
  );
}
