import { HttpErrorResponse } from '@angular/common/http';
import { DecimalPipe } from '@angular/common';
import { Component, HostListener, OnInit, computed, inject, input, output, signal } from '@angular/core';
import {
  FoodSummary,
  MenuMeal,
  MenuResponse,
  RecipeSummary,
  menuMealTitles,
} from '../../core/api.models';
import { describeProblem } from '../../core/problem';
import { RecipesService } from '../recipes/recipes.service';
import { CustomMenuDayPayload, MenuService } from './menu.service';

type PickKind = 'recipe' | 'food';

/** Выбранное блюдо в приеме: рецепт целиком или отдельный продукт. */
interface MenuPick {
  kind: PickKind;
  id: string;
  name: string;
  kcalPer100g: number;
  proteinPer100g: number;
  fatPer100g: number;
  carbsPer100g: number;
  grams: number;
  isLiquid: boolean;
  photoDataUrl: string | null;
  cookingMinutes: number | null;
  tags: string[];
}

interface DraftDay {
  dayNumber: number;
  meals: Partial<Record<MenuMeal, MenuPick[]>>;
}

interface DishEstimate {
  pick: MenuPick;
  grams: number;
  kcal: number;
  protein: number;
  fat: number;
  carbs: number;
}

/** Доли калорий по приемам - те же, что в генераторе рекомендаций. */
const Shares: Record<MenuMeal, number> = {
  Breakfast: 0.25,
  MorningSnack: 0.075,
  Lunch: 0.275,
  AfternoonSnack: 0.075,
  Dinner: 0.275,
  EveningSnack: 0.05,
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
  protected readonly mealOrder: MenuMeal[] = [
    'Breakfast',
    'MorningSnack',
    'Lunch',
    'AfternoonSnack',
    'Dinner',
    'EveningSnack',
  ];

  protected readonly recipes = signal<RecipeSummary[]>([]);
  protected readonly foods = signal<FoodSummary[]>([]);
  protected readonly recipesLoading = signal(true);
  protected readonly foodsLoading = signal(true);
  protected readonly recipesError = signal<string | null>(null);
  protected readonly foodsError = signal<string | null>(null);
  protected readonly sourceMode = signal<PickKind>('recipe');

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

  protected readonly filteredFoods = computed(() => {
    const query = this.query().trim().toLowerCase();

    return this.foods()
      .filter((food) => query === '' || food.name.toLowerCase().includes(query))
      .sort((left, right) => left.name.localeCompare(right.name, 'ru'));
  });

  protected readonly activeMealCount = computed(() => {
    const day = this.activeDayDraft();

    return day?.meals[this.activeMeal()]?.length ?? 0;
  });

  protected readonly dayTotals = computed(() => {
    const day = this.activeDayDraft();

    if (day === null) {
      return { kcal: 0, protein: 0, fat: 0, carbs: 0 };
    }

    return this.mealOrder.reduce(
      (totals, meal) => {
        const dishes = this.allocateMeal(meal, day.meals[meal] ?? []);

        return {
          kcal: totals.kcal + dishes.reduce((sum, dish) => sum + dish.kcal, 0),
          protein: totals.protein + dishes.reduce((sum, dish) => sum + dish.protein, 0),
          fat: totals.fat + dishes.reduce((sum, dish) => sum + dish.fat, 0),
          carbs: totals.carbs + dishes.reduce((sum, dish) => sum + dish.carbs, 0),
        };
      },
      { kcal: 0, protein: 0, fat: 0, carbs: 0 },
    );
  });

  // Сохранить можно, когда в каждом дне есть хотя бы одно блюдо: заполнять все
  // шесть приемов не обязательно, пустые просто не попадут в меню.
  protected readonly canSave = computed(
    () => !this.busy() && this.draft().every((day) => this.hasDishes(day)),
  );

  protected readonly completedDays = computed(
    () => this.draft().filter((day) => this.hasDishes(day)).length,
  );

  protected canFillAllFromFirst(): boolean {
    const first = this.draft().find((day) => day.dayNumber === 1);

    return this.days() > 1 && first !== undefined && this.hasDishes(first);
  }

  protected canCopyPrevious(): boolean {
    if (this.activeDay() <= 1) {
      return false;
    }

    const previous = this.draft().find((day) => day.dayNumber === this.activeDay() - 1);

    return previous !== undefined && this.hasDishes(previous);
  }

  ngOnInit(): void {
    this.draft.set(
      Array.from({ length: this.days() }, (_, index) => ({
        dayNumber: index + 1,
        meals: {},
      })),
    );

    this.recipesService.list({ scope: 'all' }).subscribe({
      next: (response) => {
        this.recipes.set(response.items);
        this.recipesLoading.set(false);
      },
      error: (error: HttpErrorResponse) => {
        this.recipesLoading.set(false);
        this.recipesError.set(describeProblem(error));
      },
    });

    this.menus.foods().subscribe({
      next: (response) => {
        this.foods.set(response.items);
        this.foodsLoading.set(false);
      },
      error: (error: HttpErrorResponse) => {
        this.foodsLoading.set(false);
        this.foodsError.set(describeProblem(error));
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

  protected recipeFor(meal: MenuMeal): MenuPick[] {
    return this.activeDayDraft()?.meals[meal] ?? [];
  }

  protected portionGrams(meal: MenuMeal, pick: MenuPick): number {
    return (
      this.allocateMeal(meal, this.recipeFor(meal)).find(
        (dish) => dish.pick.kind === pick.kind && dish.pick.id === pick.id,
      )?.grams ?? 0
    );
  }

  protected setSource(kind: PickKind): void {
    this.sourceMode.set(kind);
    this.query.set('');
  }

  private pick(item: MenuPick): void {
    const dayNumber = this.activeDay();
    const meal = this.activeMeal();

    this.draft.update((days) =>
      days.map((day) => {
        if (day.dayNumber !== dayNumber) {
          return day;
        }

        const current = day.meals[meal] ?? [];

        if (current.some((existing) => existing.kind === item.kind && existing.id === item.id)) {
          return day;
        }

        return { ...day, meals: { ...day.meals, [meal]: [...current, item] } };
      }),
    );
  }

  private isPicked(kind: PickKind, id: string): boolean {
    return this.recipeFor(this.activeMeal()).some(
      (item) => item.kind === kind && item.id === id,
    );
  }

  private fromRecipe(recipe: RecipeSummary): MenuPick {
    return {
      kind: 'recipe',
      id: recipe.id,
      name: recipe.name,
      kcalPer100g: recipe.kcalPer100g,
      proteinPer100g: recipe.proteinPer100g,
      fatPer100g: recipe.fatPer100g,
      carbsPer100g: recipe.carbsPer100g,
      grams: recipe.grams,
      isLiquid: false,
      photoDataUrl: recipe.photoDataUrl,
      cookingMinutes: recipe.cookingMinutes,
      tags: recipe.tags,
    };
  }

  private fromFood(food: FoodSummary): MenuPick {
    return {
      kind: 'food',
      id: food.id,
      name: food.name,
      kcalPer100g: food.kcalPer100g,
      proteinPer100g: food.proteinPer100g,
      fatPer100g: food.fatPer100g,
      carbsPer100g: food.carbsPer100g,
      grams: food.baseUnit === 'Milliliter' ? 200 : 100,
      isLiquid: food.baseUnit === 'Milliliter',
      photoDataUrl: null,
      cookingMinutes: null,
      tags: [],
    };
  }

  protected pickRecipe(recipe: RecipeSummary): void {
    this.pick(this.fromRecipe(recipe));
  }

  protected pickFood(food: FoodSummary): void {
    this.pick(this.fromFood(food));
  }

  protected isRecipePicked(recipe: RecipeSummary): boolean {
    return this.isPicked('recipe', recipe.id);
  }

  protected isFoodPicked(food: FoodSummary): boolean {
    return this.isPicked('food', food.id);
  }

  protected removePick(meal: MenuMeal, kind: PickKind, id: string, event: Event): void {
    event.stopPropagation();

    const dayNumber = this.activeDay();

    this.draft.update((days) =>
      days.map((day) => {
        if (day.dayNumber !== dayNumber) {
          return day;
        }

        const picks = (day.meals[meal] ?? []).filter(
          (item) => !(item.kind === kind && item.id === id),
        );

        return {
          ...day,
          meals: picks.length === 0
            ? { ...day.meals, [meal]: undefined }
            : { ...day.meals, [meal]: picks },
        };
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

    if (!previous || !this.hasDishes(previous)) {
      return;
    }

    const target = this.activeDay();

    this.draft.update((days) =>
      days.map((day) =>
        day.dayNumber === target
          ? { ...day, meals: this.copyMeals(previous.meals) }
          : day,
      ),
    );
  }

  /** Неделя: быстро размножить заполненный первый день на все остальные. */
  protected fillAllFromFirst(): void {
    const first = this.draft().find((day) => day.dayNumber === 1);

    if (!first || !this.hasDishes(first)) {
      return;
    }

    this.draft.update((days) =>
      days.map((day) =>
        day.dayNumber === 1 ? day : { ...day, meals: this.copyMeals(first.meals) },
      ),
    );
  }

  /** Есть ли в дне хотя бы одно блюдо (приемы могут быть пустыми). */
  protected hasDishes(day: DraftDay): boolean {
    return this.mealOrder.some((meal) => (day.meals[meal]?.length ?? 0) > 0);
  }

  protected dayProgress(day: DraftDay): number {
    return this.mealOrder.filter((meal) => (day.meals[meal]?.length ?? 0) > 0).length;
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

    if (!this.draft().every((day) => this.hasDishes(day))) {
      this.error.set('Добавь хотя бы одно блюдо в каждый день меню.');
      return;
    }

    const plan: CustomMenuDayPayload[] = this.draft().map((day) => ({
      dayNumber: day.dayNumber,
      meals: this.mealOrder.flatMap((meal) =>
        (day.meals[meal] ?? []).map((item) => ({
          meal,
          kind: item.kind,
          sourceId: item.id,
        })),
      ),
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

  private copyMeals(meals: DraftDay['meals']): DraftDay['meals'] {
    const copy: DraftDay['meals'] = {};

    for (const meal of this.mealOrder) {
      const selected = meals[meal];

      if (selected && selected.length > 0) {
        copy[meal] = [...selected];
      }
    }

    return copy;
  }

  /**
   * Как сервер: несколько блюд в приеме делят калории поровну, но ни одно не
   * получает больше своего полного состава; остаток уходит остальным блюдам.
   */
  private allocateMeal(meal: MenuMeal, picks: MenuPick[]): DishEstimate[] {
    if (picks.length === 0) {
      return [];
    }

    const slotKcal = this.targetKcal() * Shares[meal];
    const foods = picks.filter((pick) => pick.kind === 'food');
    const recipes = picks.filter((pick) => pick.kind === 'recipe');
    const result: DishEstimate[] = [];
    let remaining = slotKcal;

    // Продукты добавляются фиксированной порцией: 100 г или 200 мл. Так кофе
    // не превращается в два литра при делении калорий приема.
    for (const food of foods) {
      const dish = this.dishForGrams(food, food.grams);
      result.push(dish);
      remaining -= dish.kcal;
    }

    if (recipes.length === 0) {
      return result;
    }

    remaining = Math.max(0, remaining);
    result.push(...this.allocateRecipes(recipes, remaining));

    return result;
  }

  private allocateRecipes(recipes: MenuPick[], slotKcal: number): DishEstimate[] {
    if (recipes.length === 1) {
      return [this.dishForKcal(recipes[0], slotKcal)];
    }

    let pending = [...recipes];
    const result: DishEstimate[] = [];
    let remaining = slotKcal;

    while (pending.length > 0 && remaining > 0) {
      const share = remaining / pending.length;
      const capped = pending.filter(
        (recipe) => this.gramsForKcal(recipe, share) > recipe.grams,
      );

      if (capped.length === 0) {
        result.push(...pending.map((recipe) => this.dishForKcal(recipe, share)));
        return result;
      }

      for (const recipe of capped) {
        const dish = this.dishForGrams(recipe, recipe.grams);
        result.push(dish);
        remaining -= dish.kcal;
        pending = pending.filter(
          (item) => !(item.kind === recipe.kind && item.id === recipe.id),
        );
      }
    }

    for (const recipe of pending) {
      result.push(this.dishForGrams(recipe, Math.min(5, recipe.grams)));
    }

    return result;
  }

  private gramsForKcal(pick: MenuPick, kcal: number): number {
    return (kcal / Math.max(pick.kcalPer100g, 1)) * 100;
  }

  private dishForKcal(pick: MenuPick, kcal: number): DishEstimate {
    const grams = Math.max(
      5,
      Math.round(this.gramsForKcal(pick, kcal) / 5) * 5,
    );

    return this.dishForGrams(pick, grams);
  }

  private dishForGrams(pick: MenuPick, grams: number): DishEstimate {
    const factor = grams / 100;

    return {
      pick,
      grams,
      kcal: pick.kcalPer100g * factor,
      protein: pick.proteinPer100g * factor,
      fat: pick.fatPer100g * factor,
      carbs: pick.carbsPer100g * factor,
    };
  }
}
