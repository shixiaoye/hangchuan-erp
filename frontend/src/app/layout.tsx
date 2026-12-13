import type { Metadata } from 'next';
import './globals.css';
import { ClientConfigLoader } from '@/components/ClientConfigLoader';

export const metadata: Metadata = {
  title: '桁川ERP管理系统',
  description: '多租户桁川ERP管理系统（工作台 + 系统管理）',
};

/**
 * 根布局
 */
export default function RootLayout({
  children,
}: {
  children: React.ReactNode;
}) {
  return (
    <html lang="zh-CN" suppressHydrationWarning data-scroll-behavior="smooth">
      <head>
        <link rel="preconnect" href="https://fonts.googleapis.com" />
        <link rel="preconnect" href="https://fonts.gstatic.com" crossOrigin="anonymous" />
        <link
          href="https://fonts.googleapis.com/css2?family=Plus+Jakarta+Sans:wght@300;400;500;600;700;800&display=swap"
          rel="stylesheet"
        />
      </head>
      <body className="antialiased">
        <ClientConfigLoader />
        {children}
      </body>
    </html>
  );
}
