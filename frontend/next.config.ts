import type { NextConfig } from "next";

const nextConfig: NextConfig = {
  // standalone 模式：产物可独立运行（Docker 部署用）
  output: "standalone",
  allowedDevOrigins: [
    "localhost",
    "127.0.0.1",
    ".local",
    ".lan",
  ],
  poweredByHeader: false,

  // 关闭开发模式角落的 "N" 图标
  devIndicators: false,
};

export default nextConfig;
