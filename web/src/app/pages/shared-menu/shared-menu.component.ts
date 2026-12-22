import { HttpErrorResponse } from '@angular/common/http';
import { Component, OnInit, inject, signal } from '@angular/core';
import { ActivatedRoute, Router, RouterLink } from '@angular/router';
import {
  MenuDay,
  MenuMeal,
  MenuMealEntry,
  SavedMenu,
  menuMealTitles,
} from '../../core/api.models';
import { describeProblem } from '../../core/problem';
import { MenuService } from '../menu/menu.service';

/**
 * Меню по ссылке: отдельная страница-ознакомление. Для недели дни идут блоками
 * «понедельник», «вторник» и так далее; для дня - просто приёмы пищи.
 * Кнопка «Сохранить себе» копирует снимок в личную историю меню.
 */
@Component({
  selector: 'app-shared-menu-page',
  imports: [RouterLink],
  templateUrl: './shared-menu.component.html',
  styleUrl: './shared-menu.component.scss',
})
export class SharedMenuPage implements OnInit {
  private readonly menus = inject(MenuService);
  private readonly route = inject(ActivatedRoute);
  private readonly router = inject(Router);

  protected readonly titles = menuMealTitles;
  protected readonly mealOrder: MenuMeal[] = [
    'Breakfast',
    'MorningSnack',
    'Lunch',
    'AfternoonSnack',
    'Dinner',
    'EveningSnack',
  ];

  protected readonly menu = signal<SavedMenu | null>(null);
  protected readonly loading = signal(true);
  protected readonly error = signal<string | null>(null);
  protected readonly copyBusy = signal(false);
  protected readonly notice = signal<string | null>(null);

  private token = '';

  ngOnInit(): void {
    this.token = this.route.snapshot.paramMap.get('token') ?? '';

    this.menus.getShared(this.token).subscribe({
      next: (menu) => {
        this.menu.set(menu);
        this.loading.set(false);
      },
      error: (error: HttpErrorResponse) => {
        this.loading.set(false);
        this.error.set(
          error.status === 404
            ? 'Ссылка недействительна или её отозвали.'
            : describeProblem(error),
        );
      },
    });
  }

  protected saveToSelf(): void {
    const menu = this.menu();

    if (!menu || this.copyBusy()) {
      return;
    }

    this.copyBusy.set(true);
    this.error.set(null);

    this.menus.copyShared(this.token).subscribe({
      next: (copy) => {
        this.copyBusy.set(false);
        void this.router.navigate(['/menu'], { queryParams: { menu: copy.id } });
      },
      error: (error: HttpErrorResponse) => {
        this.copyBusy.set(false);
        this.error.set(describeProblem(error));
      },
    });
  }

  protected openOwn(): void {
    const menu = this.menu();

    if (menu) {
      void this.router.navigate(['/menu'], { queryParams: { menu: menu.id } });
    }
  }

  protected startLabel(): string {
    const menu = this.menu();

    if (!menu) {
      return '';
    }

    return new Date(`${menu.startDate}T00:00:00`).toLocaleDateString('ru-RU', {
      day: 'numeric',
      month: 'long',
      year: 'numeric',
    });
  }

  protected dayTitle(day: MenuDay): string {
    const menu = this.menu();

    if (!menu) {
      return `День ${day.dayNumber}`;
    }

    if (menu.daysCount === 1) {
      return 'Приёмы пищи';
    }

    const date = new Date(`${menu.startDate}T00:00:00`);
    date.setDate(date.getDate() + day.dayNumber - 1);

    const weekday = date.toLocaleDateString('ru-RU', { weekday: 'long' });
    const rest = date.toLocaleDateString('ru-RU', { day: 'numeric', month: 'long' });

    return `${weekday.charAt(0).toUpperCase()}${weekday.slice(1)}, ${rest}`;
  }

  protected groups(day: MenuDay): { meal: MenuMeal; dishes: MenuMealEntry[]; kcal: number }[] {
    return this.mealOrder
      .map((meal) => {
        const dishes = day.meals.filter((item) => item.meal === meal);

        return { meal, dishes, kcal: dishes.reduce((sum, item) => sum + item.kcal, 0) };
      })
      .filter((group) => group.dishes.length > 0);
  }

  protected mealTitle(meal: MenuMeal): string {
    return this.titles[meal];
  }

  protected round(value: number): string {
    return Math.round(value).toLocaleString('ru-RU');
  }
}
