'use client';

import { useEffect } from 'react';
import { setRuntimeApiBase } from '@/lib/constants';

/**
 * 运行时配置加载器
 * 应用启动时请求 /api/client-config 获取后端地址（服务端读取部署环境变量），
 * 支持部署后通过环境变量动态切换后端，无需重新构建
 */
export function ClientConfigLoader() {
  useEffect(() => {
    fetch('/api/client-config')
      .then((r) => r.json())
      .then((cfg: { apiBase?: string }) => {
        if (cfg?.apiBase) setRuntimeApiBase(cfg.apiBase);
      })
      .catch(() => {
        // 接口不可用时保持默认配置
      });
  }, []);
  return null;
}
