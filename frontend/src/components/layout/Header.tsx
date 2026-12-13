'use client';

import React, { useState, useRef, useEffect } from 'react';
import { usePathname } from 'next/navigation';
import { cn } from '@/lib/utils';
import { useAuthStore } from '@/store/auth-store';
import { SIDEBAR_PRESETS, useThemeStore } from '@/store/theme-store';
import { useTenantFilterStore } from '@/store/tenant-filter-store';
import { useMenuStore } from '@/store/menu-store';
import { PAGE_TITLES } from '@/lib/constants';
import {
  Menu, LogOut, Lock,
  ChevronDown, Palette, Building2, Check,
} from 'lucide-react';
import { systemApi, SysTenantData } from '@/lib/api';

/** 身份描述：优先登录响应 identityDesc，否则按身份标识映射 */
const IDENTITY_DESC_FALLBACK: Record<string, string> = {
  S: '超级管理员',
  L: '租户管理员',
};

const themes = [
  { value: 'blue', label: '默认蓝', color: '#5D87FF' },
  { value: 'aqua', label: '水蓝', color: '#0074BA' },
  { value: 'purple', label: '紫色', color: '#763EBD' },
  { value: 'green', label: '绿色', color: '#0A7EA4' },
  { value: 'cyan', label: '青色', color: '#01C0C8' },
  { value: 'orange', label: '橙色', color: '#FA896B' },
] as const;

/** 租户标签颜色池 - 与系统中状态标签风格一致 */
const TENANT_TAG_COLORS = [
  'bg-primary-50 text-primary',
  'bg-success-50 text-success',
  'bg-warning-50 text-warning',
  'bg-info-50 text-info',
  'bg-error-50 text-error',
  'bg-purple-50 text-purple',
];

interface HeaderProps {
  /** 手动锁屏回调（AppLayout 弹出锁屏遮罩） */
  onLock?: () => void;
}

/**
 * 顶栏组件 - 从 modernize-v2 VerticalHeader.vue + _topbar.scss 迁移
 * - 高度 70px，左右 padding 24px
 * - 包含：企业切换、搜索、主题切换、用户下拉
 */
export function Header({ onLock }: HeaderProps) {
  const pathname = usePathname();
  const { user, logout, activeTenant, loginResponse } = useAuthStore();
  const { theme, setTheme, toggleSidebar, sidebarColor, setSidebarColor } = useThemeStore();
  const { selectedTenantId, selectedTenantName, setSelectedTenant, clearSelectedTenant } = useTenantFilterStore();
  const { getMenuTitle } = useMenuStore();
  const [showUserMenu, setShowUserMenu] = useState(false);
  const [showThemeMenu, setShowThemeMenu] = useState(false);
  const [showTenantFilter, setShowTenantFilter] = useState(false);
  const [allTenants, setAllTenants] = useState<SysTenantData[]>([]);
  const userRef = useRef<HTMLDivElement>(null);
  const themeRef = useRef<HTMLDivElement>(null);
  const tenantFilterRef = useRef<HTMLDivElement>(null);

  // 页面标题：优先取菜单名称（与侧边栏一致），其次静态映射表，最后兑底
  const pageTitle =
    getMenuTitle(pathname) ||
    Object.entries(PAGE_TITLES).find(([path]) => pathname.startsWith(path))?.[1] ||
    '页面';

  // 超级管理员：加载所有租户列表
  useEffect(() => {
    if (user?.identityFlag === 'S') {
      systemApi.tenants.list({ pageNum: 1, pageSize: 999 }).then(res => {
        if (res?.rows) setAllTenants(res.rows);
      }).catch(() => {});
    }
  }, [user]);

  // 点击外部关闭下拉
  useEffect(() => {
    function handleClick(e: MouseEvent) {
      if (userRef.current && !userRef.current.contains(e.target as Node)) setShowUserMenu(false);
      if (themeRef.current && !themeRef.current.contains(e.target as Node)) setShowThemeMenu(false);
      if (tenantFilterRef.current && !tenantFilterRef.current.contains(e.target as Node)) setShowTenantFilter(false);
    }
    document.addEventListener('mousedown', handleClick);
    return () => document.removeEventListener('mousedown', handleClick);
  }, []);

  const handleLogout = () => { logout(); window.location.href = '/login'; };

  return (
    <header className="sticky top-0 z-20 h-[70px] bg-white border-b border-border-color flex items-center px-6 gap-3">
      {/* Hamburger */}
      <button onClick={toggleSidebar}
        className="p-2 rounded-md text-grey-400 hover:text-text-primary hover:bg-hover-color lg:hidden">
        <Menu size={20} />
      </button>

      {/* 页面标题 */}
      <h1 className="text-h5 text-text-primary font-semibold hidden sm:block">{pageTitle}</h1>

      <div className="flex-1" />
      
      {/* 当前企业标签（非管理员，仅展示） */}
      {(!user || user.identityFlag !== 'S') && activeTenant && (
        <div className={`hidden sm:inline-flex items-center gap-1.5 px-2.5 py-0.5 rounded-full text-caption font-medium ${TENANT_TAG_COLORS[activeTenant.tenantId % TENANT_TAG_COLORS.length]}`}>
          <Building2 size={14} className="flex-shrink-0" />
          <span className="max-w-[160px] truncate">{activeTenant.name}</span>
        </div>
      )}

      {/* 超级管理员：租户筛选下拉 */}
      {user?.identityFlag === 'S' && (
        <div className="relative" ref={tenantFilterRef}>
          <button onClick={() => setShowTenantFilter(!showTenantFilter)}
            className="flex items-center gap-2 px-3 py-1.5 rounded-md border border-border-color hover:border-primary/50 hover:bg-hover-color transition-colors text-left">
            <Building2 size={16} className="text-primary flex-shrink-0" />
            <span className="text-body text-text-primary font-medium max-w-[120px] truncate hidden sm:inline">
              {selectedTenantName || '全部租户'}
            </span>
            <ChevronDown size={14} className="text-grey-400 flex-shrink-0" />
          </button>
          {showTenantFilter && (
            <div className="absolute right-0 top-full mt-1 w-56 bg-white rounded-md shadow-dropdown border border-border-color p-1.5 animate-fade-in">
              <p className="px-3 py-1.5 text-caption text-grey-400 font-medium">筛选目标租户</p>
              <button
                onClick={() => { clearSelectedTenant(); setShowTenantFilter(false); }}
                className={cn(
                  'flex items-center gap-2 w-full px-3 py-2 rounded-sm text-body transition-colors',
                  !selectedTenantId ? 'bg-primary-50 text-primary' : 'text-text-primary hover:bg-hover-color'
                )}
              >
                <Building2 size={16} className="text-grey-400" />
                <span className="font-medium flex-1 min-w-0 truncate">全部租户</span>
                {!selectedTenantId && <Check size={14} className="text-primary ml-auto" />}
              </button>
              {allTenants.map((t) => (
                <button key={t.id}
                  onClick={() => { setSelectedTenant(t.id, t.name); setShowTenantFilter(false); }}
                  className={cn(
                    'flex items-center gap-2 w-full px-3 py-2 rounded-sm text-body transition-colors',
                    selectedTenantId === t.id ? 'bg-primary-50 text-primary' : 'text-text-primary hover:bg-hover-color'
                  )}
                >
                  <Building2 size={16} className={cn(
                    selectedTenantId === t.id ? 'text-primary' : 'text-grey-400'
                  )} />
                  <span className="font-medium flex-1 min-w-0 truncate">{t.name}</span>
                  {selectedTenantId === t.id && <Check size={14} className="text-primary ml-auto" />}
                </button>
              ))}
            </div>
          )}
        </div>
      )}

      {/* 手动锁屏 */}
      <button onClick={onLock} title="锁屏"
        className="p-2 rounded-md text-grey-400 hover:text-text-primary hover:bg-hover-color">
        <Lock size={20} />
      </button>

      {/* 主题切换 */}
      <div className="relative" ref={themeRef}>
        <button onClick={() => setShowThemeMenu(!showThemeMenu)}
          className="p-2 rounded-md text-grey-400 hover:text-text-primary hover:bg-hover-color">
          <Palette size={20} />
        </button>
        {showThemeMenu && (
          <div className="absolute right-0 top-full mt-1 w-48 bg-white rounded-md shadow-dropdown border border-border-color p-2 animate-fade-in">
            <p className="px-2 py-1 text-caption text-grey-400 font-medium">切换主题</p>
            {themes.map((t) => (
              <button key={t.value}
                onClick={() => { setTheme(t.value as typeof theme); setShowThemeMenu(false); }}
                className={cn('flex items-center gap-2 w-full px-2 py-1.5 rounded-sm text-body hover:bg-hover-color',
                  theme === t.value && 'bg-primary-50 text-primary')}>
                <span className="w-4 h-4 rounded-full border border-border-color" style={{ backgroundColor: t.color }} />
                {t.label}
              </button>
            ))}

            {/* 左侧菜单颜色：预设色板 + 自定义取色 */}
            <div className="mt-2 pt-2 border-t border-border-color">
              <p className="px-2 py-1 text-caption text-grey-400 font-medium">左侧菜单颜色</p>
              <div className="flex flex-wrap items-center gap-2 px-2 py-1.5">
                {SIDEBAR_PRESETS.map(p => (
                  <button
                    key={p.color}
                    title={p.label}
                    aria-label={`左侧菜单颜色 ${p.label}`}
                    onClick={() => setSidebarColor(p.color)}
                    className={cn(
                      'w-5 h-5 rounded-full border transition-transform hover:scale-110',
                      sidebarColor.toLowerCase() === p.color
                        ? 'ring-2 ring-primary ring-offset-1 border-transparent'
                        : 'border-border-color'
                    )}
                    style={{ backgroundColor: p.color }}
                  />
                ))}
                {/* 自定义：彩虹圆代表取色器，点击弹出系统调色盘 */}
                <label
                  title="自定义颜色"
                  className="relative w-5 h-5 rounded-full border border-dashed border-grey-400 cursor-pointer overflow-hidden"
                  style={{ background: 'conic-gradient(#f87171,#fbbf24,#34d399,#60a5fa,#a78bfa,#f87171)' }}
                >
                  <input
                    type="color"
                    value={sidebarColor}
                    onChange={e => setSidebarColor(e.target.value)}
                    aria-label="自定义左侧菜单颜色"
                    className="absolute inset-0 w-full h-full opacity-0 cursor-pointer"
                  />
                </label>
              </div>
            </div>
          </div>
        )}
      </div>

      {/* 用户下拉 */}
      <div className="relative" ref={userRef}>
        <button onClick={() => setShowUserMenu(!showUserMenu)}
          className="flex items-center gap-2 p-1.5 rounded-md hover:bg-hover-color">
          <div className="w-8 h-8 rounded-full bg-primary text-white flex items-center justify-center text-sm font-semibold">
            {(loginResponse?.nickName || user?.userName || 'U').charAt(0).toUpperCase()}
          </div>
          <div className="hidden lg:block text-left">
            <p className="text-body font-medium text-text-primary leading-tight">{loginResponse?.nickName || user?.userName || '用户'}</p>
            <p className="text-caption text-grey-400 leading-tight">
              {loginResponse?.deptName || loginResponse?.identityDesc || IDENTITY_DESC_FALLBACK[user?.identityFlag || ''] || '用户'}
            </p>
          </div>
          <ChevronDown size={14} className="text-grey-400 hidden lg:block" />
        </button>
        {showUserMenu && (
          <div className="absolute right-0 top-full mt-1 w-56 bg-white rounded-md shadow-dropdown border border-border-color p-1.5 animate-fade-in">
            <div className="px-3 py-2 border-b border-border-color mb-1">
              <p className="text-body font-medium text-text-primary">{loginResponse?.nickName || user?.userName}</p>
              <p className="text-caption text-grey-400">{loginResponse?.deptName || loginResponse?.identityDesc || IDENTITY_DESC_FALLBACK[user?.identityFlag || ''] || '用户'}</p>
            </div>
            <div className="border-t border-border-color mt-1 pt-1">
              <button onClick={handleLogout}
                className="flex items-center gap-2 w-full px-3 py-2 text-body text-error rounded-sm hover:bg-error-50">
                <LogOut size={16} /> 退出登录
              </button>
            </div>
          </div>
        )}
      </div>
    </header>
  );
}
