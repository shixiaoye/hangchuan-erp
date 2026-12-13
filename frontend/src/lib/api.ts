/**
 * API 请求封装
 * 对接后端 Go 微服务（网关 8080）
 * 兼容 Go AppResult 和 TableDataInfo 响应格式
 */

import { ApiResponse, PageResponse, PageParams } from '@/types/api';
import { MenuItem } from '@/types/menu';
export type { MenuItem };
import { AUTH_TOKEN_KEY, getApiBase, BFF_PREFIX } from './constants';

/** 请求选项 */
interface RequestOptions {
  /** 是否跳过 token 检查 */
  noAuth?: boolean;
  /** 401 时不触发全局跳转登录页，仅抛出业务错误（登录接口使用） */
  skip401?: boolean;
  /** 自定义基础路径 */
  baseUrl?: string;
  /** 请求超时（ms） */
  timeout?: number;
  /** HTTP 方法 */
  method?: string;
  /** 请求体 */
  body?: BodyInit | null;
  /** 自定义请求头 */
  headers?: Record<string, string>;
  /** 信号 */
  signal?: AbortSignal;
}

/** 自定义错误类 */
export class ApiError extends Error {
  constructor(
    public code: number,
    message: string,
    public data?: unknown
  ) {
    super(message);
    this.name = 'ApiError';
  }
}

/** 获取认证头 */
function getAuthHeaders(): Record<string, string> {
  const headers: Record<string, string> = {};
  const token = localStorage.getItem(AUTH_TOKEN_KEY);
  if (token) {
    headers['Authorization'] = `Bearer ${token}`;
  }
  return headers;
}

/** 清空登录态并跳转登录页（携带提示信息，登录页展示） */
function redirectToLogin(message: string): void {
  if (typeof window === 'undefined') return;
  localStorage.removeItem(AUTH_TOKEN_KEY);
  window.location.href = `/login?msg=${encodeURIComponent(message)}`;
}

/**
 * 基础请求方法
 * - 自动添加 JWT Authorization 头
 * - 统一错误处理
 * - 与 Go BFF 的 AppResult 格式兼容
 */
export async function request<T = unknown>(
  url: string,
  options: RequestOptions = {}
): Promise<T> {
  const {
    noAuth = false,
    skip401 = false,
    baseUrl = getApiBase(),
    timeout = 30000,
    headers: extraHeaders = {},
    ...rest
  } = options;

  const controller = new AbortController();
  const timeoutId = setTimeout(() => controller.abort(), timeout);

  try {
    // 合并请求头：FormData 不手动设置 Content-Type（让浏览器自动处理 multipart boundary）
    const finalHeaders: Record<string, string> = {
      ...extraHeaders,
    };
    if (!(rest.body instanceof FormData)) {
      finalHeaders['Content-Type'] = 'application/json';
    }
    if (!noAuth) {
      Object.assign(finalHeaders, getAuthHeaders());
    }

    const response = await fetch(`${baseUrl}${url}`, {
      ...rest,
      headers: finalHeaders,
      signal: controller.signal,
    });

    clearTimeout(timeoutId);

    if (!response.ok) {
      // 先尝试读取 JSON body 中的业务错误信息
      let bodyMsg = '';
      try {
        const body = await response.json();
        bodyMsg = body.msg || '';
      } catch {
        // JSON 解析失败，忽略
      }

      if (response.status === 401) {
        // 登录等明确传入 skip401 的请求：不触发全局跳转，仅抛出业务错误
        if (!skip401) {
          redirectToLogin(bodyMsg || '登录已过期，请重新登录');
        }
        throw new ApiError(401, bodyMsg || '登录已过期，请重新登录');
      }
      if (response.status === 403) {
        throw new ApiError(403, bodyMsg || '无权限访问');
      }
      throw new ApiError(response.status, bodyMsg || `HTTP ${response.status}: ${response.statusText}`);
    }

    const result: ApiResponse<T> = await response.json();

    // 业务错误（Go AppResult.code != 200）
    if (result.code !== 200) {
      // Go 网关对未认证返回 HTTP 200 + body.code=401（令牌无效/缺失），需同样触发登录跳转
      if (result.code === 401 && !skip401) {
        redirectToLogin(result.msg || '登录已过期，请重新登录');
      }
      throw new ApiError(result.code, result.msg, result.data);
    }

    return result.data;
  } catch (error) {
    clearTimeout(timeoutId);
    if (error instanceof ApiError) throw error;
    if ((error as Error).name === 'AbortError') {
      throw new ApiError(408, '请求超时');
    }
    throw new ApiError(500, (error as Error).message || '网络错误');
  }
}

// ===== 便捷方法 =====

/** GET 请求 */
export function get<T = unknown>(url: string, params?: Record<string, unknown>, options?: RequestOptions) {
  // 过滤 undefined/null/空串：URLSearchParams 会把 undefined 序列化成字符串 "undefined"，
  // 后端 keyword 等筛选条件会因此变成 LIKE '%undefined%'，导致查询结果为空。
  const search = new URLSearchParams();
  Object.entries(params || {}).forEach(([k, v]) => {
    if (v !== undefined && v !== null && v !== '') {
      search.append(k, String(v));
    }
  });
  const qs = search.toString();
  return request<T>(`${url}${qs ? `?${qs}` : ''}`, { method: 'GET', ...options });
}

/** POST 请求 */
export function post<T = unknown>(url: string, data?: unknown, options?: RequestOptions) {
  // 租户参数提取到 URL query：后端 tenant.FromRequest 仅从 query 读取 tenantId（POST body 不生效），
  // body 保留 tenantId 供 BodyTenantID（创建/更新指定租户归属）使用
  let finalUrl = url;
  const body = data as Record<string, unknown> | undefined;
  if (body && body.tenantId !== undefined && body.tenantId !== null && body.tenantId !== '') {
    finalUrl += (finalUrl.includes('?') ? '&' : '?') + `tenantId=${encodeURIComponent(String(body.tenantId))}`;
  }
  return request<T>(finalUrl, {
    method: 'POST',
    body: data ? JSON.stringify(data) : undefined,
    ...options,
  });
}

/** PUT 请求 */
export function put<T = unknown>(url: string, data?: unknown, options?: RequestOptions) {
  return request<T>(url, {
    method: 'PUT',
    body: data ? JSON.stringify(data) : undefined,
    ...options,
  });
}

/** DELETE 请求 */
export function del<T = unknown>(url: string, options?: RequestOptions) {
  return request<T>(url, { method: 'DELETE', ...options });
}

/**
 * 分页查询 - 兼容 Go TableDataInfo 格式
 */
export async function getPage<T = unknown>(
  url: string,
  params: PageParams = {},
  options?: RequestOptions
): Promise<PageResponse<T>> {
  const query = '?' + new URLSearchParams(
    Object.entries(params).reduce((acc, [k, v]) => {
      if (v !== undefined && v !== null && v !== '') {
        acc[k] = String(v);
      }
      return acc;
    }, {} as Record<string, string>)
  ).toString();

  const headers: Record<string, string> = {
    'Content-Type': 'application/json',
    ...getAuthHeaders(),
    ...(options?.headers || {}),
  };

  const response = await fetch(`${getApiBase()}${url}${query}`, { headers });
  if (!response.ok) {
    throw new ApiError(response.status, `HTTP ${response.status}`);
  }
  return response.json();
}

// ===== 系统管理数据类型 =====

export interface SysUserData {
  id: number;
  username: string;
  nickName: string;
  email: string;
  phone: string;
  status: string;
  roleIds: number[];
  roles: string[];
  allowedApps: string[];
  deptId: number;
  deptName?: string;
  tenantId: number;
  tenantName?: string;
  createTime: string;
  updateTime: string;
}

export interface SysRoleData {
  id: number;
  name: string;
  key: string;
  status: string;
  sort: number;
  tenantId: number;
  tenantName?: string;
  menuIds: number[];
  dataScope: string;
  remark: string;
}

export interface SysDeptData {
  id: number;
  parentId: number;
  name: string;
  sort: number;
  status: string;
  tenantId: number;
  tenantName?: string;
  leader: string;
  phone: string;
  email: string;
  children?: SysDeptData[];
}

export interface SysPostData {
  id: number;
  name: string;
  code: string;
  sort: number;
  status: string;
  tenantId: number;
  tenantName?: string;
  remark: string;
}

export interface SysTenantData {
  id: number;
  name: string;
  description: string;
  status: string;
  createTime: string;
  updateTime: string;
}

export interface SysConfigData {
  id: number;
  name: string;
  configKey: string;
  configValue: string;
  type: string;
  status: string;
  remark: string;
}

// ===== 系统消息（发送任务） =====

export interface SendTaskPayload {
  title: string;
  content: string;
  scope: 'all' | 'app' | 'users';
  app?: string;
  receiverIds?: number[];
  /** 定时发送时间（空=立即发送） */
  sendTime?: string;
  createBy?: string;
}

export interface SendTaskResult {
  id: number;
  status: string;
  scheduled?: boolean;
  sentCount?: number;
  failMsg?: string;
}

export interface SendTaskData {
  id: number;
  title: string;
  content: string;
  scope: 'all' | 'app' | 'users';
  app: string;
  receiverIds: string;
  sendTime: string | null;
  status: string; // 0=待发送 1=已发送 2=已取消
  sentCount: number;
  storeStatus: string; // 信息落库 1=成功 0=失败
  pushStatus: string; // 极光推送 1=成功 0=失败
  failMsg: string;
  createBy: string;
  createTime: string;
  sentTime: string | null;
}

export interface AppUserItem {
  id: number;
  username?: string;
  nickName?: string;
  /** 供应商时返回 supplier_name */
  name?: string;
}

// ===== 工作台统计 =====

export interface NameValueItem {
  name: string;
  value: number;
}

export interface DashboardStats {
  followUpCount: number;
  todayFollowUpCount: number;
  contractCount: number;
  contractAmount: number;
  intentCount: number;
  customerCount: number;
  productionOrderCount: number;
  pendingProductionCount: number;
  inProgressCount: number;
  completedCount: number;
}

// ===== 认证服务 API（/api/v1/auth/*）=====

export const authApi = {
  /** 获取验证码 */
  captcha: () =>
    get<{ uuid: string; img: string }>('/api/v1/auth/captcha', undefined, { noAuth: true }),
  /** 登录 */
  login: (data: { username: string; password: string; captchaCode: string; uuid: string }) =>
    post<{
      token: string;
      tokenType: string;
      userId: number;
      userName: string;
      nickName: string;
      avatar: string;
      identityFlags: string;
      identityDesc: string;
      tenantId: number;
      tenantName?: string;
      deptName?: string;
      roles: string[];
      permissions: string[];
    }>('/api/v1/auth/login', data, { noAuth: true, skip401: true }),
  logout: () => post<void>('/api/v1/auth/logout'),
  userInfo: () => get('/api/v1/auth/userinfo'),
  /** 锁屏解锁（校验当前用户密码，Go auth 服务直连路径，与登录同级） */
  unlock: (username: string, password: string) =>
    post<{ ok: boolean }>('/api/auth/unlock', { username, password }),
  // 系统管理 - 用户（认证域）
  users: {
    list: (params?: PageParams) => getPage<SysUserData>('/api/v1/auth/users', params),
    get: (id: number) => get<SysUserData>(`/api/v1/auth/users/${id}`),
    create: (data: Partial<SysUserData> & { password: string }) => post<SysUserData>('/api/v1/auth/users', data),
    update: (id: number, data: Partial<SysUserData>) => put<SysUserData>(`/api/v1/auth/users/${id}`, data),
    delete: (id: number) => del(`/api/v1/auth/users/${id}`),
    updateRoles: (id: number, roleIds: number[]) => put(`/api/v1/auth/users/${id}/roles`, { roleIds }),
  },
};

// ===== 系统服务 API（/api/v1/bff/*）=====

export const systemApi = {
  // 角色
  roles: {
    list: (params?: PageParams) => getPage<SysRoleData>(`${BFF_PREFIX}/roles`, params),
    get: (id: number) => get<SysRoleData>(`${BFF_PREFIX}/roles/${id}`),
    create: (data: Partial<SysRoleData>) => post<SysRoleData>(`${BFF_PREFIX}/roles`, data),
    update: (id: number, data: Partial<SysRoleData>) => put<SysRoleData>(`${BFF_PREFIX}/roles/${id}`, data),
    delete: (id: number) => del(`${BFF_PREFIX}/roles/${id}`),
    updateMenus: (id: number, menuIds: number[]) => put(`${BFF_PREFIX}/roles/${id}/menus`, { menuIds }),
    getUsers: (id: number) => get<SysUserData[]>(`${BFF_PREFIX}/roles/${id}/users`),
    setUsers: (id: number, userIds: number[]) => post(`${BFF_PREFIX}/roles/${id}/users`, { userIds }),
  },
  // 部门
  depts: {
    tree: (params?: Record<string, unknown>) => get<SysDeptData[]>(`${BFF_PREFIX}/depts`, params),
    get: (id: number) => get<SysDeptData>(`${BFF_PREFIX}/depts/${id}`),
    create: (data: Partial<SysDeptData>) => post<SysDeptData>(`${BFF_PREFIX}/depts`, data),
    update: (id: number, data: Partial<SysDeptData>) => put<SysDeptData>(`${BFF_PREFIX}/depts/${id}`, data),
    delete: (id: number) => del(`${BFF_PREFIX}/depts/${id}`),
  },
  // 岗位
  posts: {
    list: (params?: PageParams) => getPage<SysPostData>(`${BFF_PREFIX}/posts`, params),
    get: (id: number) => get<SysPostData>(`${BFF_PREFIX}/posts/${id}`),
    create: (data: Partial<SysPostData>) => post<SysPostData>(`${BFF_PREFIX}/posts`, data),
    update: (id: number, data: Partial<SysPostData>) => put<SysPostData>(`${BFF_PREFIX}/posts/${id}`, data),
    delete: (id: number) => del(`${BFF_PREFIX}/posts/${id}`),
  },
  // 菜单
  menus: {
    tree: () => get<MenuItem[]>(`${BFF_PREFIX}/menus`),
    all: () => get<MenuItem[]>(`${BFF_PREFIX}/menus/all`),
    list: () => get<MenuItem[]>(`${BFF_PREFIX}/menus/all`),
    get: (id: number) => get<MenuItem>(`${BFF_PREFIX}/menus/${id}`),
    create: (data: Partial<MenuItem>) => post<MenuItem>(`${BFF_PREFIX}/menus`, data),
    update: (id: number, data: Partial<MenuItem>) => put<MenuItem>(`${BFF_PREFIX}/menus/${id}`, data),
    delete: (id: number) => del(`${BFF_PREFIX}/menus/${id}`),
    treeselect: () => get<MenuItem[]>(`${BFF_PREFIX}/menus/treeselect`),
  },
  // 用户权限
  userPerms: {
    get: () => get<string[]>(`${BFF_PREFIX}/user/perms`),
  },
  // 租户
  tenants: {
    list: (params?: PageParams) => getPage<SysTenantData>(`${BFF_PREFIX}/tenants`, params),
    get: (id: number) => get<SysTenantData>(`${BFF_PREFIX}/tenants/${id}`),
    create: (data: Partial<SysTenantData>) => post<SysTenantData>(`${BFF_PREFIX}/tenants`, data),
    update: (id: number, data: Partial<SysTenantData>) => put<SysTenantData>(`${BFF_PREFIX}/tenants/${id}`, data),
    delete: (id: number) => del(`${BFF_PREFIX}/tenants/${id}`),
    toggleStatus: (id: number, status: string) => put(`${BFF_PREFIX}/tenants/${id}/status`, { status }),
  },
  // 租户菜单
  tenantMenus: {
    get: (tenantId: number) => get<number[]>(`${BFF_PREFIX}/tenants/${tenantId}/menus`),
    set: (tenantId: number, menuIds: number[]) => put(`${BFF_PREFIX}/tenants/${tenantId}/menus`, { menuIds }),
  },
  // 参数配置（cztsy BFF：/api/v1/bff 前缀）
  configs: {
    list: (params?: PageParams) => getPage<SysConfigData>(`${BFF_PREFIX}/configs`, params),
    get: (id: number) => get<SysConfigData>(`${BFF_PREFIX}/configs/${id}`),
    create: (data: Partial<SysConfigData>) => post<SysConfigData>(`${BFF_PREFIX}/configs`, data),
    update: (id: number, data: Partial<SysConfigData>) => put<SysConfigData>(`${BFF_PREFIX}/configs/${id}`, data),
    delete: (id: number) => del(`${BFF_PREFIX}/configs/${id}`),
  },
  // 系统消息发送任务（Go notification 服务：/api/notification 前缀）
  systemMessages: {
    create: (data: SendTaskPayload) => post<SendTaskResult>('/api/notification/send-tasks', data),
    list: (params?: PageParams) => getPage<SendTaskData>('/api/notification/send-tasks', params),
    cancel: (id: number) => del(`/api/notification/send-tasks/${id}`),
    /** 指定 APP 的可接收用户列表（app=supplier 时返回供应商） */
    users: (app: string) => get<AppUserItem[]>('/api/notification/send-tasks/users', { app }),
  },
};

// ===== 文件存储配置 API（Go admin 服务：/api/admin → 8089，仅超管） =====

/**
 * 一行存储配置（后端出参：表字段 + 密钥脱敏）。
 * access_secret 在结构体上是 json:"-"，接口不可能把它带出去，所以页面只能看到 hasSecret/secretMask。
 */
export interface StorageConfigRow {
  id: number;
  provider: string;
  endpoint: string;
  bucket: string;
  bucketUrl: string;
  accessKey: string;
  region: string;
  /** '1' 启用中（全站唯一生效的那一行） */
  enabled: string;
  remark: string;
  hasSecret: boolean;
  secretMask: string;
  createTime?: string | null;
  updateTime?: string | null;
}

/** 新增/编辑入参：编辑态 accessSecret 留空表示沿用库里那把，不是清空 */
export interface StorageConfigPayload {
  provider: string;
  endpoint: string;
  bucket: string;
  bucketUrl: string;
  accessKey: string;
  accessSecret: string;
  region: string;
  remark: string;
}

export const storageApi = {
  /** 已注册厂商（后端 Register 结果，新厂商上线不用改前端） */
  providers: () => get<{ providers: string[] }>('/api/admin/storage-providers'),
  list: () => get<StorageConfigRow[]>('/api/admin/storage-configs'),
  create: (data: StorageConfigPayload) => post<StorageConfigRow>('/api/admin/storage-configs', data),
  update: (id: number, data: StorageConfigPayload) =>
    put<StorageConfigRow>(`/api/admin/storage-configs/${id}`, data),
  remove: (id: number) => del(`/api/admin/storage-configs/${id}`),
  /** 启用会先探桶，探不过直接 400（一按下去全站上传就换目标，宁可拒掉） */
  enable: (id: number) => put<{ message: string }>(`/api/admin/storage-configs/${id}/enable`),
  /** 测试连接：不落库、不影响正在生效的配置；编辑态带 id 以便沿用库里已存的密钥 */
  test: (data: StorageConfigPayload, id?: number) =>
    post<{ message: string }>(`/api/admin/storage-configs/test${id ? `?id=${id}` : ''}`, data),
};

// ===== 文件管理（浏览当前生效的桶） =====

/** 后端按扩展名归的四类，与页签一一对应 */
export type FileKind = 'image' | 'video' | 'audio' | 'file';

export interface FileObjectRow {
  /** 桶内对象 key，删除时按它定位（不是 URL） */
  key: string;
  /** 文件名（key 的最后一段） */
  name: string;
  size: number;
  lastModified: string;
  /** 客户端可直接打开的地址；存储厂商不支持拼地址时为空串 */
  url: string;
  kind: FileKind;
  /** 被业务数据引用多少处（合同附件/跟进图片语音/用户头像），0 表示可安全删除 */
  refs: number;
}

export interface FileListResult {
  rows: FileObjectRow[];
  total: number;
  /** 各类型的数量（按当前关键字过滤后统计，不含类型过滤） */
  counts: Record<FileKind, number>;
  /** 当前生效的厂商与桶，页面顶部展示 */
  provider: string;
  bucket: string;
  /** 实际扫描到的对象数；truncated 时说明桶里对象超过单次扫描上限 */
  scanned: number;
  limit: number;
  truncated: boolean;
}

export interface FileDeleteResult {
  deleted: number;
  failed: { key: string; error: string }[];
}

export const fileManagerApi = {
  list: (params: { kind?: string; keyword?: string; page?: number; pageSize?: number }) =>
    get<FileListResult>('/api/admin/files', params),
  /** force=false 时后端会拒绝仍被业务引用的文件，前端确认过才带 true */
  remove: (keys: string[], force = false) =>
    post<FileDeleteResult>('/api/admin/files/delete', { keys, force }),
};

// ===== 生产管理 =====

/** Go SuccessPage 分页结构（data 内嵌 rows/total） */
export interface GoPageResult<T> {
  rows: T[];
  total: number;
  page: number;
  size: number;
}

/** 生产订单（t_production_order，状态 0待传BOM清单 1设计中 2待审核 3已审核 4生产中 5已完成 9已取消） */
export interface ProductionOrder {
  id: number;
  tenantId?: number;
  orderNo: string;
  contractId: number;
  contractNo: string;
  intentId: number;
  bizFlowId: string;
  customerName: string;
  productName: string;
  productSpec: string;
  productQuantity: number;
  unit: string;
  planStartDate?: string | null;
  planEndDate?: string | null;
  deliveryDate?: string | null;
  actualStartDate?: string | null;
  actualEndDate?: string | null;
  completionRate: number;
  completedQuantity: number;
  technicianId: number;
  technicianName: string;
  productionManagerId: number;
  productionManagerName: string;
  status: string;
  reviewerName: string;
  reviewTime?: string | null;
  reviewRemark: string;
  drawingCount: number;
  hasBom: string;
  /** 关联合同金额（详情接口补齐） */
  contractAmount?: number;
  /** BOM 清单总金额（详情接口补齐，取生效份 t_bom_list.total_amount） */
  bomTotalAmount?: number;
  remark: string;
  createBy: string;
  /** 展示用中文名（后端按 bff_user.nick_name 映射） */
  createByName?: string;
  reviewerDisplayName?: string;
  technicianDisplayName?: string;
  productionManagerDisplayName?: string;
  createTime: string;
  updateTime: string;
  delFlag: string;
}

/** BOM 物料清单（t_bom_list，状态 0草稿 1待审核 2已审核 3已驳回） */
export interface BomListData {
  id: number;
  tenantId?: number;
  bomNo: string;
  productionOrderId: number;
  productionOrderNo: string;
  /** 生产订单名称（后端按 production_order_id 取 product_name） */
  productionOrderName?: string;
  technicianId: number;
  technicianName: string;
  /** 技术员中文名（后端按 bff_user.nick_name 映射） */
  technicianDisplayName?: string;
  drawingNo: string;
  drawingUrl: string;
  templateId: number;
  templateName: string;
  copiedFromId: number;
  projectName?: string; // 工程名称（Excel 导入）
  sourceFiles?: string; // 来源文件（构件清单/提料单）
  totalItems: number;
  totalAmount: number;
  /** 构件理论总重（kg，后端聚合 t_bom_detail 构件行） */
  totalWeight?: number;
  status: string;
  /** 同一生产订单下的 BOM 份数：>1 即重复导入，仅生效份参与装车/预检 */
  bomCountInOrder?: number;
  /** 是否为该订单的生效份（已审核中取最新一份） */
  isEffective?: boolean;
  reviewerName: string;
  reviewTime?: string | null;
  reviewRemark: string;
  remark: string;
  createBy: string;
  createTime: string;
  updateTime: string;
  delFlag: string;
  details?: BomDetailData[];
}

/** BOM 构件/明细（t_bom_detail） */
export interface BomDetailData {
  id: number;
  bomId: number;
  detailType?: string; // 1=构件 2=原料（Excel 导入）
  materialCode: string;
  productId: number;
  productName: string;
  specification: string;
  materialType: string;
  length: string;
  unit: string;
  category: string;
  requiredQuantity: number;
  safetyStock: number;
  estimatedPrice: number;
  estimatedAmount: number;
  currentStock: number;
  stockSufficient: string;
  constructionStatus: string;
  qrCode: string;
  currentOperatorId: number;
  currentOperatorName: string;
  lastProgressTime?: string | null;
  reworkCount: number;
  isCritical: string;
  priority: number;
  usageNote: string;
  remark: string;
  sortOrder: number;
  unitWeight: number;
  totalWeight: number;
}

/** 构件流转历史（t_bom_detail_progress） */
export interface BomDetailProgress {
  id: number;
  bomDetailId: number;
  fromStatus: string;
  toStatus: string;
  operatorId: number;
  operatorName: string;
  operateTime: string;
  remark: string;
}

/** 生产订单统计 */
export interface ProductionOrderStats {
  pendingProductionCount: number;
  inProgressCount: number;
  completedCount: number;
  total: number;
}

/** BOM 原料库存预检项（全仓汇总口径，仅提示不扣减） */
export interface StockCheckItem {
  materialId: number;
  materialCode: string;
  materialName: string;
  specification: string;
  unit: string;
  requiredQuantity: number;
  currentStock: number;
  shortageQuantity: number;
  stockSufficient: boolean;
}

/** BOM 原料库存预检结果 */
export interface BomStockValidateResult {
  bomId: number;
  bomNo: string;
  totalItems: number;
  insufficientCount: number;
  sufficient: boolean;
  details: StockCheckItem[];
  /** 前端生成申请后附加 */
  generated?: { requestId: number; requestNo: string };
}

/** BOM 缺料生成采购申请结果 */
export interface BomStockGenerateResult {
  requestId: number | null;
  requestNo: string;
  status?: string;
  createTime?: string;
  isExisting: boolean;
}

/** BOM 统计 */
export interface BomStats {
  draftCount: number;
  pendingReviewCount: number;
  approvedCount: number;
  rejectedCount: number;
  total: number;
}

/** Excel 导入预检：解析后的单行（构件/原料通用） */
export interface BomImportRow {
  code: string;
  name: string;
  spec: string;
  material: string;
  length: string;
  unit: string;
  qty: number;
  unitWeight: number;
  totalWeight: number;
  remark: string;
  lineNo: number;
  errors?: string[] | null;
}

/** Excel 导入预检：待自动建码的原料 */
export interface BomImportAutoCreate {
  name: string;
  spec: string;
  material: string;
  unit: string;
  category: string;
  qty: number;
  totalWeight: number;
}

/** Excel 导入预检结果 */
export interface BomImportPreview {
  orderId: number;
  orderNo: string;
  projectName: string;
  componentCount: number;
  materialCount: number;
  componentWeight: number;
  materialWeight: number;
  weightDiff: number;
  weightDiffPercent: number;
  matched: BomImportRow[];
  autoCreate: BomImportAutoCreate[];
  errorRows: BomImportRow[];
  componentPreview: BomImportRow[];
}

/** Excel 导入确认结果 */
export interface BomImportResult {
  bomId: number;
  bomNo: string;
  projectName: string;
  componentCount: number;
  materialCount: number;
  autoCreatedCount: number;
}

// ===== 业务服务（合同/客户，网关 /api/business → 8088） =====

/** 合同列表行 */
export interface ContractRow {
  id: number;
  tenantId?: number;
  contractNo: string;
  contractName: string;
  customerId: number;
  customerName: string;
  amount: number;
  contractDate?: string | null;
  startDate?: string | null;
  endDate?: string | null;
  deliveryDate?: string | null;
  status: number;
  followUserName: string;
  companyName: string;
}

// ===== 生产管理 API（网关 /api/production → 8084） =====

export const productionApi = {
  // 生产订单
  orders: {
    list: (params?: Record<string, unknown>) =>
      get<GoPageResult<ProductionOrder>>('/api/production/orders', params),
    get: (id: number) => get<ProductionOrder>(`/api/production/orders/${id}`),
    statistics: (params?: Record<string, unknown>) =>
      get<ProductionOrderStats>('/api/production/orders/statistics', params),
    generateNo: () => get<{ orderNo: string }>('/api/production/orders/generateNo'),
    create: (data: Partial<ProductionOrder>) => post<ProductionOrder>('/api/production/orders', data),
    update: (id: number, data: Partial<ProductionOrder>) => put<ProductionOrder>(`/api/production/orders/${id}`, data),
    confirm: (id: number) => post<void>(`/api/production/orders/${id}/confirm`),
    start: (id: number) => post<void>(`/api/production/orders/${id}/start`),
    complete: (id: number) => post<void>(`/api/production/orders/${id}/complete`),
    cancel: (id: number, remark: string) => post<void>(`/api/production/orders/${id}/cancel`, { remark }),
    progress: (id: number, completedQuantity: number) =>
      post<{ completedQuantity: number; completionRate: number }>(
        `/api/production/orders/${id}/progress`,
        { completedQuantity }
      ),
    components: (id: number, params?: Record<string, unknown>) =>
      get<BomDetailData[]>(`/api/production/orders/${id}/components`, params),
    // 生效份 BOM 的原料行（detail_type=2），订单详情「BOM清单」原料页签
    bomMaterials: (id: number, params?: Record<string, unknown>) =>
      get<BomDetailData[]>(`/api/production/orders/${id}/bom-materials`, params),
    // 生效份 BOM 的构件汇总（与后端生产入库上限同一口径，前端算上限不会错位）
    bomStats: (id: number) =>
      get<{ componentRows: number; componentQty: number; componentWeightKg: number; componentWeightTon: number }>(
        `/api/production/orders/${id}/bom-stats`
      ),
    componentDetail: (detailId: number) =>
      get<{ detail: BomDetailData; history: BomDetailProgress[] }>(`/api/production/orders/component/${detailId}`),
    advanceComponent: (detailId: number, remark: string) =>
      post(`/api/production/orders/component/${detailId}/advance`, { remark }),
    reworkComponent: (detailId: number, remark: string) =>
      post(`/api/production/orders/component/${detailId}/rework`, { remark }),
    /**
     * 提料单缺料重新校验（与生产端 APP 同一接口）
     * 只对 status='5'（缺料）的单子生效：逐行重算可用库存，已补足的写回充足并把
     * 缺料池对应行结案，全部补足时单子回到 '1'（可领料），仍缺则保持 '5' 并刷新待料数。
     */
    requisitionRequalify: (id: number) =>
      post<{ requisitionId: number; requisitionNo: string; status: string; shortageCount: number }>(
        `/api/production/orders/requisition/requalify/${id}`,
      ),
  },
  // BOM 清单
  boms: {
    list: (params?: Record<string, unknown>) =>
      get<BomListData[]>('/api/production/boms', params),
    get: (id: number) => get<BomListData>(`/api/production/boms/${id}`),
    statistics: (params?: Record<string, unknown>) =>
      get<BomStats>('/api/production/boms/statistics', params),
    pendingReview: () => get<BomListData[]>('/api/production/boms/pendingReview'),
    submitReview: (id: number) => post<{ newStatus: string; statusText: string }>(`/api/production/boms/submitReview/${id}`),
    approve: (id: number, reviewRemark: string) =>
      post<{ newStatus: string; statusText: string }>(`/api/production/boms/approve/${id}`, { reviewRemark }),
    reject: (id: number, reviewRemark: string) =>
      post<{ newStatus: string; statusText: string }>(`/api/production/boms/reject/${id}`, { reviewRemark }),
    // 原料库存预检（按 BOM 原料行汇总全仓可用库存，对比需求量）
    stockValidate: (id: number) => get<BomStockValidateResult>(`/api/production/bomStock/validate/${id}`),
    // 缺料生成采购申请（已存在则返回 existing，库存充足则 requestId 为空）
    stockGenerate: (bomId: number, priority = '2') =>
      post<BomStockGenerateResult>('/api/production/bomStock/generate/purchase', { bomId, priority }),
    /**
     * 批量版：每个 BOM 各生成一张采购申请（不是合并为一张）。
     * 后端逐条处理并在回执里分原因计数：createdCount 真新增 / existingCount 早就有申请 /
     * sufficientCount 库存充足无需采购 / failedCount 不存在或无权访问，
     * successCount = createdCount + existingCount，只靠它无法向用户解释“为什么一张都没建”。
     * 单次上限 100 张（后端逐张串查库存，多了会跑到超时）。
     * priority/requiredDate 走 query（后端从 URL 参数读）。
     */
    stockGenerateBatch: (bomIds: number[], priority = '2') =>
      post<{
        successCount: number;
        createdCount: number;
        existingCount: number;
        sufficientCount: number;
        failedCount: number;
      }>(
        `/api/production/bomStock/generate/purchase/batch?priority=${priority}`,
        bomIds,
        { timeout: 120000 },
      ),
    // 按提料单生成领料单（与生产端 APP「一键提料」同一接口）：
    // 汇总原料行→校库存→写缺料池→自动建采购申请草稿，同时产出一张待审核领料单。
    // 生产端工人不上报时，PC 点这一下就能让原料库存、缺料、采购三段账跑起来。
    generateRequisition: (orderId: number, warehouseId: number) =>
      post<{
        requisitionId: number; requisitionNo: string; totalItems: number;
        shortageCount: number; transferableCount: number; purchaseRequestId: number;
      }>('/api/production/orders/generateRequisition', { orderId, warehouseId }),
    // Excel 双文件导入（构件清单 + 提料单），multipart/form-data
    importPreview: (form: FormData) =>
      request<BomImportPreview>('/api/production/boms/import/preview', { method: 'POST', body: form, timeout: 60000 }),
    importConfirm: (form: FormData) =>
      request<BomImportResult>('/api/production/boms/import/confirm', { method: 'POST', body: form, timeout: 120000 }),
  },
};

// ===== 物料服务 API（网关 /api/material → 8085） =====
// PC 侧既是「基础数据 → 物料档案/物料分类」的维护入口，也被映射管理等页面当选料数据源。

/** 物料档案（t_material） */
export interface MaterialRow {
  id: number;
  tenantId: number;
  materialCode: string;
  materialName: string;
  categoryId: number;
  categoryName: string;
  specification: string;
  length: string;
  materialType: string;
  unit: string;
  barcode: string;
  alias: string;
  minStock: number;
  maxStock: number;
  stock: number;
  status: string;
  remark: string;
  createTime: string;
  updateTime: string;
}

/**
 * 物料分类（t_material_category）
 * 全局表（无 tenant_id 列），所有租户共用一套分类，故列表页没有租户列。
 * status：0=正常 1=停用。
 */
export interface MaterialCategoryRow {
  id: number;
  categoryCode: string;
  categoryName: string;
  parentId: number;
  ancestors: string;
  sortOrder: number;
  status: string;
  remark: string;
  createBy?: string;
  updateBy?: string;
}

/** 物料写操作入参：编码/库存等由后端维护的字段编辑时不传（编码不可改是后端约定） */
export type MaterialPayload = Partial<Omit<MaterialRow, 'stock' | 'createTime' | 'updateTime'>>;

export const materialApi = {
  list: (params?: Record<string, unknown>) =>
    get<GoPageResult<MaterialRow>>('/api/material/list', params),
  /** 详情（含聚合库存） */
  get: (id: number) => get<MaterialRow>(`/api/material/${id}`),
  create: (data: MaterialPayload) => post<MaterialRow>('/api/material', data),
  /** 更新：后端 material_code 不在可改列内，租户归属也不可改 */
  update: (id: number, data: MaterialPayload) => put<void>(`/api/material/${id}`, data),
  /** 删除 = 软删（后端把 status 写成 '1'，行仍保留供历史单据引用） */
  remove: (id: number) => del<void>(`/api/material/${id}`),
  categories: {
    /** 默认只返回正常状态；status=all 可带出已停用（用于重新启用） */
    list: (params?: Record<string, unknown>) =>
      get<MaterialCategoryRow[]>('/api/material/categories', params),
    create: (data: Partial<MaterialCategoryRow>) => post<MaterialCategoryRow>('/api/material/categories', data),
    /** 更新：category_code 后端不允许改（唯一键且被历史物料引用） */
    update: (id: number, data: Partial<MaterialCategoryRow>) => put<void>(`/api/material/categories/${id}`, data),
    /** 删除：分类下仍有物料时后端拒绝 */
    remove: (id: number) => del<void>(`/api/material/categories/${id}`),
  },
};

// ===== 采购管理（网关 /api/purchase → 8087） =====

/** 缺料池行（t_material_requisition_shortage，状态 0待采购 1采购中 2已解决 3已挂起） */
export interface ShortageRow {
  id: number;
  tenantId?: number;
  requisitionId: number;
  requisitionNo: string;
  materialId: number | null;
  materialName: string;
  specification: string;
  length: string;
  materialType: string;
  unit: string;
  warehouseId: number | null;
  warehouseName: string;
  productionOrderId: number | null;
  productionOrderNo: string;
  bomNo: string;
  requiredQuantity: number;
  currentStock: number;
  shortageQuantity: number;
  resolvedQuantity: number;
  transferAvailableQuantity: number;
  status: string;
  purchaseRequestId: number | null;
  holdReason: string;
  createTime: string;
}

/** 缺料池统计 */
export interface ShortagePoolStats {
  pending: number;
  inPurchase: number;
  resolved: number;
  held: number;
  total: number;
  pendingQuantity: number;
}

/** 采购申请明细（t_purchase_request_detail） */
export interface PurchaseRequestItem {
  id: number;
  requestId: number;
  requestNo: string;
  materialId: number | null;
  materialCode: string;
  materialName: string;
  specification: string;
  length: string;
  materialType: string;
  unit: string;
  requiredQuantity: number;
  currentStock: number;
  shortageQuantity: number;
  estimatedPrice: number;
  estimatedAmount: number;
  suggestedSupplier: string;
  purchaseQuantity: number;
  actualPrice: number;
  actualAmount: number;
  receivedQuantity: number;
  status: string;
  remark: string;
  sortOrder: number;
}

/** 采购申请（t_purchase_request，状态 0待审核 1已审核 2已驳回 3已转单） */
export interface PurchaseRequest {
  id: number;
  tenantId?: number;
  requestNo: string;
  bomId: number | null;
  bomNo: string;
  productionOrderId: number | null;
  productionOrderNo: string;
  warehouseId: number | null;
  requestType: string;
  applicantId: number | null;
  applicantName: string;
  applicationDate: string | null;
  department: string;
  priority: string;
  requiredDate: string | null;
  totalItems: number;
  totalQuantity: number;
  estimatedAmount: number;
  status: string;
  reviewerId: number | null;
  reviewerName: string;
  reviewTime: string | null;
  reviewRemark: string;
  buyerId: number | null;
  buyerName: string;
  purchaseContact: string;
  purchaseContactPhone: string;
  purchaseStartTime: string | null;
  purchaseCompleteTime: string | null;
  remark: string;
  createBy: string;
  createTime: string;
  updateTime: string;
  delFlag: string;
  detailList?: PurchaseRequestItem[];
}

/** 采购申请统计 */
export interface RequestStats {
  total: number;
  pending: number;
  approved: number;
  rejected: number;
  converted: number;
}

/** 采购订单明细（t_purchase_order_detail） */
export interface PurchaseOrderItem {
  id: number;
  orderId: number;
  materialId: number;
  materialName: string;
  specification: string;
  materialLength: string;
  materialType: string;
  unit: string;
  orderQuantity: number;
  receivedQuantity: number;
  pendingQuantity: number;
  unitPrice: number;
  amount: number;
  deliveryStatus: string;
  expectedDeliveryDate: string | null;
  actualDeliveryDate: string | null;
  remark: string;
}

/** 采购订单日志（t_purchase_order_log） */
export interface PurchaseOrderLog {
  id: number;
  orderId: number;
  orderNo: string;
  operationType: string;
  operationContent: string;
  oldStatus: string;
  newStatus: string;
  operatorId: number | null;
  operatorName: string;
  operationTime: string;
  remark: string;
}

/** 采购订单（t_purchase_order，状态 0待审核 1已审核 2已驳回 3执行中 4部分到货 5全部到货 6已完成 9已取消） */
export interface PurchaseOrder {
  id: number;
  tenantId?: number;
  orderNo: string;
  purchaseRequestId: number | null;
  supplierId: number;
  supplierName: string;
  orderDate: string | null;
  expectedDeliveryDate: string | null;
  actualDeliveryDate: string | null;
  totalAmount: number;
  paymentMethod: string;
  paymentTerms: string;
  deliveryAddress: string;
  contactPerson: string;
  contactPhone: string;
  status: string;
  reviewerId: number | null;
  reviewerName: string;
  reviewTime: string | null;
  reviewRemark: string;
  cancelReason: string;
  cancelBy: string;
  cancelTime: string | null;
  attachmentUrls: string;
  delFlag: string;
  createBy: string;
  createTime: string;
  updateTime: string;
  remark: string;
  detailList?: PurchaseOrderItem[];
  logs?: PurchaseOrderLog[];
}

/** 采购订单统计 */
export interface PurchaseOrderStats {
  total: number;
  pending: number;
  approved: number;
  rejected: number;
  processing: number;
  partialReceived: number;
  completed: number;
  cancelled: number;
}

/** 供应商（t_supplier，status 0已停用 1合作中） */
export interface SupplierRow {
  id: number;
  tenantId?: number;
  supplierCode: string;
  supplierName: string;
  account: string;
  accountStatus: string;
  lastLoginTime: string | null;
  /** 上次重置/修改 APP 登录密码的时间（后端重置接口会同步写这一列） */
  pwdUpdateDate?: string | null;
  /** 连续登录失败达阈后被锁定的时间（accountStatus 为 '2' 时生效） */
  lockTime?: string | null;
  contactPerson: string;
  contactPhone: string;
  contactMobile: string;
  contactEmail: string;
  contactAddress: string;
  province: string;
  city: string;
  district: string;
  bankName: string;
  bankAccount: string;
  bankAccountName: string;
  taxNumber: string;
  mainProducts: string;
  cooperationStatus: string;
  creditLevel: string;
  creditScore: number;
  paymentTerms: string;
  deliveryCycle: number | null;
  settlementMethod: string;
  qualityLevel: string;
  serviceLevel: string;
  cooperationStartDate: string | null;
  cooperationEndDate: string | null;
  sortOrder: number;
  status: string;
  delFlag: string;
  createBy: string;
  createTime: string;
  updateTime: string;
  remark: string;
}

/** 供应商统计 */
export interface SupplierStats {
  total: number;
  active: number;
  inactive: number;
}

/** 供应商选项（下拉） */
export interface SupplierOption {
  id: number;
  supplierName: string;
  contactPerson: string;
  contactPhone: string;
  /** 归属租户：超管在 PC 代录采购单时用来过滤供应商，避免单据和供应商分属两个租户 */
  tenantId?: number;
}

/** 物料-供应商映射（t_material_supplier，拆单自动分配的数据基础） */
export interface MaterialSupplierRow {
  id: number;
  materialId: number;
  materialCode: string;
  materialName: string;
  supplierId: number;
  supplierName: string;
  purchasePrice: number;
  minPurchaseQty: number;
  priceUnit: string;
  leadTime: number;
  isPreferred: string;
  priorityLevel: number;
  comprehensiveScore: number;
  lastPurchaseDate: string | null;
  status: string;
  delFlag: string;
  remark: string;
  createBy: string;
  createTime: string;
  updateTime: string;
}

/** 拆分明细（一条申请明细） */
export interface SplitItem {
  itemId: number;
  materialId: number;
  materialCode: string;
  materialName: string;
  specification: string;
  unit: string;
  requiredQuantity: number;
  unitPrice: number;
  amount: number;
  leadTime: number;
}

/** 拆单分组（一个供应商一张订单） */
export interface SplitGroup {
  supplierId: number;
  supplierName: string;
  items: SplitItem[];
  itemCount: number;
  totalQty: number;
  totalAmount: number;
  leadTime: number;
}

/** 拆单预览数据 */
export interface SplitPreviewData {
  requestId: number;
  requestNo: string;
  groups: SplitGroup[];
  unassigned: SplitItem[];
  groupCount: number;
  unassignedCount: number;
  totalItems: number;
}

/** 拆单执行结果 */
export interface SplitResult {
  requestId: number;
  requestNo: string;
  orders: string[];
  orderCount: number;
}

/** 缺料合并结果 */
export interface MergeShortageResult {
  purchaseRequestId: number;
  requestNo: string;
  shortageCount: number;
  boundCount: number;
}

export const purchaseApi = {
  // 缺料池
  shortagePool: {
    list: (params?: Record<string, unknown>) =>
      get<GoPageResult<ShortageRow>>('/api/purchase/shortagePool/list', params),
    summary: (params?: Record<string, unknown>) =>
      get<ShortagePoolStats>('/api/purchase/shortagePool/summary', params),
    merge: (ids: number[], warehouseId?: number | null, remark?: string) =>
      post<MergeShortageResult>('/api/purchase/shortagePool/merge', { ids, warehouseId, remark }),
  },
  // 采购申请
  requests: {
    list: (params?: Record<string, unknown>) =>
      get<GoPageResult<PurchaseRequest>>('/api/purchase/requests', params),
    get: (id: number) => get<PurchaseRequest>(`/api/purchase/requests/${id}`),
    statistics: (params?: Record<string, unknown>) =>
      get<RequestStats>('/api/purchase/requests/statistics', params),
    generateNo: () => get<string>('/api/purchase/requests/generateNo'),
    // PC 代录：建单明细只传得出台面字段，Omit 掉 detailList 再重定义，
    // 否则与 PurchaseRequest 自带的 detailList 交集会退化成「全字段必填」
    create: (data: Omit<Partial<PurchaseRequest>, 'detailList'> & { detailList?: Partial<PurchaseRequestItem>[] }) =>
      post<PurchaseRequest>('/api/purchase/requests', data),
    approve: (id: number, status: string, remark: string) =>
      put<void>(`/api/purchase/requests/${id}/approve`, { status, remark }),
    splitPreview: (id: number) => get<SplitPreviewData>(`/api/purchase/requests/${id}/splitPreview`),
    split: (id: number) => post<SplitResult>(`/api/purchase/requests/${id}/split`),
    splitManual: (id: number, assignments: { supplierId: number; itemIds: number[] }[]) =>
      post<SplitResult>(`/api/purchase/requests/${id}/splitManual`, { assignments }),
  },
  // 采购订单
  orders: {
    list: (params?: Record<string, unknown>) =>
      get<GoPageResult<PurchaseOrder>>('/api/purchase/orders', params),
    get: (id: number) => get<PurchaseOrder>(`/api/purchase/orders/${id}`),
    statistics: (params?: Record<string, unknown>) =>
      get<PurchaseOrderStats>('/api/purchase/orders/statistics', params),
    generateNo: () => get<string>('/api/purchase/orders/generateNo'),
    create: (data: Omit<Partial<PurchaseOrder>, 'detailList'> & { detailList?: Partial<PurchaseOrderItem>[] }) =>
      post<PurchaseOrder>('/api/purchase/orders', data),
    update: (id: number, data: Partial<PurchaseOrder>) => put<PurchaseOrder>(`/api/purchase/orders/${id}`, data),
    delete: (id: number) => del(`/api/purchase/orders/${id}`),
    approve: (id: number) => put<void>(`/api/purchase/orders/${id}/approve`),
    reject: (id: number, remark: string) => put<void>(`/api/purchase/orders/${id}/reject`, { remark }),
    confirm: (id: number) => put<void>(`/api/purchase/orders/${id}/confirm`),
    cancel: (id: number, reason: string) => put<void>(`/api/purchase/orders/${id}/cancel`, { reason }),
    logs: (id: number) => get<PurchaseOrderLog[]>(`/api/purchase/orders/${id}/logs`),
  },
  // 供应商
  suppliers: {
    list: (params?: Record<string, unknown>) =>
      get<GoPageResult<SupplierRow>>('/api/purchase/suppliers', params),
    get: (id: number) => get<SupplierRow>(`/api/purchase/suppliers/${id}`),
    statistics: (params?: Record<string, unknown>) =>
      get<SupplierStats>('/api/purchase/suppliers/statistics', params),
    options: () => get<SupplierOption[]>('/api/purchase/suppliers/options'),
    create: (data: Partial<SupplierRow>) => post<SupplierRow>('/api/purchase/suppliers', data),
    update: (id: number, data: Partial<SupplierRow>) => put<SupplierRow>(`/api/purchase/suppliers/${id}`, data),
    delete: (id: number) => del(`/api/purchase/suppliers/${id}`),
    /**
     * 重置供应商 APP 登录账号与密码（与后端 /suppliers/:id/reset-password 同一口径）。
     * 密码 6-20 位（后端按 rune 计），账号 2-50 位且全局唯一；
     * 后端会把 account_status 归 0（顺带解除连续登录失败锁定）并写 pwd_update_date。
     */
    resetPassword: (id: number, data: { account: string; password: string }) =>
      put<void>(`/api/purchase/suppliers/${id}/reset-password`, data),
  },
  // 物料-供应商映射
  materialSuppliers: {
    list: (params?: Record<string, unknown>) =>
      get<GoPageResult<MaterialSupplierRow>>('/api/purchase/materialSuppliers', params),
    historyMaterials: (supplierId: number) =>
      get<SupplierHistoryMaterial[]>('/api/purchase/materialSuppliers/historyMaterials', { supplierId }),
    create: (data: Partial<MaterialSupplierRow>) => post<MaterialSupplierRow>('/api/purchase/materialSuppliers', data),
    batchCreate: (data: { supplierId: number; materialIds: number[]; purchasePrice?: number; minPurchaseQty?: number; priceUnit?: string; leadTime?: number; isPreferred?: string; priorityLevel?: number; remark?: string }) =>
      post<{ createdCount: number; skippedCount: number }>('/api/purchase/materialSuppliers/batch', data),
    update: (id: number, data: Partial<MaterialSupplierRow>) =>
      put<MaterialSupplierRow>(`/api/purchase/materialSuppliers/${id}`, data),
    setPreferred: (id: number, isPreferred: string) =>
      put<void>(`/api/purchase/materialSuppliers/${id}/preferred`, { isPreferred }),
    delete: (id: number) => del(`/api/purchase/materialSuppliers/${id}`),
  },
};

/** 供应商历史采购物料（批量映射一键带出，mapped: 0未映射 1已映射） */
export interface SupplierHistoryMaterial {
  materialId: number;
  materialCode: string;
  materialName: string;
  specification: string;
  unit: string;
  lastPrice: number;
  mapped: number;
}

// ===== 业务服务扩展（网关 /api/business → 8088） =====

/** 客户档案（t_company） */
export interface CustomerRow {
  id: number;
  tenantId?: number;
  customerName: string;
  contact: string;
  phone: string;
  address: string;
  companyEmail?: string;
  companyType: number;
  contactBirthday?: string;
  contactHobby?: string;
  userId?: number;
  createTime: string;
  updateTime?: string | null;
  invoiceCompany?: string;
  invoiceNumber?: string;
  invoiceBank?: string;
  invoiceBankNum?: string;
  invoiceMobile?: string;
  invoiceAddress?: string;
  receivingPerson?: string;
  receivingMobile?: string;
  receivingAddress?: string;
  financialPerson?: string;
  financialMobile?: string;
  contactTags?: string;
}

/** 销售意向（t_sales_intent）；意向阶段不采集规格/数量/单位，后端 product_quantity 列已废弃不再读写 */
export interface IntentRow {
  id: number;
  tenantId?: number;
  intentNo: string;
  bizFlowId?: string;
  customerId: number;
  customerName: string;
  followId?: number;
  productName: string;
  expectedDate?: string | null;
  deadline?: string | null;
  remark?: string;
  contractId?: number;
  status: string; // 0待报价 1已报价 2已成交 3已流失
  creatorId?: number;
  handler?: string; // 创建人
  createTime: string;
}

/** 跟进记录（t_follow） */
export interface FollowUpRow {
  id: number;
  tenantId?: number;
  customerId: number;
  contact: string;
  contactMobile: string;
  content: string;
  followStatus: number;
  contactAmount?: number;
  upFollowTime: string;
  userId: number;
  handler?: string;
  customerName?: string;
  createTime: string;
  followContentList?: {
    id: number;
    followDesc: string;
    userNickname?: string;
    createTime: string;
    nextFollowTime?: string | null;
    nextFollowDesc?: string;
    images?: { id: number; followContentId: number; imagePath: string }[];
    voices?: { id: number; followContentId: number; voicePath: string; voiceDuration: number }[];
  }[];
}

/** 合同详情（t_contract + 明细/文件） */
export interface ContractDetailData {
  id: number;
  contractNo: string;
  contractName: string;
  customerId: number;
  customerName: string;
  companyName: string;
  amount: number;
  paidAmount: number;
  unpaidAmount: number;
  contractDate?: string | null;
  /** 合同执行起止日期（合同打印单据使用） */
  startDate?: string | null;
  endDate?: string | null;
  deliveryDate?: string | null;
  deliveryAddress?: string;
  contactName?: string;
  contactMobile?: string;
  status: number;
  remark?: string;
  reviewRemark?: string;
  followTitle?: string;
  followUserName?: string;
  followUserId?: number;
  followId?: number;
  isLocked?: number;
  createTime: string;
  files?: { id: number; fileName: string; filePath: string; contractId?: number }[];
}

export interface ContractPaymentRow {
  id: number;
  contractId: number;
  amount: number;
  payDate: string;
  payMethod: string;
  remark?: string;
  createBy?: number;
  createTime?: string;
}

/**
 * 合同录入载荷（字段名与后端 BizContract 一致）
 *
 * 合同编号、状态(强制 0 待审核)、租户、归属业务员都由后端兜底生成，前端不传。
 * 日期必须带时区偏移：后端 ContractDate 是 time.Time，纯 "YYYY-MM-DD" 会让
 * json 解析失败并返回「参数错误」，口径与业务端 APP、生产订单页一致。
 */
export interface ContractForm {
  contractName: string;
  customerId: number;
  customerName?: string;
  amount: number;
  contractDate: string; // YYYY-MM-DDTHH:mm:ss+08:00
  /** 仅新建时生效：超级管理员可指定归属租户，其他用户由后端强制当前租户 */
  tenantId?: number;
  startDate?: string;
  endDate?: string;
  deliveryDate?: string;
  deliveryAddress?: string;
  contactName?: string;
  contactMobile?: string;
  companyName?: string;
  intentId?: number;
  followId?: number;
  remark?: string;
}

export const businessApi = {
  /** 合同列表（Go 分页格式，取 data.rows） */
  contracts: async (params?: Record<string, unknown>): Promise<ContractRow[]> => {
    const res = await get<GoPageResult<ContractRow>>('/api/business/contracts', params);
    return res.rows || [];
  },
  contractsPage: (params?: Record<string, unknown>) =>
    get<GoPageResult<ContractRow>>('/api/business/contracts', params),
  contractDetail: (id: number) => get<ContractDetailData>(`/api/business/contracts/${id}`),
  // PC 代录合同：提交后仍是待审核，由管理员审核生效（与业务端 APP 同一接口）
  createContract: (data: ContractForm) => post<ContractRow>('/api/business/contracts', data),
  updateContract: (id: number, data: Partial<ContractForm>) =>
    put<ContractRow>(`/api/business/contracts/${id}`, data),
  /** 合同审核（仅管理员）：approve 通过 / reject 驳回（驳回需填写原因） */
  reviewContract: (id: number, action: 'approve' | 'reject', reviewRemark = '') =>
    post(`/api/business/contracts/${id}/review`, { action, remark: reviewRemark }),
  // 合同收款流水
  contractPayments: (id: number) =>
    get<ContractPaymentRow[]>(`/api/business/contracts/${id}/payments`),
  createContractPayment: (id: number, data: { amount: number; payDate: string; payMethod: string; remark?: string }) =>
    post(`/api/business/contracts/${id}/payments`, data),
  deleteContractPayment: (paymentId: number) => del(`/api/business/payments/${paymentId}`),
  /**
   * 附件上传第一步：传到网关自带的上传端点（不转发给任何微服务），
   * multipart 字段名固定为 file，返回体 data 直接是 CDN URL 字符串。
   * 端点名带 image 但存储层不限制类型（PDF/Word 也走这一条），
   * 与业务端 APP 的 UploadApi.uploadFile 是同一个地址。
   */
  uploadAttachment: (file: File) => {
    const form = new FormData();
    form.append('file', file);
    return request<string>('/api/upload/image', { method: 'POST', body: form, timeout: 120000 });
  },
  /** 附件上传第二步：把已拿到的 URL 绑定到合同（仅能为本租户合同新增，否则 403） */
  createContractFile: (id: number, data: { fileName: string; filePath: string }) =>
    post<{ id: number; fileName: string; filePath: string; contractId: number }>(
      `/api/business/contracts/${id}/files`, data,
    ),
  // 客户
  customers: (params?: Record<string, unknown>) =>
    get<GoPageResult<CustomerRow>>('/api/business/customers', params),
  allCustomers: () => get<CustomerRow[]>('/api/business/customers/all'),
  customer: (id: number) => get<CustomerRow>(`/api/business/customers/${id}`),
  createCustomer: (data: Partial<CustomerRow>) => post<CustomerRow>('/api/business/customers', data),
  updateCustomer: (id: number, data: Partial<CustomerRow>) => put<CustomerRow>(`/api/business/customers/${id}`, data),
  deleteCustomer: (id: number) => del(`/api/business/customers/${id}`),
  // 意向
  intents: (params?: Record<string, unknown>) =>
    post<GoPageResult<IntentRow>>('/api/business/intents/list', params || {}),
  intentsByCustomer: (customerId: number) =>
    get<IntentRow[]>(`/api/business/intents`, { customerId }),
  intentDetail: (id: number) => get<IntentRow>(`/api/business/intents/${id}`),
  intentPendingCount: (params?: Record<string, unknown>) =>
    get<number>('/api/business/intents/pending-count', params),
  createIntent: (data: Partial<IntentRow>) => post<IntentRow>('/api/business/intents', data),
  updateIntent: (id: number, data: Partial<IntentRow>) => put<IntentRow>(`/api/business/intents/${id}`, data),
  // 跟进
  followUps: (params?: Record<string, unknown>) =>
    get<GoPageResult<FollowUpRow>>('/api/business/follow-ups', params),
  todayFollowUps: (params?: Record<string, unknown>) =>
    get<FollowUpRow[]>('/api/business/follow-ups/today', params),
  followUp: (id: number) => get<FollowUpRow>(`/api/business/follow-ups/${id}`),
  createFollowUp: (data: Partial<FollowUpRow>) => post<FollowUpRow>('/api/business/follow-ups', data),
  followUpStatusCount: (params?: Record<string, unknown>) =>
    get<Record<string, number>>('/api/business/follow-ups/status-count', params),
  users: () => get<{ userId: number; nickName: string }[]>('/api/business/users'),
};

// ===== 仓库服务 API（网关 /api/warehouse → 8089） =====

/** 仓库（t_warehouse） */
export interface WarehouseRow {
  id: number;
  tenantId?: number;
  pid: number;
  whName: string;
  whCode?: string;
  whAbbr?: string;
  manager?: string;
  phone?: string;
  status: string;
  createTime: string;
  children?: WarehouseRow[];
}

/** 库存（t_material_stock，JOIN 物料/仓库） */
export interface InventoryRow {
  id: number;
  tenantId?: number;
  materialId: number;
  materialNo: string;
  materialName: string;
  spec: string;
  whId: number;
  whName: string;
  quantity: number;
  lockedQuantity: number;
  availableQuantity: number;
  unit: string;
  minStock?: number;
  lastInboundTime?: string | null;
  lastOutboundTime?: string | null;
  updateTime: string;
}

/** 出入库记录 */
export interface StockRecordRow {
  id: number;
  tenantId?: number;
  recordNo: string;
  recordType: string; // 1=入库 2=出库
  materialId: number;
  materialNo: string;
  materialName: string;
  spec: string;
  whId: number;
  whName: string;
  quantity: number;
  unit: string;
  sourceNo?: string;
  createTime: string;
}

/** 入库单（t_inbound_order，状态 0待审核 1已审核 2已入库 9已取消） */
export interface InboundRow {
  id: number;
  tenantId?: number;
  inboundNo: string;
  inboundType: string; // 0采购 1退货 2调拨 3盘盈 4手动 5OCR 6生产入库
  whId: number;
  whName: string;
  supplierId?: number;
  supplierName?: string;
  purchaseOrderId?: number;
  purchaseOrderNo?: string;
  productionOrderId?: number;
  productionOrderNo?: string;
  totalQuantity: number;
  totalVariety: number;
  totalWeight?: number; // 总重量(kg)
  status: string;
  keeperName?: string;
  inboundTime?: string | null;
  reviewerName?: string;
  reviewTime?: string | null;
  reviewRemark?: string;
  cancelReason?: string;
  remark?: string;
  createTime: string;
  detailList?: InboundDetailRow[];
}

export interface InboundDetailRow {
  id: number;
  inboundId: number;
  inboundNo?: string;
  materialId: number;
  materialNo?: string;
  materialName: string;
  spec: string;
  unit: string;
  quantity: number;
  unitWeight?: number; // 单重(kg)
  totalWeight?: number; // 总重(kg)
  unitPrice?: number;
  amount?: number;
  batchNo?: string;
  stockLocation?: string;
  remark?: string;
}

/** 送货单统计（键名 = SubmitStats 接口返回，状态 0待收货 1已到货 2已审核 3已入库） */
export interface SubmitStats {
  total: number;
  pendingConfirm: number;
  confirmed: number;
  reviewed: number;
  inbound: number;
  diff: number;
}

/** 送货单（t_supplier_outbound_submit，状态 0待确认 1已到货 2已审核 3已入库 4有差异 9已驳回） */
export interface SubmitRow {
  id: number;
  tenantId?: number;
  submitNo: string;
  supplierId?: number;
  supplierName: string;
  purchaseOrderId?: number;
  purchaseOrderNo?: string;
  status: string;
  totalQuantity: number;
  totalVariety: number;
  totalAmount: number;
  totalWeight?: number; // 总重量(kg)
  whId?: number;
  whName?: string;
  inboundOrderId?: number;
  reviewRemark?: string;
  remark?: string;
  /** 核查结果：0未核查 1无差异 2有差异（差异核销/补发的前置条件） */
  checkStatus?: string;
  checkRemark?: string;
  discrepancyCount?: number;
  /** 非空=补发单，指向原差异送货单 */
  parentSubmitId?: number;
  /** 差异处理状态：0未处理 1待补发 2已补发 3核销申请中 4已核销 */
  replenishStatus?: string;
  /** 核销原因：1损坏 2规格不符 3已协商免补发 */
  writeOffType?: string;
  writeOffRemark?: string;
  createTime: string;
  detailList?: SubmitDetailRow[];
  logList?: LogRow[];
}

export interface SubmitDetailRow {
  id: number;
  submitId: number;
  materialId: number;
  materialNo: string;
  materialName: string;
  spec: string;
  unit: string;
  submitQty: number; // 送货数量
  receiptQty: number; // 实收数量
  diffQty: number; // 差异数量
  unitWeight?: number; // 单重(kg)
  totalWeight?: number; // 总重(kg)
  unitPrice: number;
  amount: number;
  remark?: string;
  /** 补发来源：原差异明细ID（0=正常行） */
  parentDetailId?: number;
  /** 已补发数量（与 diffQty 比对得出剩余待补） */
  replenishedQuantity?: number;
}

/** 出库单（t_outbound_order，状态 0待审核 1已审核 2已出库 9已取消） */
export interface OutboundRow {
  id: number;
  tenantId?: number;
  outboundNo: string;
  whId: number;
  whName: string;
  outboundType: string; // 0领料 1销售 2调拨 3盘亏 4其他
  productionOrderId?: number;
  productionOrderNo?: string;
  totalQuantity: number;
  totalVariety: number;
  status: string;
  applicantName?: string;
  reviewerName?: string;
  reviewTime?: string | null;
  reviewRemark?: string;
  outboundPersonName?: string;
  outboundTime?: string | null;
  cancelReason?: string;
  remark?: string;
  createTime: string;
  detailList?: OutboundDetailRow[];
  logList?: LogRow[];
}

export interface OutboundDetailRow {
  id: number;
  outboundId: number;
  materialId: number;
  bomDetailId?: number; // 构件明细ID（发货按构件编号时填写，后端校验/回填）
  componentCode?: string; // 构件编号
  materialNo: string;
  materialName: string;
  spec: string;
  unit: string;
  unitWeight?: number; // 单重(kg)
  totalWeight?: number; // 总重(kg)
  requiredQty: number;
  actualQty: number;
  stockLocation?: string;
  remark?: string;
}

/** 发货单（t_shipping_order，状态 0待发货 1已发货 9已取消）一单=一车 */
export interface ShippingRow {
  id: number;
  tenantId?: number;
  shippingNo: string;
  productionOrderId?: number;
  productionOrderNo?: string;
  contractId?: number;
  contractNo?: string;
  projectName?: string;
  productName?: string;
  customerName?: string;
  deliveryAddress?: string;
  warehouseId?: number;
  warehouseName?: string;
  licensePlate?: string; // 车牌号
  driverName?: string; // 司机
  driverPhone?: string; // 司机电话
  deliveryDate?: string | null;
  totalQuantity: number; // 总件数
  totalVariety: number; // 种数
  totalWeightTon: number; // 预估重量(吨)
  status: string;
  outboundPersonName?: string; // 发货人
  outboundTime?: string | null;
  remark?: string;
  createTime: string;
  detailList?: ShippingDetailRow[];
}

/** 发货单明细（构件+本次数量+预估重量吨） */
export interface ShippingDetailRow {
  id: number;
  shippingOrderId: number;
  bomDetailId?: number; // 构件明细ID
  componentCode?: string; // 构件编号
  materialId?: number;
  materialName: string;
  spec: string;
  unit: string;
  unitWeight?: number; // 单重(kg)
  shipQty: number; // 本次发货数量
  weightTon: number; // 预估重量(吨)
  remark?: string;
}

/** 可发货生产订单（发货人员定位构件） */
export interface ShippingOrderRow {
  id: number;
  orderNo: string;
  contractId?: number;
  contractNo?: string;
  customerName?: string;
  productName?: string;
  status: string;
  projectName?: string;
}

/** 订单构件（含可发数量=需求-已累计发货） */
export interface ShippingComponentRow {
  bomDetailId: number; // 构件明细ID
  componentCode?: string; // 构件编号
  productName: string;
  spec: string;
  unit: string;
  unitWeight?: number; // 单重(kg)
  requiredQuantity: number; // 需求数量
  shippedQty: number; // 已累计发货
  availableQty: number; // 可发数量
}

/**
 * 合同构件交付进度（以构件支数为主账、理论吨为派生值）
 * 需求按合同的「生效清单」（最新已审核 BOM）统计，发货按合同下全部发货单统计。
 */
export interface ContractProgressRow {
  contractId: number;
  contractNo: string;
  contractName: string;
  customerName: string;
  companyName: string;
  projectName: string;
  deliveryDate: string;
  effectiveBomId: number;
  effectiveBomNo: string; // 基准清单号
  effectiveBomStatus: string; // 基准清单状态，'2' 才是已审核
  bomCount: number; // 该合同下清单份数，>1 需清理重复
  requiredQty: number; // 需求支数
  shippedQty: number; // 已发支数
  remainQty: number; // 剩余支数
  progressPct: number; // 支数完成度（封顶 100）
  rawProgressPct: number; // 原始完成度（超发时 >100）
  baseTon: number; // 基准理论总重（吨）
  shippedTon: number; // 已发理论吨
  inboundTon: number; // 生产入库吨（仅参考）
  driftTon: number; // 口径漂移（发货吨 与 生效清单单重不一致）
  orphanQty: number; // 不在生效清单内的已发支数
  status: string; // 0未发货 1装车中 2已发完 3超发 4未导入清单
  warnings: string[];
}

/** 合同交付进度的构件行（status='4' 为清单外构件，无需求数据） */
export interface ContractProgressComponentRow {
  bomDetailId: number;
  componentCode: string;
  productName: string;
  spec: string;
  length: string;
  materialType: string;
  unit: string;
  unitWeight: number; // kg/支
  requiredQty: number;
  shippedQty: number;
  remainQty: number;
  baseTon: number;
  shippedTon: number;
  status: string; // 0未发 1部分 2已发完 3超发 4清单外
}

/** 领料单（t_material_requisition，状态 0待审核 1已审核 2已驳回 3已领料 4已完成 9已取消） */
export interface RequisitionRow {
  id: number;
  tenantId?: number;
  requisitionNo: string;
  whId: number;
  whName: string;
  productionOrderId?: number;
  productionOrderNo?: string;
  applicantName?: string;
  status: string;
  totalQuantity: number;
  totalVariety: number;
  reviewerName?: string;
  reviewTime?: string | null;
  reviewRemark?: string;
  pickPersonName?: string;
  pickTime?: string | null;
  completeTime?: string | null;
  cancelReason?: string;
  remark?: string;
  createTime: string;
  detailList?: RequisitionDetailRow[];
  logList?: LogRow[];
}

export interface RequisitionDetailRow {
  id: number;
  requisitionId: number;
  materialId: number;
  materialNo?: string;
  materialName: string;
  spec: string;
  unit: string;
  requiredQty: number;
  actualQty: number;
  currentStock: number;
  stockSufficient: string;
  remark?: string;
}

/** 盘点单（t_stock_check，状态 0待盘点 1盘点中 2待审核 3已完成 9已取消） */
export interface CheckRow {
  id: number;
  tenantId?: number;
  checkNo: string;
  whId: number;
  whName: string;
  checkType: string; // 0全盘 1抽盘 2循环
  status: string;
  materialTypes: number;
  totalItems: number;
  profitItems: number;
  lossItems: number;
  checkerName?: string;
  checkStartTime?: string | null;
  checkEndTime?: string | null;
  reviewerName?: string;
  reviewTime?: string | null;
  reviewRemark?: string;
  remark?: string;
  createTime: string;
  detailList?: CheckDetailRow[];
  logList?: LogRow[];
}

export interface CheckDetailRow {
  id: number;
  checkId: number;
  materialId: number;
  materialNo: string;
  materialName: string;
  spec: string;
  unit: string;
  stockLocation?: string;
  bookQty: number;
  actualQty: number;
  diffQty: number;
  diffType: string; // 0无差异 1盘盈 2盘亏
  unitPrice?: number;
  diffAmount: number;
  diffReason?: string;
}

/** 操作日志行 */
export interface LogRow {
  id: number;
  operateType: string;
  operateContent: string;
  oldStatus: string;
  newStatus: string;
  operatorName: string;
  operateTime: string;
}

/** 库存统计 */
export interface InventoryStats {
  materialCount: number;
  totalQuantity: number;
  warningCount: number;
}

/** 单据统计（入库/出库/领料/盘点通用） */
export interface OrderStats {
  pendingCount: number;
  approvedCount: number;
  doneCount: number;
  total: number;
}

/** 经营统计-采购 */
export interface BusinessPurchaseStats {
  quantity: number; // 采购数量
  tonnage: number; // 吨数
  amount: number; // 金额
}

/** 经营统计-废料 */
export interface BusinessScrapStats {
  quantity: number; // 废料数量
  tonnage: number; // 吨数
  amount: number; // 金额
}

/** 经营统计-消耗品/劳保 补充与消耗 */
export interface BusinessConsumeStats {
  supplyQty: number; // 补充数量（入库）
  supplyAmount: number; // 补充金额（当月采购）
  consumeQty: number; // 消耗数量（领料+出库）
  consumeAmount: number; // 消耗金额
}

/** 经营统计-月度趋势点 */
export interface BusinessTrendPoint {
  month: string; // YYYY-MM
  purchaseAmount: number; // 采购金额
  scrapAmount: number; // 废料金额
  consumeAmount: number; // 消耗金额（消耗品+劳保）
}

/** 经营统计结果 */
export interface BusinessStats {
  purchase: BusinessPurchaseStats;
  scrap: BusinessScrapStats;
  consumable: BusinessConsumeStats;
  safety: BusinessConsumeStats;
  trend: BusinessTrendPoint[];
}

export const warehouseApi = {
  // 仓库
  warehouses: {
    list: (params?: Record<string, unknown>) => get<WarehouseRow[]>('/api/warehouse/list', params),
    tree: () => get<WarehouseRow[]>('/api/warehouse/tree'),
    page: (params?: Record<string, unknown>) => get<GoPageResult<WarehouseRow>>('/api/warehouse/page', params),
  },
  // 库存
  inventory: {
    list: (params?: Record<string, unknown>) => get<GoPageResult<InventoryRow>>('/api/warehouse/inventory', params),
    stats: (params?: Record<string, unknown>) => get<InventoryStats>('/api/warehouse/inventory/stats', params),
    warning: (params?: Record<string, unknown>) => get<InventoryRow[]>('/api/warehouse/inventory/warning', params),
    records: (params?: Record<string, unknown>) => get<GoPageResult<StockRecordRow>>('/api/warehouse/records', params),
    recordsStats: (recordType?: string) =>
      get<Record<string, number>>('/api/warehouse/records/stats', recordType ? { recordType } : {}),
  },
  // 入库单
  inbounds: {
    list: (params?: Record<string, unknown>) => get<GoPageResult<InboundRow>>('/api/warehouse/inbound/list', params),
    get: (id: number) => get<InboundRow>(`/api/warehouse/inbound/${id}`),
    stats: (params?: Record<string, unknown>) => get<OrderStats>('/api/warehouse/inbound/stats', params),
    pending: () => get<InboundRow[]>('/api/warehouse/inbound/pending'),
    review: (id: number, pass: boolean, remark = '') =>
      post<void>(`/api/warehouse/inbound/review/${id}`, { pass, remark }),
    // 操作人由后端取网关注入的登录身份，这里只传用户填写的操作备注
    confirm: (id: number, remark = '') =>
      post<void>(`/api/warehouse/inbound/confirm/${id}`, { remark }),
    cancel: (id: number, reason = '') => post<void>(`/api/warehouse/inbound/cancel/${id}`, { reason }),
    // 手工入库（inbound_type=4）：后端直接置为已入库并加库存，无审核环节，故操作人必须留痕
    createManual: (data: {
      whId: number;
      whName?: string;
      /** 入库类型：4手动(默认) 1退货入库 3盘盈入库；调拨入库需配对出库，不走本接口 */
      inboundType?: string;
      keeperName?: string;
      supplierId?: number;
      supplierName?: string;
      productionOrderId?: number;
      remark?: string;
      detailList: {
        materialId: number;
        materialNo?: string;
        materialName: string;
        spec?: string;
        unit?: string;
        unitWeight?: number;
        quantity: number;
        unitPrice?: number;
        batchNo?: string;
        remark?: string;
      }[];
    }) => post<{ id: number; inboundNo: string }>('/api/warehouse/inbound/manual', data),
    // 生产入库（inbound_type=6，按吨）：PC 代生产端补录，工人不上报也能让成品物料/入库吨/库存账齐全
    createProduction: (data: {
      productionOrderId: number;
      warehouseId: number;
      quantity: number; // 吨
      remark?: string;
    }) => post<{ id: number; inboundNo: string }>('/api/warehouse/inbound/production', data),
  },
  // 出库单
  outbounds: {
    list: (params?: Record<string, unknown>) => get<GoPageResult<OutboundRow>>('/api/warehouse/outbound/list', params),
    get: (id: number) => get<OutboundRow>(`/api/warehouse/outbound/${id}`),
    stats: (params?: Record<string, unknown>) => get<OrderStats>('/api/warehouse/outbound/stats', params),
    pending: () => get<OutboundRow[]>('/api/warehouse/outbound/pending'),
    logs: (id: number) => get<LogRow[]>(`/api/warehouse/outbound/logs/${id}`),
    create: (data: {
      whId: number;
      productionOrderId?: number;
      outboundType: string;
      applicantName?: string;
      remark?: string;
      detailList: { bomDetailId?: number; requiredQty: number }[];
    }) => post<{ id: number; outboundNo: string }>('/api/warehouse/outbound', data),
    review: (id: number, pass: boolean, remark = '') =>
      post<void>(`/api/warehouse/outbound/review/${id}`, { pass, remark }),
    confirm: (id: number, outboundPerson = '') =>
      post<void>(`/api/warehouse/outbound/confirm/${id}`, { outboundPerson }),
    cancel: (id: number, reason = '') => post<void>(`/api/warehouse/outbound/cancel/${id}`, { reason }),
  },
  // 发货单（发货人员按构件登记车辆发货，状态 0待发货 1已发货 9已取消）
  shippings: {
    list: (params?: Record<string, unknown>) =>
      get<GoPageResult<ShippingRow>>('/api/warehouse/shipping/list', params),
    get: (id: number) => get<ShippingRow>(`/api/warehouse/shipping/${id}`),
    stats: (params?: Record<string, unknown>) =>
      get<OrderStats>('/api/warehouse/shipping/stats', params),
    orders: (params?: Record<string, unknown>) =>
      get<ShippingOrderRow[]>('/api/warehouse/shipping/orders', params),
    components: (orderId: number) =>
      get<ShippingComponentRow[]>('/api/warehouse/shipping/components', { orderId }),
    create: (data: {
      productionOrderId: number;
      warehouseId?: number;
      licensePlate?: string;
      driverName?: string;
      driverPhone?: string;
      deliveryDate?: string;
      remark?: string;
      detailList: { bomDetailId: number; shipQty: number }[];
    }) => post<{ id: number; shippingNo: string }>('/api/warehouse/shipping', data),
    confirm: (id: number) => post<void>(`/api/warehouse/shipping/confirm/${id}`),
    cancel: (id: number, reason = '') =>
      post<void>(`/api/warehouse/shipping/cancel/${id}`, { reason }),
  },
  // 合同构件交付进度（支数为主账、吨为派生；只读聚合）
  progress: {
    list: (params?: Record<string, unknown>) =>
      get<ContractProgressRow[]>('/api/warehouse/contract-progress/list', params),
    components: (contractId: number) =>
      get<{ summary: ContractProgressRow; details: ContractProgressComponentRow[] }>(
        '/api/warehouse/contract-progress/components', { contractId }),
  },
  // 领料单
  requisitions: {
    list: (params?: Record<string, unknown>) =>
      get<GoPageResult<RequisitionRow>>('/api/warehouse/requisition/list', params),
    get: (id: number) => get<RequisitionRow>(`/api/warehouse/requisition/${id}`),
    stats: (params?: Record<string, unknown>) => get<OrderStats>('/api/warehouse/requisition/stats', params),
    pending: () => get<RequisitionRow[]>('/api/warehouse/requisition/pending'),
    logs: (id: number) => get<LogRow[]>(`/api/warehouse/requisition/logs/${id}`),
    // PC 代录领料单（提交后待审核，走原有 审核→确认领料 链路）
    create: (data: {
      whId: number;
      whName?: string;
      productionOrderId?: number;
      productionOrderNo?: string;
      applicantName?: string;
      purpose?: string;
      remark?: string;
      detailList: {
        materialId: number;
        materialName: string;
        spec?: string;
        unit?: string;
        requiredQty: number;
        remark?: string;
      }[];
    }) => post<{ id: number; requisitionNo: string }>('/api/warehouse/requisition', data),
    review: (id: number, pass: boolean, remark = '') =>
      post<void>(`/api/warehouse/requisition/review/${id}`, { pass, remark }),
    confirmPick: (id: number, pickPerson = '') =>
      post<void>(`/api/warehouse/requisition/confirm-pick/${id}`, { pickPerson }),
    complete: (id: number) => post<void>(`/api/warehouse/requisition/complete/${id}`),
    cancel: (id: number, reason = '') => post<void>(`/api/warehouse/requisition/cancel/${id}`, { reason }),
  },
  // 盘点单
  checks: {
    list: (params?: Record<string, unknown>) => get<GoPageResult<CheckRow>>('/api/warehouse/check/list', params),
    get: (id: number) => get<CheckRow>(`/api/warehouse/check/${id}`),
    stats: (params?: Record<string, unknown>) => get<OrderStats>('/api/warehouse/check/stats', params),
    pending: () => get<CheckRow[]>('/api/warehouse/check/pending'),
    generate: (whId: number, checkType = '0', checker = '') =>
      post<CheckRow>('/api/warehouse/check/generate', { whId, checkType, checker }),
    start: (id: number, checkerName = '') => post<void>(`/api/warehouse/check/start/${id}`, { checkerName }),
    complete: (id: number, detailList: { id: number; actualQty: number }[], operator = '') =>
      post<void>('/api/warehouse/check/complete', { id, detailList, operator }),
    review: (id: number, remark = '', reviewer = '') => post<void>(`/api/warehouse/check/review/${id}`, { remark, reviewer }),
    cancel: (id: number, reason = '', operator = '') => post<void>(`/api/warehouse/check/cancel/${id}`, { reason, operator }),
    logs: (id: number) => get<LogRow[]>(`/api/warehouse/check/logs/${id}`),
  },
  // 供应商送货单
  submits: {
    list: (params?: Record<string, unknown>) => get<GoPageResult<SubmitRow>>('/api/warehouse/submit/list', params),
    get: (id: number) => get<SubmitRow>(`/api/warehouse/submit/${id}`),
    stats: (params?: Record<string, unknown>) => get<SubmitStats>('/api/warehouse/submit/stats', params),
    pendingCount: () => get<{ pendingCount: number }>('/api/warehouse/submit/pending/count'),
    pending: () => get<SubmitRow[]>('/api/warehouse/submit/pending'),
    logs: (id: number) => get<LogRow[]>(`/api/warehouse/submit/logs/${id}`),
    // whId：供应商 APP 提交时不采集收货仓库，未指定的送货单须在确认到货这一步由仓库端选定
    confirm: (id: number, remark = '', whId = 0) => post<void>(`/api/warehouse/submit/confirm/${id}`, { remark, whId }),
    review: (id: number, pass: boolean, remark = '') =>
      post<void>(`/api/warehouse/submit/review/${id}`, { pass, remark }),
    confirmInbound: (id: number, keeperName = '') =>
      post<void>(`/api/warehouse/submit/confirm-inbound/${id}`, { keeperName }),
    // PC 代录供应商送货单：供应商未用 APP 时由仓库/采购代录，后续确认→审核→入库链路不变
    create: (data: {
      supplierId: number;
      supplierName?: string;
      whId: number;
      whName?: string;
      purchaseOrderId?: number;
      purchaseOrderNo?: string;
      deliveryNoteNo?: string;
      licensePlate?: string;
      driverName?: string;
      driverPhone?: string;
      deliveryDate?: string;
      remark?: string;
      /** 非空=按原差异单补发（PC 代录补发单） */
      parentSubmitId?: number;
      detailList: {
        materialId: number;
        materialNo?: string;
        materialName: string;
        spec?: string;
        unit?: string;
        unitWeight?: number;
        submitQty: number;
        unitPrice?: number;
        remark?: string;
        /** 补发时回填对应的原差异明细ID，确认入库后自动闭合差异 */
        parentDetailId?: number;
      }[];
    }) => post<{ id: number; submitNo: string }>('/api/warehouse/submit', data),
    /** PC 代录核销申请（免补发）：供应商无 APP 时由采购/仓管登记，状态流转与供应商端一致 */
    applyWriteOff: (id: number, data: { writeOffType: string; writeOffRemark?: string; operator?: string }) =>
      post<void>(`/api/warehouse/submit/write-off/apply/${id}`, data),
    /** 仓库确认差异核销（免补发关闭差异单） */
    confirmWriteOff: (id: number, operator = '', remark = '') =>
      post<void>(`/api/warehouse/submit/write-off/confirm/${id}`, { operator, remark }),
  },
  // 经营统计（采购/废料/消耗品/劳保 月度汇总）
  businessStats: (params?: Record<string, unknown>) =>
    get<BusinessStats>('/api/warehouse/stats/business', params),
};

// ===== 工作台统计 API =====

/** 收入统计-月度趋势点（合同维度） */
export interface FinanceTrendPoint {
  month: string; // YYYY-MM
  contractCount: number;
  contractAmount: number; // 合同金额
  paidAmount: number; // 已收金额
  unpaidAmount: number; // 未收金额
}

/** 收入统计（合同维度）：当月汇总 + 近 12 个月趋势 */
export interface FinanceStats {
  contractCount: number;
  contractAmount: number;
  paidAmount: number;
  unpaidAmount: number;
  trend: FinanceTrendPoint[];
}

/** 今日任务完成情况 */
export interface DayTaskStats {
  completedCount: number;
  totalCount: number;
}

export const dashboardApi = {
  stats: (params?: Record<string, unknown>) =>
    get<DashboardStats>('/api/business/dashboard/stats', params),
  finance: (params?: Record<string, unknown>) =>
    get<FinanceStats>('/api/business/finance/stats', params),
  dayTask: (params?: Record<string, unknown>) =>
    get<DayTaskStats>('/api/business/dashboard/day-task', params),
};
