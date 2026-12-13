'use client';

import React from 'react';
import { AppLayout } from '@/components/layout/AppLayout';

/**
 * 主导航区域布局
 * 包含侧边栏(从 modernize-v2 VerticalSidebar 迁移)
 * 顶栏(从 modernize-v2 VerticalHeader 迁移)
 * 内容区(从 modernize-v2 page-wrapper 迁移)
 */
export default function DashboardLayout({
  children,
}: {
  children: React.ReactNode;
}) {
  return <AppLayout>{children}</AppLayout>;
}
