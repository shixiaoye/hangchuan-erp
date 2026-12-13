'use client';

import React, { useState, useRef, useEffect, useCallback } from 'react';
import { createPortal } from 'react-dom';

interface TooltipProps {
  /** 提示文本内容 */
  content: string;
  /** 子元素（通常是按钮） */
  children: React.ReactNode;
  /** 鼠标悬停后显示的延迟（毫秒），默认 600ms */
  enterDelay?: number;
  /** 鼠标离开后消失的延迟（毫秒），默认 100ms */
  leaveDelay?: number;
  /** 气泡相对锚点的方向，默认上方 */
  placement?: 'top' | 'bottom';
}

/**
 * 自定义 Tooltip 组件
 * - 替代原生 HTML title 属性（浏览器默认延迟 ~5s，太慢）
 * - 支持 enterDelay / leaveDelay 控制显隐速度
 * - 用 Portal 渲染到 body + fixed 定位：不再被祖先的 overflow-hidden、
 *   卡片边框、固定头部或兄弟卡片的层叠顺序裁掉/盖住
 */
export function Tooltip({
  content,
  children,
  enterDelay = 600,
  leaveDelay = 100,
  placement = 'top',
}: TooltipProps) {
  const [visible, setVisible] = useState(false);
  const [coords, setCoords] = useState<{ top: number; left: number } | null>(null);
  const anchorRef = useRef<HTMLDivElement>(null);
  const enterTimer = useRef<number>(0);
  const leaveTimer = useRef<number>(0);

  const reveal = useCallback(() => {
    const el = anchorRef.current;
    if (!el) return;
    const rect = el.getBoundingClientRect();
    // 按最长文案估一个半宽，把气泡钳制在视口内，避免最右侧按钮的气泡被屏幕边缘截断
    const halfWidth = 80;
    const left = Math.max(
      halfWidth,
      Math.min(rect.left + rect.width / 2, window.innerWidth - halfWidth)
    );
    setCoords({
      top: placement === 'top' ? rect.top - 8 : rect.bottom + 8,
      left,
    });
    setVisible(true);
  }, [placement]);

  const handleMouseEnter = () => {
    window.clearTimeout(leaveTimer.current);
    enterTimer.current = window.setTimeout(reveal, enterDelay);
  };

  const handleMouseLeave = () => {
    window.clearTimeout(enterTimer.current);
    leaveTimer.current = window.setTimeout(() => setVisible(false), leaveDelay);
  };

  useEffect(() => {
    return () => {
      window.clearTimeout(enterTimer.current);
      window.clearTimeout(leaveTimer.current);
    };
  }, []);

  // 页面滚动时锚点已经移开，直接收起，避免气泡浮在错误位置
  useEffect(() => {
    if (!visible) return;
    const hide = () => setVisible(false);
    window.addEventListener('scroll', hide, true);
    return () => window.removeEventListener('scroll', hide, true);
  }, [visible]);

  return (
    <div
      ref={anchorRef}
      className="relative inline-flex"
      onMouseEnter={handleMouseEnter}
      onMouseLeave={handleMouseLeave}
    >
      {children}
      {visible &&
        coords &&
        createPortal(
          <div
            role="tooltip"
            className="fixed z-[9999] px-2.5 py-1 text-sm text-white bg-grey-600 rounded-md whitespace-nowrap pointer-events-none shadow-lg"
            style={{
              top: coords.top,
              left: coords.left,
              transform: `translate(-50%, ${placement === 'top' ? '-100%' : '0'})`,
            }}
          >
            {content}
            <div
              className="absolute left-1/2 -translate-x-1/2 w-2 h-2 bg-grey-600"
              style={
                placement === 'top'
                  ? { top: '100%', marginTop: '-4px', clipPath: 'polygon(0 0, 100% 0, 50% 100%)' }
                  : { bottom: '100%', marginBottom: '-4px', clipPath: 'polygon(50% 0, 0 100%, 100% 100%)' }
              }
            />
          </div>,
          document.body
        )}
    </div>
  );
}
