import { HttpClient, HttpErrorResponse } from '@angular/common/http';
import { Injectable, inject } from '@angular/core';
import { Observable, catchError, forkJoin, map, of, switchMap } from 'rxjs';
import { environment } from '../../environments/environment';
import { ProfileService } from '../pages/profile/profile.service';
import { Plan } from './api.models';
import { isProfileFilled } from './profile-status';
import { WeightService } from './weight.service';

/** Итог загрузки плана: готовый план, недозаполненный профиль или сетевая ошибка. */
export type PlanResult =
  | { status: 'ready'; plan: Plan }
  | { status: 'setup' }
  | { status: 'error'; error: HttpErrorResponse };

/**
 * Целевая норма по профилю с проверкой готовности данных на клиенте.
 *
 * Сервер на недозаполненный профиль отвечает 400 («Профиль не заполнен»), но для
 * нового пользователя это обычное состояние, а не ошибка: браузер все равно пишет
 * такой ответ в консоль. Поэтому сначала смотрим профиль и вес, а /plan запрашиваем,
 * только когда план действительно можно посчитать.
 */
@Injectable({ providedIn: 'root' })
export class PlanService {
  private readonly http = inject(HttpClient);
  private readonly profiles = inject(ProfileService);
  private readonly weights = inject(WeightService);

  load(): Observable<PlanResult> {
    return forkJoin({
      profile: this.profiles.get(),
      weights: this.weights.list(),
    }).pipe(
      switchMap(({ profile, weights }) => {
        if (!isProfileFilled(profile) || weights.items.length === 0) {
          return of<PlanResult>({ status: 'setup' });
        }

        return this.http.get<Plan>(`${environment.apiUrl}/plan`).pipe(
          map((plan): PlanResult => ({ status: 'ready', plan })),
          catchError((error: HttpErrorResponse) =>
            of<PlanResult>(
              error.status === 400 ? { status: 'setup' } : { status: 'error', error },
            ),
          ),
        );
      }),
      catchError((error: HttpErrorResponse) => of<PlanResult>({ status: 'error', error })),
    );
  }
}
