'use client';

import React, { useState, useEffect } from 'react';
import Link from 'next/link';
import { Card, CardContent } from '@/components/ui/Card';
import { Button } from '@/components/ui/Button';
import { Input } from '@/components/ui/Input';
import { Select } from '@/components/ui/Select';
import { Pagination } from '@/components/ui/Pagination';
import { businessApi, FollowUpRow } from '@/lib/api';
import { formatDate } from '@/lib/utils';
import { useTenant } from '@/hooks/use-tenant';
import { Search, RotateCw, MessageSquareText, Clock, Target, CheckCircle2, X } from 'lucide-react';

/** 跟进状态（1=初步接触 2=待跟进 3=跟进中 4=意向客户 5=失败 6=完成跟进） */
const FOLLOW_STATUS: Record<string, { label: string; cls: string }> = {
  '1': { label: '初步接触', cls: 'bg-info-50 text-info' },
  '2': { label: '待跟进', cls: 'bg-warning-50 text-warning' },
  '3': { label: '跟进中', cls: 'bg-primary-50 text-primary' },
  '4': { label: '意向客户', cls: 'bg-purple-50 text-purple' },
  '5': { label: '失败', cls: 'bg-danger-50 text-danger' },
  '6': { label: '完成跟进', cls: 'bg-success-50 text-success' },
};

const statusOptions = [
  { label: '全部状态', value: '' },
  { label: '初步接触', value: '1' },
  { label: '待跟进', value: '2' },
  { label: '跟进中', value: '3' },
  { label: '意向客户', value: '4' },
  { label: '失败', value: '5' },
  { label: '完成跟进', value: '6' },
];

export default function BusinessFollowUpsPage() {
  const [focusId, setFocusId] = useState(0);

  const [rows, setRows] = useState<FollowUpRow[]>([]);
  const [total, setTotal] = useState(0);
  const [loading, setLoading] = useState(false);
  const [pageNum, setPageNum] = useState(1);
  const [pageSize] = useState(10);
  const [keyword, setKeyword] = useState('');
  const [status, setStatus] = useState('');
  const [refreshKey, setRefreshKey] = useState(0);
  const [todayCount, setTodayCount] = useState(0);
  const [statusCount, setStatusCount] = useState<Record<string, number>>({});
  const [detail, setDetail] = useState<FollowUpRow | null>(null);
  const [detailLoading, setDetailLoading] = useState(false);
  // 租户：S 顶栏筛选 + 列表租户列
  const { isAdmin, selectedTenantId, tenantParams, TenantHeader, tenantCell } = useTenant();

  useEffect(() => {
    let ignore = false;
    setLoading(true);
    (async () => {
      try {
        const params: Record<string, unknown> = { pageNum, pageSize };
        if (keyword) params.keyword = keyword;
        if (status) params.status = status;
        tenantParams(params);
        const res = await businessApi.followUps(params);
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
    businessApi.todayFollowUps(tenantParams({})).then(res => setTodayCount(res?.length ?? 0)).catch(() => {});
    businessApi.followUpStatusCount(tenantParams({})).then(res => setStatusCount(res || {})).catch(() => {});
  }, [selectedTenantId, refreshKey]);

  // 从 URL 恢复查询条件（列表 → 详情 → 返回时保持分页/筛选）
  useEffect(() => {
    const sp = new URLSearchParams(window.location.search);
    const p = Number(sp.get('page')) || 1;
    if (p > 1) setPageNum(p);
    if (sp.get('keyword')) setKeyword(sp.get('keyword')!);
    if (sp.get('status')) setStatus(sp.get('status')!);
    setFocusId(Number(sp.get('id')) || 0);
  }, []);

  // 查询条件同步到 URL（replaceState 不触发路由刷新）
  useEffect(() => {
    const sp = new URLSearchParams();
    if (pageNum > 1) sp.set('page', String(pageNum));
    if (keyword) sp.set('keyword', keyword);
    if (status) sp.set('status', status);
    const qs = sp.toString();
    window.history.replaceState(null, '', '/business/followups' + (qs ? `?${qs}` : ''));
  }, [pageNum, keyword, status]);

  useEffect(() => {
    if (!focusId) return;
    setDetailLoading(true);
    businessApi.followUp(focusId).then(d => setDetail(d)).catch(() => {}).finally(() => setDetailLoading(false));
  }, [focusId]);

  const handleSearch = () => { setPageNum(1); setRefreshKey(k => k + 1); };
  const handleReset = () => { setKeyword(''); setStatus(''); setPageNum(1); setRefreshKey(k => k + 1); };

  // 详情页链接：携带当前分页/筛选条件，返回时可恢复
  const detailHref = (id: number) =>
    `/business/followups/${id}?page=${pageNum}${keyword ? `&keyword=${encodeURIComponent(keyword)}` : ''}${status ? `&status=${status}` : ''}`;

  const statCards = [
    { key: '', label: '跟进总数', value: statusCount.total ?? 0, icon: MessageSquareText, bg: 'bg-primary-50', color: 'text-primary' },
    { key: '2', label: '待跟进', value: statusCount.followUp ?? 0, icon: Clock, bg: 'bg-warning-50', color: 'text-warning' },
    { key: '4', label: '意向客户', value: statusCount.intention ?? 0, icon: Target, bg: 'bg-purple-50', color: 'text-purple' },
    { key: '6', label: '完成跟进', value: statusCount.success ?? 0, icon: CheckCircle2, bg: 'bg-success-50', color: 'text-success' },
  ];

  return (
    <div className="space-y-6 animate-fade-in">
      <div className="flex items-center justify-between">
        <div>
          <h2 className="text-h4 text-text-primary">客户跟进</h2>
          <p className="text-body text-grey-400 mt-1">业务员 APP 端跟进记录集中查看，按状态驱动报价 → 合同 → 生产全链路</p>
        </div>
      </div>

      {/* 统计卡（纯展示） */}
      <div className="grid grid-cols-2 lg:grid-cols-4 gap-6">
        {statCards.map(item => {
          const Icon = item.icon;
          return (
            <Card key={item.key || 'all'} bordered={false}>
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

      {/* 详情卡片（URL ?id= 定位） */}
      {focusId > 0 && (
        <Card>
          <CardContent>
            <div className="flex items-center justify-between mb-4">
              <h3 className="text-body font-medium text-text-primary">跟进详情 #{focusId}</h3>
              <Link href="/business/followups" className="p-1.5 rounded-md text-grey-400 hover:text-primary hover:bg-primary-50 transition-colors" title="关闭">
                <X size={16} />
              </Link>
            </div>
            {detailLoading ? (
              <p className="text-body text-grey-400 py-6 text-center">加载中...</p>
            ) : detail ? (
              <div className="grid grid-cols-2 md:grid-cols-5 gap-4">
                <div>
                  <p className="text-caption text-grey-400 mb-1">主题</p>
                  <p className="text-body text-text-primary font-medium">{detail.content || '-'}</p>
                </div>
                <div>
                  <p className="text-caption text-grey-400 mb-1">客户</p>
                  <p className="text-body text-text-primary">{detail.customerName || '-'}</p>
                </div>
                <div>
                  <p className="text-caption text-grey-400 mb-1">联系人</p>
                  <p className="text-body text-text-primary">{detail.contact || '-'}</p>
                </div>
                <div>
                  <p className="text-caption text-grey-400 mb-1">跟进金额</p>
                  <p className="text-body text-text-primary">¥{(detail.contactAmount ?? 0).toLocaleString()}</p>
                </div>
                <div>
                  <p className="text-caption text-grey-400 mb-1">状态</p>
                  <p className="text-body text-text-primary">{FOLLOW_STATUS[String(detail.followStatus)]?.label || detail.followStatus}</p>
                </div>
                <div className="col-span-2 md:col-span-5">
                  <p className="text-caption text-grey-400 mb-1">下次跟进</p>
                  <p className="text-body text-text-primary">{detail.upFollowTime ? formatDate(detail.upFollowTime, 'datetime') : '-'}</p>
                </div>
              </div>
            ) : (
              <p className="text-body text-grey-400 py-6 text-center">跟进记录不存在</p>
            )}
          </CardContent>
        </Card>
      )}

      {/* 搜索区 */}
      <Card>
        <CardContent>
          <div className="flex flex-wrap items-end gap-4">
            <div className="w-64">
              <Input label="主题/联系人/客户" placeholder="输入搜索" value={keyword} onChange={e => setKeyword(e.target.value)} onKeyDown={e => e.key === 'Enter' && handleSearch()} />
            </div>
            <div className="w-36">
              <Select label="状态" value={status} options={statusOptions} onChange={v => { setStatus(v); setPageNum(1); setRefreshKey(k => k + 1); }} />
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
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">主题</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">客户</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">联系人</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">跟进金额</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">下次跟进</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">跟进人</th>
                  {TenantHeader}
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">状态</th>
                </tr>
              </thead>
              <tbody>
                {loading ? (
                  <tr><td colSpan={isAdmin ? 8 : 7} className="py-12 text-center text-body text-grey-400">加载中...</td></tr>
                ) : rows.length === 0 ? (
                  <tr><td colSpan={isAdmin ? 8 : 7} className="py-12 text-center text-body text-grey-400">暂无跟进记录</td></tr>
                ) : rows.map(row => {
                  const st = FOLLOW_STATUS[String(row.followStatus)] || { label: String(row.followStatus), cls: 'bg-grey-100 text-grey-600' };
                  return (
                    <tr key={row.id} className="border-b border-border-color hover:bg-hover-color transition-colors">
                      <td className="py-3 px-3">
                        <Link href={detailHref(row.id)} className="text-primary text-body hover:underline font-medium max-w-[220px] truncate inline-block align-bottom">{row.content || `#${row.id}`}</Link>
                      </td>
                      <td className="py-3 px-3 text-body text-text-primary">
                        {row.customerId ? (
                          <Link href={`/business/customers/${row.customerId}`} className="hover:text-primary transition-colors">{row.customerName || '-'}</Link>
                        ) : <span className="text-grey-500">{row.customerName || '-'}</span>}
                      </td>
                      <td className="py-3 px-3 text-body text-grey-500">
                        {row.contact || '-'}
                        {row.contactMobile && <span className="text-caption text-grey-400 ml-1">· {row.contactMobile}</span>}
                      </td>
                      <td className="py-3 px-3 text-body text-text-primary">¥{(row.contactAmount ?? 0).toLocaleString()}</td>
                      <td className="py-3 px-3 text-body text-grey-500">{row.upFollowTime ? formatDate(row.upFollowTime, 'date') : '-'}</td>
                      <td className="py-3 px-3 text-body text-grey-500">{row.handler || '-'}</td>
                      {tenantCell(row.tenantId)}
                      <td className="py-3 px-3"><span className={`inline-flex items-center px-2 py-0.5 rounded-full text-caption font-medium ${st.cls}`}>{st.label}</span></td>
                    </tr>
                  );
                })}
              </tbody>
            </table>
          </div>
          <Pagination current={pageNum} pageSize={pageSize} total={total} onChange={setPageNum} />
        </CardContent>
      </Card>

      {/* 流程提示 */}
      <Card bordered={false}>
        <CardContent>
          <div className="flex items-start gap-3 px-4 py-3 rounded-lg bg-info-50">
            <MessageSquareText size={18} className="text-info flex-shrink-0 mt-0.5" />
            <div className="text-body text-grey-600">
              闭环说明：跟进状态「意向客户」的客户可在 APP 端直接生成 <Link href="/business/contracts" className="text-primary hover:underline">合同</Link>，合同生效后自动流转到 <Link href="/production/orders" className="text-primary hover:underline">生产订单</Link>，无需重复录入。
            </div>
          </div>
        </CardContent>
      </Card>
    </div>
  );
}
