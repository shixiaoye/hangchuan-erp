// ===== API 通用响应（与 Go AppResult 一致） =====
export interface ApiResponse<T = unknown> {
  code: number;
  msg: string;
  data: T;
  timestamp: number;
}

// ===== 分页响应（与 Go TableDataInfo 一致） =====
export interface PageResponse<T> {
  total: number;
  rows: T[];
  code: number;
  msg: string;
}

// ===== 分页请求参数 =====
export interface PageParams {
  pageNum?: number;
  pageSize?: number;
  [key: string]: unknown;
}

// ===== 业务通用查询参数 =====
export interface QueryParams {
  pageNum?: number;
  pageSize?: number;
  orderBy?: string;
  isAsc?: 'asc' | 'desc';
  beginTime?: string;
  endTime?: string;
  [key: string]: unknown;
}

// ===== 租户信息 =====
export interface TenantInfo {
  tenantId: number;
  tenantName: string;
  description?: string;
  [key: string]: unknown;
}
