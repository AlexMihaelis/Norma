import { HttpErrorResponse } from '@angular/common/http';
import { Component, DestroyRef, OnInit, inject, input, output, signal } from '@angular/core';
import { takeUntilDestroyed } from '@angular/core/rxjs-interop';
import { Subject, debounceTime, distinctUntilChanged, forkJoin, map, of, switchMap } from 'rxjs';
import { FavoriteFood, FoodSummary, MealKind, RecipeSummary } from '../../core/api.models';
import { parseDecimal } from '../../core/number';
import { describeProblem } from '../../core/problem';
import { RecipesService } from '../recipes/recipes.service';
import { DiaryService } from './diary.service';

/**
 * Что можно записать в прием: продукт из каталога или свой рецепт.
 * Для дневника рецепт ведет себя как продукт - КБЖУ на 100 г.
 */
interface PickOption {
  kind: 'food' | 'recipe';
  id: string;
  name: string;
  unit: 'Gram' | 'Milliliter';
  kcalPer100g: number;
  proteinPer100g: number;
  fatPer100g: number;
  carbsPer100g: number;
  /** Подпись справа: «рецепт, 25 мин» или пусто у продукта. */
  note: string | null;
}

/**
 * Окно добавления еды в конкретный прием: поиск по продуктам и рецептам,
 * «часто выбираешь» из избранного и быстрая форма своего продукта.
 */
@Component({
  selector: 'app-add-entry',
  templateUrl: './add-entry.component.html',
  styleUrl: './add-entry.component.scss',
})
export class AddEntryComponent implements OnInit {
  private readonly diary = inject(DiaryService);
  private readonly recipes = inject(RecipesService);
  private readonly destroyRef = inject(DestroyRef);

  /** Дата записи в формате yyyy-MM-dd. */
  readonly date = input.required<string>();

  /** Прием, в который добавляем: выбран на экране дня. */
  readonly meal = input.required<MealKind>();

  readonly added = output<void>();

  protected readonly query = signal('');
  protected readonly results = signal<PickOption[]>([]);
  protected readonly searched = signal(false);
  protected readonly selected = signal<PickOption | null>(null);
  protected readonly favorites = signal<PickOption[]>([]);
  protected readonly favoriteRecipes = signal<PickOption[]>([]);
  protected readonly quantityText = signal('100');
  protected readonly busy = signal(false);
  protected readonly error = signal<string | null>(null);

  /** Форма своего продукта, если в каталоге ничего не нашлось. */
  protected readonly showCreate = signal(false);
  protected readonly newName = signal('');
  protected readonly newUnit = signal<'Gram' | 'Milliliter'>('Gram');
  protected readonly newKcal = signal('');
  protected readonly newProtein = signal('');
  protected readonly newFat = signal('');
  protected readonly newCarbs = signal('');
  protected readonly createBusy = signal(false);
  protected readonly createError = signal<string | null>(null);

  private readonly queries = new Subject<string>();

  ngOnInit(): void {
    // «Часто выбираешь»: избранные продукты и избранные рецепты пользователя.
    this.diary.favorites().subscribe({
      next: (response) => this.favorites.set(response.items.map((item) => this.fromFavorite(item))),
      error: () => this.favorites.set([]),
    });

    this.recipes.list({ favorite: true }).subscribe({
      next: (response) => this.favoriteRecipes.set(response.items.map((item) => this.fromRecipe(item))),
      error: () => this.favoriteRecipes.set([]),
    });

    this.queries
      .pipe(
        debounceTime(300),
        distinctUntilChanged(),
        switchMap((query) => {
          const trimmed = query.trim();

          if (trimmed.length < 2) {
            return of<PickOption[]>([]);
          }

          // Ищем сразу в двух каталогах: продукты и свои рецепты.
          return forkJoin({
            foods: this.diary.search(trimmed).pipe(map((response) => response.items.map((food) => this.fromFood(food)))),
            recipes: this.recipes
              .list({ q: trimmed })
              .pipe(map((response) => response.items.map((item) => this.fromRecipe(item)))),
          }).pipe(map(({ foods, recipes }) => [...recipes, ...foods]));
        }),
        takeUntilDestroyed(this.destroyRef),
      )
      .subscribe({
        next: (items) => {
          this.results.set(items);
          this.searched.set(items.length > 0 || this.query().trim().length >= 2);
        },
        error: () => {
          this.results.set([]);
          this.searched.set(false);
        },
      });
  }

  protected onQuery(value: string): void {
    this.query.set(value);
    this.queries.next(value);
  }

  /** Enter в поле поиска: не ждем дебаунса, ищем сразу. */
  protected searchNow(): void {
    this.queries.next(this.query());
  }

  protected pick(option: PickOption): void {
    this.selected.set(option);
    this.quantityText.set('100');
    this.results.set([]);
    this.searched.set(false);
    this.error.set(null);
  }

  protected clearSelection(): void {
    this.selected.set(null);
  }

  /** КБЖУ выбранной позиции для набранного количества. */
  protected quantityKcal(): number {
    const option = this.selected();
    const quantity = parseDecimal(this.quantityText()) ?? 0;

    return option === null ? 0 : Math.round((option.kcalPer100g * quantity) / 100);
  }

  protected onQuantity(raw: string): void {
    this.quantityText.set(raw);
  }

  protected unitLabel(): string {
    return this.selected()?.unit === 'Milliliter' ? 'мл' : 'г';
  }

  protected formatKcal(value: number): string {
    return Math.round(value).toLocaleString('ru-RU');
  }

  protected toggleCreate(): void {
    this.showCreate.update((open) => !open);
    this.createError.set(null);
    this.error.set(null);
  }

  protected onNewName(raw: string): void {
    this.newName.set(raw);
  }

  protected onNewUnit(raw: string): void {
    this.newUnit.set(raw === 'Milliliter' ? 'Milliliter' : 'Gram');
  }

  protected onNewNumber(field: 'kcal' | 'protein' | 'fat' | 'carbs', raw: string): void {
    switch (field) {
      case 'kcal':
        this.newKcal.set(raw);
        break;
      case 'protein':
        this.newProtein.set(raw);
        break;
      case 'fat':
        this.newFat.set(raw);
        break;
      case 'carbs':
        this.newCarbs.set(raw);
        break;
    }
  }

  protected createFood(): void {
    const name = this.newName().trim();

    if (name.length < 2) {
      this.createError.set('Название продукта должно быть от 2 символов.');
      return;
    }

    this.createBusy.set(true);
    this.createError.set(null);

    this.diary
      .createFood({
        name,
        state: 'Unknown',
        baseUnit: this.newUnit(),
        kcalPer100: parseDecimal(this.newKcal()) ?? 0,
        proteinPer100: parseDecimal(this.newProtein()) ?? 0,
        fatPer100: parseDecimal(this.newFat()) ?? 0,
        carbsPer100: parseDecimal(this.newCarbs()) ?? 0,
      })
      .subscribe({
        next: (food) => {
          this.createBusy.set(false);
          this.showCreate.set(false);
          this.newName.set('');
          this.createError.set(null);
          this.pick(this.fromFood(food));
        },
        error: (error: HttpErrorResponse) => {
          this.createBusy.set(false);
          this.createError.set(describeProblem(error));
        },
      });
  }

  protected submit(): void {
    const option = this.selected();
    const quantity = parseDecimal(this.quantityText());

    if (option === null) {
      this.error.set('Сначала выбери продукт или рецепт из списка.');
      return;
    }

    if (quantity === null || quantity <= 0 || quantity > 5000) {
      this.error.set('Количество должно быть от 1 до 5000 граммов.');
      return;
    }

    this.busy.set(true);
    this.error.set(null);

    const request =
      option.kind === 'recipe'
        ? this.recipes.addToDiary(option.id, quantity, this.meal(), this.date())
        : this.diary.add({ meal: this.meal(), foodId: option.id, quantity, date: this.date() });

    request.subscribe({
      next: () => {
        this.busy.set(false);
        this.selected.set(null);
        this.query.set('');
        this.results.set([]);
        this.searched.set(false);
        this.quantityText.set('100');
        this.added.emit();
      },
      error: (error: HttpErrorResponse) => {
        this.busy.set(false);
        this.error.set(describeProblem(error));
      },
    });
  }

  private fromFood(food: FoodSummary): PickOption {
    return {
      kind: 'food',
      id: food.id,
      name: food.name,
      unit: food.baseUnit,
      kcalPer100g: food.kcalPer100g,
      proteinPer100g: food.proteinPer100g,
      fatPer100g: food.fatPer100g,
      carbsPer100g: food.carbsPer100g,
      note: null,
    };
  }

  private fromFavorite(favorite: FavoriteFood): PickOption {
    return {
      kind: 'food',
      id: favorite.foodId,
      name: favorite.name,
      unit: favorite.baseUnit,
      kcalPer100g: favorite.kcalPer100g,
      proteinPer100g: favorite.proteinPer100g,
      fatPer100g: favorite.fatPer100g,
      carbsPer100g: favorite.carbsPer100g,
      note: null,
    };
  }

  private fromRecipe(recipe: RecipeSummary): PickOption {
    return {
      kind: 'recipe',
      id: recipe.id,
      name: recipe.name,
      unit: 'Gram',
      kcalPer100g: recipe.kcalPer100g,
      proteinPer100g: recipe.proteinPer100g,
      fatPer100g: recipe.fatPer100g,
      carbsPer100g: recipe.carbsPer100g,
      note: recipe.cookingMinutes === null ? 'рецепт' : `рецепт, ${recipe.cookingMinutes} мин`,
    };
  }
}
