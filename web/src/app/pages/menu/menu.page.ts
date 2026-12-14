import { HttpErrorResponse } from '@angular/common/http';
import { Component, OnInit, computed, inject, signal } from '@angular/core';
import { RouterLink } from '@angular/router';
import {
  MenuAllergen,
  MenuDay,
  MenuMeal,
  MenuMealEntry,
  MenuResponse,
  Plan,
  menuMealTitles,
} from '../../core/api.models';
import { describeProblem } from '../../core/problem';
import { PlanService } from '../../core/plan.service';
import { MenuEditorComponent } from './menu-editor.component';
import { MenuService } from './menu.service';

/**
 * Экран «Меню»: генератор на день или неделю. Сначала проверяем, есть ли из
 * чего считать цель (профиль и вес), потом собираем блюда и показываем, насколько
 * меню попало в коридор, плюс список покупок.
 */
@Component({
  selector: 'app-menu-page',
  imports: [RouterLink, MenuEditorComponent],
  templateUrl: './menu.page.html',
  styleUrl: './menu.page.scss',
})
export class MenuPage implements OnInit {
  private readonly menus = inject(MenuService);
  private readonly plans = inject(PlanService);

  protected readonly titles = menuMealTitles;
  protected readonly mealOrder: MenuMeal[] = [
    'Breakfast',
    'MorningSnack',
    'Lunch',
    'AfternoonSnack',
    'Dinner',
    'EveningSnack',
  ];

  protected readonly plan = signal<Plan | null>(null);
  protected readonly needsSetup = signal(false);
  protected readonly planError = signal<string | null>(null);

  protected readonly allergens = signal<MenuAllergen[]>([]);
  protected readonly selectedAllergens = signal<string[]>([]);
  protected readonly days = signal(1);

  protected readonly menu = signal<MenuResponse | null>(null);
  protected readonly busy = signal(false);
  protected readonly error = signal<string | null>(null);
  protected readonly customOpen = signal(false);
  protected readonly customMode = signal(false);

  protected readonly targetKcal = computed(() => Math.round(this.plan()?.targetKcal ?? 0));
  protected readonly targetProtein = computed(() => Math.round(this.plan()?.macros?.proteinG ?? 0));
  protected readonly targetFat = computed(() => Math.round(this.plan()?.macros?.fatG ?? 0));
  protected readonly targetCarbs = computed(() => Math.round(this.plan()?.macros?.carbsG ?? 0));

  ngOnInit(): void {
    this.menus.allergens().subscribe({
      next: (response) => this.allergens.set(response.items),
      error: () => this.allergens.set([]),
    });

    this.plans.load().subscribe((result) => {
      if (result.status === 'ready') {
        this.plan.set(result.plan);
        this.needsSetup.set(false);
        this.generate();
      } else if (result.status === 'setup') {
        this.plan.set(null);
        this.needsSetup.set(true);
        this.planError.set('Для меню нужны профиль и хотя бы один замер веса.');
      } else {
        this.plan.set(null);
        this.needsSetup.set(false);
        this.planError.set(describeProblem(result.error));
      }
    });
  }

  protected setDays(value: number): void {
    if (this.days() === value) {
      return;
    }

    this.days.set(value);
    this.generate();
  }

  protected toggleAllergen(code: string): void {
    this.selectedAllergens.update((current) =>
      current.includes(code) ? current.filter((item) => item !== code) : [...current, code],
    );
  }

  protected isAllergenSelected(code: string): boolean {
    return this.selectedAllergens().includes(code);
  }

  protected generate(): void {
    if (this.busy() || this.plan() === null) {
      return;
    }

    this.customMode.set(false);
    this.busy.set(true);
    this.error.set(null);

    this.menus.generate(this.days(), this.selectedAllergens(), this.nextSeed()).subscribe({
      next: (menu) => {
        this.busy.set(false);
        this.menu.set(menu);
      },
      error: (error: HttpErrorResponse) => {
        this.busy.set(false);
        this.error.set(describeProblem(error));
      },
    });
  }

  protected openCustom(): void {
    if (this.plan() === null) {
      return;
    }

    // Своё меню заменяет рекомендации, а не дополняет их: старый результат
    // убираем, чтобы не путать его с тем, что человек выберет сам.
    this.menu.set(null);
    this.customMode.set(false);
    this.error.set(null);
    this.customOpen.set(true);
  }

  protected closeCustom(): void {
    this.customOpen.set(false);
  }

  protected onCustomSaved(menu: MenuResponse): void {
    this.customOpen.set(false);
    this.customMode.set(true);
    this.menu.set(menu);
  }

  protected round(value: number | null | undefined): string {
    return value === null || value === undefined ? '—' : Math.round(value).toLocaleString('ru-RU');
  }

  /** Новый seed на каждую сборку, чтобы «Пересобрать» давало другой вариант. */
  private nextSeed(): number {
    return Math.floor(Math.random() * 2_000_000_000) + 1;
  }

  protected unitLabel(unit: string): string {
    return unit === 'Milliliter' ? 'мл' : 'г';
  }

  protected mealTitle(meal: string): string {
    return this.titles[meal as keyof typeof this.titles] ?? meal;
  }

  /** Группировка блюд по приемам: в своем меню в приеме может быть несколько блюд. */
  protected groups(day: MenuDay): { meal: MenuMeal; dishes: MenuMealEntry[]; kcal: number }[] {
    return this.mealOrder
      .map((meal) => {
        const dishes = day.meals.filter((item) => item.meal === meal);

        return {
          meal,
          dishes,
          kcal: dishes.reduce((sum, item) => sum + item.kcal, 0),
        };
      })
      .filter((group) => group.dishes.length > 0);
  }
}
