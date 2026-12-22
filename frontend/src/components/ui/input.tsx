import * as React from 'react';
import { cn } from '@/lib/utils';

const field =
  'w-full rounded-xl border border-line bg-white px-3.5 py-2.5 text-[15px] placeholder:text-ink-mute focus-visible:border-accent';

export function Input({ className, ...props }: React.ComponentProps<'input'>) {
  return <input className={cn(field, className)} {...props} />;
}

export function Textarea({ className, ...props }: React.ComponentProps<'textarea'>) {
  return <textarea className={cn(field, 'resize-y', className)} {...props} />;
}
