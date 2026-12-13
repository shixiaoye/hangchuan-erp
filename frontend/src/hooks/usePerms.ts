'use client';

import { useState, useEffect } from 'react';
import { systemApi } from '@/lib/api';
import { useAuthStore } from '@/store/auth-store';

/** 模块级缓存，避免多个组件重复请求 */
let cachedPerms: string[] | null = null;
let loadingPromise: Promise<string[]> | null = null;

/**
 * usePerms - 获取当前用户的按钮级权限列表
 *
 * 特性：
 * - 自动缓存结果，避免重复请求
 * - 多个组件同时调用时共享同一个请求
 * - 返回 hasPerm(perm) 方法用于检查权限
 */
export function usePerms() {
  const { user } = useAuthStore();
  const [perms, setPerms] = useState<string[]>(cachedPerms || []);
  const [loading, setLoading] = useState(!cachedPerms);

  useEffect(() => {
    if (cachedPerms) {
      setPerms(cachedPerms);
      setLoading(false);
      return;
    }
    if (!loadingPromise) {
      loadingPromise = systemApi.userPerms.get().catch(() => []);
    }
    loadingPromise.then((data) => {
      const safe = data || [];
      cachedPerms = safe;
      setPerms(safe);
      setLoading(false);
    });
  }, []);

  /**
   * 按钮级权限判定（数据源：bff_menu 的 F 型记录，经 /user/perms 按角色聚合）
   *
   * 超级管理员（identityFlag='S'）的 bff_role.menu_ids 历史上为空，接口只会返回空
   * 数组，因此必须按身份位直接放行，否则超管的所有录入按钮会集体消失。
   * 'L' 不能当管理员用——实测所有 PC 岗位账号（仓库管理员、采购员、业务员）
   * 身份位都是 'L'，它只表示「PC 端登录身份」。
   */
  const hasPerm = (perm: string): boolean => {
    if (user?.identityFlag === 'S') return true;
    return perms.includes('*:*:*') || perms.includes(perm);
  };

  return { perms, loading, hasPerm };
}

/** 清除权限缓存（登出时调用） */
export function clearPermsCache() {
  cachedPerms = null;
  loadingPromise = null;
}
