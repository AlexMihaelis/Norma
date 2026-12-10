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
  const timeZone = browserTimeZone();
  const headers: Record<string, string> = {};

  if (token !== null) {
    headers['Authorization'] = `Bearer ${token}`;
  }

  if (timeZone !== null) {
    headers['X-TimeZone'] = timeZone;
  }

  const prepared = Object.keys(headers).length === 0 ? request : request.clone({ setHeaders: headers });

  return next(prepared).pipe(
    catchError((error: unknown) => {
      if (error instanceof HttpErrorResponse && error.status === 401 && !isAuthCall(request.url)) {
        redirectToLogin();
      }

      return throwError(() => error);
    }),
  );
};

/** Пояс устройства: сервер считает по нему «сегодня», иначе ночью запись уходит во «вчера». */
function browserTimeZone(): string | null {
  try {
    return Intl.DateTimeFormat().resolvedOptions().timeZone ?? null;
  } catch {
    return null;
  }
}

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
