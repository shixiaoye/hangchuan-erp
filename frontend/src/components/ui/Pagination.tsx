'use client';

import React from 'react';
import { ChevronLeft, ChevronRight } from 'lucide-react';
import { Tooltip } from '@/components/ui/Tooltip';
import { cn } from '@/lib/utils';

interface PaginationProps {
  current: number;
  pageSize: number;
  total: number;
  onChange: (page: number) => void;
}

export function Pagination({ current, pageSize, total, onChange }: PaginationProps) {
  const totalPages = Math.ceil(total / pageSize);
  if (totalPages <= 1) return null;

  const getPages = (): (number | string)[] => {
    const pages: (number | string)[] = [];
    const delta = 2;
    const left = Math.max(2, current - delta);
    const right = Math.min(totalPages - 1, current + delta);

    pages.push(1);
    if (left > 2) pages.push('...');
    for (let i = left; i <= right; i++) pages.push(i);
    if (right < totalPages - 1) pages.push('...');
    if (totalPages > 1) pages.push(totalPages);

    return pages;
  };

  return (
    <div className="flex items-center justify-between mt-4">
      <p className="text-caption text-grey-400">
        共 {total} 条，第 {current}/{totalPages} 页
      </p>
      <div className="flex items-center gap-1">
        <Tooltip content="上一页">
        <button
          onClick={() => onChange(current - 1)}
          disabled={current <= 1}
          className="p-1.5 rounded-md text-grey-400 hover:text-text-primary hover:bg-hover-color disabled:opacity-30 disabled:cursor-not-allowed transition-colors"
        >
          <ChevronLeft size={16} />
        </button>
        </Tooltip>
        {getPages().map((page, idx) =>
          typeof page === 'string' ? (
            <span key={`ellipsis-${idx}`} className="px-1 text-caption text-grey-400">...</span>
          ) : (
            <button
              key={page}
              onClick={() => onChange(page)}
              className={cn(
                'min-w-[32px] h-8 px-2 rounded-md text-caption font-medium transition-colors',
                page === current
                  ? 'bg-primary text-white'
                  : 'text-text-primary hover:bg-hover-color'
              )}
            >
              {page}
            </button>
          )
        )}
        <Tooltip content="下一页">
        <button
          onClick={() => onChange(current + 1)}
          disabled={current >= totalPages}
          className="p-1.5 rounded-md text-grey-400 hover:text-text-primary hover:bg-hover-color disabled:opacity-30 disabled:cursor-not-allowed transition-colors"
        >
          <ChevronRight size={16} />
        </button>
        </Tooltip>
      </div>
    </div>
  );
}
