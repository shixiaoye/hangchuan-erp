import { create } from 'zustand';

/**
 * 租户筛选 Store
 * 超级管理员(S)可以通过此 store 设置当前要管理的目标租户，
 * 系统管理各页面读取此值并自动在 API 请求中加入 tenantId 筛选参数，
 * 实现"按租户做数据隔离"的效果。
 */
interface TenantFilterState {
  /** 选中的目标租户 ID（0 表示查看全部） */
  selectedTenantId: number;
  /** 选中的目标租户名称 */
  selectedTenantName: string;
  /** 设置筛选租户 */
  setSelectedTenant: (tenantId: number, tenantName: string) => void;
  /** 清除筛选（查看全部） */
  clearSelectedTenant: () => void;
}

export const useTenantFilterStore = create<TenantFilterState>((set) => ({
  selectedTenantId: 0,
  selectedTenantName: '',
  setSelectedTenant: (tenantId: number, tenantName: string) => {
    set({ selectedTenantId: tenantId, selectedTenantName: tenantName });
  },
  clearSelectedTenant: () => {
    set({ selectedTenantId: 0, selectedTenantName: '' });
  },
}));
