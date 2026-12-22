import { HttpErrorResponse } from '@angular/common/http';
import { Component, OnDestroy, OnInit, inject, input, output, signal } from '@angular/core';
import { FormControl, FormGroup, ReactiveFormsModule, Validators } from '@angular/forms';
import { AuthService } from '../../../core/auth.service';
import { describePasswordProblem, passwordRules } from '../../../core/password';
import { describeProblem } from '../../../core/problem';

/** Сколько ждать до повторной отправки кода: столько же, сколько на сервере. */
const RESEND_SECONDS = 180;

type ResetStep = 'email' | 'code' | 'password';

/**
 * Окно сброса пароля: почта → код из письма → новый пароль. Здесь, в отличие
 * от регистрации, код ещё не отправлен - первый шаг тоже в этом окне.
 */
@Component({
  selector: 'app-reset-password-dialog',
  imports: [ReactiveFormsModule],
  templateUrl: './reset-password-dialog.component.html',
  styleUrl: '../auth-dialog.scss',
})
export class ResetPasswordDialogComponent implements OnInit, OnDestroy {
  private readonly auth = inject(AuthService);

  /** Почта, уже введённая на экране входа: не заставляем набирать её снова. */
  readonly initialEmail = input('');

  readonly closed = output<void>();
  readonly completed = output<string>();

  protected readonly step = signal<ResetStep>('email');
  protected readonly busy = signal(false);
  protected readonly error = signal<string | null>(null);
  protected readonly notice = signal<string | null>(null);
  protected readonly showPassword = signal(false);
  protected readonly sentEmail = signal('');

  /** Обратный отсчёт до «Отправить ещё раз». */
  protected readonly secondsLeft = signal(0);

  protected readonly emailForm = new FormGroup({
    email: new FormControl('', {
      nonNullable: true,
      validators: [Validators.required, Validators.email],
    }),
  });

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

  ngOnInit(): void {
    const prefilled = this.initialEmail().trim().toLowerCase();

    if (prefilled) {
      this.emailForm.controls.email.setValue(prefilled);
    }
  }

  ngOnDestroy(): void {
    this.stopTimer();
  }

  protected stepNumber(): number {
    return this.step() === 'email' ? 1 : this.step() === 'code' ? 2 : 3;
  }

  protected title(): string {
    if (this.step() === 'email') {
      return 'Восстановление пароля';
    }

    return this.step() === 'code' ? 'Проверь почту' : 'Новый пароль';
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

  /** Шаг 1: проверяем почту и отправляем код. */
  protected submitEmail(): void {
    if (this.busy()) {
      return;
    }

    const control = this.emailForm.controls.email;

    if (control.invalid) {
      control.markAsTouched();
      return;
    }

    const email = control.value.trim().toLowerCase();

    this.busy.set(true);
    this.error.set(null);
    this.notice.set(null);

    this.auth.requestPasswordResetCode(email).subscribe({
      next: () => {
        this.busy.set(false);
        this.sentEmail.set(email);
        this.step.set('code');
        this.startCountdown(RESEND_SECONDS);
      },
      error: (error: HttpErrorResponse) => {
        this.busy.set(false);

        // Заявка с этого адреса уже есть: код не пропал, просто ждём таймер.
        // Сразу переводим на шаг с кодом, чтобы человек не ждал письмо заново.
        const retryAfter = Number(error.headers.get('Retry-After'));

        if (error.status === 429 && retryAfter > 0) {
          this.sentEmail.set(email);
          this.step.set('code');
          this.startCountdown(retryAfter);
          this.notice.set('Код уже отправлен ранее - введи его из письма.');
          return;
        }

        this.error.set(describeProblem(error));
      },
    });
  }

  /** Шаг 2: код из письма меняем на короткий билет. */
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

    this.auth.verifyPasswordResetCode(this.sentEmail(), this.codeForm.controls.code.value).subscribe({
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

  /** Повторная отправка: старый код после неё не действует. */
  protected resend(): void {
    if (this.busy() || this.secondsLeft() > 0) {
      return;
    }

    this.busy.set(true);
    this.error.set(null);
    this.notice.set(null);

    this.auth.requestPasswordResetCode(this.sentEmail()).subscribe({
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

  /** Шаг 3: билет и новый пароль. */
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

    this.auth.resetPassword(this.ticket, password, passwordConfirm).subscribe({
      next: () => {
        this.busy.set(false);
        this.completed.emit(this.sentEmail());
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

  protected emailProblem(): string | null {
    const control = this.emailForm.controls.email;

    if (!(control.touched || control.dirty)) {
      return null;
    }

    if (control.hasError('required')) {
      return 'Введи почту.';
    }

    if (control.hasError('email')) {
      return 'Похоже, в адресе опечатка.';
    }

    return null;
  }

  protected codeProblem(): string | null {
    const control = this.codeForm.controls.code;

    if ((control.touched || control.dirty) && control.invalid) {
      return 'Код - шесть цифр из письма.';
    }

    return null;
  }

  /** Вернуться к вводу почты: адрес мог быть с опечаткой. */
  protected backToEmail(): void {
    this.stopTimer();
    this.secondsLeft.set(0);
    this.step.set('email');
    this.error.set(null);
    this.notice.set(null);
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
