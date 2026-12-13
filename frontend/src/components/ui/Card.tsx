'use client';

import React from 'react';
import { cn } from '@/lib/utils';

interface CardProps {
  children: React.ReactNode;
  className?: string;
  bordered?: boolean;
  hover?: boolean;
  onClick?: () => void;
}

/**
 * 卡片组件 - 从 modernize-v2 _VCard.scss 迁移
 * 默认使用 $box-shadow 阴影，hover 时有 scale(1.01) 效果
 */
export function Card({ children, className, bordered, hover, onClick }: CardProps) {
  return (
    <div
      className={cn(
        'bg-white rounded-md p-6 transition-all duration-200',
        bordered ? 'card-bordered' : 'card',
        hover && 'card-hover',
        onClick && 'cursor-pointer',
        className
      )}
      onClick={onClick}
    >
      {children}
    </div>
  );
}

export function CardHeader({ children, className }: { children: React.ReactNode; className?: string }) {
  return <div className={cn('mb-4', className)}>{children}</div>;
}

export function CardTitle({ children, className }: { children: React.ReactNode; className?: string }) {
  return <h5 className={cn('text-h5 text-text-primary', className)}>{children}</h5>;
}

export function CardContent({ children, className }: { children: React.ReactNode; className?: string }) {
  return <div className={cn('text-body text-grey-500', className)}>{children}</div>;
}
