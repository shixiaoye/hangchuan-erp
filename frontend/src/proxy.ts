/**
 * Next.js Proxy (前身为 Middleware) - 路由守卫
 *
 * 开发阶段：放行所有请求，登录态由客户端 AppLayout 管理
 * 生产阶段：取消 proxy() 中的注释以启用 cookie 校验
 */

import { NextResponse } from 'next/server';
import type { NextRequest } from 'next/server';

export function proxy(_request: NextRequest) {
  // 开发阶段跳过认证检查，所有路由直接放行
  return NextResponse.next();
}

export const config = {
  matcher: ['/((?!_next/static|_next/image|favicon.ico).*)'],
};
