'use client';

import React, { useState, useEffect } from 'react';
import { useParams } from 'next/navigation';
import Link from 'next/link';
import { Card, CardContent } from '@/components/ui/Card';
import { Button } from '@/components/ui/Button';
import { Input } from '@/components/ui/Input';
import { Modal } from '@/components/ui/Modal';
import { warehouseApi, CheckRow, LogRow } from '@/lib/api';
import { formatDate } from '@/lib/utils';
import { useBackHref } from '@/hooks/use-list-url-sync';
import { usePermission } from '@/hooks/usePermission';
import { useAuthStore } from '@/store/auth-store';
import { ArrowLeft, Loader2, ClipboardCheck, Play, XCircle } from 'lucide-react';

const CHECK_STATUS: Record<string, { label: string; cls: string }> = {
  '0': { label: '待盘点', cls: 'bg-warning-50 text-warning' },
  '1': { label: '盘点中', cls: 'bg-info-50 text-info' },
  '2': { label: '待审核', cls: 'bg-primary-50 text-primary' },
  '3': { label: '已完成', cls: 'bg-success-50 text-success' },
  '9': { label: '已取消', cls: 'bg-grey-100 text-grey-600' },
};

const CHECK_TYPE: Record<string, string> = { '0': '全盘', '1': '抽盘', '2': '循环盘点' };

export default function WarehouseCheckDetailPage() {
  // 开始盘点/取消属盘点单维护，审核调整库存属更高权限，两者分开判定
  const { can } = usePermission();
  const params = useParams<{ id: string }>();
  const id = Number(params.id);
  // 返回列表时携带进入时的分页/筛选参数
  const backHref = useBackHref('/warehouse/checks');
  const nickName = useAuthStore(s => s.loginResponse?.nickName || s.loginResponse?.userName || '');
  const [row, setRow] = useState<CheckRow | null>(null);
  const [loading, setLoading] = useState(true);
  const [refreshKey, setRefreshKey] = useState(0);
  const [actionType, setActionType] = useState<'start' | 'complete' | 'review' | 'cancel' | null>(null);
  const [remark, setRemark] = useState('');
  // 完成盘点：逐行录入实盘数量（key = 明细 id）
  const [actualQtyMap, setActualQtyMap] = useState<Record<number, string>>({});
  const [submitting, setSubmitting] = useState(false);
  const [error, setError] = useState('');

  useEffect(() => {
    // eslint-disable-next-line react-hooks/set-state-in-effect -- 进页/操作后刷新就拉详情，与本仓其余详情页取数写法一致
    setLoading(true);
    warehouseApi.checks.get(id).then(setRow).catch(() => {}).finally(() => setLoading(false));
  }, [id, refreshKey]);

  const openAction = (type: 'start' | 'complete' | 'review' | 'cancel') => {
    setActionType(type);
    setRemark('');
    setError('');
  };

  /** 打开完成盘点：实盘数量默认取原值（未修改过则等于账面数量） */
  const openComplete = () => {
    if (!row) return;
    const map: Record<number, string> = {};
    (row.detailList || []).forEach(d => { map[d.id] = String(d.actualQty ?? d.bookQty ?? 0); });
    setActualQtyMap(map);
    openAction('complete');
  };

  const handleAction = async () => {
    if (!row) return;
    setSubmitting(true);
    setError('');
    try {
      if (actionType === 'complete') {
        const list = (row.detailList || []).map(d => {
          const raw = actualQtyMap[d.id];
          return { id: d.id, actualQty: raw === undefined || raw === '' ? Number(d.bookQty || 0) : Number(raw) };
        });
        if (list.some(x => !Number.isFinite(x.actualQty) || x.actualQty < 0)) {
          setError('实盘数量必须为不小于 0 的数字');
          return;
        }
        await warehouseApi.checks.complete(row.id, list, nickName);
      } else if (actionType === 'start') await warehouseApi.checks.start(row.id, remark || nickName);
      else if (actionType === 'review') await warehouseApi.checks.review(row.id, remark, nickName);
      else await warehouseApi.checks.cancel(row.id, remark, nickName);
      setActionType(null);
      setRefreshKey(k => k + 1);
    } catch (err: unknown) {
      setError((err as { message?: string })?.message || '操作失败');
    } finally {
      setSubmitting(false);
    }
  };

  if (loading) {
    return <div className="py-20 text-center text-body text-grey-400">加载中...</div>;
  }
  if (!row) {
    return <div className="py-20 text-center text-body text-grey-400">盘点单不存在</div>;
  }

  const st = CHECK_STATUS[row.status] || { label: row.status, cls: 'bg-grey-100 text-grey-600' };

  const canEdit = can('warehouse:check:edit');
  const canReview = can('warehouse:check:review');

  const actionBtn = (() => {
    if (row.status === '0') return canEdit ? (<>
      <Button variant="warning" title="开始盘点" onClick={() => openAction('start')}><Play size={16} className="mr-1" />开始盘点</Button>
      <Button variant="outlined" title="取消盘点" onClick={() => openAction('cancel')}><XCircle size={16} className="mr-1" />取消</Button>
    </>) : null;
    // 盘点中：PC 端也可录入实盘数量并提交，进入待审核
    if (row.status === '1') return canEdit ? (<>
      <Button variant="success" title="录入实盘数量并完成盘点" onClick={openComplete}><ClipboardCheck size={16} className="mr-1" />完成盘点</Button>
      <Button variant="outlined" title="取消盘点" onClick={() => openAction('cancel')}><XCircle size={16} className="mr-1" />取消</Button>
    </>) : null;
    if (row.status === '2') return canReview ? (
      <Button variant="success" title="审核通过并调整库存" onClick={() => openAction('review')}><ClipboardCheck size={16} className="mr-1" />审核（调整库存）</Button>
    ) : null;
    return null;
  })();

  return (
    <div className="space-y-6 animate-fade-in">
      <div className="flex items-center justify-between">
        <div className="flex items-center gap-3">
          <Link href={backHref} className="p-2 rounded-md text-grey-400 hover:text-primary hover:bg-primary-50 transition-colors" title="返回列表">
            <ArrowLeft size={18} />
          </Link>
          <div>
            <h2 className="text-h4 text-text-primary flex items-center gap-2">{row.checkNo} <span className={`inline-flex items-center px-2 py-0.5 rounded-full text-caption font-medium ${st.cls}`}>{st.label}</span></h2>
            <p className="text-body text-grey-400 mt-1">{CHECK_TYPE[row.checkType] || row.checkType} · 盘点单详情</p>
          </div>
        </div>
        <div className="flex gap-2">{actionBtn}</div>
      </div>

      {/* 基本信息 */}
      <Card>
        <CardContent>
          <div className="grid grid-cols-2 md:grid-cols-4 gap-6">
            <div>
              <p className="text-caption text-grey-400 mb-1">仓库</p>
              <p className="text-body text-text-primary">{row.whName || '-'}</p>
            </div>
            <div>
              <p className="text-caption text-grey-400 mb-1">盘点人</p>
              <p className="text-body text-text-primary">{row.checkerName || '-'}</p>
            </div>
            <div>
              <p className="text-caption text-grey-400 mb-1">创建时间</p>
              <p className="text-body text-text-primary">{row.createTime ? formatDate(row.createTime, 'datetime') : '-'}</p>
            </div>
            <div>
              <p className="text-caption text-grey-400 mb-1">盘点时间</p>
              <p className="text-body text-text-primary">
                {row.checkStartTime ? formatDate(row.checkStartTime, 'datetime') : '-'}
                {row.checkEndTime ? ` ~ ${formatDate(row.checkEndTime, 'datetime')}` : ''}
              </p>
            </div>
            <div>
              <p className="text-caption text-grey-400 mb-1">物料种类</p>
              <p className="text-body text-text-primary">{row.materialTypes ?? '-'}</p>
            </div>
            <div>
              <p className="text-caption text-grey-400 mb-1">盘盈/盘亏</p>
              <p className="text-body"><span className="text-success">{row.profitItems ? `+${row.profitItems}` : '0'}</span> / <span className="text-error">{row.lossItems ? `-${row.lossItems}` : '0'}</span></p>
            </div>
            {row.reviewerName ? (
              <div>
                <p className="text-caption text-grey-400 mb-1">审核人</p>
                <p className="text-body text-text-primary">{row.reviewerName} {row.reviewTime ? `· ${formatDate(row.reviewTime, 'datetime')}` : ''}</p>
              </div>
            ) : null}
            {row.reviewRemark ? (
              <div>
                <p className="text-caption text-grey-400 mb-1">审核备注</p>
                <p className="text-body text-text-primary">{row.reviewRemark}</p>
              </div>
            ) : null}
          </div>
        </CardContent>
      </Card>

      {/* 明细 */}
      <Card>
        <CardContent>
          <h3 className="text-body font-medium text-text-primary mb-4">盘点明细</h3>
          <div className="overflow-x-auto">
            <table className="w-full">
              <thead>
                <tr className="border-b border-border-color">
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">物料</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">规格</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">账面数量</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">实盘数量</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">差异</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">差异原因</th>
                </tr>
              </thead>
              <tbody>
                {(row.detailList || []).map(d => (
                  <tr key={d.id} className="border-b border-border-color hover:bg-hover-color transition-colors">
                    <td className="py-3 px-3 text-body text-text-primary">
                      <p className="font-medium">{d.materialName}</p>
                      <p className="text-caption text-grey-400">{d.materialNo}</p>
                    </td>
                    <td className="py-3 px-3 text-body text-grey-500">{d.spec || '-'}</td>
                    <td className="py-3 px-3 text-body text-text-primary">{d.bookQty} <span className="text-caption text-grey-400">{d.unit || ''}</span></td>
                    <td className="py-3 px-3 text-body text-text-primary">{d.actualQty ?? d.bookQty} <span className="text-caption text-grey-400">{d.unit || ''}</span></td>
                    <td className="py-3 px-3">
                      {d.diffQty ? (
                        d.diffType === '1' ? (
                          <span className="inline-flex items-center px-2 py-0.5 rounded-full text-caption font-medium bg-success-50 text-success">+{d.diffQty} 盘盈</span>
                        ) : (
                          <span className="inline-flex items-center px-2 py-0.5 rounded-full text-caption font-medium bg-error-50 text-error">{d.diffQty} 盘亏</span>
                        )
                      ) : <span className="text-caption text-grey-300">无差异</span>}
                    </td>
                    <td className="py-3 px-3 text-body text-grey-500">{d.diffReason || '-'}</td>
                  </tr>
                ))}
                {!row.detailList?.length && (
                  <tr><td colSpan={6} className="py-8 text-center text-body text-grey-400">暂无明细</td></tr>
                )}
              </tbody>
            </table>
          </div>
        </CardContent>
      </Card>

      {/* 操作日志 */}
      {row.logList && row.logList.length > 0 && (
        <Card>
          <CardContent>
            <h3 className="text-body font-medium text-text-primary mb-4">操作日志</h3>
            <div className="space-y-0">
              {row.logList.map((log: LogRow) => (
                <div key={log.id} className="flex gap-4 py-2.5 border-b border-border-color last:border-0">
                  <div className="w-32 flex-shrink-0 text-caption text-grey-400 pt-0.5">{log.operateTime ? formatDate(log.operateTime, 'datetime') : '-'}</div>
                  <div className="flex-1">
                    <p className="text-body text-text-primary">{log.operateContent || log.operateType}</p>
                    <p className="text-caption text-grey-400 mt-0.5">{log.operatorName || '-'}</p>
                  </div>
                </div>
              ))}
            </div>
          </CardContent>
        </Card>
      )}

      {/* 操作确认 */}
      <Modal
        open={actionType !== null}
        onClose={() => !submitting && setActionType(null)}
        title={{ start: '开始盘点', complete: '完成盘点', review: '审核盘点单', cancel: '取消盘点单' }[actionType || 'start']}
        width={actionType === 'complete' ? 'max-w-2xl' : 'max-w-md'}
        footer={<>
          <Button variant="outlined" title="取消" onClick={() => setActionType(null)} disabled={submitting}>取消</Button>
          <Button title="确定" onClick={handleAction} disabled={submitting} variant={actionType === 'cancel' ? 'outlined' : 'success'}>
            {submitting && <Loader2 size={16} className="mr-1 animate-spin" />}确定
          </Button>
        </>}
      >
        {actionType === 'complete' ? (
          <div className="space-y-3">
            <p className="text-body text-text-primary">录入各项物料实盘数量，提交后进入「待审核」，审核通过时按差异调整库存。</p>
            <div className="max-h-[45vh] overflow-y-auto">
              <table className="w-full">
                <thead>
                  <tr className="border-b border-border-color">
                    <th className="text-left py-2 px-2 text-caption font-medium text-grey-400 uppercase">物料</th>
                    <th className="text-left py-2 px-2 text-caption font-medium text-grey-400 uppercase">规格</th>
                    <th className="text-right py-2 px-2 text-caption font-medium text-grey-400 uppercase">账面数量</th>
                    <th className="text-right py-2 px-2 text-caption font-medium text-grey-400 uppercase">实盘数量</th>
                  </tr>
                </thead>
                <tbody>
                  {(row.detailList || []).map(d => (
                    <tr key={d.id} className="border-b border-border-color last:border-0">
                      <td className="py-2 px-2 text-body text-text-primary">
                        <p className="font-medium">{d.materialName || '-'}</p>
                        <p className="text-caption text-grey-400">{d.materialNo}</p>
                      </td>
                      <td className="py-2 px-2 text-body text-grey-500">{d.spec || '-'}</td>
                      <td className="py-2 px-2 text-body text-text-primary text-right">{d.bookQty} <span className="text-caption text-grey-400">{d.unit || ''}</span></td>
                      <td className="py-2 px-2 text-right">
                        <input
                          type="number"
                          min={0}
                          step="any"
                          value={actualQtyMap[d.id] ?? ''}
                          onChange={e => setActualQtyMap(prev => ({ ...prev, [d.id]: e.target.value }))}
                          className="w-24 px-2 py-1 text-right text-body rounded-md border border-grey-200 focus:border-primary focus:outline-none"
                        />
                        <span className="ml-1 text-caption text-grey-400">{d.unit || ''}</span>
                      </td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
            {error && <div className="px-3 py-2 rounded-md bg-error-50 text-error text-body">{error}</div>}
          </div>
        ) : (
          <div className="space-y-3">
            <p className="text-body text-text-primary">
              {actionType === 'start' && '开始盘点后可在 APP 仓库端进行扫码盘点，也可在 PC 详情页直接录入实盘数量？'}
              {actionType === 'review' && '审核通过后按差异数量自动调整库存（盘盈增加/盘亏扣减）？'}
              {actionType === 'cancel' && '取消后该盘点单作废？'}
            </p>
            <Input
              label={actionType === 'start' ? '盘点人' : '备注'}
              placeholder={actionType === 'start' ? '默认当前登录人' : '填写操作备注（可选）'}
              value={remark}
              onChange={e => setRemark(e.target.value)}
            />
            {error && <div className="px-3 py-2 rounded-md bg-error-50 text-error text-body">{error}</div>}
          </div>
        )}
      </Modal>
    </div>
  );
}
