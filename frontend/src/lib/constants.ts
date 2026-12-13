// ===== 身份标识常量（与 Go 后端一致） =====
// S=超级管理员（平台级） L=租户管理员
export const IDENTITY = {
  SUPER_ADMIN: 'S' as const,
  TENANT_ADMIN: 'L' as const,
} as const;

// ===== API 基础路径 =====
// 优先级：运行时动态配置（/api/client-config 注入） > 构建时环境变量 NEXT_PUBLIC_API_BASE > 默认值
export const API_BASE = process.env.NEXT_PUBLIC_API_BASE || 'http://127.0.0.1:8080';
export const API_PREFIX = '/api/v1';

// 运行时后端地址（部署时通过环境变量注入，无需重新构建）
let runtimeApiBase = '';

export function setRuntimeApiBase(base: string) {
  if (base && base.trim()) {
    runtimeApiBase = base.trim().replace(/\/+$/, '');
  }
}

export function getApiBase(): string {
  return runtimeApiBase || API_BASE;
}

// ===== BFF 路径 =====
export const BFF_PREFIX = `${API_PREFIX}/bff`;

// ===== 认证相关 =====
export const AUTH_TOKEN_KEY = 'cztsy_token';
export const AUTH_USER_KEY = 'cztsy_user';
export const TENANT_ID_KEY = 'cztsy_tenant_id';
export const ACTIVE_TENANT_KEY = 'cztsy_active_tenant';

// ===== 路由守卫白名单 =====
export const PUBLIC_ROUTES = ['/login'];

// ===== 菜单基础路径 =====
export const ROUTES = {
  DASHBOARD: '/dashboard',
  USERS: '/system/users',
  ROLES: '/system/roles',
  MENUS: '/system/menus',
  DEPTS: '/system/depts',
  POSTS: '/system/posts',
  CONFIGS: '/system/config',
  TENANTS: '/system/tenants',
  STORAGE: '/system/storage',
  FILES: '/system/files',
} as const;

// ===== 页面标题映射 =====
// 兜底映射：正常情况由菜单表动态提供标题，此处保证菜单未加载时也能正确显示
export const PAGE_TITLES: Record<string, string> = {
  [ROUTES.DASHBOARD]: '工作台',
  [ROUTES.USERS]: '用户管理',
  [ROUTES.ROLES]: '角色管理',
  [ROUTES.MENUS]: '菜单管理',
  [ROUTES.DEPTS]: '部门管理',
  [ROUTES.POSTS]: '岗位管理',
  [ROUTES.CONFIGS]: '参数配置',
  [ROUTES.TENANTS]: '租户管理',
  [ROUTES.STORAGE]: '文件存储',
  [ROUTES.FILES]: '文件管理',
  // 生产管理
  '/production/orders': '生产订单',
  '/production/boms': 'BOM 管理',
  // 业务管理
  '/business/customers': '客户管理',
  '/business/intents': '销售意向',
  '/business/contracts': '合同管理',
  '/business/followups': '客户跟进',
  // 采购管理
  '/purchase/shortages': '缺料池',
  '/purchase/requests': '采购申请',
  '/purchase/orders': '采购订单',
  '/purchase/suppliers': '供应商管理',
  // 仓库管理
  '/warehouse/inventory': '库存总览',
  '/warehouse/submits': '送货单',
  '/warehouse/inbounds': '入库单',
  '/warehouse/outbounds': '出库单',
  '/warehouse/requisitions': '领料单',
  '/warehouse/checks': '盘点管理',
};
