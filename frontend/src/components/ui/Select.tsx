'use client';

import React, { useState, useRef, useEffect } from 'react';
import { cn } from '@/lib/utils';
import { ChevronDown } from 'lucide-react';

interface SelectOption {
  label: string;
  value: string;
}

interface SelectProps {
  label?: string;
  value?: string;
  options: SelectOption[];
  placeholder?: string;
  onChange: (value: string) => void;
  className?: string;
  error?: string;
  disabled?: boolean;
}

export function Select({
  label,
  value,
  options,
  placeholder = '请选择',
  onChange,
  className,
  error,
  disabled = false,
}: SelectProps) {
  const [open, setOpen] = useState(false);
  const ref = useRef<HTMLDivElement>(null);

  useEffect(() => {
    const handleClickOutside = (e: MouseEvent) => {
      if (ref.current && !ref.current.contains(e.target as Node)) {
        setOpen(false);
      }
    };
    document.addEventListener('mousedown', handleClickOutside);
    return () => document.removeEventListener('mousedown', handleClickOutside);
  }, []);

  const selectedOption = options.find((opt) => opt.value === value);

  return (
    <div className="w-full" ref={ref}>
      {label && (
        <label className="block mb-1.5 text-body font-medium text-text-primary">{label}</label>
      )}
      <div className="relative">
        <button
          type="button"
          onClick={() => !disabled && setOpen(!open)}
          className={cn(
            'w-full px-3 py-2.5 text-body rounded-md border outline-none transition-colors duration-200 text-left flex items-center justify-between',
            'bg-[rgba(0,0,0,0.025)]',
            error ? 'border-error' : 'border-input-border',
            'focus:border-primary focus:shadow-[0_0_0_2px_var(--color-primary-light)]',
            disabled && 'opacity-50 cursor-not-allowed bg-grey-100',
            className
          )}
        >
          <span className={cn(!selectedOption && 'text-grey-400')}>
            {selectedOption ? selectedOption.label : placeholder}
          </span>
          <ChevronDown size={14} className={cn('text-grey-400 transition-transform', open && 'rotate-180')} />
        </button>
        {open && (
          <div className="absolute z-50 mt-1 w-full bg-white border border-border-color rounded-md shadow-lg max-h-60 overflow-y-auto">
            {options.map((opt) => (
              <button
                key={opt.value}
                type="button"
                onClick={() => {
                  onChange(opt.value);
                  setOpen(false);
                }}
                className={cn(
                  'w-full px-3 py-2 text-body text-left hover:bg-hover-color transition-colors',
                  opt.value === value ? 'text-primary font-medium bg-primary-50' : 'text-text-primary'
                )}
              >
                {opt.label}
              </button>
            ))}
            {options.length === 0 && (
              <div className="px-3 py-2 text-caption text-grey-400">暂无选项</div>
            )}
          </div>
        )}
      </div>
      {error && <p className="mt-1 text-caption text-error">{error}</p>}
    </div>
  );
}
