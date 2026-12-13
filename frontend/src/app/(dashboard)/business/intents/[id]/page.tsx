'use client';

import React, { useState, useEffect } from 'react';
import { useParams } from 'next/navigation';
import Link from 'next/link';
import { Card, CardContent } from '@/components/ui/Card';
import { businessApi, IntentRow } from '@/lib/api';
import { formatDate } from '@/lib/utils';
import { useBackHref } from '@/hooks/use-list-url-sync';
import { ArrowLeft, Package, MessageSquareText, FileText } from 'lucide-react';

/** 意向状态（0待报价 1已报价 2已成交 3已流失） */
const INTENT_STATUS: Record<string, { label: string; cls: string }> = {
  '0': { label: '待报价', cls: 'bg-warning-50 text-warning' },
  '1': { label: '已报价', cls: 'bg-info-50 text-info' },
  '2': { label: '已成交', cls: 'bg-success-50 text-success' },
  '3': { label: '已流失', cls: 'bg-grey-100 text-grey-600' },
};

export default function BusinessIntentDetailPage() {
  const params = useParams<{ id: string }>();
  const id = Number(params.id);
  const [row, setRow] = useState<IntentRow | null>(null);
  const [loading, setLoading] = useState(true);
  // 返回列表时携带进入时的分页/筛选参数
  const backHref = useBackHref('/business/intents');

  useEffect(() => {
    (async () => {
      try {
        const it = await businessApi.intentDetail(id);
        setRow(it);
      } catch { /* ignore */ } finally {
        setLoading(false);
      }
    })();
  }, [id]);

  if (loading) {
    return <div className="py-20 text-center text-body text-grey-400">加载中...</div>;
  }
  if (!row) {
    return <div className="py-20 text-center text-body text-grey-400">意向单不存在</div>;
  }

  const st = INTENT_STATUS[row.status] || { label: row.status, cls: 'bg-grey-100 text-grey-600' };

  return (
    <div className="space-y-6 animate-fade-in">
      <div className="flex items-center justify-between">
        <div className="flex items-center gap-3">
          <Link href={backHref} className="p-2 rounded-md text-grey-400 hover:text-primary hover:bg-primary-50 transition-colors" title="返回列表">
            <ArrowLeft size={18} />
          </Link>
          <div>
            <h2 className="text-h4 text-text-primary flex items-center gap-2">
              {row.intentNo || `#${row.id}`}
              <span className={`inline-flex items-center px-2 py-0.5 rounded-full text-caption font-medium ${st.cls}`}>{st.label}</span>
            </h2>
            <p className="text-body text-grey-400 mt-1">销售意向详情</p>
          </div>
        </div>
      </div>

      {/* 基本信息 */}
      <Card>
        <CardContent>
          <div className="grid grid-cols-2 md:grid-cols-4 gap-6">
            <div>
              <p className="text-caption text-grey-400 mb-1">客户</p>
              {row.customerId ? (
                <Link href={`/business/customers/${row.customerId}`} className="text-primary text-body hover:underline">{row.customerName || '-'}</Link>
              ) : <p className="text-body text-text-primary">{row.customerName || '-'}</p>}
            </div>
            <div>
              <p className="text-caption text-grey-400 mb-1">产品</p>
              <p className="text-body text-text-primary font-medium">{row.productName || '-'}</p>
            </div>
            <div>
              <p className="text-caption text-grey-400 mb-1">创建时间</p>
              <p className="text-body text-text-primary">{row.createTime ? formatDate(row.createTime, 'datetime') : '-'}</p>
            </div>
            <div>
              <p className="text-caption text-grey-400 mb-1">期望交付</p>
              <p className="text-body text-text-primary">{row.expectedDate ? formatDate(row.expectedDate, 'date') : '-'}</p>
            </div>
            <div>
              <p className="text-caption text-grey-400 mb-1">报价截止</p>
              <p className="text-body text-text-primary">{row.deadline ? formatDate(row.deadline, 'date') : '-'}</p>
            </div>
            <div>
              <p className="text-caption text-grey-400 mb-1">跟进人</p>
              <p className="text-body text-text-primary">{row.handler || '-'}</p>
            </div>
            <div>
              <p className="text-caption text-grey-400 mb-1">意向单号</p>
              <p className="text-body text-grey-500">{row.intentNo || '-'}</p>
            </div>
          </div>
          {row.remark && (
            <div className="mt-6 pt-6 border-t border-border-color">
              <p className="text-caption text-grey-400 mb-1">备注</p>
              <p className="text-body text-text-primary">{row.remark}</p>
            </div>
          )}
        </CardContent>
      </Card>

      {/* 关联单据 */}
      <div className="grid grid-cols-1 md:grid-cols-2 gap-6">
        <Card>
          <CardContent>
            <h3 className="text-body font-medium text-text-primary mb-4 flex items-center gap-2">
              <FileText size={16} className="text-primary" />关联合同
            </h3>
            {row.contractId ? (
              <Link href={`/business/contracts/${row.contractId}`} className="inline-flex items-center gap-2 px-4 py-3 rounded-lg border border-border-color hover:border-primary hover:bg-primary-50/40 transition-colors">
                <FileText size={18} className="text-primary" />
                <span className="text-body text-text-primary">合同 #{row.contractId}</span>
                <span className="text-caption text-primary">查看详情 →</span>
              </Link>
            ) : (
              <p className="text-body text-grey-400 py-4 text-center">暂未关联合同。意向成交后可在 APP 端生成合同。</p>
            )}
          </CardContent>
        </Card>
        <Card>
          <CardContent>
            <h3 className="text-body font-medium text-text-primary mb-4 flex items-center gap-2">
              <MessageSquareText size={16} className="text-primary" />关联跟进
            </h3>
            {row.followId ? (
              <Link href={`/business/followups/${row.followId}`} className="inline-flex items-center gap-2 px-4 py-3 rounded-lg border border-border-color hover:border-primary hover:bg-primary-50/40 transition-colors">
                <MessageSquareText size={18} className="text-primary" />
                <span className="text-body text-text-primary">跟进记录 #{row.followId}</span>
                <span className="text-caption text-primary">查看详情 →</span>
              </Link>
            ) : (
              <p className="text-body text-grey-400 py-4 text-center">暂无跟进记录</p>
            )}
          </CardContent>
        </Card>
      </div>

      {/* 流程提示 */}
      <Card bordered={false}>
        <CardContent>
          <div className="flex items-start gap-3 px-4 py-3 rounded-lg bg-info-50">
            <Package size={18} className="text-info flex-shrink-0 mt-0.5" />
            <div className="text-body text-grey-600">
              流程闭环：业务员 APP 端录入意向 → PC 端报价跟进 → <Link href="/business/contracts" className="text-primary hover:underline">合同</Link> 生效 → <Link href="/production/orders" className="text-primary hover:underline">生产订单</Link> 排产 → 采购备料 → 仓库出入库。
            </div>
          </div>
        </CardContent>
      </Card>
    </div>
  );
}
