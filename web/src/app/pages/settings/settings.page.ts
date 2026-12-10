import { HttpErrorResponse } from '@angular/common/http';
import { Component, inject, signal } from '@angular/core';
import { Router } from '@angular/router';
import { AccountDataService } from '../../core/account-data.service';
import { AccountService } from '../../core/account.service';
import { AuthService } from '../../core/auth.service';
import { describeProblem } from '../../core/problem';
import { ThemeMode, ThemeService } from '../../core/theme.service';

/**
 * Настройки: тема, выгрузка данных, удаление аккаунта. Часовой пояс и единицы
 * пока помечены «скоро»: это отдельные задачи.
 */
@Component({
  selector: 'app-settings-page',
  templateUrl: './settings.page.html',
  styleUrl: './settings.page.scss',
})
export class SettingsPage {
  protected readonly theme = inject(ThemeService);
  protected readonly account = inject(AccountService);

  private readonly auth = inject(AuthService);
  private readonly router = inject(Router);
  private readonly data = inject(AccountDataService);

  protected readonly modes: { value: ThemeMode; title: string; hint: string }[] = [
    { value: 'light', title: 'Светлая', hint: 'Светлый фон и мягкие карточки - как в макете.' },
    { value: 'dark', title: 'Тёмная', hint: 'Для вечера: тёмные поверхности, приглушённый текст.' },
    { value: 'system', title: 'Системная', hint: 'Переключается вместе с темой операционной системы.' },
  ];

  /** Пояс определяется браузером: сервер получает его заголовком и считает «сегодня» по нему. */
  protected readonly timeZone = detectedTimeZone();

  protected readonly exportBusy = signal(false);
  protected readonly exportError = signal<string | null>(null);

  protected readonly deleteOpen = signal(false);
  protected readonly deleteInput = signal('');
  protected readonly deleteBusy = signal(false);
  protected readonly deleteError = signal<string | null>(null);

  protected selectMode(mode: ThemeMode): void {
    this.theme.set(mode);
  }

  /** Выгрузка: скачиваем JSON с профилем, весом, водой, дневником и рецептами. */
  protected exportData(): void {
    if (this.exportBusy()) {
      return;
    }

    this.exportBusy.set(true);
    this.exportError.set(null);

    this.data.exportData().subscribe({
      next: (payload) => {
        this.exportBusy.set(false);
        this.download(payload);
      },
      error: (error: HttpErrorResponse) => {
        this.exportBusy.set(false);
        this.exportError.set(describeProblem(error));
      },
    });
  }

  protected openDelete(): void {
    this.deleteInput.set('');
    this.deleteError.set(null);
    this.deleteOpen.set(true);
  }

  protected closeDelete(): void {
    this.deleteOpen.set(false);
  }

  protected onDeleteInput(raw: string): void {
    this.deleteInput.set(raw);
  }

  /** Подтверждение словом: удаление необратимо, случайным кликом не должно срабатывать. */
  protected confirmDelete(): void {
    if (this.deleteInput().trim().toUpperCase() !== 'УДАЛИТЬ') {
      this.deleteError.set('Напиши УДАЛИТЬ заглавными, чтобы подтвердить.');
      return;
    }

    this.deleteBusy.set(true);
    this.deleteError.set(null);

    this.data.deleteAccount().subscribe({
      next: () => {
        this.deleteBusy.set(false);
        this.deleteOpen.set(false);
        this.signOut();
      },
      error: (error: HttpErrorResponse) => {
        this.deleteBusy.set(false);
        this.deleteError.set(describeProblem(error));
      },
    });
  }

  protected signOut(): void {
    this.auth.logout();
    this.account.reset();
    void this.router.navigateByUrl('/login');
  }

  private download(payload: unknown): void {
    const blob = new Blob([JSON.stringify(payload, null, 2)], { type: 'application/json' });
    const url = URL.createObjectURL(blob);
    const link = document.createElement('a');

    link.href = url;
    link.download = `norma-${new Date().toISOString().slice(0, 10)}.json`;
    link.click();
    URL.revokeObjectURL(url);
  }
}

/** «Europe/Moscow · UTC+03:00» - чтобы было видно, какой пояс реально используется. */
function detectedTimeZone(): string {
  try {
    const zone = Intl.DateTimeFormat().resolvedOptions().timeZone;
    const offset = new Intl.DateTimeFormat('ru-RU', { timeZone: zone, timeZoneName: 'shortOffset' })
      .formatToParts(new Date())
      .find((part) => part.type === 'timeZoneName')?.value;

    return offset ? `${zone} · ${offset}` : zone;
  } catch {
    return 'UTC';
  }
}
