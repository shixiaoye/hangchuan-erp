'use client';

import React from 'react';
import { cn } from '@/lib/utils';

interface InputProps extends React.InputHTMLAttributes<HTMLInputElement> {
  label?: string;
  error?: string;
  icon?: React.ReactNode;
  /** 右侧图标（如密码显示/隐藏切换） */
  suffix?: React.ReactNode;
}

/**
 * 输入框组件 - 从 modernize-v2 _VTextField.scss 迁移
 * - font-size: 0.875rem
 * - border-color: #DFE5EF (inputBorder)
 * - 背景色: rgba(0, 0, 0, 0.025)
 * - focus: primary 色边框 + 浅色阴影
 */
export function Input({ label, error, icon, suffix, className, id, ...props }: InputProps) {
  const inputId = id || label?.toLowerCase().replace(/\s+/g, '-');

  return (
    <div className="w-full">
      {label && (
        <label
          htmlFor={inputId}
          className="block mb-1.5 text-body font-medium text-text-primary"
        >
          {label}
        </label>
      )}
      <div className="relative">
        {icon && (
          <div className="absolute inset-y-0 left-0 flex items-center pl-3 pointer-events-none text-grey-400">
            {icon}
          </div>
        )}
        <input
          id={inputId}
          className={cn(
            'w-full px-3 py-2.5 text-body rounded-md border outline-none transition-colors duration-200',
            'bg-[rgba(0,0,0,0.025)]',
            error ? 'border-error' : 'border-input-border',
            'focus:border-primary focus:shadow-[0_0_0_2px_var(--color-primary-light)]',
            icon && 'pl-10',
            suffix && 'pr-10',
            className
          )}
          {...props}
        />
        {suffix && (
          <div className="absolute inset-y-0 right-0 flex items-center pr-2">
            {suffix}
          </div>
        )}
      </div>
      {error && <p className="mt-1 text-caption text-error">{error}</p>}
    </div>
  );
}
