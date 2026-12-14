import { HttpClient } from '@angular/common/http';
import { Injectable, inject } from '@angular/core';
import { Observable } from 'rxjs';
import { environment } from '../../../environments/environment';
import { MenuAllergen, MenuResponse } from '../../core/api.models';

/** Запросы экрана меню: справочник аллергенов и генерация на день или неделю. */
@Injectable({ providedIn: 'root' })
export class MenuService {
  private readonly http = inject(HttpClient);

  allergens(): Observable<{ items: MenuAllergen[] }> {
    return this.http.get<{ items: MenuAllergen[] }>(`${environment.apiUrl}/menu/allergens`);
  }

  generate(days: number, allergens: string[]): Observable<MenuResponse> {
    return this.http.post<MenuResponse>(`${environment.apiUrl}/menu`, { days, allergens });
  }
}
