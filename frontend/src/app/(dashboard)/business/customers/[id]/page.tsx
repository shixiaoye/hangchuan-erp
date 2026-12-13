'use client';

import React, { useState, useEffect } from 'react';
import { useParams } from 'next/navigation';
import Link from 'next/link';
import { Card, CardContent } from '@/components/ui/Card';
import { Button } from '@/components/ui/Button';
import { businessApi, CustomerRow, IntentRow, ContractRow } from '@/lib/api';
import { formatDate, parseTagField, birthdayInfo } from '@/lib/utils';
import { useBackHref } from '@/hooks/use-list-url-sync';
import { ArrowLeft, Building2, Users, FileText, Mail, MapPin, Tag } from 'lucide-react';

/** 意向状态（0待报价 1已报价 2已成交 3已流失） */
const INTENT_STATUS: Record<string, { label: string; cls: string }> = {
  '0': { label: '待报价', cls: 'bg-warning-50 text-warning' },
  '1': { label: '已报价', cls: 'bg-info-50 text-info' },
  '2': { label: '已成交', cls: 'bg-success-50 text-success' },
  '3': { label: '已流失', cls: 'bg-grey-100 text-grey-600' },
};

export default function BusinessCustomerDetailPage() {
  const params = useParams<{ id: string }>();
  const id = Number(params.id);
  const [customer, setCustomer] = useState<CustomerRow | null>(null);
  const [loading, setLoading] = useState(true);
  const [intents, setIntents] = useState<IntentRow[]>([]);
  const [contracts, setContracts] = useState<ContractRow[]>([]);
  // 返回列表时携带进入时的分页/筛选参数
  const backHref = useBackHref('/business/customers');

  useEffect(() => {
    (async () => {
      try {
        const [c, i, con] = await Promise.all([
          businessApi.customer(id),
          businessApi.intentsByCustomer(id).catch(() => []),
          businessApi.contracts({ customerId: id }).catch(() => []),
        ]);
        setCustomer(c);
        setIntents(i || []);
        setContracts(con || []);
      } catch { /* ignore */ } finally {
        setLoading(false);
      }
    })();
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [id]);

  if (loading) {
    return <div className="py-20 text-center text-body text-grey-400">加载中...</div>;
  }
  if (!customer) {
    return <div className="py-20 text-center text-body text-grey-400">客户不存在</div>;
  }

  return (
    <div className="space-y-6 animate-fade-in">
      <div className="flex items-center gap-3">
        <Link href={backHref} className="p-2 rounded-md text-grey-400 hover:text-primary hover:bg-primary-50 transition-colors" title="返回列表">
          <ArrowLeft size={18} />
        </Link>
        <div>
          <h2 className="text-h4 text-text-primary">{customer.customerName}</h2>
          <p className="text-body text-grey-400 mt-1">{customer.companyType === 2 ? '重点客户' : '普通客户'} · 客户详情</p>
        </div>
      </div>

      {/* 基本信息 */}
      <Card>
        <CardContent>
          <div className="grid grid-cols-2 md:grid-cols-4 gap-6">
            <div>
              <p className="text-caption text-grey-400 mb-1 flex items-center gap-1"><Users size={12} />联系人</p>
              <p className="text-body text-text-primary">{customer.contact || '-'}</p>
            </div>
            <div>
              <p className="text-caption text-grey-400 mb-1 flex items-center gap-1"><Building2 size={12} />电话</p>
              <p className="text-body text-text-primary">{customer.phone || '-'}</p>
            </div>
            <div>
              <p className="text-caption text-grey-400 mb-1 flex items-center gap-1"><Mail size={12} />邮箱</p>
              <p className="text-body text-text-primary">{customer.companyEmail || '-'}</p>
            </div>
            <div>
              <p className="text-caption text-grey-400 mb-1 flex items-center gap-1"><MapPin size={12} />地址</p>
              <p className="text-body text-text-primary">{customer.address || '-'}</p>
            </div>
            {customer.contactBirthday && (() => {
              const bd = birthdayInfo(customer.contactBirthday);
              return (
                <div>
                  <p className="text-caption text-grey-400 mb-1">生日</p>
                  <p className={`text-body text-text-primary ${bd && bd.days <= 7 ? (bd.days === 0 ? 'text-error font-medium' : 'text-warning font-medium') : ''}`}>{customer.contactBirthday}</p>
                  {bd && bd.days <= 7 && (
                    <span className={`inline-flex px-1.5 py-0.5 rounded-full text-caption mt-1 ${bd.days === 0 ? 'bg-error-50 text-error' : 'bg-warning-50 text-warning'}`}>
                      {bd.days === 0 ? '今天生日' : bd.days === 1 ? '明天生日' : `${bd.days} 天后`}
                    </span>
                  )}
                </div>
              );
            })()}
            {customer.contactHobby && parseTagField(customer.contactHobby).length > 0 && (
              <div>
                <p className="text-caption text-grey-400 mb-1">兴趣爱好</p>
                <div className="flex flex-wrap gap-1.5">
                  {parseTagField(customer.contactHobby).map((t, i) => (
                    <span key={i} className="inline-flex items-center px-2.5 py-0.5 rounded-full text-caption font-medium bg-info-50 text-info">{t}</span>
                  ))}
                </div>
              </div>
            )}
            {customer.contactTags && parseTagField(customer.contactTags).length > 0 && (
              <div>
                <p className="text-caption text-grey-400 mb-1 flex items-center gap-1"><Tag size={12} />标签</p>
                <div className="flex flex-wrap gap-1.5">
                  {parseTagField(customer.contactTags).map((t, i) => (
                    <span key={i} className="inline-flex items-center px-2.5 py-0.5 rounded-full text-caption font-medium bg-primary-50 text-primary">{t}</span>
                  ))}
                </div>
              </div>
            )}
            <div>
              <p className="text-caption text-grey-400 mb-1">创建时间</p>
              <p className="text-body text-text-primary">{customer.createTime ? formatDate(customer.createTime, 'date') : '-'}</p>
            </div>
          </div>
          {(customer.invoiceCompany || customer.receivingPerson || customer.financialPerson) && (
            <div className="mt-6 pt-6 border-t border-border-color grid grid-cols-2 md:grid-cols-3 gap-6">
              {customer.invoiceCompany && (
                <div className="col-span-2 md:col-span-3">
                  <p className="text-caption text-grey-400 mb-1">发票信息</p>
                  <p className="text-body text-text-primary">{customer.invoiceCompany} {customer.invoiceNumber && <span className="text-caption text-grey-400">税号 {customer.invoiceNumber}</span>}</p>
                  {(customer.invoiceBank || customer.invoiceBankNum) && (
                    <p className="text-caption text-grey-500 mt-0.5">
                      {customer.invoiceBank && <>开户行 {customer.invoiceBank}</>}
                      {customer.invoiceBank && customer.invoiceBankNum && ' · '}
                      {customer.invoiceBankNum && <>账号 {customer.invoiceBankNum}</>}
                    </p>
                  )}
                  {(customer.invoiceMobile || customer.invoiceAddress) && (
                    <p className="text-caption text-grey-500 mt-0.5">
                      {customer.invoiceMobile && <>电话 {customer.invoiceMobile}</>}
                      {customer.invoiceMobile && customer.invoiceAddress && ' · '}
                      {customer.invoiceAddress && <>地址 {customer.invoiceAddress}</>}
                    </p>
                  )}
                </div>
              )}
              {customer.receivingPerson && (
                <div>
                  <p className="text-caption text-grey-400 mb-1">收货人</p>
                  <p className="text-body text-text-primary">{customer.receivingPerson} {customer.receivingMobile && <span className="text-caption text-grey-400">· {customer.receivingMobile}</span>}</p>
                  {customer.receivingAddress && <p className="text-caption text-grey-400 mt-0.5">{customer.receivingAddress}</p>}
                </div>
              )}
              {customer.financialPerson && (
                <div>
                  <p className="text-caption text-grey-400 mb-1">财务联系人</p>
                  <p className="text-body text-text-primary">{customer.financialPerson} {customer.financialMobile && <span className="text-caption text-grey-400">· {customer.financialMobile}</span>}</p>
                </div>
              )}
            </div>
          )}
        </CardContent>
      </Card>

      {/* 销售意向 */}
      <Card>
        <CardContent>
          <div className="flex items-center justify-between mb-4">
            <h3 className="text-body font-medium text-text-primary">销售意向 <span className="text-caption text-grey-400 ml-1">({intents.length})</span></h3>
            <Link href="/business/intents"><Button size="sm" variant="text" title="查看全部意向">查看全部</Button></Link>
          </div>
          <div className="overflow-x-auto">
            <table className="w-full">
              <thead>
                <tr className="border-b border-border-color">
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">意向单号</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">产品</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">期望交付</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">状态</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">跟进人</th>
                </tr>
              </thead>
              <tbody>
                {intents.length === 0 ? (
                  <tr><td colSpan={5} className="py-8 text-center text-body text-grey-400">暂无销售意向</td></tr>
                ) : intents.map(row => {
                  const st = INTENT_STATUS[row.status] || { label: row.status, cls: 'bg-grey-100 text-grey-600' };
                  return (
                    <tr key={row.id} className="border-b border-border-color hover:bg-hover-color transition-colors">
                      <td className="py-3 px-3">
                        <Link href={`/business/intents/${row.id}`} className="text-primary text-body hover:underline font-medium">{row.intentNo || `#${row.id}`}</Link>
                      </td>
                      <td className="py-3 px-3 text-body text-text-primary">{row.productName}</td>
                      <td className="py-3 px-3 text-body text-grey-500">{row.expectedDate ? formatDate(row.expectedDate, 'date') : '-'}</td>
                      <td className="py-3 px-3"><span className={`inline-flex items-center px-2 py-0.5 rounded-full text-caption font-medium ${st.cls}`}>{st.label}</span></td>
                      <td className="py-3 px-3 text-body text-grey-500">{row.handler || '-'}</td>
                    </tr>
                  );
                })}
              </tbody>
            </table>
          </div>
        </CardContent>
      </Card>

      {/* 合同 */}
      <Card>
        <CardContent>
          <div className="flex items-center justify-between mb-4">
            <h3 className="text-body font-medium text-text-primary flex items-center gap-2"><FileText size={16} className="text-primary" />合同 <span className="text-caption text-grey-400 ml-1">({contracts.length})</span></h3>
            <Link href="/business/contracts"><Button size="sm" variant="text" title="查看全部合同">查看全部</Button></Link>
          </div>
          <div className="overflow-x-auto">
            <table className="w-full">
              <thead>
                <tr className="border-b border-border-color">
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">合同编号</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">合同名称</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">金额</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">签订日期</th>
                  <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">状态</th>
                </tr>
              </thead>
              <tbody>
                {contracts.length === 0 ? (
                  <tr><td colSpan={5} className="py-8 text-center text-body text-grey-400">暂无合同</td></tr>
                ) : contracts.map(row => (
                  <tr key={row.id} className="border-b border-border-color hover:bg-hover-color transition-colors">
                    <td className="py-3 px-3">
                      <Link href={`/business/contracts/${row.id}`} className="text-primary text-body hover:underline font-medium">{row.contractNo}</Link>
                    </td>
                    <td className="py-3 px-3 text-body text-text-primary">{row.contractName}</td>
                    <td className="py-3 px-3 text-body text-text-primary">¥{(row.amount ?? 0).toLocaleString()}</td>
                    <td className="py-3 px-3 text-body text-grey-500">{row.contractDate ? formatDate(row.contractDate, 'date') : '-'}</td>
                    <td className="py-3 px-3">
                      {row.status === 0 ? (
                        <span className="inline-flex items-center px-2 py-0.5 rounded-full text-caption font-medium bg-warning-50 text-warning">待审核</span>
                      ) : (
                        <span className="inline-flex items-center px-2 py-0.5 rounded-full text-caption font-medium bg-success-50 text-success">已生效</span>
                      )}
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        </CardContent>
      </Card>
    </div>
  );
}
