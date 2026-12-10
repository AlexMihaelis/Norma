import { Injectable, computed, effect, signal } from '@angular/core';
import { storageKeys } from '../../environments/environment';

export type ThemeMode = 'light' | 'dark' | 'system';
export type ResolvedTheme = 'light' | 'dark';

/**
 * Тема приложения: светлая, тёмная или системная. Выбор лежит в localStorage,
 * а на <html> ставится `data-theme` - палитра в `_theme.scss` реагирует на него.
 * До отрисовки то же самое делает маленький скрипт в `index.html`, чтобы не было
 * вспышки светлой темы.
 */
@Injectable({ providedIn: 'root' })
export class ThemeService {
  private readonly media = window.matchMedia('(prefers-color-scheme: dark)');
  private readonly systemDark = signal(this.media.matches);

  readonly mode = signal<ThemeMode>(this.readStored());

  /** Что реально показано сейчас: системный режим разворачивается в светлый или тёмный. */
  readonly resolved = computed<ResolvedTheme>(() => {
    const mode = this.mode();

    if (mode === 'system') {
      return this.systemDark() ? 'dark' : 'light';
    }

    return mode === 'dark' ? 'dark' : 'light';
  });

  constructor() {
    this.media.addEventListener('change', (event) => this.systemDark.set(event.matches));

    effect(() => {
      document.documentElement.dataset['theme'] = this.resolved();
    });
  }

  set(mode: ThemeMode): void {
    this.mode.set(mode);
    localStorage.setItem(storageKeys.theme, mode);
  }

  private readStored(): ThemeMode {
    const stored = localStorage.getItem(storageKeys.theme);

    return stored === 'light' || stored === 'dark' || stored === 'system' ? stored : 'system';
  }
}
