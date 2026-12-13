'use client';

import React, { useState, useEffect } from 'react';
import Link from 'next/link';
import { usePathname } from 'next/navigation';
import { cn } from '@/lib/utils';
import { useAuthStore } from '@/store/auth-store';
import { useThemeStore } from '@/store/theme-store';
import { useMenuStore, hydrateMenus } from '@/store/menu-store';
import { MenuItem } from '@/types/menu';
import { usePerms } from '@/hooks/usePerms';
import {
  LayoutDashboard, Settings, Users, Shield,
  Menu, Building2, Briefcase, Sliders, ChevronDown,
  Factory, ClipboardList, BookOpen, Workflow, Truck, ShoppingCart, Warehouse,
  Package, PackagePlus, PackageMinus, PackageCheck, ScanLine, Contact, Target,
  FileSignature, MessageSquare, AlertTriangle, FilePlus, FileText, Store,
  Server, FolderOpen, Boxes, Tags,
} from 'lucide-react';

/** Lucide 图标映射（key 使用 PascalCase，与 lucide 组件名一致） */
const iconMap: Record<string, React.ReactNode> = {
  LayoutDashboard: <LayoutDashboard size={20} />,
  Settings: <Settings size={20} />,
  Users: <Users size={20} />,
  Shield: <Shield size={20} />,
  Menu: <Menu size={20} />,
  Building2: <Building2 size={20} />,
  Briefcase: <Briefcase size={20} />,
  Sliders: <Sliders size={20} />,
  Factory: <Factory size={20} />,
  ClipboardList: <ClipboardList size={20} />,
  BookOpen: <BookOpen size={20} />,
  Workflow: <Workflow size={20} />,
  Truck: <Truck size={20} />,
  ShoppingCart: <ShoppingCart size={20} />,
  Warehouse: <Warehouse size={20} />,
  Package: <Package size={20} />,
  PackagePlus: <PackagePlus size={20} />,
  PackageMinus: <PackageMinus size={20} />,
  PackageCheck: <PackageCheck size={20} />,
  ScanLine: <ScanLine size={20} />,
  Contact: <Contact size={20} />,
  Target: <Target size={20} />,
  FileSignature: <FileSignature size={20} />,
  MessageSquare: <MessageSquare size={20} />,
  AlertTriangle: <AlertTriangle size={20} />,
  FilePlus: <FilePlus size={20} />,
  FileText: <FileText size={20} />,
  Store: <Store size={20} />,
  Server: <Server size={20} />,
  FolderOpen: <FolderOpen size={20} />,
  // 530 基础数据 / 532 物料分类 —— 库里早有值，缺映射导致侧栏空白
  Boxes: <Boxes size={20} />,
  Tags: <Tags size={20} />,
};

/** 图标名归一化：兼容 kebab-case（shopping-cart）与 PascalCase（ShoppingCart） */
function resolveIcon(name?: string) {
  if (!name) return null;
  const pascal = name.includes('-')
    ? name.split('-').map((p) => p.charAt(0).toUpperCase() + p.slice(1)).join('')
    : name.charAt(0).toUpperCase() + name.slice(1);
  return iconMap[pascal] || null;
}

/** 判断背景是否为浅色（sRGB 相对亮度），决定侧栏文字走深色还是浅色方案 */
function isLightColor(hex: string) {
  const match = /^#?([0-9a-f]{6})$/i.exec(hex.trim());
  if (!match) return true;
  const value = parseInt(match[1], 16);
  const r = (value >> 16) & 255;
  const g = (value >> 8) & 255;
  const b = value & 255;
  return (0.299 * r + 0.587 * g + 0.114 * b) / 255 > 0.6;
}

export function Sidebar() {
  const pathname = usePathname();
  const { user, token, loginResponse } = useAuthStore();
  const { sidebarCollapsed, toggleSidebar, sidebarColor } = useThemeStore();
  const { menus, fetchMenus } = useMenuStore();
  /** 用户手动开过的分组（key=分组标题）；未手动开过的分组走默认策略 */
  const [groupOpenOverride, setGroupOpenOverride] = useState<Record<string, boolean>>({});
  const [initialized, setInitialized] = useState(false);

  // 初始化菜单
  useEffect(() => {
    if (token && !initialized) {
      // 先从 localStorage 恢复
      const cached = hydrateMenus();
      if (cached.length > 0) {
        useMenuStore.setState({ menus: cached });
      }
      // 异步刷新
      fetchMenus();
      setInitialized(true);
    }
  }, [token, initialized, fetchMenus]);

  const { hasPerm } = usePerms();

  /** 分组内是否有当前路由（含详情/新建等子路径） */
  const containsPath = (item: MenuItem) =>
    (item.children ?? []).some(
      c => c.path && (pathname === c.path || pathname.startsWith(`${c.path}/`))
    );

  /**
   * 折叠判定：默认只展开「当前路由所在分组」，其余全收起（16 个业务页不再需要滚 1300px）；
   * 用户手动点过的分组以用户的选择为准，避免一点就跳路由时又被默认策略拉开。
   */
  const isOpenGroup = (item: MenuItem) =>
    groupOpenOverride[item.title] ?? containsPath(item);

  const toggleGroup = (item: MenuItem) =>
    setGroupOpenOverride(prev => ({ ...prev, [item.title]: !isOpenGroup(item) }));

  /** 渲染单个菜单项（叶子=链接，分组=可折叠把手） */
  const renderMenuItem = (item: MenuItem) => {
    const isActive = pathname === item.path;
    const hasChildren = !!item.children && item.children.length > 0;
    const isExpanded = hasChildren && isOpenGroup(item);
    const childActive = hasChildren && containsPath(item);

    return (
      <div key={item.id}>
        {!hasChildren ? (
          <Link
            href={item.path || '#'}
            className={cn(
              'flex items-center gap-3 px-3 py-2.5 mx-3 mb-0.5 rounded-md text-body transition-colors',
              isActive
                ? 'bg-primary text-white shadow-sm'
                : 'text-[var(--sidebar-fg)] hover:text-[var(--sidebar-accent)] hover:bg-[var(--sidebar-hover)]'
            )}
          >
            <span className="flex-shrink-0 w-5 h-5 flex items-center justify-center">
              {resolveIcon(item.icon)}
            </span>
            {!sidebarCollapsed && (
              <span className="flex-1 truncate">{item.title}</span>
            )}
          </Link>
        ) : (
          <>
            <button
              onClick={() => toggleGroup(item)}
              aria-expanded={isExpanded}
              title={`${item.title}（${isExpanded ? '收起' : '展开'}）`}
              className={cn(
                'flex items-center gap-3 w-full px-3 py-2.5 mx-3 mb-0.5 rounded-md text-body transition-colors',
                childActive
                  ? 'text-[var(--sidebar-accent)] font-medium hover:bg-[var(--sidebar-hover)]'
                  : 'text-[var(--sidebar-fg)] hover:text-[var(--sidebar-accent)] hover:bg-[var(--sidebar-hover)]'
              )}
              style={{ width: sidebarCollapsed ? 'auto' : 'calc(100% - 24px)' }}
            >
              <span className="flex-shrink-0 w-5 h-5 flex items-center justify-center">
                {resolveIcon(item.icon)}
              </span>
              {!sidebarCollapsed && (
                <>
                  <span className="flex-1 truncate text-left">{item.title}</span>
                  <ChevronDown
                    size={16}
                    className={cn('transition-transform', isExpanded && 'rotate-180')}
                  />
                </>
              )}
            </button>
            {/* 收起图标栏时也要能展开（否则折叠后无入口可用），但图标栏不做缩进，避免子项溢出 */}
            {isExpanded && item.children && (
              <div className={cn(!sidebarCollapsed && 'ml-4 border-l border-[var(--sidebar-border)] pl-1')}>
                {item.children.map((child) => renderMenuItem(child))}
              </div>
            )}
          </>
        )}
      </div>
    );
  };

  if (!user) return null;

  /** 过滤菜单树：隐藏项不展示；按钮类型(F)再按 perms 校验（导航菜单 M/C 由后端 roles 下发） */
  const filterMenusByPerm = (items: MenuItem[]): MenuItem[] => {
    return items
      // 用 !== false 而非 truthy 判断：菜单管理页/本地旧缓存可能不带 visible 字段，缺字段时保持可见
      .filter(item => item.visible !== false)
      .filter(item => {
        // 只有按钮类型(F)才做 perms 检查，导航菜单(M/C)由后端角色过滤
        if (item.type === 'F' && item.perms) return hasPerm(item.perms);
        return true;
      })
      .map(item => ({
        ...item,
        children: item.children ? filterMenusByPerm(item.children) : undefined,
      }));
  };

  const rootItems = filterMenusByPerm((menus ?? []).filter(m => !m.parentId));

  const sidebarLight = isLightColor(sidebarColor);
  // 用 CSS 变量驱动侧栏配色：换背景色时文字、hover、分割线自动适配明暗
  const sidebarVars = {
    '--sidebar-bg': sidebarColor,
    '--sidebar-fg': sidebarLight ? '#5A6A85' : 'rgba(255,255,255,0.72)',
    '--sidebar-fg-strong': sidebarLight ? '#2A3547' : '#FFFFFF',
    '--sidebar-accent': sidebarLight ? 'var(--color-primary)' : '#FFFFFF',
    '--sidebar-hover': sidebarLight ? '#f6f9fc' : 'rgba(255,255,255,0.10)',
    '--sidebar-border': sidebarLight ? '#e5eaef' : 'rgba(255,255,255,0.14)',
  } as React.CSSProperties;

  return (
    <aside
      className={cn(
        'fixed left-0 top-0 h-screen border-r z-30 transition-all duration-300 flex flex-col',
        sidebarCollapsed ? 'w-sidebar-collapsed' : 'w-sidebar'
      )}
      style={{ ...sidebarVars, backgroundColor: 'var(--sidebar-bg)', borderColor: 'var(--sidebar-border)' }}
    >
      {/* Logo */}
      <div className="flex items-center h-[70px] px-4 border-b border-[var(--sidebar-border)]">
        <Link href="/dashboard" className="flex items-center gap-2">
          <div className="w-8 h-8 rounded-md bg-primary flex items-center justify-center text-white font-bold text-sm">
            桁
          </div>
          {!sidebarCollapsed && (
            <span className="text-h6 text-[var(--sidebar-fg-strong)] font-bold">桁川ERP管理</span>
          )}
        </Link>
        <button
          onClick={toggleSidebar}
          className="ml-auto p-1.5 rounded-md text-[var(--sidebar-fg)] hover:text-[var(--sidebar-fg-strong)] hover:bg-[var(--sidebar-hover)] hidden lg:block"
        >
          <Menu size={18} />
        </button>
      </div>

      {/* 导航菜单：分组统一走可折叠渲染（以前分组在这里被无条件平铺，accordion 分支根本走不到） */}
      <nav className="flex-1 overflow-y-auto py-4 sidebar-scroll">
        {rootItems.map((item) => renderMenuItem(item))}
      </nav>

      {/* 底部用户信息 */}
      {!sidebarCollapsed && (
        <div className="border-t border-[var(--sidebar-border)] p-4">
          <div className="flex items-center gap-3">
            <div
              className={cn(
                'w-9 h-9 rounded-full flex items-center justify-center text-sm font-semibold',
                sidebarLight ? 'bg-primary-50 text-primary' : 'bg-white/15 text-white'
              )}
            >
              {(loginResponse?.nickName || user?.userName || '用').charAt(0)}
            </div>
            <div className="flex-1 min-w-0">
              <p className="text-body font-medium text-[var(--sidebar-fg-strong)] truncate">
                {loginResponse?.nickName || user?.userName || ''}
              </p>
              <p className="text-caption text-[var(--sidebar-fg)]">
                {loginResponse?.deptName || loginResponse?.identityDesc || (user?.identityFlag === 'S' ? '超级管理员' : '租户管理员')}
              </p>
            </div>
          </div>
        </div>
      )}
    </aside>
  );
}
