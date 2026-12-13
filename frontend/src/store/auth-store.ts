import { create } from 'zustand';
import { IdentityFlag, LoginResponse, UserInfo, TenantInfo } from '@/types/auth';
import { AUTH_TOKEN_KEY, AUTH_USER_KEY, TENANT_ID_KEY, ACTIVE_TENANT_KEY } from '@/lib/constants';
import { parseJwt } from '@/lib/utils';
import { clearPermsCache } from '@/hooks/usePerms';

interface AuthState {
  /** JWT token */
  token: string | null;
  /** 当前用户信息 */
  user: UserInfo | null;
  /** 登录响应完整数据 */
  loginResponse: LoginResponse | null;
  /** 当前活跃租户（管理员可切换） */
  activeTenant: TenantInfo | null;
  /** 用户可访问的所有租户列表 */
  availableTenants: TenantInfo[];
  /** 是否已初始化（从 localStorage 恢复） */
  initialized: boolean;

  /** 设置认证信息 */
  setAuth: (token: string, response: LoginResponse, tenants?: TenantInfo[]) => void;
  /** 切换活跃租户 */
  setActiveTenant: (tenant: TenantInfo) => void;
  /** 从 token 解析用户信息 */
  parseUserFromToken: (token: string) => UserInfo | null;
  /** 登出 */
  logout: () => void;
  /** 恢复登录态 */
  hydrate: () => void;
  /** 是否有权限 */
  hasPermission: (requiredRoles?: IdentityFlag[]) => boolean;
  /** 是否为指定身份 */
  isIdentity: (flag: IdentityFlag) => boolean;
}

export const useAuthStore = create<AuthState>((set, get) => ({
  token: null,
  user: null,
  loginResponse: null,
  activeTenant: null,
  availableTenants: [],
  initialized: false,

  setAuth: (token: string, response: LoginResponse, tenants?: TenantInfo[]) => {
    const user = get().parseUserFromToken(token);
    const availableTenants = tenants || [];
    // 默认活跃租户为登录响应的 tenantId
    const defaultTenant = availableTenants.find((t) => t.tenantId === response.tenantId) || null;
    localStorage.setItem(AUTH_TOKEN_KEY, token);
    localStorage.setItem(AUTH_USER_KEY, JSON.stringify(response));
    localStorage.setItem(TENANT_ID_KEY, String(response.tenantId));
    localStorage.setItem(ACTIVE_TENANT_KEY, JSON.stringify(defaultTenant));
    set({ token, user, loginResponse: response, activeTenant: defaultTenant, availableTenants, initialized: true });
  },

  setActiveTenant: (tenant: TenantInfo) => {
    localStorage.setItem(ACTIVE_TENANT_KEY, JSON.stringify(tenant));
    set({ activeTenant: tenant });
  },

  parseUserFromToken: (token: string): UserInfo | null => {
    const payload = parseJwt(token);
    if (!payload) return null;
    return {
      userId: (payload.userId || payload.user_id) as number,
      userName: (payload.userName || payload.user_name) as string,
      identityFlag: (payload.identityFlag || payload.identity_flag || 'L') as IdentityFlag,
      tenantId: (payload.tenantId || payload.tenant_id || 0) as number,
    };
  },

  logout: () => {
    clearPermsCache();
    localStorage.removeItem(AUTH_TOKEN_KEY);
    localStorage.removeItem(AUTH_USER_KEY);
    localStorage.removeItem(TENANT_ID_KEY);
    localStorage.removeItem(ACTIVE_TENANT_KEY);
    set({ token: null, user: null, loginResponse: null, activeTenant: null, availableTenants: [] });
  },

  hydrate: () => {
    const token = localStorage.getItem(AUTH_TOKEN_KEY);
    const userStr = localStorage.getItem(AUTH_USER_KEY);
    if (token && userStr) {
      try {
        const response = JSON.parse(userStr) as LoginResponse;
        const user = get().parseUserFromToken(token);
        // 恢复活跃租户
        const activeTenantStr = localStorage.getItem(ACTIVE_TENANT_KEY);
        const activeTenant = activeTenantStr ? JSON.parse(activeTenantStr) : null;
        // 旧缓存校准：租户名称以登录响应的 tenantName（后端租户表）为准
        if (activeTenant && response.tenantName && activeTenant.tenantId === response.tenantId) {
          activeTenant.name = response.tenantName;
        }
        set({ token, user, loginResponse: response, activeTenant, initialized: true });
        return;
      } catch {
        // 解析失败，清除
      }
    }
    set({ initialized: true });
  },

  hasPermission: (requiredRoles?: IdentityFlag[]) => {
    if (!requiredRoles || requiredRoles.length === 0) return true;
    const { user } = get();
    if (!user) return false;
    if (user.identityFlag === 'S') return true;
    return requiredRoles.includes(user.identityFlag);
  },

  isIdentity: (flag: IdentityFlag) => {
    return get().user?.identityFlag === flag;
  },
}));
