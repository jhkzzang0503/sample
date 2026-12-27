import * as React from 'react';
import { Slot } from '@radix-ui/react-slot';
import { cva, type VariantProps } from 'class-variance-authority';
import { cn } from '@/lib/utils';

const buttonVariants = cva(
  'inline-flex items-center justify-center gap-2 whitespace-nowrap rounded-xl text-sm font-bold transition-colors disabled:pointer-events-none disabled:opacity-50',
  {
    variants: {
      variant: {
        default: 'bg-gradient-to-br from-accent to-violet-500 text-white shadow-md shadow-accent/25 hover:brightness-110',
        outline: 'border border-line bg-surface text-ink hover:bg-accent-soft',
        ghost: 'text-ink-sub hover:bg-accent-soft',
        danger: 'text-danger hover:bg-danger-soft',
      },
      size: { default: 'h-11 px-5', sm: 'h-9 px-3', icon: 'h-9 min-w-9 px-2' },
    },
    defaultVariants: { variant: 'default', size: 'default' },
  },
);

type Props = React.ComponentProps<'button'> & VariantProps<typeof buttonVariants> & { asChild?: boolean };

export function Button({ className, variant, size, asChild = false, ...props }: Props) {
  const Comp = asChild ? Slot : 'button';
  return <Comp className={cn(buttonVariants({ variant, size }), className)} {...props} />;
}
