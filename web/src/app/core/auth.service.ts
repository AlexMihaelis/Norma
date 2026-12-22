import { HttpClient } from '@angular/common/http';
import { Injectable, computed, inject, signal } from '@angular/core';
import { Observable, tap } from 'rxjs';
import { environment, storageKeys } from '../../environments/environment';
import { AuthResponse, RegisterTicketResponse } from './api.models';

/**
 * Вход, регистрация и хранение токена. Токен лежит в localStorage: для dev это
 * удобно, но XSS его прочитает - в проде нужен httpOnly cookie или память.
 *
 * Регистрация идёт тремя шагами: код на почту, проверка кода, пароль. Пока
 * почта не подтверждена, аккаунта на сервере нет.
 */
@Injectable({ providedIn: 'root' })
export class AuthService {
  private readonly http = inject(HttpClient);

  readonly token = signal<string | null>(localStorage.getItem(storageKeys.token));
  readonly email = signal<string | null>(localStorage.getItem(storageKeys.email));
  readonly signedIn = computed(() => this.token() !== null);

  login(email: string, password: string): Observable<AuthResponse> {
    return this.http
      .post<AuthResponse>(`${environment.apiUrl}/auth/login`, { email, password })
      .pipe(tap((response) => this.store(response)));
  }

  /** Первый шаг: отправить код на email. Аккаунт ещё не создаётся. */
  requestRegisterCode(email: string): Observable<void> {
    return this.http.post<void>(`${environment.apiUrl}/auth/register/code`, { email });
  }

  /** Второй шаг: код из письма в обмен на короткий билет. */
  verifyRegisterCode(email: string, code: string): Observable<RegisterTicketResponse> {
    return this.http.post<RegisterTicketResponse>(`${environment.apiUrl}/auth/register/verify`, {
      email,
      code,
    });
  }

  /** Третий шаг: билет + пароль и повтор пароля. Сразу сохраняем сессию. */
  register(ticket: string, password: string, passwordConfirm: string): Observable<AuthResponse> {
    return this.http
      .post<AuthResponse>(`${environment.apiUrl}/auth/register`, { ticket, password, passwordConfirm })
      .pipe(tap((response) => this.store(response)));
  }

  /** Сброс пароля, шаг 1: код на почту. Аккаунт должен существовать. */
  requestPasswordResetCode(email: string): Observable<void> {
    return this.http.post<void>(`${environment.apiUrl}/auth/password/code`, { email });
  }

  /** Сброс пароля, шаг 2: код из письма в обмен на короткий билет. */
  verifyPasswordResetCode(email: string, code: string): Observable<RegisterTicketResponse> {
    return this.http.post<RegisterTicketResponse>(`${environment.apiUrl}/auth/password/verify`, {
      email,
      code,
    });
  }

  /** Сброс пароля, шаг 3: билет + новый пароль. Сессию не создаем - вход отдельно. */
  resetPassword(ticket: string, password: string, passwordConfirm: string): Observable<void> {
    return this.http.post<void>(`${environment.apiUrl}/auth/password/reset`, {
      ticket,
      password,
      passwordConfirm,
    });
  }

  logout(): void {
    localStorage.removeItem(storageKeys.token);
    localStorage.removeItem(storageKeys.email);
    this.token.set(null);
    this.email.set(null);
  }

  private store(response: AuthResponse): void {
    localStorage.setItem(storageKeys.token, response.token);
    localStorage.setItem(storageKeys.email, response.email);
    this.token.set(response.token);
    this.email.set(response.email);
  }
}
