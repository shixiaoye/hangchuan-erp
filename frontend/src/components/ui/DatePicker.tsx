'use client';

import React, { useState, useRef, useEffect } from 'react';
import { cn } from '@/lib/utils';
import { Calendar, ChevronLeft, ChevronRight } from 'lucide-react';

interface DatePickerProps {
  label?: string;
  /** 日期值，格式 YYYY-MM-DD */
  value?: string;
  placeholder?: string;
  onChange: (value: string) => void;
  className?: string;
  error?: string;
  disabled?: boolean;
}

/** 年月导航用的月份结构 */
interface ViewMonth {
  y: number;
  m: number; // 0-11
}

const WEEK_HEADER = ['日', '一', '二', '三', '四', '五', '六'];

/**
 * 日期选择组件：只读展示（YYYY/MM/DD），单击弹出日历面板选择
 * - 样式与 Input/Select 一致（border-input-border、bg-[rgba(0,0,0,0.025)]、focus 阴影）
 * - 不可键盘输入，仅通过日历选择
 */
export function DatePicker({
  label,
  value,
  placeholder = '请选择日期',
  onChange,
  className,
  error,
  disabled = false,
}: DatePickerProps) {
  const [open, setOpen] = useState(false);
  const ref = useRef<HTMLDivElement>(null);
  const [alignRight, setAlignRight] = useState(false);
  const [alignUp, setAlignUp] = useState(false);
  const [view, setView] = useState<ViewMonth>(() => {
    const d = value ? new Date(value) : new Date();
    return { y: d.getFullYear(), m: d.getMonth() };
  });

  useEffect(() => {
    const handleClickOutside = (e: MouseEvent) => {
      if (ref.current && !ref.current.contains(e.target as Node)) {
        setOpen(false);
      }
    };
    document.addEventListener('mousedown', handleClickOutside);
    return () => document.removeEventListener('mousedown', handleClickOutside);
  }, []);

  /** 打开时定位到当前值所在月份（无值则今天），并按最近滚动容器判断面板展开方向避免被裁切 */
  const handleToggle = () => {
    if (disabled) return;
    if (!open) {
      const d = value ? new Date(value) : new Date();
      setView({ y: d.getFullYear(), m: d.getMonth() });
      const rect = ref.current?.getBoundingClientRect();
      if (rect) {
        // 向上找最近的滚动容器（如抽屉/弹窗内容区），以它为准判断面板展开方向
        let container: HTMLElement | null = ref.current;
        while (container) {
          const cs = getComputedStyle(container);
          if (/(auto|scroll|hidden)/.test(cs.overflowY) && container.clientHeight > 0) break;
          container = container.parentElement;
        }
        if (container && container !== ref.current) {
          const cRect = container.getBoundingClientRect();
          // 面板宽 288px：左对齐会溢出右侧 → 改右对齐；右对齐会溢出左侧 → 保持左对齐
          const panelW = 288;
          const rightOverflow = rect.left + panelW > cRect.right - 8;
          const leftOverflow = rect.right - panelW < cRect.left + 8;
          setAlignRight(rightOverflow && !leftOverflow);
          // 容器底部剩余空间不足 → 面板向上展开（顶部空间同样不足时保持向下）
          const belowSpace = cRect.bottom - rect.bottom;
          const aboveSpace = rect.top - cRect.top;
          setAlignUp(belowSpace < 340 && aboveSpace >= 340);
        }
      }
    }
    setOpen(!open);
  };

  const shiftMonth = (delta: number) => {
    setView(prev => {
      const m = prev.m + delta;
      if (m < 0) return { y: prev.y - 1, m: 11 };
      if (m > 11) return { y: prev.y + 1, m: 0 };
      return { y: prev.y, m };
    });
  };

  const today = new Date();
  const todayStr = `${today.getFullYear()}-${String(today.getMonth() + 1).padStart(2, '0')}-${String(today.getDate()).padStart(2, '0')}`;

  // 当月日历网格（固定 6 行 42 格，前后补相邻月日期）
  const firstWeekday = new Date(view.y, view.m, 1).getDay();
  const daysInMonth = new Date(view.y, view.m + 1, 0).getDate();
  const daysInPrev = new Date(view.y, view.m, 0).getDate();
  const cells: { day: number; inMonth: boolean; dateStr: string }[] = [];
  for (let i = 0; i < 42; i++) {
    const day = i - firstWeekday + 1;
    const inMonth = day >= 1 && day <= daysInMonth;
    const d = inMonth
      ? day
      : day < 1
        ? daysInPrev + day
        : day - daysInMonth;
    const m = inMonth ? view.m : day < 1 ? (view.m === 0 ? 11 : view.m - 1) : (view.m === 11 ? 0 : view.m + 1);
    const y = inMonth ? view.y : day < 1 ? (view.m === 0 ? view.y - 1 : view.y) : (view.m === 11 ? view.y + 1 : view.y);
    cells.push({
      day: d,
      inMonth,
      dateStr: `${y}-${String(m + 1).padStart(2, '0')}-${String(d).padStart(2, '0')}`,
    });
  }

  const display = value ? value.replace(/-/g, '/') : '';

  return (
    <div className="w-full" ref={ref}>
      {label && (
        <label className="block mb-1.5 text-body font-medium text-text-primary">{label}</label>
      )}
      <div className="relative">
        <button
          type="button"
          onClick={handleToggle}
          className={cn(
            'w-full px-3 py-2.5 text-body rounded-md border outline-none transition-colors duration-200 text-left flex items-center justify-between',
            'bg-[rgba(0,0,0,0.025)]',
            error ? 'border-error' : 'border-input-border',
            'focus:border-primary focus:shadow-[0_0_0_2px_var(--color-primary-light)]',
            disabled && 'opacity-50 cursor-not-allowed bg-grey-100',
            className
          )}
        >
          <span className={cn(!value && 'text-grey-400')}>{display || placeholder}</span>
          <Calendar size={14} className="text-grey-400" />
        </button>
        {open && (
          <div className={cn(
            'absolute z-50 w-72 bg-white border border-border-color rounded-md shadow-lg p-3',
            alignRight ? 'right-0' : 'left-0',
            alignUp ? 'bottom-full mb-1' : 'top-full mt-1'
          )}>
            {/* 年月导航 */}
            <div className="flex items-center justify-between mb-2">
              <button
                type="button"
                onClick={() => shiftMonth(-1)}
                className="p-1 rounded-md text-grey-500 hover:bg-hover-color transition-colors"
                title="上个月"
              >
                <ChevronLeft size={16} />
              </button>
              <span className="text-body font-medium text-text-primary">{view.y}年 {view.m + 1}月</span>
              <button
                type="button"
                onClick={() => shiftMonth(1)}
                className="p-1 rounded-md text-grey-500 hover:bg-hover-color transition-colors"
                title="下个月"
              >
                <ChevronRight size={16} />
              </button>
            </div>
            {/* 星期表头 */}
            <div className="grid grid-cols-7 mb-1">
              {WEEK_HEADER.map((w, i) => (
                <div key={i} className="h-7 flex items-center justify-center text-caption text-grey-400">{w}</div>
              ))}
            </div>
            {/* 日期网格 */}
            <div className="grid grid-cols-7 gap-0.5">
              {cells.map((c, i) => {
                const isSelected = value === c.dateStr;
                const isToday = c.dateStr === todayStr;
                return (
                  <button
                    key={i}
                    type="button"
                    onClick={() => {
                      onChange(c.dateStr);
                      setOpen(false);
                    }}
                    className={cn(
                      'h-7 text-caption rounded-md transition-colors flex items-center justify-center',
                      !c.inMonth && 'text-grey-300',
                      c.inMonth && !isSelected && 'text-text-primary hover:bg-hover-color',
                      isToday && !isSelected && 'text-primary font-medium',
                      isSelected && 'bg-primary text-white font-medium hover:bg-primary'
                    )}
                  >
                    {c.day}
                  </button>
                );
              })}
            </div>
          </div>
        )}
      </div>
      {error && <p className="mt-1 text-caption text-error">{error}</p>}
    </div>
  );
}
