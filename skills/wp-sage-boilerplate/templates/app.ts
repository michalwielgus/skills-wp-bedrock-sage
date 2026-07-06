import { Livewire, Alpine } from 'livewire';
import AsyncAlpine from 'async-alpine';
import collapse from '@alpinejs/collapse';
import focus from '@alpinejs/focus';

declare global {
  interface Window {
    Alpine: typeof Alpine;
  }
}

window.Alpine = Alpine;

const main = (): void => {
  Alpine.plugin(AsyncAlpine);
  Alpine.plugin(collapse);
  Alpine.plugin(focus);
  Alpine.asyncAlias((name: string) => import(`./alpineModules/${name}.ts`));

  Livewire.start();
};

main();

import.meta.glob(['../images/**']);
