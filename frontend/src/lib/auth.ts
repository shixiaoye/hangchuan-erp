/**
 * 认证工具函数
 * 用于服务端组件、中间件和客户端
 */

import { IdentityFlag } from '@/types/auth';

/** 身份标识中文名 */
export function getIdentityLabel(flag: IdentityFlag): string {
  const labels: Record<IdentityFlag, string> = {
    S: '超级管理员',
    L: '租户管理员',
  };
  return labels[flag] || flag;
}

/** 身份标识对应的 Tailwind 颜色类名 */
export function getIdentityBadgeClass(flag: IdentityFlag): string {
  const classes: Record<IdentityFlag, string> = {
    S: 'bg-error-50 text-error',
    L: 'bg-primary-50 text-primary',
  };
  return classes[flag] || 'bg-grey-100 text-grey-600';
}
