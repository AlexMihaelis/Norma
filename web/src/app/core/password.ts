import { AbstractControl, FormGroup, ValidationErrors } from '@angular/forms';

/** Разрешённые знаки: как в правилах пароля на сервере (Norma.Core/Auth/PasswordPolicy). */
const ALLOWED_CHARS = /^[A-Za-z0-9!@#$%^&*()\-_=+[\]{};:'",.<>/?\\|~]+$/;

/**
 * Правила пароля повторяют серверные: 8+, латиница и цифра обязательны.
 * Формы входа и сброса используют одни и те же поля `password` и
 * `passwordConfirm`.
 */
export function passwordRules(control: AbstractControl): ValidationErrors | null {
  const value = typeof control.value === 'string' ? control.value : '';

  if (value.length === 0) {
    return null;
  }

  if (!/[A-Za-z]/.test(value)) {
    return { letter: true };
  }

  if (!/\d/.test(value)) {
    return { digit: true };
  }

  if (!ALLOWED_CHARS.test(value)) {
    return { allowed: true };
  }

  return null;
}

/** Подсказка к форме пароля: объясняет первую проблему, а не все сразу. */
export function describePasswordProblem(form: FormGroup): string | null {
  const password = form.controls['password'];
  const confirm = form.controls['passwordConfirm'];

  if (password.touched || password.dirty) {
    if (password.hasError('required')) {
      return 'Придумай пароль.';
    }

    if (password.hasError('minlength')) {
      return 'Минимум 8 символов.';
    }

    if (password.hasError('maxlength')) {
      return 'Не больше 100 символов.';
    }

    if (password.hasError('letter')) {
      return 'Добавь хотя бы одну латинскую букву.';
    }

    if (password.hasError('digit')) {
      return 'Добавь хотя бы одну цифру.';
    }

    if (password.hasError('allowed')) {
      return 'Только латинские буквы, цифры и знаки.';
    }
  }

  const values = form.getRawValue() as { password?: string; passwordConfirm?: string };

  if (confirm.dirty && values.passwordConfirm && values.passwordConfirm !== values.password) {
    return 'Пароли не совпадают.';
  }

  return null;
}
