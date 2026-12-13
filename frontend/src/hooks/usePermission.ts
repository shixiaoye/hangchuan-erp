'use client';

import { useAuthStore } from '@/store/auth-store';
import { IdentityFlag } from '@/types/auth';
import { usePerms } from './usePerms';

/**
 * 权限检查钩子
 * 用于控制页面元素显示
 */
export function usePermission() {
  const { user, hasPermission } = useAuthStore();
  const { hasPerm } = usePerms();

  /**
   * 按钮级权限（PC 代录/审核按钮的唯一判据）
   *
   * 曾经这里用的是 hasRole()，按登录响应的 roles 做岗位匹配。但那套逻辑实际不起
   * 作用：一是所有 PC 岗位账号身份位都是 'L'，第一行短路就返回 true；二是登录响应
   * 里的 roles 是中文角色名（「仓库管理员」），拿 role_key（warehouse）去比永远不等。
   * 结果是 22 个代录/审核按钮对所有登录用户全显。
   *
   * 现在改成只认 perms：数据来自 bff_menu 的 F 型记录，经 /api/v1/bff/user/perms
   * 按 bff_role.menu_ids 聚合（已实测）。传多个权限串时命中任一即放行，语义等价于
   * 「该按钮允许多个岗位使用」。超管与通配符的兜底在 usePerms.hasPerm 内统一处理。
   */
  const can = (...perms: string[]): boolean => {
    if (perms.length === 0) return true;
    return perms.some((p) => hasPerm(p));
  };

  return {
    /** 当前用户身份 */
    identityFlag: user?.identityFlag,
    /** 是否有指定角色权限 */
    canAccess: (roles?: IdentityFlag[]) => hasPermission(roles),
    /** 是否为超级管理员 */
    isAdmin: user?.identityFlag === 'S',
    /** 是否为租户管理员 */
    isTenantAdmin: user?.identityFlag === 'L',
    /** 是否具备指定按钮权限 */
    can,
  };
}
