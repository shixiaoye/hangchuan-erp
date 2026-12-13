'use client';

import React, { useState, useEffect, useCallback } from 'react';
import { useRouter } from 'next/navigation';
import { Button } from '@/components/ui/Button';
import { Input } from '@/components/ui/Input';
import { useAuthStore } from '@/store/auth-store';
import { useMenuStore } from '@/store/menu-store';
import { TenantInfo } from '@/types/auth';
import { authApi, systemApi } from '@/lib/api';
import { Eye, EyeOff, User, Lock, RefreshCw } from 'lucide-react';

export default function LoginPage() {
  const router = useRouter();
  const { setAuth } = useAuthStore();
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState('');
  const [showPassword, setShowPassword] = useState(false);
  const [captchaImg, setCaptchaImg] = useState('');
  const [captchaUUID, setCaptchaUUID] = useState('');
  const [form, setForm] = useState({
    username: '',
    password: '',
    captchaCode: '',
  });

  /**
   * 获取验证码
   * @param silent 静默模式：失败时不覆盖已有错误提示（登录失败后自动刷新验证码时使用）
   */
  const fetchCaptcha = useCallback(async (silent = false) => {
    try {
      const res = await authApi.captcha();
      setCaptchaImg(`data:image/png;base64,${res.img}`);
      setCaptchaUUID(res.uuid);
      setForm((prev) => ({ ...prev, captchaCode: '' }));
    } catch {
      if (!silent) setError('获取验证码失败，请检查网络连接');
    }
  }, []);

  useEffect(() => { fetchCaptcha(); }, [fetchCaptcha]);

  // 读取跳转携带的提示（如 token 失效被 401 拦截返回登录页时展示）
  useEffect(() => {
    const params = new URLSearchParams(window.location.search);
    const msg = params.get('msg');
    if (msg) setError(msg);
  }, []);

  const handleSubmit = async (e: React.FormEvent) => {
    e.preventDefault();
    setError('');

    if (!form.username || !form.password) { setError('请输入用户名和密码'); return; }
    if (!form.captchaCode) { setError('请输入验证码'); return; }

    setLoading(true);
    try {
      const res = await authApi.login({
        username: form.username,
        password: form.password,
        captchaCode: form.captchaCode.toUpperCase(),
        uuid: captchaUUID,
      });

      // 根据身份确定可访问租户（名称取自后端租户表，非前端静态数据）
      let availableTenants: TenantInfo[] = [];
      if (res.identityFlags === 'S') {
        try {
          const tRes = await systemApi.tenants.list({ pageNum: 1, pageSize: 999 });
          availableTenants = (tRes?.rows || []).map((t) => ({
            tenantId: t.id,
            name: t.name,
            description: t.description || undefined,
          }));
        } catch {
          availableTenants = [];
        }
      } else {
        availableTenants = [{ tenantId: res.tenantId, name: res.tenantName || `租户${res.tenantId}` }];
      }

      const loginResponse = {
        token: res.token,
        tokenType: res.tokenType,
        userId: res.userId,
        userName: res.userName,
        nickName: res.nickName,
        avatar: res.avatar,
        identityFlags: res.identityFlags,
        identityDesc: res.identityDesc,
        tenantId: res.tenantId,
        tenantName: res.tenantName,
        roles: res.roles,
        permissions: res.permissions,
      };

      setAuth(res.token, loginResponse, availableTenants);
      // 登录后获取菜单树
      useMenuStore.getState().fetchMenus();
      router.push('/dashboard');
    } catch (err: unknown) {
      const apiErr = err as { code?: number; message?: string };
      if (apiErr?.message) {
        setError(apiErr.message);
      } else {
        setError('登录失败，请重试');
      }
      // 刷新验证码（静默：不覆盖上面的登录错误提示）
      fetchCaptcha(true);
    } finally {
      setLoading(false);
    }
  };

  return (
    // 外层（auth layout）已负责左右留白，这里不再叠加 mx-4，避免桌面端离右边缘过远
    <div className="w-full max-w-[420px]">
      <div className="bg-white rounded-md card p-8">
        <div className="flex items-center gap-2 mb-8">
          <div className="w-10 h-10 rounded-lg bg-primary flex items-center justify-center text-white font-bold text-lg">桁</div>
          <span className="text-h4 text-text-primary font-bold">桁川ERP管理系统</span>
        </div>

        <h2 className="text-h3 text-text-primary mb-1">欢迎回来</h2>
        <p className="text-body text-grey-400 mb-6">请登录您的账号</p>

        <form onSubmit={handleSubmit} className="space-y-5">
          <Input label="用户名" placeholder="请输入用户名" value={form.username}
            onChange={(e) => setForm({ ...form, username: e.target.value })}
            icon={<User size={16} />} className="h-[48px] py-0" />
          <Input label="密码" type={showPassword ? 'text' : 'password'} placeholder="请输入密码"
            value={form.password} onChange={(e) => setForm({ ...form, password: e.target.value })}
            icon={<Lock size={16} />} className="h-[48px] py-0" autoComplete="off"
            suffix={<button type="button" onClick={() => setShowPassword(!showPassword)}
              className="p-1 text-grey-400 hover:text-text-primary rounded-sm transition-colors" tabIndex={-1}>
              {showPassword ? <EyeOff size={16} /> : <Eye size={16} />}
            </button>} />
          <div>
            <label className="block mb-1.5 text-body font-medium text-text-primary">验证码</label>
            <div className="flex gap-3">
              <div className="flex-1">
                <input placeholder="请输入验证码" value={form.captchaCode}
                  onChange={(e) => setForm({ ...form, captchaCode: e.target.value.toUpperCase() })} maxLength={4}
                  autoCapitalize="characters" autoComplete="off" spellCheck={false}
                  onKeyDown={(e) => e.key === 'Enter' && handleSubmit(e)}
                  className="w-full h-[48px] px-3 text-body uppercase tracking-wider rounded-md border border-input-border bg-[rgba(0,0,0,0.025)] outline-none transition-colors duration-200 focus:border-primary focus:shadow-[0_0_0_2px_var(--color-primary-light)]" />
              </div>
              {captchaImg && (
                <button type="button" onClick={() => fetchCaptcha()}
                  className="relative flex-shrink-0 rounded-md overflow-hidden border border-input-border hover:border-primary transition-colors group" title="点击刷新验证码">
                  <img src={captchaImg} alt="验证码" className="h-[48px] w-[142px] block" />
                  <div className="absolute inset-0 bg-black/0 group-hover:bg-black/10 transition-colors flex items-center justify-center">
                    <RefreshCw size={16} className="text-white opacity-0 group-hover:opacity-80 transition-opacity" />
                  </div>
                </button>
              )}
            </div>
          </div>
          {error && <div className="px-3 py-2 rounded-md bg-error-50 text-error text-body">{error}</div>}
          <Button type="submit" loading={loading} className="w-full" size="lg">
            {loading ? '登录中...' : '登 录'}
          </Button>
        </form>
      </div>
    </div>
  );
}
