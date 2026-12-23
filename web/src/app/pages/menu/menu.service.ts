import { HttpClient } from '@angular/common/http';
import { Injectable, inject } from '@angular/core';
import { Observable } from 'rxjs';
import { environment } from '../../../environments/environment';
import {
  FoodSummary,
  MenuAllergen,
  MenuDay,
  MenuFixItem,
  MenuMeal,
  MenuProgress,
  MenuResponse,
  MenuShareResponse,
  SavedMenu,
  SavedMenuListResponse,
} from '../../core/api.models';

/** Одно блюдо своего меню для сохранения: рецепт или отдельный продукт. */
export interface CustomMenuMealPayload {
  meal: MenuMeal;
  kind: 'recipe' | 'food';
  sourceId: string;
}

/** День своего меню для сохранения. */
export interface CustomMenuDayPayload {
  dayNumber: number;
  meals: CustomMenuMealPayload[];
}

/** Прием при сохранении целого дня: тип приема и его блюда. */
export interface MenuFixMealPayload {
  meal: MenuMeal;
  items: MenuFixItem[];
}

/** Запросы экрана меню: справочник аллергенов, рекомендации и своё меню. */
@Injectable({ providedIn: 'root' })
export class MenuService {
  private readonly http = inject(HttpClient);

  allergens(): Observable<{ items: MenuAllergen[] }> {
    return this.http.get<{ items: MenuAllergen[] }>(`${environment.apiUrl}/menu/allergens`);
  }

  foods(): Observable<{ items: FoodSummary[] }> {
    return this.http.get<{ items: FoodSummary[] }>(`${environment.apiUrl}/menu/foods`);
  }

  generate(
    days: number,
    allergens: string[],
    meals: MenuMeal[],
    seed: number,
  ): Observable<MenuResponse> {
    return this.http.post<MenuResponse>(`${environment.apiUrl}/menu`, {
      days,
      allergens,
      meals,
      seed,
    });
  }

  buildCustom(days: number, plan: CustomMenuDayPayload[]): Observable<MenuResponse> {
    return this.http.post<MenuResponse>(`${environment.apiUrl}/menu/custom`, { days, plan });
  }

  /** Сохраняет текущий снимок меню в историю. */
  save(menu: MenuResponse): Observable<SavedMenu> {
    return this.http.post<SavedMenu>(`${environment.apiUrl}/menus`, { days: menu.days });
  }

  /**
   * Прогресс по меню, которого ещё нет в истории: сервер сверяет дни с дневником,
   * первый день считается сегодняшним. Нужен, чтобы шкала была видна сразу.
   */
  progress(days: MenuDay[]): Observable<MenuProgress> {
    return this.http.post<MenuProgress>(`${environment.apiUrl}/menus/progress`, { days });
  }

  history(): Observable<SavedMenuListResponse> {
    return this.http.get<SavedMenuListResponse>(`${environment.apiUrl}/menus`);
  }

  saved(id: string): Observable<SavedMenu> {
    return this.http.get<SavedMenu>(`${environment.apiUrl}/menus/${id}`);
  }

  shareSaved(id: string): Observable<MenuShareResponse> {
    return this.http.post<MenuShareResponse>(`${environment.apiUrl}/menus/${id}/share`, {});
  }

  revokeShare(id: string): Observable<void> {
    return this.http.delete<void>(`${environment.apiUrl}/menus/${id}/share`);
  }

  getShared(token: string): Observable<SavedMenu> {
    return this.http.get<SavedMenu>(`${environment.apiUrl}/menus/shared/${encodeURIComponent(token)}`);
  }

  copyShared(token: string): Observable<SavedMenu> {
    return this.http.post<SavedMenu>(
      `${environment.apiUrl}/menus/shared/${encodeURIComponent(token)}/copy`,
      {},
    );
  }

  /**
   * Фиксирует весь рацион (день меню) в дневник одной операцией. Если переданы
   * `meals`, сервер берет граммовки из них; иначе - из меню.
   */
  fixDay(
    menuId: string,
    dayNumber: number,
    meals?: MenuFixMealPayload[],
  ): Observable<SavedMenu> {
    return this.http.post<SavedMenu>(`${environment.apiUrl}/menus/${menuId}/fix-day`, {
      dayNumber,
      meals,
    });
  }

  /** Фиксирует прием меню в дневник: дата берется из дня меню. */
  fixMeal(
    menuId: string,
    dayNumber: number,
    meal: MenuMeal,
    items: MenuFixItem[],
  ): Observable<SavedMenu> {
    return this.http.post<SavedMenu>(`${environment.apiUrl}/menus/${menuId}/fix`, {
      dayNumber,
      meal,
      items,
    });
  }
}

