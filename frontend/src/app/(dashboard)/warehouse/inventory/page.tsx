'use client';

import React, { useState, useEffect } from 'react';
import Link from 'next/link';
import { Card, CardContent } from '@/components/ui/Card';
import { Button } from '@/components/ui/Button';
import { Input } from '@/components/ui/Input';
import { Select } from '@/components/ui/Select';
import { Pagination } from '@/components/ui/Pagination';
import { warehouseApi, InventoryRow, StockRecordRow, InventoryStats, WarehouseRow } from '@/lib/api';
import { formatDate } from '@/lib/utils';
import { useTenant } from '@/hooks/use-tenant';
import { Search, RotateCw, Boxes, Layers, AlertTriangle, ArrowDownToLine, ArrowUpFromLine } from 'lucide-react';

/** 库存状态：低于最低库存=预警 */
const recordTypeOptions = [
  { label: '全部记录', value: '' },
  { label: '入库', value: '1' },
  { label: '出库', value: '2' },
];

export default function WarehouseInventoryPage() {
  const [tab, setTab] = useState<'stock' | 'records'>('stock');
  // 库存
  const [rows, setRows] = useState<InventoryRow[]>([]);
  const [total, setTotal] = useState(0);
  const [loading, setLoading] = useState(false);
  const [pageNum, setPageNum] = useState(1);
  const [pageSize] = useState(10);
  const [keyword, setKeyword] = useState('');
  const [whId, setWhId] = useState('');
  const [stats, setStats] = useState<InventoryStats>({ materialCount: 0, totalQuantity: 0, warningCount: 0 });
  const [warnings, setWarnings] = useState<InventoryRow[]>([]);
  // 记录
  const [records, setRecords] = useState<StockRecordRow[]>([]);
  const [recordTotal, setRecordTotal] = useState(0);
  const [recordPage, setRecordPage] = useState(1);
  const [recordType, setRecordType] = useState('');
  const [recordLoading, setRecordLoading] = useState(false);
  const [warehouses, setWarehouses] = useState<WarehouseRow[]>([]);
  const [refreshKey, setRefreshKey] = useState(0);
  // 租户：S 顶栏筛选 + 列表租户列
  const { isAdmin, selectedTenantId, tenantParams, TenantHeader, tenantCell } = useTenant();

  /** 加载仓库下拉 */
  useEffect(() => {
    warehouseApi.warehouses.list(tenantParams({})).then(res => setWarehouses(res || [])).catch(() => {});
  }, [selectedTenantId]);

  /** 库存列表 */
  useEffect(() => {
    setLoading(true);
    (async () => {
      try {
        const params: Record<string, unknown> = { pageNum, pageSize };
        if (keyword) params.keyword = keyword;
        if (whId) params.whId = whId;
        tenantParams(params);
        const res = await warehouseApi.inventory.list(params);
        setRows(res.rows || []);
        setTotal(res.total || 0);
      } catch { /* ignore */ } finally {
        setLoading(false);
      }
    })();
  }, [pageNum, pageSize, keyword, whId, selectedTenantId, refreshKey, tab]);

  /** 出入库记录 */
  useEffect(() => {
    if (tab !== 'records') return;
    setRecordLoading(true);
    (async () => {
      try {
        const params: Record<string, unknown> = { pageNum: recordPage, pageSize };
        if (recordType) params.recordType = recordType;
        if (keyword) params.keyword = keyword;
        tenantParams(params);
        const res = await warehouseApi.inventory.records(params);
        setRecords(res.rows || []);
        setRecordTotal(res.total || 0);
      } catch { /* ignore */ } finally {
        setRecordLoading(false);
      }
    })();
  }, [tab, recordPage, pageSize, recordType, keyword, selectedTenantId, refreshKey]);

  /** 统计 + 预警 */
  useEffect(() => {
    warehouseApi.inventory.stats(tenantParams({})).then(setStats).catch(() => {});
    warehouseApi.inventory.warning(tenantParams({ threshold: 10 })).then(setWarnings).catch(() => {});
  }, [selectedTenantId, refreshKey]);

  const handleSearch = () => { setPageNum(1); setRecordPage(1); setRefreshKey(k => k + 1); };
  const handleReset = () => { setKeyword(''); setWhId(''); setRecordType(''); setPageNum(1); setRecordPage(1); setRefreshKey(k => k + 1); };

  const statCards = [
    { label: '物料种类', value: stats.materialCount ?? 0, icon: Boxes, bg: 'bg-primary-50', color: 'text-primary' },
    { label: '库存总量', value: stats.totalQuantity ?? 0, icon: Layers, bg: 'bg-info-50', color: 'text-info' },
    { label: '库存预警', value: stats.warningCount ?? 0, icon: AlertTriangle, bg: 'bg-warning-50', color: 'text-warning' },
    { label: '今日入库', value: 0, icon: ArrowDownToLine, bg: 'bg-success-50', color: 'text-success' },
  ];

  return (
    <div className="space-y-6 animate-fade-in">
      <div className="flex items-center justify-between">
        <div>
          <h2 className="text-h4 text-text-primary">库存总览</h2>
          <p className="text-body text-grey-400 mt-1">全仓库存与出入库流水，联动采购到货入库、生产领料出库</p>
        </div>
        <div className="flex gap-2">
          <Link href="/warehouse/submits"><Button variant="outlined" title="处理供应商送货单">送货单</Button></Link>
          <Link href="/warehouse/checks"><Button variant="outlined" title="库存盘点">盘点</Button></Link>
        </div>
      </div>

      {/* 统计卡 */}
      <div className="grid grid-cols-1 sm:grid-cols-2 xl:grid-cols-4 gap-6">
        {statCards.map(item => {
          const Icon = item.icon;
          return (
            <Card key={item.label} bordered={false}>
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

      {/* Tab 切换 */}
      <div className="flex items-center justify-between">
        <div className="inline-flex rounded-lg bg-grey-100 p-1">
          {([['stock', '库存列表'], ['records', '出入库记录']] as const).map(([key, label]) => (
            <button
              key={key}
              onClick={() => { setTab(key); setPageNum(1); setRecordPage(1); }}
              className={`px-4 py-1.5 rounded-md text-body transition-colors ${tab === key ? 'bg-white text-primary shadow-sm font-medium' : 'text-grey-500 hover:text-text-primary'}`}
            >
              {label}
            </button>
          ))}
        </div>
        {/* 预警 */}
        {tab === 'stock' && warnings.length > 0 && (
          <div className="flex items-center gap-2 text-body text-warning">
            <AlertTriangle size={16} />
            {warnings.length} 项物料低于最低库存
          </div>
        )}
      </div>

      {/* 搜索区 */}
      <Card>
        <CardContent>
          <div className="flex flex-wrap items-end gap-4">
            <div className="w-64">
              <Input label="物料名称/编码" placeholder="输入搜索" value={keyword} onChange={e => setKeyword(e.target.value)} onKeyDown={e => e.key === 'Enter' && handleSearch()} />
            </div>
            {tab === 'stock' && (
              <div className="w-48">
                <Select
                  label="仓库"
                  value={whId}
                  options={[{ label: '全部仓库', value: '' }, ...warehouses.map(w => ({ label: w.whName, value: String(w.id) }))]}
                  onChange={setWhId}
                />
              </div>
            )}
            {tab === 'records' && (
              <div className="w-36">
                <Select label="类型" value={recordType} options={recordTypeOptions} onChange={setRecordType} />
              </div>
            )}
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
          {tab === 'stock' ? (
            <>
              <div className="overflow-x-auto">
                <table className="w-full">
                  <thead>
                    <tr className="border-b border-border-color">
                      <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">物料</th>
                      <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">仓库</th>
                      <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">库存</th>
                      <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">可用/锁定</th>
                      <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">最近入库</th>
                      <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">最近出库</th>
                      {TenantHeader}
                    </tr>
                  </thead>
                  <tbody>
                    {loading ? (
                      <tr><td colSpan={isAdmin ? 7 : 6} className="py-12 text-center text-body text-grey-400">加载中...</td></tr>
                    ) : rows.length === 0 ? (
                      <tr><td colSpan={isAdmin ? 7 : 6} className="py-12 text-center text-body text-grey-400">暂无库存数据</td></tr>
                    ) : rows.map(row => {
                      const warn = row.minStock && row.quantity < row.minStock;
                      return (
                        <tr key={row.id} className="border-b border-border-color hover:bg-hover-color transition-colors">
                          <td className="py-3 px-3 text-body text-text-primary">
                            <p className="font-medium">{row.materialName || '-'}</p>
                            <p className="text-caption text-grey-400">{row.materialNo}{row.spec ? ` · ${row.spec}` : ''}</p>
                          </td>
                          <td className="py-3 px-3 text-body text-grey-500">{row.whName || '-'}</td>
                          <td className="py-3 px-3">
                            <p className={`text-body font-medium ${warn ? 'text-warning' : 'text-text-primary'}`}>
                              {row.quantity} <span className="text-caption text-grey-400">{row.unit || ''}</span>
                            </p>
                            {warn && <p className="text-caption text-warning">低于最低库存</p>}
                          </td>
                          <td className="py-3 px-3 text-body text-grey-500">{row.availableQuantity ?? '-'} / {row.lockedQuantity ?? 0}</td>
                          <td className="py-3 px-3 text-body text-grey-500 text-sm">{row.lastInboundTime ? formatDate(row.lastInboundTime, 'date') : '-'}</td>
                          <td className="py-3 px-3 text-body text-grey-500 text-sm">{row.lastOutboundTime ? formatDate(row.lastOutboundTime, 'date') : '-'}</td>
                          {tenantCell(row.tenantId)}
                        </tr>
                      );
                    })}
                  </tbody>
                </table>
              </div>
              <Pagination current={pageNum} pageSize={pageSize} total={total} onChange={setPageNum} />
            </>
          ) : (
            <>
              <div className="overflow-x-auto">
                <table className="w-full">
                  <thead>
                    <tr className="border-b border-border-color">
                      <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">类型</th>
                      <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">物料</th>
                      <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">仓库</th>
                      <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">数量</th>
                      <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">来源单据</th>
                      <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">时间</th>
                      {TenantHeader}
                    </tr>
                  </thead>
                  <tbody>
                    {recordLoading ? (
                      <tr><td colSpan={isAdmin ? 7 : 6} className="py-12 text-center text-body text-grey-400">加载中...</td></tr>
                    ) : records.length === 0 ? (
                      <tr><td colSpan={isAdmin ? 7 : 6} className="py-12 text-center text-body text-grey-400">暂无出入库记录</td></tr>
                    ) : records.map(row => (
                      <tr key={row.id} className="border-b border-border-color hover:bg-hover-color transition-colors">
                        <td className="py-3 px-3">
                          {row.recordType === '1' ? (
                            <span className="inline-flex items-center gap-1 px-2 py-0.5 rounded-full text-caption font-medium bg-success-50 text-success"><ArrowDownToLine size={12} />入库</span>
                          ) : (
                            <span className="inline-flex items-center gap-1 px-2 py-0.5 rounded-full text-caption font-medium bg-warning-50 text-warning"><ArrowUpFromLine size={12} />出库</span>
                          )}
                        </td>
                        <td className="py-3 px-3 text-body text-text-primary">
                          <p className="font-medium">{row.materialName || '-'}</p>
                          <p className="text-caption text-grey-400">{row.materialNo}</p>
                        </td>
                        <td className="py-3 px-3 text-body text-grey-500">{row.whName || '-'}</td>
                        <td className="py-3 px-3 text-body text-text-primary">{row.quantity} <span className="text-caption text-grey-400">{row.unit || ''}</span></td>
                        <td className="py-3 px-3 text-body text-grey-500">{row.sourceNo || '-'}</td>
                        <td className="py-3 px-3 text-body text-grey-500 text-sm">{row.createTime ? formatDate(row.createTime, 'date') : '-'}</td>
                        {tenantCell(row.tenantId)}
                      </tr>
                    ))}
                  </tbody>
                </table>
              </div>
              <Pagination current={recordPage} pageSize={pageSize} total={recordTotal} onChange={setRecordPage} />
            </>
          )}
        </CardContent>
      </Card>
    </div>
  );
}
