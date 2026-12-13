'use client';

import React from 'react';
import { cn } from '@/lib/utils';

type ButtonVariant = 'primary' | 'secondary' | 'outlined' | 'text' | 'success' | 'warning' | 'error';
type ButtonSize = 'sm' | 'md' | 'lg';

interface ButtonProps extends React.ButtonHTMLAttributes<HTMLButtonElement> {
  variant?: ButtonVariant;
  size?: ButtonSize;
  loading?: boolean;
  icon?: boolean;
}

/**
 * 按钮组件 - 从 modernize-v2 Vuetify 按钮样式迁移
 * - variant: primary(默认填充) / outlined(边框) / text(文字)
 * - rounded: 默认 7px border-radius
 * - text-transform: capitalize
 * - elevation: 默认 0, hover 4, active 8
 */
export function Button({
  children,
  variant = 'primary',
  size = 'md',
  loading = false,
  icon = false,
  className,
  disabled,
  ...props
}: ButtonProps) {
  const baseStyles =
    'inline-flex items-center justify-center font-medium rounded-md transition-all duration-200 focus:outline-none focus:ring-2 focus:ring-offset-2 capitalize select-none';

  const sizeStyles: Record<ButtonSize, string> = {
    sm: icon ? 'h-8 w-8' : 'px-3 py-1.5 text-caption',
    md: icon ? 'h-10 w-10' : 'px-4 py-2 text-btn',
    lg: icon ? 'h-12 w-12' : 'px-6 py-3 text-btn',
  };

  const variantStyles: Record<ButtonVariant, string> = {
    primary:
      'bg-primary text-white hover:shadow-primary-glow hover:shadow-md active:shadow-lg focus:ring-primary-300 disabled:bg-grey-200 disabled:text-grey-400',
    secondary:
      'bg-secondary text-white hover:opacity-90 active:opacity-80 focus:ring-secondary/30 disabled:bg-grey-200 disabled:text-grey-400',
    outlined:
      'border border-border-color text-text-primary hover:bg-hover-color active:bg-grey-200 focus:ring-grey-300 disabled:border-grey-200 disabled:text-grey-400',
    text:
      'text-text-primary hover:bg-hover-color active:bg-grey-200 focus:ring-grey-300 disabled:text-grey-400',
    success:
      'bg-success text-white hover:opacity-90 active:opacity-80 focus:ring-success/30 disabled:bg-grey-200 disabled:text-grey-400',
    warning:
      'bg-warning text-white hover:opacity-90 active:opacity-80 focus:ring-warning/30 disabled:bg-grey-200 disabled:text-grey-400',
    error:
      'bg-error text-white hover:opacity-90 active:opacity-80 focus:ring-error/30 disabled:bg-grey-200 disabled:text-grey-400',
  };

  return (
    <button
      className={cn(baseStyles, sizeStyles[size], variantStyles[variant], className)}
      disabled={disabled || loading}
      {...props}
    >
      {loading && (
        <svg className="animate-spin -ml-1 mr-2 h-4 w-4" fill="none" viewBox="0 0 24 24">
          <circle className="opacity-25" cx="12" cy="12" r="10" stroke="currentColor" strokeWidth="4" />
          <path
            className="opacity-75"
            fill="currentColor"
            d="M4 12a8 8 0 018-8V0C5.373 0 0 5.373 0 12h4z"
          />
        </svg>
      )}
      {children}
    </button>
  );
}
