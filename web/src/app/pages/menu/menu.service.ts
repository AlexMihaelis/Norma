import { HttpClient } from '@angular/common/http';
import { Injectable, inject } from '@angular/core';
import { Observable } from 'rxjs';
import { environment } from '../../../environments/environment';
import { FoodSummary, MenuAllergen, MenuMeal, MenuResponse } from '../../core/api.models';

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

  generate(days: number, allergens: string[], seed: number): Observable<MenuResponse> {
    return this.http.post<MenuResponse>(`${environment.apiUrl}/menu`, { days, allergens, seed });
  }

  buildCustom(days: number, plan: CustomMenuDayPayload[]): Observable<MenuResponse> {
    return this.http.post<MenuResponse>(`${environment.apiUrl}/menu/custom`, { days, plan });
  }
}

