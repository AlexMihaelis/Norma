import { HttpErrorResponse } from '@angular/common/http';
import { Component, OnDestroy, OnInit, inject, input, output, signal } from '@angular/core';
import { FormControl, FormGroup, ReactiveFormsModule, Validators } from '@angular/forms';
import { AuthService } from '../../../core/auth.service';
import { describePasswordProblem, passwordRules } from '../../../core/password';
import { describeProblem } from '../../../core/problem';

/** Сколько ждать до повторной отправки кода: столько же, сколько на сервере. */
const RESEND_SECONDS = 180;

/**
 * Окно регистрации: код из письма, затем пароль с повтором. Первый шаг уже
 * сделан вызывающим экраном - код отправлен до открытия окна.
 */
@Component({
  selector: 'app-register-dialog',
  imports: [ReactiveFormsModule],
  templateUrl: './register-dialog.component.html',
  styleUrl: '../auth-dialog.scss',
})
export class RegisterDialogComponent implements OnInit, OnDestroy {
  private readonly auth = inject(AuthService);

  readonly email = input.required<string>();

  /**
   * Сколько секунд осталось до повторной отправки. Обычно полные три минуты, но
   * если код уже отправляли до открытия окна, сервер говорит, сколько ждать.
   */
  readonly initialSeconds = input(RESEND_SECONDS);

  readonly closed = output<void>();
  readonly registered = output<void>();

  protected readonly step = signal<'code' | 'password'>('code');
  protected readonly busy = signal(false);
  protected readonly error = signal<string | null>(null);
  protected readonly notice = signal<string | null>(null);
  protected readonly showPassword = signal(false);

  /** Обратный отсчёт до «Отправить ещё раз». */
  protected readonly secondsLeft = signal(RESEND_SECONDS);

  protected readonly codeForm = new FormGroup({
    code: new FormControl('', {
      nonNullable: true,
      validators: [Validators.required, Validators.pattern(/^\d{6}$/)],
    }),
  });

  protected readonly passwordForm = new FormGroup({
    password: new FormControl('', {
      nonNullable: true,
      validators: [
        Validators.required,
        Validators.minLength(8),
        Validators.maxLength(100),
        passwordRules,
      ],
    }),
    passwordConfirm: new FormControl('', { nonNullable: true, validators: [Validators.required] }),
  });

  private ticket = '';
  private timerId: ReturnType<typeof setInterval> | null = null;

  /** Отсчёт запускаем в ngOnInit: до привязки входа initialSeconds ещё не задан. */
  ngOnInit(): void {
    this.startCountdown(this.initialSeconds());
  }

  ngOnDestroy(): void {
    this.stopTimer();
  }

  protected countdown(): string {
    const total = this.secondsLeft();

    return `${Math.floor(total / 60)}:${String(total % 60).padStart(2, '0')}`;
  }

  protected onCodeInput(event: Event): void {
    const input = event.target as HTMLInputElement;
    const digits = input.value.replace(/\D/g, '').slice(0, 6);

    this.codeForm.controls.code.setValue(digits);
    input.value = digits;
  }

  protected submitCode(): void {
    if (this.busy()) {
      return;
    }

    if (this.codeForm.invalid) {
      this.codeForm.markAllAsTouched();
      return;
    }

    this.busy.set(true);
    this.error.set(null);
    this.notice.set(null);

    this.auth.verifyRegisterCode(this.email(), this.codeForm.controls.code.value).subscribe({
      next: (response) => {
        this.ticket = response.ticket;
        this.busy.set(false);
        this.stopTimer();
        this.step.set('password');
      },
      error: (error: HttpErrorResponse) => {
        this.busy.set(false);
        this.error.set(describeProblem(error));
      },
    });
  }

  /** Первый шаг после истечения таймера: старый код перестаёт действовать. */
  protected resend(): void {
    if (this.busy() || this.secondsLeft() > 0) {
      return;
    }

    this.busy.set(true);
    this.error.set(null);
    this.notice.set(null);

    this.auth.requestRegisterCode(this.email()).subscribe({
      next: () => {
        this.busy.set(false);
        this.codeForm.controls.code.setValue('');
        this.notice.set('Новый код отправлен, прежний больше не действует.');
        this.startCountdown(RESEND_SECONDS);
      },
      error: (error: HttpErrorResponse) => {
        this.busy.set(false);

        // Если сервер попросил подождать, показываем оставшиеся секунды, а не 0:00.
        const retryAfter = Number(error.headers.get('Retry-After'));

        if (retryAfter > 0) {
          this.startCountdown(retryAfter);
        }

        this.error.set(describeProblem(error));
      },
    });
  }

  protected submitPassword(): void {
    if (this.busy()) {
      return;
    }

    if (this.passwordForm.invalid || this.passwordsDiffer()) {
      this.passwordForm.markAllAsTouched();
      return;
    }

    const { password, passwordConfirm } = this.passwordForm.getRawValue();

    this.busy.set(true);
    this.error.set(null);

    this.auth.register(this.ticket, password, passwordConfirm).subscribe({
      next: () => {
        this.busy.set(false);
        this.registered.emit();
      },
      error: (error: HttpErrorResponse) => {
        this.busy.set(false);
        this.error.set(describeProblem(error));
      },
    });
  }

  protected passwordProblem(): string | null {
    return describePasswordProblem(this.passwordForm);
  }

  protected close(): void {
    this.closed.emit();
  }

  private passwordsDiffer(): boolean {
    const { password, passwordConfirm } = this.passwordForm.getRawValue();

    return passwordConfirm.length > 0 && passwordConfirm !== password;
  }

  private startCountdown(seconds: number): void {
    this.stopTimer();
    this.secondsLeft.set(seconds);

    this.timerId = setInterval(() => {
      const next = this.secondsLeft() - 1;

      this.secondsLeft.set(Math.max(next, 0));

      if (next <= 0) {
        this.stopTimer();
      }
    }, 1000);
  }

  private stopTimer(): void {
    if (this.timerId !== null) {
      clearInterval(this.timerId);
      this.timerId = null;
    }
  }
}
