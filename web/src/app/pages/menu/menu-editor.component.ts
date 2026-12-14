import { HttpErrorResponse } from '@angular/common/http';
import { DecimalPipe } from '@angular/common';
import { Component, HostListener, OnInit, computed, inject, input, output, signal } from '@angular/core';
import {
  MenuMeal,
  MenuResponse,
  RecipeSummary,
  menuMealTitles,
} from '../../core/api.models';
import { describeProblem } from '../../core/problem';
import { RecipesService } from '../recipes/recipes.service';
import { CustomMenuDayPayload, MenuService } from './menu.service';

interface DraftDay {
  dayNumber: number;
  meals: Partial<Record<MenuMeal, RecipeSummary>>;
}

/** Доли калорий по приемам - те же, что в генераторе рекомендаций. */
const Shares: Record<MenuMeal, number> = {
  Breakfast: 0.25,
  Lunch: 0.3,
  Dinner: 0.3,
  Snack: 0.15,
};

/**
 * Модалка «Своё меню»: пользователь сам расставляет рецепты по приемам на день
 * или неделю. Для недели можно скопировать день на остальные и подправить
 * отдельные дни - заполнять 28 слотов вручную слишком долго.
 */
@Component({
  selector: 'app-menu-editor',
  imports: [DecimalPipe],
  templateUrl: './menu-editor.component.html',
  styleUrl: './menu-editor.component.scss',
})
export class MenuEditorComponent implements OnInit {
  private readonly menus = inject(MenuService);
  private readonly recipesService = inject(RecipesService);

  readonly days = input.required<number>();
  readonly targetKcal = input.required<number>();
  readonly targetProtein = input.required<number>();
  readonly targetFat = input.required<number>();
  readonly targetCarbs = input.required<number>();

  readonly saved = output<MenuResponse>();
  readonly closed = output<void>();

  protected readonly titles = menuMealTitles;
  protected readonly mealOrder: MenuMeal[] = ['Breakfast', 'Lunch', 'Dinner', 'Snack'];

  protected readonly recipes = signal<RecipeSummary[]>([]);
  protected readonly recipesLoading = signal(true);
  protected readonly recipesError = signal<string | null>(null);

  protected readonly draft = signal<DraftDay[]>([]);
  protected readonly activeDay = signal(1);
  protected readonly activeMeal = signal<MenuMeal>('Breakfast');
  protected readonly showAllRecipes = signal(false);
  protected readonly query = signal('');

  protected readonly busy = signal(false);
  protected readonly error = signal<string | null>(null);

  protected readonly activeDayDraft = computed(
    () => this.draft().find((day) => day.dayNumber === this.activeDay()) ?? null,
  );

  protected readonly filteredRecipes = computed(() => {
    const query = this.query().trim().toLowerCase();
    const meal = this.activeMeal();
    const showAll = this.showAllRecipes();
    const items = this.recipes().filter(
      (recipe) =>
        (showAll || recipe.tags.includes(meal)) &&
        (query === '' || recipe.name.toLowerCase().includes(query)),
    );

    return items.sort((left, right) => left.name.localeCompare(right.name, 'ru'));
  });

  protected readonly activeRecipe = computed(() => {
    const day = this.activeDayDraft();

    return day?.meals[this.activeMeal()] ?? null;
  });

  protected readonly dayTotals = computed(() => {
    const day = this.activeDayDraft();

    if (day === null) {
      return { kcal: 0, protein: 0, fat: 0, carbs: 0 };
    }

    return this.mealOrder.reduce(
      (totals, meal) => {
        const recipe = day.meals[meal];

        if (!recipe) {
          return totals;
        }

        const dish = this.dishOf(recipe, meal);

        return {
          kcal: totals.kcal + dish.kcal,
          protein: totals.protein + dish.protein,
          fat: totals.fat + dish.fat,
          carbs: totals.carbs + dish.carbs,
        };
      },
      { kcal: 0, protein: 0, fat: 0, carbs: 0 },
    );
  });

  protected readonly canSave = computed(
    () => !this.busy() && this.draft().every((day) => this.isDayComplete(day)),
  );

  protected readonly completedDays = computed(
    () => this.draft().filter((day) => this.isDayComplete(day)).length,
  );

  protected canFillAllFromFirst(): boolean {
    const first = this.draft().find((day) => day.dayNumber === 1);

    return this.days() > 1 && first !== undefined && this.isDayComplete(first);
  }

  protected canCopyPrevious(): boolean {
    if (this.activeDay() <= 1) {
      return false;
    }

    const previous = this.draft().find((day) => day.dayNumber === this.activeDay() - 1);

    return previous !== undefined && this.isDayComplete(previous);
  }

  ngOnInit(): void {
    this.draft.set(
      Array.from({ length: this.days() }, (_, index) => ({
        dayNumber: index + 1,
        meals: {},
      })),
    );

    this.recipesService.list({}).subscribe({
      next: (response) => {
        this.recipes.set(response.items);
        this.recipesLoading.set(false);
      },
      error: (error: HttpErrorResponse) => {
        this.recipesLoading.set(false);
        this.recipesError.set(describeProblem(error));
      },
    });
  }

  protected setDay(dayNumber: number): void {
    this.activeDay.set(dayNumber);

    const day = this.draft().find((item) => item.dayNumber === dayNumber);
    const firstEmpty = this.mealOrder.find((meal) => !day?.meals[meal]);

    if (firstEmpty) {
      this.activeMeal.set(firstEmpty);
    }
  }

  protected activate(meal: MenuMeal): void {
    this.activeMeal.set(meal);
  }

  protected recipeFor(meal: MenuMeal): RecipeSummary | null {
    return this.activeDayDraft()?.meals[meal] ?? null;
  }

  protected pickRecipe(recipe: RecipeSummary): void {
    const dayNumber = this.activeDay();
    const meal = this.activeMeal();

    this.draft.update((days) =>
      days.map((day) =>
        day.dayNumber === dayNumber
          ? { ...day, meals: { ...day.meals, [meal]: recipe } }
          : day,
      ),
    );

    const updated = this.draft().find((day) => day.dayNumber === dayNumber);
    const index = this.mealOrder.indexOf(meal);
    const next = this.mealOrder
      .slice(index + 1)
      .concat(this.mealOrder.slice(0, index))
      .find((item) => !updated?.meals[item]);

    if (next) {
      this.activeMeal.set(next);
    }
  }

  protected removeRecipe(meal: MenuMeal, event: Event): void {
    event.stopPropagation();

    const dayNumber = this.activeDay();

    this.draft.update((days) =>
      days.map((day) => {
        if (day.dayNumber !== dayNumber) {
          return day;
        }

        const meals = { ...day.meals };
        delete meals[meal];

        return { ...day, meals };
      }),
    );

    this.activeMeal.set(meal);
  }

  protected clearDay(): void {
    const dayNumber = this.activeDay();

    this.draft.update((days) =>
      days.map((day) => (day.dayNumber === dayNumber ? { ...day, meals: {} } : day)),
    );
    this.activeMeal.set('Breakfast');
  }

  protected clearAll(): void {
    this.draft.update((days) => days.map((day) => ({ ...day, meals: {} })));
    this.activeDay.set(1);
    this.activeMeal.set('Breakfast');
  }

  /** Неделя: заполнить активный день так же, как предыдущий. */
  protected copyPreviousDay(): void {
    if (this.activeDay() <= 1) {
      return;
    }

    const previous = this.draft().find((day) => day.dayNumber === this.activeDay() - 1);

    if (!previous || !this.isDayComplete(previous)) {
      return;
    }

    const target = this.activeDay();

    this.draft.update((days) =>
      days.map((day) =>
        day.dayNumber === target ? { ...day, meals: { ...previous.meals } } : day,
      ),
    );
  }

  /** Неделя: быстро размножить заполненный первый день на все остальные. */
  protected fillAllFromFirst(): void {
    const first = this.draft().find((day) => day.dayNumber === 1);

    if (!first || !this.isDayComplete(first)) {
      return;
    }

    this.draft.update((days) =>
      days.map((day) => (day.dayNumber === 1 ? day : { ...day, meals: { ...first.meals } })),
    );
  }

  protected isDayComplete(day: DraftDay): boolean {
    return this.mealOrder.every((meal) => day.meals[meal] !== undefined);
  }

  protected dayProgress(day: DraftDay): number {
    return this.mealOrder.filter((meal) => day.meals[meal] !== undefined).length;
  }

  protected onQuery(raw: string): void {
    this.query.set(raw);
  }

  protected toggleShowAll(): void {
    this.showAllRecipes.update((value) => !value);
  }

  protected save(): void {
    if (this.busy()) {
      return;
    }

    if (!this.draft().every((day) => this.isDayComplete(day))) {
      this.error.set('Заполни все приемы во всех днях - иначе меню не сохранить.');
      return;
    }

    const plan: CustomMenuDayPayload[] = this.draft().map((day) => ({
      dayNumber: day.dayNumber,
      meals: this.mealOrder.map((meal) => ({
        meal,
        recipeId: day.meals[meal]!.id,
      })),
    }));

    this.busy.set(true);
    this.error.set(null);

    this.menus.buildCustom(this.days(), plan).subscribe({
      next: (menu) => {
        this.busy.set(false);
        this.saved.emit(menu);
      },
      error: (error: HttpErrorResponse) => {
        this.busy.set(false);
        this.error.set(describeProblem(error));
      },
    });
  }

  protected close(): void {
    if (!this.busy()) {
      this.closed.emit();
    }
  }

  @HostListener('document:keydown.escape')
  protected closeOnEscape(): void {
    this.close();
  }

  private dishOf(recipe: RecipeSummary, meal: MenuMeal): {
    kcal: number;
    protein: number;
    fat: number;
    carbs: number;
  } {
    const target = this.targetKcal() * Shares[meal];
    const grams = Math.max(
      5,
      Math.round((target / Math.max(recipe.kcalPer100g, 1)) * 100 / 5) * 5,
    );
    const factor = grams / 100;

    return {
      kcal: recipe.kcalPer100g * factor,
      protein: recipe.proteinPer100g * factor,
      fat: recipe.fatPer100g * factor,
      carbs: recipe.carbsPer100g * factor,
    };
  }
}
