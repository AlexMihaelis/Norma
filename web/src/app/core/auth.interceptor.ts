import { HttpErrorResponse, HttpInterceptorFn } from '@angular/common/http';
import { catchError, throwError } from 'rxjs';
import { storageKeys } from '../../environments/environment';

/**
 * Подставляет Bearer-токен во все запросы к API.
 *
 * Токен читается из localStorage, а не из AuthService: interceptor вызывает
 * HttpClient, а AuthService сам зависит от HttpClient - так цикл зависимостей
 * не возникает.
 *
 * Отдельно ловим 401: токен живет 7 дней, и после истечения каждый запрос
 * возвращал бы «Не удалось выполнить запрос (401)». Вместо этого чистим сессию
 * и отправляем на вход с подсказкой.
 */
export const authInterceptor: HttpInterceptorFn = (request, next) => {
  const token = localStorage.getItem(storageKeys.token);
  const authorized =
    token === null ? request : request.clone({ setHeaders: { Authorization: `Bearer ${token}` } });

  return next(authorized).pipe(
    catchError((error: unknown) => {
      if (error instanceof HttpErrorResponse && error.status === 401 && !isAuthCall(request.url)) {
        redirectToLogin();
      }

      return throwError(() => error);
    }),
  );
};

/** 401 на входе и регистрации - это неверный пароль, а не истекшая сессия. */
function isAuthCall(url: string): boolean {
  return url.includes('/auth/login') || url.includes('/auth/register');
}

let redirecting = false;

/** Чистит токен и перезагружает приложение на экран входа (один раз на пачку запросов). */
function redirectToLogin(): void {
  if (redirecting) {
    return;
  }

  redirecting = true;
  localStorage.removeItem(storageKeys.token);
  localStorage.removeItem(storageKeys.email);

  // Полная перезагрузка: AuthService заново прочитает localStorage и покажет вход.
  location.assign('/login?expired=1');
}
