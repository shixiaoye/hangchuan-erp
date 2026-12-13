'use client';

import type { ReactNode } from 'react';
import { useSyncExternalStore } from 'react';
import { createPortal } from 'react-dom';

const emptySubscribe = () => () => {};

/**
 * 打印层容器：把单据 Portal 到 body 下。
 * 打印时用 `body > *:not(.print-doc) { display: none }` 直接隐藏应用外壳，
 * 避免旧方案 visibility:hidden 保留布局高度而打印出大量空白页。
 */
export function PrintDoc({ children }: { children: ReactNode }) {
  // SSR 阶段返回 false，客户端 hydrate 后再挂 Portal，避免 document 未定义
  const mounted = useSyncExternalStore(emptySubscribe, () => true, () => false);
  if (!mounted) return null;
  return createPortal(<div className="print-doc">{children}</div>, document.body);
}