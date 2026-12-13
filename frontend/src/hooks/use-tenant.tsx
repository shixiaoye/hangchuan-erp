'use client';

import { useEffect, useMemo, useState } from 'react';
import { systemApi, SysTenantData } from '@/lib/api';
import { useTenantFilterStore } from '@/store/tenant-filter-store';
import { usePermission } from '@/hooks/usePermission';

/**
 * 业务列表页租户钩子
 * - 加载租户列表（bff_tenant，跨库无法 JOIN，租户名走前端映射）
 * - 提供 isAdmin（超级管理员 S）、selectedTenantId（顶栏筛选值）
 * - tenantParams(params)：请求参数注入 tenantId（非管理员强制本租户由后端兜底）
 * - tenantName(id)：租户 ID -> 名称映射
 * - TenantHeader/tenantCell：租户列 JSX 辅助（仅 S 显示）
 */
export function useTenant() {
  const { isAdmin } = usePermission();
  const { selectedTenantId, selectedTenantName } = useTenantFilterStore();
  const [tenants, setTenants] = useState<SysTenantData[]>([]);

  useEffect(() => {
    systemApi.tenants.list({ pageNum: 1, pageSize: 200 })
      .then(r => setTenants(r.rows || []))
      .catch(() => { /* ignore */ });
  }, []);

  /** 租户 ID -> 名称（未知租户返回 '-'） */
  const tenantName = useMemo(() => {
    const map = new Map(tenants.map(t => [t.id, t.name]));
    return (id?: number | null) => (id && map.get(id)) || '-';
  }, [tenants]);

  /** 请求参数注入：S 选中目标租户时传 tenantId */
  const tenantParams = (params: Record<string, unknown>) => {
    if (selectedTenantId) params.tenantId = selectedTenantId;
    return params;
  };

  /** 租户列表表头（仅 S 显示） */
  const TenantHeader = isAdmin ? (
    <th className="text-left py-3 px-3 text-caption font-medium text-grey-400 uppercase">租户</th>
  ) : null;

  /** 租户列表单元格（仅 S 显示） */
  const tenantCell = (tenantId?: number | null) =>
    isAdmin ? <td className="py-3 px-3 text-body text-grey-500">{tenantName(tenantId)}</td> : null;

  return {
    /** 是否为超级管理员（S） */
    isAdmin,
    /** 顶栏筛选的目标租户 ID（0=查看全部） */
    selectedTenantId,
    /** 顶栏筛选的目标租户名称 */
    selectedTenantName,
    /** 全部租户列表 */
    tenants,
    /** 租户 ID -> 名称 */
    tenantName,
    /** 请求参数注入 */
    tenantParams,
    /** 租户列表表头 JSX（非 S 为 null） */
    TenantHeader,
    /** 租户列表单元格 JSX（非 S 为 null） */
    tenantCell,
  };
}
