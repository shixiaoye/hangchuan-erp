'use client';

import React from 'react';
import { cn } from '@/lib/utils';

interface CheckboxProps {
  label?: string;
  checked: boolean;
  onChange: (checked: boolean) => void;
  className?: string;
  disabled?: boolean;
}

export function Checkbox({ label, checked, onChange, className, disabled }: CheckboxProps) {
  return (
    <label className={cn('inline-flex items-center gap-2 cursor-pointer select-none', disabled && 'opacity-50 cursor-not-allowed', className)}>
      <input
        type="checkbox"
        checked={checked}
        onChange={e => onChange(e.target.checked)}
        disabled={disabled}
        className="w-4 h-4 rounded border-border-color text-primary focus:ring-primary focus:ring-2 accent-primary"
      />
      {label && <span className="text-body text-text-primary">{label}</span>}
    </label>
  );
}
