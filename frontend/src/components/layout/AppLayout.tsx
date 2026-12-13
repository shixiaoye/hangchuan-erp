'use client';

import React, { useEffect, useRef, useState } from 'react';
import { useRouter, usePathname } from 'next/navigation';
import { Sidebar } from './Sidebar';
import { Header } from './Header';
import { LockScreen } from './LockScreen';
import { useAuthStore } from '@/store/auth-store';
import { useThemeStore } from '@/store/theme-store';
import { systemApi } from '@/lib/api';
import { PUBLIC_ROUTES } from '@/lib/constants';

interface AppLayoutProps {
  children: React.ReactNode;
}

/**
 * 应用主布局
 * 包含: 侧边栏(固定定位) + 顶栏 + 内容区
 * 内容区通过 margin-left 跟随侧边栏宽度变化
 * 对应 modernize-v2 FullLayout.vue 结构
 */
export function AppLayout({ children }: AppLayoutProps) {
  const router = useRouter();
  const pathname = usePathname();
  const { token, initialized, hydrate } = useAuthStore();
  const { sidebarCollapsed } = useThemeStore();

  // 锁屏状态：lockMinutes>0 启用，无操作超过该分钟数自动锁屏
  const [locked, setLocked] = useState(false);
  const [lockMinutes, setLockMinutes] = useState(0);
  const lastActiveRef = useRef(0);

  // 拉取锁屏参数（sys.lock.screenMinutes，0/未配置 = 不启用锁屏）
  useEffect(() => {
    if (!token) return;
    let cancelled = false;
    systemApi.configs
      .list({ pageNum: 1, pageSize: 50 })
      .then((res) => {
        if (cancelled) return;
        const item = res.rows?.find((c) => c.configKey === 'sys.lock.screenMinutes');
        const v = Number.parseInt(item?.configValue ?? '0', 10);
        setLockMinutes(Number.isFinite(v) && v > 0 ? v : 0);
      })
      .catch(() => {});
    return () => {
      cancelled = true;
    };
  }, [token]);

  // 全局无操作计时：监听用户活动，超时弹出锁屏
  useEffect(() => {
    if (!token || lockMinutes <= 0) return;
    // 首次启用时初始化计时基准
    if (lastActiveRef.current === 0) {
      lastActiveRef.current = Date.now();
    }
    const onActivity = () => {
      lastActiveRef.current = Date.now();
    };
    const events: (keyof WindowEventMap)[] = [
      'mousemove',
      'mousedown',
      'keydown',
      'click',
      'scroll',
      'touchstart',
      'wheel',
    ];
    events.forEach((e) => window.addEventListener(e, onActivity, { passive: true }));
    const timer = setInterval(() => {
      if (Date.now() - lastActiveRef.current >= lockMinutes * 60 * 1000) {
        setLocked(true);
      }
    }, 10 * 1000);
    return () => {
      events.forEach((e) => window.removeEventListener(e, onActivity));
      clearInterval(timer);
    };
  }, [token, lockMinutes]);

  // 解锁成功：重置计时并关闭遮罩
  const handleUnlock = () => {
    lastActiveRef.current = Date.now();
    setLocked(false);
  };

  // 初始化：从 localStorage 恢复登录态
  useEffect(() => {
    hydrate();
  }, [hydrate]);

  // 未登录且非公开路由 → 重定向到登录页（在 effect 中执行，避免 render 中调用 router.push）
  useEffect(() => {
    if (initialized && !token && !PUBLIC_ROUTES.includes(pathname)) {
      router.push('/login');
    }
  }, [initialized, token, pathname, router]);

  // 未初始化完成，显示加载
  if (!initialized) {
    return (
      <div className="h-screen flex items-center justify-center bg-background">
        <div className="flex flex-col items-center gap-3">
          <div className="w-10 h-10 border-4 border-primary border-t-transparent rounded-full animate-spin" />
          <p className="text-body text-grey-400">加载中...</p>
        </div>
      </div>
    );
  }

  // 未登录且非公开路由 → 在 effect 中已处理重定向，此处什么都不渲染
  if (!token && !PUBLIC_ROUTES.includes(pathname)) {
    return null;
  }

  // 登录页使用空布局
  if (pathname === '/login') {
    return <>{children}</>;
  }

  return (
    <div className="min-h-screen bg-grey-100">
      <Sidebar />
      {/* 右侧内容: margin-left 跟随侧边栏宽度，transition 实现平滑伸缩 */}
      <div
        className="app-content transition-all duration-300"
        style={{ marginLeft: sidebarCollapsed ? '65px' : '270px' }}
      >
        <Header onLock={() => setLocked(true)} />
        <main className="page-wrapper">
          {children}
        </main>
      </div>
      {/* 无操作超时锁屏遮罩（参数 sys.lock.screenMinutes 配置，0 不启用） */}
      {locked && <LockScreen onUnlock={handleUnlock} />}
    </div>
  );
}
