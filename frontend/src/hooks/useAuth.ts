'use client';

import { useEffect } from 'react';
import { useRouter } from 'next/navigation';
import { useAuthStore } from '@/store/auth-store';

/**
 * 认证钩子
 * 用于客户端组件检查登录状态
 */
export function useAuth(requireAuth = true) {
  const router = useRouter();
  const { token, user, initialized, hydrate, logout } = useAuthStore();

  useEffect(() => {
    hydrate();
  }, [hydrate]);

  useEffect(() => {
    if (initialized && requireAuth && !token) {
      router.push('/login');
    }
  }, [initialized, token, requireAuth, router]);

  return { token, user, initialized, isAuthenticated: !!token, logout };
}
