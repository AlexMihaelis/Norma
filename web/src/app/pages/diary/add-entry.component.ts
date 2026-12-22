import { HttpErrorResponse } from '@angular/common/http';
import { Component, DestroyRef, OnInit, computed, effect, inject, input, output, signal } from '@angular/core';
import { takeUntilDestroyed } from '@angular/core/rxjs-interop';
import { Observable, Subject, debounceTime, distinctUntilChanged, forkJoin, map, of, switchMap } from 'rxjs';
import { FavoriteFood, FoodPortion, FoodSummary, MealKind, RecipeSummary } from '../../core/api.models';
import {
  barcodeDigits,
  isBarcodeChecksumValid,
  isBarcodeLengthValid,
} from '../../core/barcode';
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

/** Позиция, уже собранная в прием, но еще не сохраненная. */
interface DraftItem {
  option: PickOption;
  quantity: number;
}

/**
 * Содержимое окна добавления еды: слева поиск и выбор, справа - таблица того,
 * что уже собрано в прием. В дневник уходит все разом, по кнопке в таблице.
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

  /** Созданный в соседнем окне продукт: сразу выбираем его в приеме. */
  readonly preset = input<FoodSummary | null>(null);

  readonly added = output<void>();

  /** Родитель открывает отдельное окно «Свой продукт». */
  readonly createRequested = output<void>();

  protected readonly query = signal('');
  protected readonly results = signal<PickOption[]>([]);
  protected readonly searched = signal(false);
  protected readonly selected = signal<PickOption | null>(null);

  /** «Часто выбираешь»: избранное, а если его нет - история или стартовый набор. */
  protected readonly favorites = signal<PickOption[]>([]);
  protected readonly suggestions = signal<PickOption[]>([]);
  protected readonly suggestionsFromHistory = signal(false);
  protected readonly recipeTitle = signal('Мои рецепты');
  protected readonly favoriteRecipes = signal<PickOption[]>([]);

  protected readonly quantityText = signal('100');
  protected readonly draft = signal<DraftItem[]>([]);
  protected readonly busy = signal(false);
  protected readonly error = signal<string | null>(null);

  /** Поиск по штрихкоду через Open Food Facts (с кэшем на сервере). */
  protected readonly barcodeOpen = signal(false);
  protected readonly barcodeText = signal('');
  protected readonly barcodeBusy = signal(false);
  protected readonly barcodeError = signal<string | null>(null);

  /** Быстрые граммовки: чаще всего пишут 50, 100, 150 или 200. */
  protected readonly quickQuantities = [50, 100, 150, 200];

  /** Порции выбранного продукта и форма «своя порция». */
  protected readonly portions = signal<FoodPortion[]>([]);
  protected readonly portionFormOpen = signal(false);
  protected readonly portionName = signal('');
  protected readonly portionAmount = signal('');
  protected readonly portionBusy = signal(false);
  protected readonly portionError = signal<string | null>(null);

  /** Блок подсказок: избранное важнее истории, история важнее каталога. */
  protected readonly hints = computed(() =>
    this.favorites().length > 0 ? this.favorites() : this.suggestions(),
  );

  protected readonly hintsTitle = computed(() => {
    if (this.favorites().length > 0 || this.suggestionsFromHistory()) {
      return 'Часто выбираешь';
    }

    return 'С чего начать';
  });

  protected readonly draftTotal = computed(() =>
    this.draft().reduce((sum, item) => sum + this.kcalOf(item.option, item.quantity), 0),
  );

  private readonly queries = new Subject<string>();

  constructor() {
    // Продукт создали в отдельном окне - подставляем его сразу.
    effect(() => {
      const preset = this.preset();

      if (preset !== null) {
        this.pick(this.fromFood(preset));
      }
    });
  }

  ngOnInit(): void {
    this.diary.favorites().subscribe({
      next: (response) => this.favorites.set(response.items.map((item) => this.fromFavorite(item))),
      error: () => this.favorites.set([]),
    });

    // История дневника, а у нового аккаунта - базовый набор каталога.
    this.diary.suggestions().subscribe({
      next: (response) => {
        this.suggestions.set(response.items.map((food) => this.fromFood(food)));
        this.suggestionsFromHistory.set(response.fromHistory);
      },
      error: () => this.suggestions.set([]),
    });

    // Свои и публичные рецепты: избранные, а если их нет - просто последние.
    this.recipes.list({ scope: 'all' }).subscribe({
      next: (response) => {
        const favorite = response.items.filter((recipe) => recipe.isFavorite);
        const picks = favorite.length > 0 ? favorite : response.items;

        this.recipeTitle.set(favorite.length > 0 ? 'Избранные блюда' : 'Мои и общие');
        this.favoriteRecipes.set(picks.slice(0, 4).map((recipe) => this.fromRecipe(recipe)));
      },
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

  protected toggleBarcode(): void {
    this.barcodeOpen.update((open) => !open);
    this.barcodeError.set(null);
  }

  protected onBarcode(raw: string): void {
    this.barcodeText.set(barcodeDigits(raw));
    this.barcodeError.set(null);
  }

  /** Штрихкод: только цифры, верная длина и контрольная цифра, потом /foods/barcode. */
  protected lookupBarcode(): void {
    if (this.barcodeBusy()) {
      return;
    }

    const digits = this.barcodeText();

    if (!isBarcodeLengthValid(digits)) {
      this.barcodeError.set('В штрихкоде должно быть 8, 12, 13 или 14 цифр.');
      return;
    }

    if (!isBarcodeChecksumValid(digits)) {
      this.barcodeError.set('Штрихкод не прошел проверку контрольной цифры. Проверь цифры.');
      return;
    }

    this.barcodeBusy.set(true);
    this.barcodeError.set(null);

    this.diary.lookupBarcode(digits).subscribe({
      next: (food) => {
        this.barcodeBusy.set(false);
        this.barcodeText.set('');
        this.barcodeOpen.set(false);
        this.pick(this.fromFood(food));
      },
      error: (error: HttpErrorResponse) => {
        this.barcodeBusy.set(false);
        this.barcodeError.set(describeProblem(error));
      },
    });
  }

  protected pick(option: PickOption): void {
    this.selected.set(option);
    this.quantityText.set('100');
    this.results.set([]);
    this.searched.set(false);
    this.error.set(null);

    this.portions.set([]);
    this.portionFormOpen.set(false);
    this.portionError.set(null);

    if (option.kind === 'food') {
      this.loadPortions(option.id);
    }
  }

  protected clearSelection(): void {
    this.selected.set(null);
    this.portions.set([]);
    this.portionFormOpen.set(false);
  }

  /** Клик по порции подставляет её вес в количество. */
  protected usePortion(portion: FoodPortion): void {
    this.quantityText.set(this.formatAmount(portion.amount));
  }

  protected openPortionForm(): void {
    if (this.selected()?.kind !== 'food') {
      return;
    }

    this.portionName.set('');
    this.portionAmount.set(this.quantityText());
    this.portionError.set(null);
    this.portionFormOpen.set(true);
  }

  protected cancelPortionForm(): void {
    this.portionFormOpen.set(false);
  }

  protected onPortionName(raw: string): void {
    this.portionName.set(raw);
  }

  protected onPortionAmount(raw: string): void {
    this.portionAmount.set(raw);
  }

  /** Своя порция: имя и вес в базовой единице продукта. */
  protected savePortion(): void {
    const option = this.selected();

    if (option === null || option.kind !== 'food' || this.portionBusy()) {
      return;
    }

    const name = this.portionName().trim();
    const amount = parseDecimal(this.portionAmount());

    if (name.length < 2) {
      this.portionError.set('Название порции - хотя бы 2 символа.');
      return;
    }

    if (amount === null || amount < 0.1 || amount > 5000) {
      this.portionError.set('В порции должно быть от 0,1 до 5000 граммов или миллилитров.');
      return;
    }

    this.portionBusy.set(true);
    this.portionError.set(null);

    this.diary.addPortion(option.id, name, amount).subscribe({
      next: (portion) => {
        this.portionBusy.set(false);
        this.portionFormOpen.set(false);
        this.loadPortions(option.id);
        this.usePortion(portion);
      },
      error: (error: HttpErrorResponse) => {
        this.portionBusy.set(false);
        this.portionError.set(describeProblem(error));
      },
    });
  }

  protected removePortion(portion: FoodPortion, event: Event): void {
    event.stopPropagation();

    const option = this.selected();

    if (option === null) {
      return;
    }

    this.diary.deletePortion(option.id, portion.id).subscribe({
      next: () => this.portions.update((items) => items.filter((item) => item.id !== portion.id)),
      error: () => undefined,
    });
  }

  private loadPortions(foodId: string): void {
    this.diary.portions(foodId).subscribe({
      next: (response) => this.portions.set(response.items),
      error: () => this.portions.set([]),
    });
  }

  private formatAmount(value: number): string {
    return String(Number(value.toFixed(1))).replace('.', ',');
  }

  protected portionLabel(portion: FoodPortion): string {
    return `${portion.name} · ${this.formatAmount(portion.amount)} ${this.unitLabel()}`;
  }

  /** КБЖУ выбранной позиции для набранного количества. */
  protected quantityKcal(): number {
    return this.kcalOf(this.selected(), parseDecimal(this.quantityText()) ?? 0);
  }

  protected onQuantity(raw: string): void {
    this.quantityText.set(raw);
  }

  protected setQuantity(value: number): void {
    this.quantityText.set(String(value));
  }

  protected unitLabel(): string {
    return this.selected()?.unit === 'Milliliter' ? 'мл' : 'г';
  }

  protected formatKcal(value: number): string {
    return Math.round(value).toLocaleString('ru-RU');
  }

  protected requestCreate(): void {
    this.createRequested.emit();
  }

  /** «В список»: позиция уходит в правую таблицу, в дневник пока не пишем. */
  protected addToDraft(): void {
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

    this.draft.update((items) => [...items, { option, quantity }]);
    this.selected.set(null);
    this.query.set('');
    this.results.set([]);
    this.searched.set(false);
    this.quantityText.set('100');
    this.error.set(null);
  }

  protected removeDraft(index: number): void {
    this.draft.update((items) => items.filter((_, itemIndex) => itemIndex !== index));
  }

  protected draftKcal(item: DraftItem): number {
    return this.kcalOf(item.option, item.quantity);
  }

  protected unitOf(option: PickOption): string {
    return option.unit === 'Milliliter' ? 'мл' : 'г';
  }

  protected formatQuantity(value: number): string {
    return String(Number(value.toFixed(1))).replace('.', ',');
  }

  /** «Записать в дневник»: отправляем все собранные позиции разом. */
  protected saveDraft(): void {
    const items = this.draft();

    if (items.length === 0) {
      return;
    }

    this.busy.set(true);
    this.error.set(null);

    const requests: Observable<unknown>[] = items.map((item) =>
      item.option.kind === 'recipe'
        ? this.recipes.addToDiary(item.option.id, item.quantity, this.meal(), this.date())
        : this.diary.add({ meal: this.meal(), foodId: item.option.id, quantity: item.quantity, date: this.date() }),
    );

    forkJoin(requests).subscribe({
      next: () => {
        this.busy.set(false);
        this.draft.set([]);
        this.added.emit();
      },
      error: (error: HttpErrorResponse) => {
        this.busy.set(false);
        this.error.set(describeProblem(error));
      },
    });
  }

  private kcalOf(option: PickOption | null, quantity: number): number {
    return option === null ? 0 : Math.round((option.kcalPer100g * quantity) / 100);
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
