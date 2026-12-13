/**
 * 认证布局 - 登录卡靠右显示 + 全幅背景图
 * 背景图（bg-logo.jpeg）主体在左侧，右侧为天空留白，故桌面端把登录框推到右侧留白区；
 * 窄屏（<lg）时右侧留白不足，回退为居中，避免登录卡压到图片主体上。
 */
import AuthBackground from '@/components/AuthBackground';

export default function AuthLayout({
  children,
}: {
  children: React.ReactNode;
}) {
  return (
    <div className="relative min-h-screen">
      <AuthBackground />
      <div className="relative z-10 flex min-h-screen items-center justify-center px-4 lg:justify-end lg:px-[6vw]">
        {children}
      </div>
    </div>
  );
}
