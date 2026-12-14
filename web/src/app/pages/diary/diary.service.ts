import { HttpClient } from '@angular/common/http';
import { Injectable, inject } from '@angular/core';
import { Observable } from 'rxjs';
import { environment } from '../../../environments/environment';
import {
  AddDiaryEntryRequest,
  CreateFoodRequest,
  DiaryDay,
  DiaryEntry,
  DiaryRepeatResult,
  FavoriteListResponse,
  FoodPortion,
  FoodSearchResponse,
  FoodSuggestionsResponse,
  FoodSummary,
  PortionListResponse,
} from '../../core/api.models';

/** Запросы экрана дня: дневник, поиск продукта и запись позиции. */
@Injectable({ providedIn: 'root' })
export class DiaryService {
  private readonly http = inject(HttpClient);

  day(date: string): Observable<DiaryDay> {
    return this.http.get<DiaryDay>(`${environment.apiUrl}/diary`, { params: { date } });
  }

  /** Повторить позиции другого дня в выбранном: по умолчанию вчера в сегодня. */
  repeat(fromDate: string, date: string): Observable<DiaryRepeatResult> {
    return this.http.post<DiaryRepeatResult>(`${environment.apiUrl}/diary/repeat`, {
      fromDate,
      date,
    });
  }

  /** Порции продукта: «яйцо = 55 г», чтобы не считать граммы руками. */
  portions(foodId: string): Observable<PortionListResponse> {
    return this.http.get<PortionListResponse>(`${environment.apiUrl}/foods/${foodId}/portions`);
  }

  addPortion(foodId: string, name: string, amount: number): Observable<FoodPortion> {
    return this.http.post<FoodPortion>(`${environment.apiUrl}/foods/${foodId}/portions`, {
      name,
      amount,
    });
  }

  deletePortion(foodId: string, portionId: string): Observable<void> {
    return this.http.delete<void>(
      `${environment.apiUrl}/foods/${foodId}/portions/${portionId}`,
    );
  }

  search(query: string): Observable<FoodSearchResponse> {
    return this.http.get<FoodSearchResponse>(`${environment.apiUrl}/foods/search`, {
      params: { q: query },
    });
  }

  /** Продукт по штрихкоду: сервер ищет в кэше, затем в Open Food Facts. */
  lookupBarcode(barcode: string): Observable<FoodSummary> {
    return this.http.get<FoodSummary>(`${environment.apiUrl}/foods/barcode/${barcode}`);
  }

  /** Избранные продукты: из них собирается блок «часто выбираемое» в окне добавления. */
  favorites(): Observable<FavoriteListResponse> {
    return this.http.get<FavoriteListResponse>(`${environment.apiUrl}/favorites`);
  }

  /** Подсказки для пустого окна: история дневника или стартовый набор каталога. */
  suggestions(): Observable<FoodSuggestionsResponse> {
    return this.http.get<FoodSuggestionsResponse>(`${environment.apiUrl}/foods/suggestions`);
  }

  add(request: AddDiaryEntryRequest): Observable<DiaryEntry> {
    return this.http.post<DiaryEntry>(`${environment.apiUrl}/diary`, request);
  }

  /** Свой продукт: попадает в общий каталог и сразу доступен поиску. */
  createFood(request: CreateFoodRequest): Observable<FoodSummary> {
    return this.http.post<FoodSummary>(`${environment.apiUrl}/foods`, request);
  }

  remove(entryId: string): Observable<void> {
    return this.http.delete<void>(`${environment.apiUrl}/diary/${entryId}`);
  }
}
