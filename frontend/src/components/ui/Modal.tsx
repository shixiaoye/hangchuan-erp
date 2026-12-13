'use client';

import React, { useEffect, useCallback } from 'react';
import { X } from 'lucide-react';
import { Tooltip } from '@/components/ui/Tooltip';
import { cn } from '@/lib/utils';

interface ModalProps {
  open: boolean;
  onClose: () => void;
  title: string;
  children: React.ReactNode;
  width?: string;
  footer?: React.ReactNode;
  disableEscape?: boolean;
}

export function Modal({ open, onClose, title, children, width = 'max-w-lg', footer, disableEscape }: ModalProps) {
  const handleKeyDown = useCallback(
    (e: KeyboardEvent) => {
      if (e.key === 'Escape' && !disableEscape) onClose();
    },
    [onClose, disableEscape]
  );

  useEffect(() => {
    if (open) {
      document.addEventListener('keydown', handleKeyDown);
      document.body.style.overflow = 'hidden';
    }
    return () => {
      document.removeEventListener('keydown', handleKeyDown);
      document.body.style.overflow = '';
    };
  }, [open, handleKeyDown]);

  if (!open) return null;

  return (
    <div className="fixed inset-0 z-50 flex items-center justify-center">
      <div className="absolute inset-0 bg-black/40" onClick={onClose} />
      <div
        className={cn(
          'relative bg-white rounded-lg shadow-xl w-full mx-4 animate-fade-in',
          width
        )}
      >
        <div className="flex items-center justify-between px-6 py-4 border-b border-border-color">
          <h4 className="text-h5 text-text-primary font-semibold">{title}</h4>
          <Tooltip content="关闭"><button
            onClick={onClose}
            className="p-1 rounded-md text-grey-400 hover:text-text-primary hover:bg-hover-color transition-colors"
          >
            <X size={18} />
          </button></Tooltip>
        </div>
        <div className="px-6 py-4 max-h-[70vh] overflow-y-auto">{children}</div>
        {footer && (
          <div className="flex items-center justify-end gap-3 px-6 py-4 border-t border-border-color bg-grey-50 rounded-b-lg">
            {footer}
          </div>
        )}
      </div>
    </div>
  );
}
