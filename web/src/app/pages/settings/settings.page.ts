import { Component, inject } from '@angular/core';
import { Router } from '@angular/router';
import { AccountService } from '../../core/account.service';
import { AuthService } from '../../core/auth.service';
import { ThemeMode, ThemeService } from '../../core/theme.service';

/**
 * Настройки: тема оформления и аккаунт. Остальное (часовой пояс, единицы,
 * выгрузка и удаление данных) помечено как будущее - честно показываем, что
 * этого еще нет, вместо неработающих переключателей.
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

  protected readonly modes: { value: ThemeMode; title: string; hint: string }[] = [
    { value: 'light', title: 'Светлая', hint: 'Светлый фон и мягкие карточки - как в макете.' },
    { value: 'dark', title: 'Тёмная', hint: 'Для вечера: тёмные поверхности, приглушённый текст.' },
    { value: 'system', title: 'Системная', hint: 'Переключается вместе с темой операционной системы.' },
  ];

  protected selectMode(mode: ThemeMode): void {
    this.theme.set(mode);
  }

  protected signOut(): void {
    this.auth.logout();
    this.account.reset();
    void this.router.navigateByUrl('/login');
  }
}
