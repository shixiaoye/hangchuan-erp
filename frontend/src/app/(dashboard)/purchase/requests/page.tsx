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
import { purchaseApi, PurchaseRequest } from '@/lib/api';
import { formatDate } from '@/lib/utils';
import { useListUrlSync } from '@/hooks/use-list-url-sync';
import { useTenant } from '@/hooks/use-tenant';
import { usePermission } from '@/hooks/usePermission';
import { Search, RotateCw, Eye, Loader2, CheckCircle2, XCircle, ClipboardList, FileText, PackageOpen, Split, Plus } from 'lucide-react';

/** 申请状态映射（0待审核 1已审核 2已驳回 3已转单） */
const REQUEST_STATUS: Record<string, { label: string; cls: string }> = {
  '0': { label: '待审核', cls: 'bg-warning-50 text-warning' },
  '1': { label: '已审核', cls: 'bg-primary-50 text-primary' },
  '2': { label: '已驳回', cls: 'bg-error-50 text-error' },
  '3': { label: '已转单', cls: 'bg-success-50 text-success' },
};

/** 申请来源映射（1自动生成 2手动申请；历史数据默认按自动生成展示） */
const REQUEST_SOURCE: Record<string, string> = {
  '1': '自动生成',
  '2': '手动申请',
};

export default function PurchaseRequestsPage() {
  const [requests, setRequests] = useState<PurchaseRequest[]>([]);
  const [total, setTotal] = useState(0);
  const [loading, setLoading] = useState(false);
  const [pageNum, setPageNum] = useState(1);
  const [pageSize] = useState(10);
  const [searchKeyword, setSearchKeyword] = useState('');
  const [searchStatus, setSearchStatus] = useState('');
  const [stats, setStats] = useState({ total: 0, pending: 0, approved: 0, rejected: 0, converted: 0 });
  const [refreshKey, setRefreshKey] = useState(0);
  // 租户：S 顶栏筛选 + 列表租户列
  const { isAdmin, selectedTenantId, tenantParams, TenantHeader, tenantCell } = useTenant();

  // 查询条件与 URL 同步：跳详情/返回时保持分页筛选
  const { detailHref } = useListUrlSync('/purchase/requests', { pageNum, keyword: searchKeyword, status: searchStatus, setPageNum, setKeyword: setSearchKeyword, setStatus: setSearchStatus }, { keywordKey: 'searchKeyword', statusKey: 'searchStatus' });
  // 代录/审核权限：按钮显隐直接按 /user/perms 下发的按钮权限判定
  const { can } = usePermission();
  const canWrite = can('purchase:request:edit');
  const canGenerate = can('purchase:shortage:generate');
  const canReview = can('purchase:request:review');
  // 审核
  const [reviewTarget, setReviewTarget] = useState<{ id: number; action: 'approve' | 'reject' } | null>(null);
  const [reviewRemark, setReviewRemark] = useState('');
  const [reviewing, setReviewing] = useState(false);
  const [reviewError, setReviewError] = useState('');

  /** 加载申请列表 */
  useEffect(() => {
    let ignore = false;
    (async () => {
      setLoading(true);
      try {
        const params: Record<string, unknown> = { pageNum, pageSize };
        if (searchKeyword) params.keyword = searchKeyword;
        if (searchStatus) params.status = searchStatus;
        tenantParams(params);
        const res = await purchaseApi.requests.list(params);
        if (!ignore) {
          setRequests(res.rows || []);
          setTotal(res.total || 0);
        }
      } catch { /* ignore */ } finally {
        if (!ignore) setLoading(false);
      }
    })();
    return () => { ignore = true; };
  }, [pageNum, pageSize, searchKeyword, searchStatus, selectedTenantId, refreshKey]);

  /** 加载统计 */
  useEffect(() => {
    purchaseApi.requests.statistics(tenantParams({})).then(setStats).catch(() => {});
  }, [selectedTenantId, refreshKey]);

  const handleSearch = () => { setPageNum(1); setRefreshKey(k => k + 1); };
  const handleReset = () => { setSearchKeyword(''); setSearchStatus(''); setPageNum(1); setRefreshKey(k => k + 1); };
  const handleStatFilter = (status: string) => { setSearchStatus(status); setPageNum(1); setRefreshKey(k => k + 1); };

  const handleReview = async () => {
    if (!reviewTarget) return;
    setReviewing(true);
    setReviewError('');
    try {
      await purchaseApi.requests.approve(reviewTarget.id, reviewTarget.action === 'approve' ? '1' : '2', reviewRemark);
      setReviewTarget(null);
      setReviewRemark('');
      setRefreshKey(k => k + 1);
    } catch (err: unknown) {
      setReviewError((err as { message?: string })?.message || '操作失败');
    } finally {
      setReviewing(false);
    }
  };

  const statCards = [
    { key: '', label: '全部申请', value: stats.total, icon: ClipboardList, bg: 'bg-primary-50', color: 'text-primary' },
    { key: '0', label: '待审核', value: stats.pending, icon: FileText, bg: 'bg-warning-50', color: 'text-warning' },
    { key: '1', label: '已审核', value: stats.approved, icon: PackageOpen, bg: 'bg-info-50', color: 'text-info' },
    { key: '3', label: '已转单', value: stats.converted, icon: Split, bg: 'bg-success-50', color: 'text-success' },
  ];

  const statusOptions = [
    { label: '全部', value: '' },
    { label: '待审核', value: '0' },
    { label: '已审核', value: '1' },
    { label: '已驳回', value: '2' },
    { label: '已转单', value: '3' },
  ];

  return (
    <div className="space-y-6 animate-fade-in">
      <div className="flex items-center justify-between">
        <div>
          <h2 className="text-h4 text-text-primary">采购申请</h2>
          <p className="text-body text-grey-400 mt-1">缺料合并生成的申请单在此审核，审核通过后一键拆单自动下发供应商</p>
        </div>
        <div className="flex gap-2">
          {canWrite && (
            <Link href="/purchase/requests/create">
              <Button variant="outlined" title="急料或池外物料直接建申请单"><Plus size={16} className="mr-1" />新建申请单</Button>
            </Link>
          )}
          {canGenerate && (
            <Link href="/purchase/shortages">
              <Button title="前往缺料池合并生成申请"><ClipboardList size={16} className="mr-1" />去缺料池合并</Button>
            </Link>
          )}
        </div>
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
              <Input label="关键字" placeholder="申请单号/生产单号/申请人" value={searchKeyword} onChange={e => setSearchKeyword(e.target.value)} onKeyDown={e => e.key === 'Enter' && handleSearch()} />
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

      {/* 申请列表 */}
      <Card>
        <CardContent>
          <div className="overflow-x-auto">
            <table className="w-full">
              <thead>
                <tr className="border-b border-border-color">
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">申请单号</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">来源</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">申请人</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">明细/数量</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">预估金额</th>
                  {TenantHeader}
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">状态</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">创建时间</th>
                  <th className="text-center py-3 px-3 text-caption font-medium text-grey-400 uppercase">操作</th>
                </tr>
              </thead>
              <tbody>
                {loading ? (
                  <tr><td colSpan={isAdmin ? 9 : 8} className="py-12 text-center text-body text-grey-400">加载中...</td></tr>
                ) : requests.length === 0 ? (
                  <tr><td colSpan={isAdmin ? 9 : 8} className="py-12 text-center text-body text-grey-400">暂无数据</td></tr>
                ) : requests.map(req => {
                  const st = REQUEST_STATUS[req.status] || { label: req.status, cls: 'bg-grey-100 text-grey-600' };
                  return (
                    <tr key={req.id} className="border-b border-border-color hover:bg-hover-color transition-colors">
                      <td className="py-3 px-3">
                        <Link href={detailHref(req.id)} className="text-primary font-medium hover:underline">{req.requestNo}</Link>
                      </td>
                      <td className="py-3 px-3 text-body text-grey-500">
                        <p className="text-text-primary">{REQUEST_SOURCE[req.requestType] || '自动生成'}</p>
                        {(req.productionOrderNo || req.bomNo) && (
                          <p className="text-caption text-grey-400 mt-0.5">
                            {[req.productionOrderNo, req.bomNo].filter(Boolean).join(' / ')}
                          </p>
                        )}
                      </td>
                      <td className="py-3 px-3 text-body text-grey-500">{req.applicantName || '-'}</td>
                      <td className="py-3 px-3 text-body text-grey-500">{req.totalItems} 项 / {req.totalQuantity} 件</td>
                      <td className="py-3 px-3 text-body text-text-primary font-medium">{req.estimatedAmount ? `¥${req.estimatedAmount.toLocaleString()}` : '-'}</td>
                      {tenantCell(req.tenantId)}
                      <td className="py-3 px-3">
                        <span className={`inline-flex items-center px-2 py-0.5 rounded-full text-caption font-medium ${st.cls}`}>{st.label}</span>
                      </td>
                      <td className="py-3 px-3 text-body text-grey-500 text-sm">{req.createTime ? formatDate(req.createTime) : '-'}</td>
                      <td className="py-3 px-3">
                        <div className="flex items-center justify-center gap-1 flex-wrap">
                          {req.status === '0' && canReview && (
                            <>
                              <Tooltip content="审核通过（通过后可拆单）"><button
                                onClick={() => { setReviewTarget({ id: req.id, action: 'approve' }); setReviewRemark(''); setReviewError(''); }}
                                className="p-1.5 rounded-md text-grey-400 hover:text-success hover:bg-success-50 transition-colors"
                              ><CheckCircle2 size={15} /></button></Tooltip>
                              <Tooltip content="驳回"><button
                                onClick={() => { setReviewTarget({ id: req.id, action: 'reject' }); setReviewRemark(''); setReviewError(''); }}
                                className="p-1.5 rounded-md text-grey-400 hover:text-error hover:bg-error-50 transition-colors"
                              ><XCircle size={15} /></button></Tooltip>
                            </>
                          )}
                          {req.status === '1' && (
                            <span className="text-caption text-grey-400">可拆单</span>
                          )}
                          <Tooltip content="查看详情"><Link href={detailHref(req.id)} className="p-1.5 rounded-md text-grey-400 hover:text-primary hover:bg-primary-50 transition-colors"><Eye size={15} /></Link></Tooltip>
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

      {/* 审核 */}
      <Modal
        open={reviewTarget !== null}
        onClose={() => setReviewTarget(null)}
        title={reviewTarget?.action === 'approve' ? '审核通过' : '审核驳回'}
        width="max-w-sm"
        footer={<>
          <Button variant="outlined" title="取消" onClick={() => setReviewTarget(null)}>取消</Button>
          <Button variant={reviewTarget?.action === 'reject' ? 'error' : undefined} title="确认" onClick={handleReview} disabled={reviewing}>
            {reviewing && <Loader2 size={16} className="mr-1 animate-spin" />}确认
          </Button>
        </>}
      >
        <div className="space-y-3">
          <p className="text-body text-text-primary">
            {reviewTarget?.action === 'approve'
              ? '审核通过后，申请单将进入「已审核」状态，可在详情页执行一键拆单（按首选供应商自动分配）。'
              : '驳回后申请单将回到「已驳回」状态，可修改后重新提交。'}
          </p>
          <Input label="审核意见" placeholder="选填" value={reviewRemark} onChange={e => setReviewRemark(e.target.value)} />
          {reviewError && <div className="px-3 py-2 rounded-md bg-error-50 text-error text-body">{reviewError}</div>}
        </div>
      </Modal>
    </div>
  );
}
