import { Injectable, computed, effect, inject, signal, untracked } from '@angular/core';
import { storageKeys } from '../../environments/environment';
import { AuthService } from './auth.service';

export type ThemeMode = 'light' | 'dark' | 'system';
export type ResolvedTheme = 'light' | 'dark';

/**
 * Тема приложения: светлая, тёмная или системная. Выбор запоминается отдельно
 * для каждого аккаунта (`norma.theme.<email>`), поэтому новый пользователь на
 * этом устройстве начинает с системной темы, а не с чужого выбора.
 * До отрисовки то же самое делает маленький скрипт в `index.html`, чтобы не было
 * вспышки светлой темы.
 */
@Injectable({ providedIn: 'root' })
export class ThemeService {
  private readonly auth = inject(AuthService);
  private readonly media = window.matchMedia('(prefers-color-scheme: dark)');
  private readonly systemDark = signal(this.media.matches);

  readonly mode = signal<ThemeMode>(this.readStored(this.auth.email()));

  /**
   * Экран входа следует только системе: до входа сохранённый выбор ещё не
   * должен влиять на оформление. Включается на странице входа.
   */
  private readonly systemOnly = signal(false);

  /** Что реально показано сейчас: системный режим разворачивается в светлый или тёмный. */
  readonly resolved = computed<ResolvedTheme>(() => {
    if (this.systemOnly()) {
      return this.systemDark() ? 'dark' : 'light';
    }

    const mode = this.mode();

    if (mode === 'system') {
      return this.systemDark() ? 'dark' : 'light';
    }

    return mode === 'dark' ? 'dark' : 'light';
  });

  constructor() {
    this.media.addEventListener('change', (event) => this.systemDark.set(event.matches));

    // Вошли другим аккаунтом - подхватываем его выбор. Для нового аккаунта
    // сохранённого выбора нет, значит работает системная тема.
    effect(() => {
      const email = this.auth.email();

      untracked(() => this.mode.set(this.readStored(email)));
    });

    effect(() => {
      document.documentElement.dataset['theme'] = this.resolved();
    });
  }

  set(mode: ThemeMode): void {
    this.mode.set(mode);
    localStorage.setItem(this.storageKey(this.auth.email()), mode);
  }

  /** Страница входа включает режим «как в системе» и выключает его при уходе. */
  followSystemOnly(value: boolean): void {
    this.systemOnly.set(value);
  }

  private readStored(email: string | null): ThemeMode {
    const stored = localStorage.getItem(this.storageKey(email));

    return stored === 'light' || stored === 'dark' || stored === 'system' ? stored : 'system';
  }

  private storageKey(email: string | null): string {
    return email ? `${storageKeys.theme}.${email.toLowerCase()}` : storageKeys.theme;
  }
}
