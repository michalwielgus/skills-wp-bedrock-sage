declare module 'livewire' {
  import type { Alpine as AlpineType } from 'alpinejs';

  export const Alpine: AlpineType;

  export const Livewire: {
    start(): void;
    hook(name: string, callback: (payload: unknown) => void): void;
    dispatch(event: string, params?: Record<string, unknown>): void;
    on(event: string, callback: (...params: unknown[]) => void): void;
  };
}
