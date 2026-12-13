// ===== 身份标识（与 Go 后端 Claims.IdentityFlag 一致） =====
// S=超级管理员（平台级） L=租户管理员
export type IdentityFlag = 'S' | 'L';

export const IDENTITY_LABELS: Record<IdentityFlag, string> = {
  S: '超级管理员',
  L: '租户管理员',
};

export const IDENTITY_COLORS: Record<IdentityFlag, string> = {
  S: 'error',
  L: 'primary',
};

// ===== 登录请求（与 Go AppLoginBody 一致） =====
export interface LoginRequest {
  username: string;
  password: string;
  captchaCode: string;
  uuid: string;
}

// ===== 登录响应（与 Go LoginResponse 一致） =====
export interface LoginResponse {
  token: string;
  tokenType: string;
  userId: number;
  userName: string;
  nickName: string;
  avatar: string;
  identityFlags: string;
  /** 身份描述（超级管理员/租户管理员），优先于 identityFlags 映射 */
  identityDesc?: string;
  tenantId: number;
  /** 所属租户名称（bff_tenant.name，登录响应动态返回） */
  tenantName?: string;
  /** 所属部门名称（bff_dept.name，登录响应动态返回） */
  deptName?: string;
  roles: string[];
  permissions: string[];
}

// ===== JWT 解析后的用户信息（与 Go Claims 一致） =====
export interface UserInfo {
  userId: number;
  userName: string;
  identityFlag: IdentityFlag;
  tenantId: number;
}

// ===== 租户/企业信息 =====
export interface TenantInfo {
  tenantId: number;
  name: string;
  description?: string;
}

// ===== 路由权限配置 =====
export interface RoutePermission {
  roles?: IdentityFlag[];
  permissions?: string[];
}

// ===== 验证码响应 =====
export interface CaptchaResponse {
  uuid: string;
  img: string; // base64 PNG
}
