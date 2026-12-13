'use client';

import React, { useState, useEffect } from 'react';
import { useRouter } from 'next/navigation';
import { Input } from '@/components/ui/Input';
import { Button } from '@/components/ui/Button';
import { authApi } from '@/lib/api';
import { useAuthStore } from '@/store/auth-store';
import { Lock, LogOut, Eye, EyeOff } from 'lucide-react';

interface LockScreenProps {
  /** 解锁成功回调（由 AppLayout 重置计时并关闭遮罩） */
  onUnlock: () => void;
}

/**
 * 锁屏遮罩
 * - 全屏覆盖 + 毛玻璃背景，仅解锁或退出登录可关闭
 * - 展示实时时钟、当前用户，密码校验走 auth 服务 /api/auth/unlock
 */
export function LockScreen({ onUnlock }: LockScreenProps) {
  const router = useRouter();
  const { user, loginResponse, logout } = useAuthStore();
  const [password, setPassword] = useState('');
  const [showPassword, setShowPassword] = useState(false);
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState('');
  const [now, setNow] = useState(new Date());

  // 实时时钟（每秒刷新）
  useEffect(() => {
    const timer = setInterval(() => setNow(new Date()), 1000);
    return () => clearInterval(timer);
  }, []);

  const displayName = loginResponse?.nickName || user?.userName || '';
  const unlockUsername = user?.userName || loginResponse?.userName || '';

  const handleUnlock = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!password) {
      setError('请输入密码');
      return;
    }
    setLoading(true);
    setError('');
    try {
      await authApi.unlock(unlockUsername, password);
      onUnlock();
    } catch (err) {
      setError(err instanceof Error ? err.message : '解锁失败，请重试');
      setPassword('');
    } finally {
      setLoading(false);
    }
  };

  const handleLogout = () => {
    logout();
    router.push('/login');
  };

  return (
    <div className="fixed inset-0 z-[9999] flex items-center justify-center bg-background/95 backdrop-blur-md">
      <div className="flex flex-col items-center gap-8 w-full max-w-sm px-6">
        {/* 时钟 */}
        <div className="text-center select-none">
          <div className="text-6xl font-bold text-text-primary tabular-nums tracking-tight">
            {now.toLocaleTimeString('zh-CN', { hour: '2-digit', minute: '2-digit' })}
          </div>
          <div className="mt-2 text-sm text-grey-400">
            {now.toLocaleDateString('zh-CN', {
              year: 'numeric',
              month: 'long',
              day: 'numeric',
              weekday: 'long',
            })}
          </div>
        </div>

        {/* 当前用户 */}
        <div className="flex flex-col items-center gap-2 select-none">
          <div className="w-14 h-14 rounded-full bg-primary/10 flex items-center justify-center">
            <span className="text-xl font-semibold text-primary">
              {displayName.slice(0, 1) || 'U'}
            </span>
          </div>
          <div className="font-medium text-text-primary">{displayName}</div>
        </div>

        {/* 解锁表单 */}
        <form onSubmit={handleUnlock} className="w-full flex flex-col gap-3">
          <Input
            type={showPassword ? 'text' : 'password'}
            placeholder="请输入密码解锁"
            value={password}
            onChange={(e) => setPassword(e.target.value)}
            icon={<Lock size={16} />}
            suffix={
              <button
                type="button"
                onClick={() => setShowPassword(!showPassword)}
                className="text-grey-400 hover:text-text-primary transition-colors"
                tabIndex={-1}
                aria-label={showPassword ? '隐藏密码' : '显示密码'}
              >
                {showPassword ? <EyeOff size={16} /> : <Eye size={16} />}
              </button>
            }
            autoFocus
          />
          {error && <p className="text-sm text-error">{error}</p>}
          <Button type="submit" className="w-full" disabled={loading}>
            {loading ? '解锁中...' : '解锁'}
          </Button>
        </form>

        {/* 退出登录 */}
        <button
          onClick={handleLogout}
          className="text-sm text-grey-400 hover:text-text-primary flex items-center gap-1.5 transition-colors"
        >
          <LogOut size={14} />
          退出登录
        </button>
      </div>
    </div>
  );
}
