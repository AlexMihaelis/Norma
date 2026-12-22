import { HttpErrorResponse } from '@angular/common/http';
import { Component, OnDestroy, signal } from '@angular/core';
import { FormControl, FormGroup, ReactiveFormsModule, Validators } from '@angular/forms';
import { Router } from '@angular/router';
import { inject } from '@angular/core';
import { AuthService } from '../../core/auth.service';
import { describeProblem } from '../../core/problem';
import { ThemeService } from '../../core/theme.service';
import { LogoComponent } from '../../ui/logo/logo.component';
import { RegisterDialogComponent } from './register-dialog/register-dialog.component';
import { ResetPasswordDialogComponent } from './reset-password-dialog/reset-password-dialog.component';

/**
 * Вход и регистрация на одном экране. Регистрация идёт через код на почту:
 * окно с кодом и паролем открывает RegisterDialogComponent. После регистрации
 * ведем в профиль: без него не посчитать цель, а дневник без цели выглядит
 * сломанным.
 */
@Component({
  selector: 'app-login-page',
  imports: [ReactiveFormsModule, LogoComponent, RegisterDialogComponent, ResetPasswordDialogComponent],
  templateUrl: './login.page.html',
  styleUrl: './login.page.scss',
})
export class LoginPage implements OnDestroy {
  private readonly auth = inject(AuthService);
  private readonly router = inject(Router);
  private readonly theme = inject(ThemeService);

  constructor() {
    // Вход и регистрация всегда следуют системной теме: сохранённый выбор из
    // «Настроек» подхватится после входа, когда эта страница закроется.
    this.theme.followSystemOnly(true);
  }

  ngOnDestroy(): void {
    this.theme.followSystemOnly(false);
  }

  protected readonly mode = signal<'login' | 'register'>('login');
  protected readonly busy = signal(false);
  protected readonly error = signal<string | null>(null);
  protected readonly showPassword = signal(false);

  /** Сессия истекла: interceptor вернул сюда с меткой ?expired=1. */
  protected readonly expired = signal(new URLSearchParams(location.search).has('expired'));

  /** Куда вернуться после входа: guard кладет сюда адрес, например ссылку на рецепт. */
  protected readonly returnUrl = safeReturnUrl(
    new URLSearchParams(location.search).get('returnUrl'),
  );

  /** Четность переключателя: меняет класс, чтобы анимация запускалась заново. */
  protected readonly swap = signal(0);
  protected readonly isRegister = () => this.mode() === 'register';

  /** Окно с кодом из письма: открывается, когда код уже отправлен. */
  protected readonly dialogOpen = signal(false);
  protected readonly registerEmail = signal('');
  protected readonly dialogSeconds = signal(180);

  /** Окно сброса пароля: почта → код → новый пароль. */
  protected readonly resetOpen = signal(false);
  protected readonly resetNotice = signal<string | null>(null);

  protected readonly form = new FormGroup({
    email: new FormControl('', { nonNullable: true, validators: [Validators.required, Validators.email] }),
    password: new FormControl('', { nonNullable: true, validators: [Validators.required] }),
  });

  protected toggleMode(): void {
    this.setMode(this.mode() === 'login' ? 'register' : 'login');
  }

  /** Переключатель «Вход / Регистрация» в шапке карточки. */
  protected setMode(mode: 'login' | 'register'): void {
    if (this.mode() === mode) {
      return;
    }

    this.mode.set(mode);
    this.swap.update((value) => value + 1);
    this.error.set(null);
    this.showPassword.set(false);
    this.dialogOpen.set(false);
    this.resetNotice.set(null);

    // Пароль между режимами не переносим: на экране регистрации его ещё нет.
    const password = this.form.controls.password;

    if (mode === 'register') {
      password.clearValidators();
      password.setValue('');
    } else {
      password.setValidators([Validators.required]);
    }

    password.updateValueAndValidity();
  }

  protected submit(): void {
    if (this.busy()) {
      return;
    }

    if (this.isRegister()) {
      this.requestCode();
      return;
    }

    if (this.form.invalid) {
      this.form.markAllAsTouched();
      return;
    }

    this.busy.set(true);
    this.error.set(null);
    this.resetNotice.set(null);

    const { email, password } = this.form.getRawValue();

    this.auth.login(email, password).subscribe({
      next: () => this.router.navigateByUrl(this.returnUrl ?? '/'),
      error: (error: HttpErrorResponse) => {
        // Сервер намеренно отвечает одинаковым 401 на «нет такого email» и
        // «неверный пароль», чтобы перебором нельзя было узнать, кто зарегистрирован.
        // Поэтому подсказываем оба варианта, а не гадаем.
        this.error.set(
          error.status === 401
            ? 'Неверный email или пароль. Если аккаунта ещё нет - нажми «Зарегистрироваться».'
            : describeProblem(error),
        );
        this.busy.set(false);
      },
    });
  }

  protected finishRegistration(): void {
    this.dialogOpen.set(false);
    this.router.navigateByUrl('/profile');
  }

  protected closeDialog(): void {
    this.dialogOpen.set(false);
  }

  /** Ссылка «Забыли пароль?»: открываем окно сброса. */
  protected openReset(): void {
    this.resetNotice.set(null);
    this.resetOpen.set(true);
  }

  protected closeReset(): void {
    this.resetOpen.set(false);
  }

  /** Пароль сброшен: снова форма входа, почта уже подставлена. */
  protected finishReset(email: string): void {
    this.resetOpen.set(false);
    this.setMode('login');
    this.form.controls.email.setValue(email);
    this.form.controls.password.setValue('');
    this.form.controls.password.updateValueAndValidity();
    this.error.set(null);
    this.resetNotice.set('Пароль обновлён. Войди с новым паролем.');
  }

  /** Регистрация, шаг 1: просим код на email и открываем окно подтверждения. */
  private requestCode(): void {
    const email = this.form.controls.email;

    if (email.invalid) {
      email.markAsTouched();
      return;
    }

    const address = email.value.trim().toLowerCase();

    this.busy.set(true);
    this.error.set(null);

    this.auth.requestRegisterCode(address).subscribe({
      next: () => {
        this.busy.set(false);
        this.dialogSeconds.set(180);
        this.registerEmail.set(address);
        this.dialogOpen.set(true);
      },
      error: (error: HttpErrorResponse) => {
        this.busy.set(false);

        // Код уже уходил на этот адрес: это не тупик, а окно с оставшимся
        // временем до повторной отправки. Человек может ввести код из письма.
        const retryAfter = Number(error.headers.get('Retry-After'));

        if (error.status === 429 && retryAfter > 0) {
          this.dialogSeconds.set(retryAfter);
          this.registerEmail.set(address);
          this.dialogOpen.set(true);
          return;
        }

        this.error.set(
          error.status === 409
            ? 'Этот email уже зарегистрирован. Переключись на «Вход» и введи пароль.'
            : describeProblem(error),
        );
      },
    });
  }
}

/** Возврат только внутрь приложения: «//evil.example» и внешние адреса отбрасываем. */
function safeReturnUrl(value: string | null): string | null {
  return value !== null && value.startsWith('/') && !value.startsWith('//') ? value : null;
}
