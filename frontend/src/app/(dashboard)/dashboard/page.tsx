'use client';

import React, { useState, useEffect } from 'react';
import { useRouter } from 'next/navigation';
import { Card, CardHeader, CardTitle, CardContent } from '@/components/ui/Card';
import {
  warehouseApi, dashboardApi, businessApi, purchaseApi,
  BusinessStats, DashboardStats, FinanceStats, DayTaskStats, ShortagePoolStats, InventoryRow,
} from '@/lib/api';
import { useAuthStore } from '@/store/auth-store';
import { useTenant } from '@/hooks/use-tenant';
import {
  RefreshCw, ShoppingCart, Recycle,
  Flame, HardHat, FileText, Building2, PhoneCall, Factory,
  Banknote, AlertTriangle, CalendarCheck, Clock, PackageX, Target, ChevronRight,
  type LucideIcon,
} from 'lucide-react';
import {
  ResponsiveContainer, BarChart, Bar, XAxis, YAxis, CartesianGrid,
  Tooltip, Legend,
} from 'recharts';

/** 金额格式化：万/亿 */
function formatMoney(v: number | undefined | null): string {
  const n = Number(v ?? 0);
  if (n >= 100000000) return (n / 100000000).toFixed(2) + ' 亿';
  if (n >= 10000) return (n / 10000).toFixed(2) + ' 万';
  return n.toLocaleString('zh-CN', { maximumFractionDigits: 2 });
}

/** 数量格式化 */
function formatNum(v: number | undefined | null): string {
  return Number(v ?? 0).toLocaleString('zh-CN', { maximumFractionDigits: 2 });
}

/** 经营统计卡片：采购/废料 */
function BizStatCard({ title, icon, color, bg, rows }: {
  title: string; icon: LucideIcon; color: string; bg: string;
  rows: { label: string; value: string }[];
}) {
  const Icon = icon;
  return (
    <Card bordered={false}>
      <div className="flex items-center gap-3 mb-3">
        <div className={`w-9 h-9 rounded-lg ${bg} ${color} flex items-center justify-center flex-shrink-0`}>
          <Icon size={18} />
        </div>
        <p className="text-body font-semibold text-text-primary">{title}</p>
      </div>
      <div className="space-y-2.5">
        {rows.map((r) => (
          <div key={r.label} className="flex items-center justify-between">
            <span className="text-caption text-grey-400">{r.label}</span>
            <span className="text-body font-semibold text-text-primary">{r.value}</span>
          </div>
        ))}
      </div>
    </Card>
  );
}

/** 经营统计卡片：消耗品/劳保 补充 vs 消耗 */
function ConsumeStatCard({ title, icon, color, bg, s }: {
  title: string; icon: LucideIcon; color: string; bg: string;
  s: { supplyQty: number; supplyAmount: number; consumeQty: number; consumeAmount: number };
}) {
  const Icon = icon;
  return (
    <Card bordered={false}>
      <div className="flex items-center gap-3 mb-3">
        <div className={`w-9 h-9 rounded-lg ${bg} ${color} flex items-center justify-center flex-shrink-0`}>
          <Icon size={18} />
        </div>
        <p className="text-body font-semibold text-text-primary">{title}</p>
      </div>
      <div className="grid grid-cols-2 gap-3">
        <div className="rounded-lg bg-success-50/60 p-3">
          <p className="text-caption text-grey-400 mb-1">补充（入库）</p>
          <p className="text-body font-semibold text-success">{formatNum(s.supplyQty)}</p>
          <p className="text-caption text-grey-400 mt-0.5">金额 ¥{formatMoney(s.supplyAmount)}</p>
        </div>
        <div className="rounded-lg bg-warning-50/60 p-3">
          <p className="text-caption text-grey-400 mb-1">消耗（领料/出库）</p>
          <p className="text-body font-semibold text-warning">{formatNum(s.consumeQty)}</p>
          <p className="text-caption text-grey-400 mt-0.5">金额 ¥{formatMoney(s.consumeAmount)}</p>
        </div>
      </div>
    </Card>
  );
}

/** 业务统计卡片：主数字 + 辅助信息 */
function BizCountCard({ label, icon, color, bg, value, foot, onClick }: {
  label: string; icon: LucideIcon; color: string; bg: string;
  value: string; foot?: React.ReactNode; onClick?: () => void;
}) {
  const Icon = icon;
  return (
    <Card bordered={false} onClick={onClick} className={onClick ? 'hover:border-primary/40 hover:shadow-sm' : ''}>
      <div className="flex items-center gap-4">
        <div className={`w-12 h-12 rounded-lg ${bg} ${color} flex items-center justify-center flex-shrink-0`}>
          <Icon size={24} />
        </div>
        <div>
          <p className="text-caption text-grey-400 mb-0.5">{label}</p>
          <p className="text-h3 text-text-primary font-bold leading-none">{value}</p>
        </div>
      </div>
      {foot && <div className="mt-3 pt-3 border-t border-border-color">{foot}</div>}
    </Card>
  );
}

/** 待办中心项：图标 + 主数字，点击跳转对应模块 */
function TodoItem({ icon, label, value, href, color, bg }: {
  icon: LucideIcon; label: string; value: number | undefined; href: string; color: string; bg: string;
}) {
  const Icon = icon;
  const router = useRouter();
  return (
    <button
      onClick={() => router.push(href)}
      className="flex items-center gap-4 rounded-lg border border-border-color p-4 hover:border-primary/50 hover:shadow-sm transition-all text-left"
    >
      <div className={`w-10 h-10 rounded-lg ${bg} ${color} flex items-center justify-center flex-shrink-0`}>
        <Icon size={20} />
      </div>
      <div className="flex-1">
        <p className="text-caption text-grey-400 mb-0.5">{label}</p>
        <p className="text-h3 text-text-primary font-bold leading-none">{formatNum(value)}</p>
      </div>
      <ChevronRight size={18} className="text-grey-300" />
    </button>
  );
}

export default function DashboardPage() {
  const { user, loginResponse } = useAuthStore();
  const router = useRouter();
  // 租户：S 顶栏筛选联动工作台数据，L 强制本租户
  const { selectedTenantId, tenantParams } = useTenant();
  const [stats, setStats] = useState<DashboardStats | null>(null);
  const [finance, setFinance] = useState<FinanceStats | null>(null);
  const [dayTask, setDayTask] = useState<DayTaskStats | null>(null);
  const [warnings, setWarnings] = useState<InventoryRow[]>([]);
  const [pendingContracts, setPendingContracts] = useState(0);
  const [shortage, setShortage] = useState<ShortagePoolStats | null>(null);
  const [intentPending, setIntentPending] = useState(0);
  const [bizStats, setBizStats] = useState<BusinessStats | null>(null);
  const [bizMonth, setBizMonth] = useState(() => {
    const now = new Date();
    return `${now.getFullYear()}-${String(now.getMonth() + 1).padStart(2, '0')}`;
  });

  /** 拉取工作台全部数据：统计卡片 + 回款/低库存/今日任务 + 待办中心 */
  const fetchAll = () => {
    dashboardApi.stats(tenantParams({}))
      .then(setStats)
      .catch(() => setStats(null));
    dashboardApi.finance(tenantParams({}))
      .then(setFinance)
      .catch(() => setFinance(null));
    dashboardApi.dayTask(tenantParams({}))
      .then(setDayTask)
      .catch(() => setDayTask(null));
    warehouseApi.inventory.warning(tenantParams({}))
      .then(setWarnings)
      .catch(() => setWarnings([]));
    businessApi.contractsPage(tenantParams({ status: '0', pageNum: 1, pageSize: 1 }))
      .then(r => setPendingContracts(r.total ?? 0))
      .catch(() => setPendingContracts(0));
    purchaseApi.shortagePool.summary(tenantParams({}))
      .then(setShortage)
      .catch(() => setShortage(null));
    businessApi.intentPendingCount(tenantParams({}))
      .then(r => setIntentPending(r ?? 0))
      .catch(() => setIntentPending(0));
  };

  const fetchBizStats = (month: string) => {
    const [y, m] = month.split('-');
    warehouseApi.businessStats(tenantParams({ year: y, month: m }))
      .then(setBizStats)
      .catch(() => setBizStats(null));
  };

  useEffect(() => {
    fetchAll();
  }, [selectedTenantId]);

  useEffect(() => {
    fetchBizStats(bizMonth);
  }, [bizMonth, selectedTenantId]);

  return (
    <div className="space-y-6">
      {/* 欢迎语 */}
      <div className="flex items-center justify-between">
        <div>
          <h1 className="text-h3 text-text-primary font-semibold">
            您好，{loginResponse?.nickName || user?.userName || '用户'}
          </h1>
          <p className="text-body text-grey-400 mt-1">
            {loginResponse?.identityDesc || (user?.identityFlag === 'S' ? '超级管理员' : '租户管理员')} · 欢迎使用桁川ERP管理系统
          </p>
        </div>
        <button
          onClick={fetchAll}
          className="flex items-center gap-2 px-3 py-2 text-body text-text-secondary rounded-md border border-border-color hover:border-primary/50 hover:text-primary transition-colors"
        >
          <RefreshCw size={16} /> 刷新
        </button>
      </div>

      {/* 回款 / 低库存 / 今日任务（领导者关键指标） */}
      <div className="grid grid-cols-1 sm:grid-cols-2 xl:grid-cols-3 gap-6">
        <BizCountCard
          label="回款统计（本月）"
          icon={Banknote}
          color="text-success"
          bg="bg-success-50"
          value={`¥${formatMoney(finance?.paidAmount)}`}
          foot={
            <div className="flex items-center justify-between">
              <span className="text-caption text-grey-400">本月新签 ¥{formatMoney(finance?.contractAmount)}</span>
              <span className="text-caption text-grey-400">未收 <b className="text-warning">¥{formatMoney(finance?.unpaidAmount)}</b></span>
            </div>
          }
        />
        <BizCountCard
          label="低库存预警"
          icon={AlertTriangle}
          color="text-error"
          bg="bg-error-50"
          value={`${formatNum(warnings?.length)} 项`}
          foot={<span className="text-caption text-grey-400">库存低于安全阈值，点击查看明细</span>}
          onClick={() => router.push('/warehouse/inventory')}
        />
        <BizCountCard
          label="今日任务"
          icon={CalendarCheck}
          color="text-info"
          bg="bg-info-50"
          value={`${formatNum(dayTask?.completedCount)} / ${formatNum(dayTask?.totalCount)}`}
          foot={<span className="text-caption text-grey-400">今日跟进任务完成情况，点击进入跟进列表</span>}
          onClick={() => router.push('/business/followups')}
        />
      </div>

      {/* 业务统计卡片：合同/客户/跟进/生产订单 */}
      <div className="grid grid-cols-1 sm:grid-cols-2 xl:grid-cols-4 gap-6">
        <BizCountCard
          label="合同统计"
          icon={FileText}
          color="text-primary"
          bg="bg-primary-50"
          value={`${formatNum(stats?.contractCount)} 份`}
          foot={
            <div className="flex items-center justify-between">
              <span className="text-caption text-grey-400">合同金额</span>
              <span className="text-body font-semibold text-text-primary">¥{formatMoney(stats?.contractAmount)}</span>
            </div>
          }
        />
        <BizCountCard
          label="客户统计"
          icon={Building2}
          color="text-info"
          bg="bg-info-50"
          value={`${formatNum(stats?.customerCount)} 家`}
          foot={
            <div className="flex items-center justify-between">
              <span className="text-caption text-grey-400">意向单</span>
              <span className="text-body font-semibold text-text-primary">{formatNum(stats?.intentCount)} 条</span>
            </div>
          }
        />
        <BizCountCard
          label="跟进统计"
          icon={PhoneCall}
          color="text-success"
          bg="bg-success-50"
          value={`${formatNum(stats?.followUpCount)} 条`}
          foot={
            <div className="flex items-center justify-between">
              <span className="text-caption text-grey-400">今日跟进</span>
              <span className="text-body font-semibold text-text-primary">{formatNum(stats?.todayFollowUpCount)} 条</span>
            </div>
          }
        />
        <BizCountCard
          label="生产订单统计"
          icon={Factory}
          color="text-warning"
          bg="bg-warning-50"
          value={`${formatNum(stats?.productionOrderCount)} 单`}
          foot={
            <div className="flex items-center gap-3 text-caption">
              <span className="text-grey-400">待生产 <b className="text-text-primary">{formatNum(stats?.pendingProductionCount)}</b></span>
              <span className="text-grey-400">生产中 <b className="text-text-primary">{formatNum(stats?.inProgressCount)}</b></span>
              <span className="text-grey-400">已完成 <b className="text-text-primary">{formatNum(stats?.completedCount)}</b></span>
            </div>
          }
        />
      </div>

      {/* 待办中心：待审核合同 / 缺料待办 / 意向待处理 */}
      <Card>
        <CardHeader className="flex items-center justify-between mb-0">
          <CardTitle>待办中心</CardTitle>
          <span className="text-caption text-grey-400">点击进入对应模块处理</span>
        </CardHeader>
        <CardContent className="mt-4">
          <div className="grid grid-cols-1 sm:grid-cols-3 gap-4">
            <TodoItem
              icon={Clock}
              label="待审核合同"
              value={pendingContracts}
              href="/business/contracts?status=0"
              color="text-warning"
              bg="bg-warning-50"
            />
            <TodoItem
              icon={PackageX}
              label="缺料待办"
              value={shortage?.pending}
              href="/purchase/shortages"
              color="text-error"
              bg="bg-error-50"
            />
            <TodoItem
              icon={Target}
              label="意向待处理"
              value={intentPending}
              href="/business/intents"
              color="text-info"
              bg="bg-info-50"
            />
          </div>
        </CardContent>
      </Card>

      {/* 收入趋势：近 12 月合同/已收/未收 */}
      <Card>
        <CardHeader>
          <CardTitle>收入趋势（近 12 个月）</CardTitle>
        </CardHeader>
        <CardContent className="mt-4">
          {finance && finance.trend && finance.trend.length > 0 ? (
            <div className="h-[240px]">
              <ResponsiveContainer width="100%" height="100%">
                <BarChart data={finance.trend} margin={{ top: 10, right: 10, left: -10, bottom: 0 }}>
                  <CartesianGrid strokeDasharray="3 3" vertical={false} stroke="var(--color-border-color)" />
                  <XAxis dataKey="month" tick={{ fontSize: 12, fill: 'var(--color-text-secondary)' }} axisLine={false} tickLine={false} />
                  <YAxis tick={{ fontSize: 12, fill: 'var(--color-text-secondary)' }} axisLine={false} tickLine={false} />
                  <Tooltip
                    cursor={{ fill: 'var(--color-hover-color)' }}
                    formatter={(value, name) => [formatMoney(Number(value)), String(name)]}
                    contentStyle={{ borderRadius: 8, border: '1px solid var(--color-border-color)', fontSize: 13 }}
                  />
                  <Legend iconType="circle" wrapperStyle={{ fontSize: 13 }} />
                  <Bar dataKey="contractAmount" name="合同金额" fill="var(--color-primary)" radius={[4, 4, 0, 0]} maxBarSize={24} />
                  <Bar dataKey="paidAmount" name="已收金额" fill="var(--color-success)" radius={[4, 4, 0, 0]} maxBarSize={24} />
                  <Bar dataKey="unpaidAmount" name="未收金额" fill="var(--color-warning)" radius={[4, 4, 0, 0]} maxBarSize={24} />
                </BarChart>
              </ResponsiveContainer>
            </div>
          ) : (
            <div className="py-10 text-center text-grey-400">收入统计数据加载失败或暂无数据</div>
          )}
        </CardContent>
      </Card>

      {/* 经营统计（采购/废料/消耗品/劳保） */}
      <Card>
        <CardHeader className="flex items-center justify-between mb-0">
          <CardTitle>经营统计（采购 / 废料 / 消耗品 / 劳保）</CardTitle>
          <div className="flex items-center gap-2">
            <input
              type="month"
              value={bizMonth}
              onChange={(e) => e.target.value && setBizMonth(e.target.value)}
              className="px-2.5 py-1.5 text-body text-text-secondary rounded-md border border-border-color bg-white focus:outline-none focus:border-primary/50"
            />
            <button
              onClick={() => fetchBizStats(bizMonth)}
              className="flex items-center gap-1.5 px-3 py-1.5 text-body text-text-secondary rounded-md border border-border-color hover:border-primary/50 hover:text-primary transition-colors"
            >
              <RefreshCw size={14} /> 刷新
            </button>
          </div>
        </CardHeader>
        <CardContent className="mt-4">
          {bizStats ? (
            <>
              <div className="grid grid-cols-1 sm:grid-cols-2 xl:grid-cols-4 gap-6">
                <BizStatCard
                  title="采购"
                  icon={ShoppingCart}
                  color="text-primary"
                  bg="bg-primary-50"
                  rows={[
                    { label: '采购数量', value: formatNum(bizStats.purchase.quantity) },
                    { label: '采购吨数', value: formatNum(bizStats.purchase.tonnage) + ' 吨' },
                    { label: '采购金额', value: '¥' + formatMoney(bizStats.purchase.amount) },
                  ]}
                />
                <BizStatCard
                  title="废料（报损出库）"
                  icon={Recycle}
                  color="text-error"
                  bg="bg-error-50"
                  rows={[
                    { label: '废料数量', value: formatNum(bizStats.scrap.quantity) },
                    { label: '废料吨数', value: formatNum(bizStats.scrap.tonnage) + ' 吨' },
                    { label: '废料金额', value: '¥' + formatMoney(bizStats.scrap.amount) },
                  ]}
                />
                <ConsumeStatCard
                  title="消耗品（气体/焊材等）"
                  icon={Flame}
                  color="text-warning"
                  bg="bg-warning-50"
                  s={bizStats.consumable}
                />
                <ConsumeStatCard
                  title="劳保用品"
                  icon={HardHat}
                  color="text-info"
                  bg="bg-info-50"
                  s={bizStats.safety}
                />
              </div>

              {/* 月度趋势：近12月采购/消耗/废料金额 */}
              {bizStats.trend && bizStats.trend.length > 0 && (
                <div className="mt-6">
                  <p className="text-body font-semibold text-text-primary mb-3">近 12 个月金额趋势（元）</p>
                  <div className="h-[240px]">
                    <ResponsiveContainer width="100%" height="100%">
                      <BarChart data={bizStats.trend} margin={{ top: 10, right: 10, left: -10, bottom: 0 }}>
                        <CartesianGrid strokeDasharray="3 3" vertical={false} stroke="var(--color-border-color)" />
                        <XAxis dataKey="month" tick={{ fontSize: 12, fill: 'var(--color-text-secondary)' }} axisLine={false} tickLine={false} />
                        <YAxis tick={{ fontSize: 12, fill: 'var(--color-text-secondary)' }} axisLine={false} tickLine={false} />
                        <Tooltip
                          cursor={{ fill: 'var(--color-hover-color)' }}
                          formatter={(value, name) => [formatMoney(Number(value)), String(name)]}
                          contentStyle={{ borderRadius: 8, border: '1px solid var(--color-border-color)', fontSize: 13 }}
                        />
                        <Legend iconType="circle" wrapperStyle={{ fontSize: 13 }} />
                        <Bar dataKey="purchaseAmount" name="采购金额" fill="var(--color-primary)" radius={[4, 4, 0, 0]} maxBarSize={24} />
                        <Bar dataKey="consumeAmount" name="消耗金额" fill="var(--color-warning)" radius={[4, 4, 0, 0]} maxBarSize={24} />
                        <Bar dataKey="scrapAmount" name="废料金额" fill="var(--color-error)" radius={[4, 4, 0, 0]} maxBarSize={24} />
                      </BarChart>
                    </ResponsiveContainer>
                  </div>
                </div>
              )}
            </>
          ) : (
            <div className="py-10 text-center text-grey-400">经营统计数据加载失败或暂无数据</div>
          )}
        </CardContent>
      </Card>
    </div>
  );
}
