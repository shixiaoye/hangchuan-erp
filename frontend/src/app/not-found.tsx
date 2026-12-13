import Link from 'next/link';

export default function NotFound() {
  return (
    <div className="min-h-screen flex items-center justify-center bg-background">
      <div className="text-center">
        <h1 className="text-[120px] font-bold text-primary leading-none mb-4">404</h1>
        <h2 className="text-h3 text-text-primary mb-2">页面未找到</h2>
        <p className="text-body text-grey-400 mb-8">
          抱歉，您访问的页面不存在或已被移除。
        </p>
        <Link
          href="/dashboard"
          className="inline-flex items-center px-6 py-2.5 bg-primary text-white rounded-md hover:opacity-90 transition-opacity font-medium"
        >
          返回工作台
        </Link>
      </div>
    </div>
  );
}
