'use client';

import React from 'react';
import { usePerms } from '@/hooks/usePerms';

interface PermCheckProps {
  /** 所需权限标识，例如 "system:user:list" */
  perm: string;
  /** 有权限时渲染的内容 */
  children: React.ReactNode;
  /** 无权限时渲染的内容（默认 null 隐藏） */
  fallback?: React.ReactNode;
}

/**
 * PermCheck - 按钮级权限控制组件
 *
 * 用法：
 * ```tsx
 * <PermCheck perm="system:user:add">
 *   <Button>新增用户</Button>
 * </PermCheck>
 * ```
 */
export function PermCheck({ perm, children, fallback = null }: PermCheckProps) {
  const { hasPerm, loading } = usePerms();

  // 加载中不渲染，避免闪烁
  if (loading) return null;

  return hasPerm(perm) ? <>{children}</> : <>{fallback}</>;
}
