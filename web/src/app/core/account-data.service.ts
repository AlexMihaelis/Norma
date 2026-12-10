import { HttpClient } from '@angular/common/http';
import { Injectable, inject } from '@angular/core';
import { Observable } from 'rxjs';
import { environment } from '../../environments/environment';

/** Данные аккаунта: выгрузка одним JSON и полное удаление. */
@Injectable({ providedIn: 'root' })
export class AccountDataService {
  private readonly http = inject(HttpClient);

  exportData(): Observable<unknown> {
    return this.http.get(`${environment.apiUrl}/me/export`);
  }

  deleteAccount(): Observable<void> {
    return this.http.delete<void>(`${environment.apiUrl}/me`);
  }
}
