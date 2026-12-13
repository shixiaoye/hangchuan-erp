'use client';

import React, { useState, useEffect } from 'react';
import Link from 'next/link';
import { Card, CardContent } from '@/components/ui/Card';
import { Button } from '@/components/ui/Button';
import { Input } from '@/components/ui/Input';
import { Select } from '@/components/ui/Select';
import { Drawer } from '@/components/ui/Drawer';
import { Pagination } from '@/components/ui/Pagination';
import { warehouseApi, CheckRow, OrderStats, WarehouseRow } from '@/lib/api';
import { formatDate } from '@/lib/utils';
import { useListUrlSync } from '@/hooks/use-list-url-sync';
import { useTenant } from '@/hooks/use-tenant';
import { usePermission } from '@/hooks/usePermission';
import { Search, RotateCw, ClipboardList, ClipboardCheck, PackageCheck, Loader2, ScanLine } from 'lucide-react';

/** 盘点单状态（0待盘点 1盘点中 2待审核 3已完成 9已取消） */
const CHECK_STATUS: Record<string, { label: string; cls: string }> = {
  '0': { label: '待盘点', cls: 'bg-warning-50 text-warning' },
  '1': { label: '盘点中', cls: 'bg-info-50 text-info' },
  '2': { label: '待审核', cls: 'bg-primary-50 text-primary' },
  '3': { label: '已完成', cls: 'bg-success-50 text-success' },
  '9': { label: '已取消', cls: 'bg-grey-100 text-grey-600' },
};

const CHECK_TYPE: Record<string, string> = { '0': '全盘', '1': '抽盘', '2': '循环盘点' };

const statusOptions = [
  { label: '全部', value: '' },
  { label: '待盘点', value: '0' },
  { label: '盘点中', value: '1' },
  { label: '待审核', value: '2' },
  { label: '已完成', value: '3' },
  { label: '已取消', value: '9' },
];

export default function WarehouseChecksPage() {
  const [rows, setRows] = useState<CheckRow[]>([]);
  const [total, setTotal] = useState(0);
  const [loading, setLoading] = useState(false);
  const [pageNum, setPageNum] = useState(1);
  const [pageSize] = useState(10);
  const [keyword, setKeyword] = useState('');
  const [status, setStatus] = useState('');
  const [stats, setStats] = useState<OrderStats>({ pendingCount: 0, approvedCount: 0, doneCount: 0, total: 0 });
  const [refreshKey, setRefreshKey] = useState(0);

  // 租户：S 顶栏筛选 + 列表租户列
  const { isAdmin, selectedTenantId, tenantParams, TenantHeader, tenantCell } = useTenant();
  // 按钮权限：生成盘点单（审核在详情页，走 warehouse:check:review）
  const { can } = usePermission();
  const canWrite = can('warehouse:check:edit');
  // 查询条件与 URL 同步：跳详情/返回时保持分页筛选
  const { detailHref } = useListUrlSync('/warehouse/checks', { pageNum, keyword, status, setPageNum, setKeyword, setStatus });
  // 生成盘点单
  const [warehouses, setWarehouses] = useState<WarehouseRow[]>([]);
  const [genOpen, setGenOpen] = useState(false);
  const [genWhId, setGenWhId] = useState('');
  const [genCheckType, setGenCheckType] = useState('0');
  const [genChecker, setGenChecker] = useState('');
  const [genError, setGenError] = useState('');
  const [generating, setGenerating] = useState(false);

  useEffect(() => {
    let ignore = false;
    setLoading(true);
    (async () => {
      try {
        const params: Record<string, unknown> = { pageNum, pageSize };
        if (keyword) params.keyword = keyword;
        if (status) params.status = status;
        tenantParams(params);
        const res = await warehouseApi.checks.list(params);
        if (!ignore) {
          setRows(res.rows || []);
          setTotal(res.total || 0);
        }
      } catch { /* ignore */ } finally {
        if (!ignore) setLoading(false);
      }
    })();
    return () => { ignore = true; };
  }, [pageNum, pageSize, keyword, status, selectedTenantId, refreshKey]);

  useEffect(() => {
    warehouseApi.checks.stats(tenantParams({})).then(setStats).catch(() => {});
    warehouseApi.warehouses.list(tenantParams({})).then(res => setWarehouses(res || [])).catch(() => {});
  }, [selectedTenantId, refreshKey]);

  const handleSearch = () => { setPageNum(1); setRefreshKey(k => k + 1); };
  const handleReset = () => { setKeyword(''); setStatus(''); setPageNum(1); setRefreshKey(k => k + 1); };

  const handleGenerate = async () => {
    if (!genWhId) { setGenError('请选择盘点仓库'); return; }
    setGenerating(true);
    setGenError('');
    try {
      const res = await warehouseApi.checks.generate(Number(genWhId), genCheckType, genChecker);
      setGenOpen(false);
      setGenWhId('');
      setGenChecker('');
      setRefreshKey(k => k + 1);
      // 跳转到详情
      window.location.href = `/warehouse/checks/${res.id}`;
    } catch (err: unknown) {
      setGenError((err as { message?: string })?.message || '生成失败');
    } finally {
      setGenerating(false);
    }
  };

  const statCards = [
    { key: '', label: '盘点单总数', value: stats.total ?? 0, icon: ScanLine, bg: 'bg-primary-50', color: 'text-primary' },
    { key: '0', label: '待盘点', value: stats.pendingCount ?? 0, icon: ClipboardList, bg: 'bg-warning-50', color: 'text-warning' },
    { key: '2', label: '待审核', value: stats.approvedCount ?? 0, icon: ClipboardCheck, bg: 'bg-info-50', color: 'text-info' },
    { key: '3', label: '已完成', value: stats.doneCount ?? 0, icon: PackageCheck, bg: 'bg-success-50', color: 'text-success' },
  ];

  return (
    <div className="space-y-6 animate-fade-in">
      <div className="flex items-center justify-between">
        <div>
          <h2 className="text-h4 text-text-primary">库存盘点</h2>
          <p className="text-body text-grey-400 mt-1">按仓库生成盘点单，APP 端扫码盘点后此处审核，差异自动调整库存</p>
        </div>
        {canWrite && (
          <Button onClick={() => { setGenOpen(true); setGenError(''); }} title="按仓库生成盘点单"><ScanLine size={16} className="mr-1" />生成盘点单</Button>
        )}
      </div>

      {/* 统计卡 */}
      <div className="grid grid-cols-1 sm:grid-cols-2 xl:grid-cols-4 gap-6">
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
              <Input label="单号/仓库" placeholder="输入搜索" value={keyword} onChange={e => setKeyword(e.target.value)} onKeyDown={e => e.key === 'Enter' && handleSearch()} />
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
          <div className="overflow-x-auto">
            <table className="w-full">
              <thead>
                <tr className="border-b border-border-color">
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">盘点单号</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">类型</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">仓库</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">物料数</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">盘盈/盘亏</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">盘点人</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">状态</th>
                  {TenantHeader}
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">创建时间</th>
                  <th className="text-center py-3 px-3 text-caption font-medium text-grey-400 uppercase">操作</th>
                </tr>
              </thead>
              <tbody>
                {loading ? (
                  <tr><td colSpan={isAdmin ? 10 : 9} className="py-12 text-center text-body text-grey-400">加载中...</td></tr>
                ) : rows.length === 0 ? (
                  <tr><td colSpan={isAdmin ? 10 : 9} className="py-12 text-center text-body text-grey-400">暂无盘点单</td></tr>
                ) : rows.map(row => {
                  const st = CHECK_STATUS[row.status] || { label: row.status, cls: 'bg-grey-100 text-grey-600' };
                  return (
                    <tr key={row.id} className="border-b border-border-color hover:bg-hover-color transition-colors">
                      <td className="py-3 px-3">
                        <Link href={detailHref(row.id)} className="text-primary text-body hover:underline font-medium">{row.checkNo}</Link>
                      </td>
                      <td className="py-3 px-3 text-body text-grey-600">{CHECK_TYPE[row.checkType] || row.checkType}</td>
                      <td className="py-3 px-3 text-body text-grey-500">{row.whName || '-'}</td>
                      <td className="py-3 px-3 text-body text-text-primary">{row.materialTypes ?? row.totalItems ?? '-'}</td>
                      <td className="py-3 px-3">
                        <span className="text-body text-success">{row.profitItems ? `+${row.profitItems}` : '-'}</span>
                        <span className="text-body text-error ml-2">{row.lossItems ? `-${row.lossItems}` : ''}</span>
                      </td>
                      <td className="py-3 px-3 text-body text-grey-500">{row.checkerName || '-'}</td>
                      <td className="py-3 px-3">
                        <span className={`inline-flex items-center px-2 py-0.5 rounded-full text-caption font-medium ${st.cls}`}>{st.label}</span>
                      </td>
                      {tenantCell(row.tenantId)}
                      <td className="py-3 px-3 text-body text-grey-500 text-sm">{row.createTime ? formatDate(row.createTime, 'date') : '-'}</td>
                      <td className="py-3 px-3">
                        <div className="flex items-center justify-center">
                          <Link href={detailHref(row.id)}><Button size="sm" variant="text" title="查看详情">详情</Button></Link>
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

      {/* 生成盘点单抽屉 */}
      <Drawer
        open={genOpen}
        onClose={() => !generating && setGenOpen(false)}
        title="生成盘点单"
        width="max-w-md"
        footer={<>
          <Button variant="outlined" title="取消" onClick={() => setGenOpen(false)} disabled={generating}>取消</Button>
          <Button title="生成" onClick={handleGenerate} disabled={generating || !genWhId}>
            {generating && <Loader2 size={16} className="mr-1 animate-spin" />}生成盘点单
          </Button>
        </>}
      >
        <div className="space-y-4">
          <Select
            label="盘点仓库"
            value={genWhId}
            options={[{ label: '请选择仓库', value: '' }, ...warehouses.map(w => ({ label: w.whName, value: String(w.id) }))]}
            onChange={setGenWhId}
          />
          <Select
            label="盘点方式"
            value={genCheckType}
            options={[{ label: '全盘（全部物料）', value: '0' }, { label: '抽盘', value: '1' }, { label: '循环盘点', value: '2' }]}
            onChange={setGenCheckType}
          />
          <Input label="盘点人" placeholder="盘点人姓名（可选）" value={genChecker} onChange={e => setGenChecker(e.target.value)} />
          {genError && <div className="px-3 py-2 rounded-md bg-error-50 text-error text-body">{genError}</div>}
        </div>
      </Drawer>
    </div>
  );
}
