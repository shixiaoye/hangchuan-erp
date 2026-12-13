import { NextResponse } from 'next/server';

/**
 * 客户端运行时配置接口
 * - 服务端读取部署环境变量（API_BASE / NEXT_PUBLIC_API_BASE），返回给浏览器端
 * - 支持运行时动态切换后端地址：部署时注入环境变量即可，无需重新构建
 */
export const dynamic = 'force-dynamic';

export async function GET() {
  return NextResponse.json({
    apiBase: process.env.API_BASE || process.env.NEXT_PUBLIC_API_BASE || '',
  });
}
