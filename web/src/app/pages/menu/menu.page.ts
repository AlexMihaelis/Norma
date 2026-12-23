import { HttpErrorResponse } from '@angular/common/http';
import { Component, OnInit, computed, inject, signal } from '@angular/core';
import { ActivatedRoute, RouterLink } from '@angular/router';
import {
  MenuAllergen,
  MenuDay,
  MenuFixItem,
  MenuMeal,
  MenuMealEntry,
  MenuProgress,
  MenuResponse,
  Plan,
  SavedMenu,
  SavedMenuSummary,
  menuMealTitles,
} from '../../core/api.models';
import { parseDecimal } from '../../core/number';
import { describeProblem } from '../../core/problem';
import { PlanService } from '../../core/plan.service';
import { MenuEditorComponent } from './menu-editor.component';
import { MenuFixMealPayload, MenuService } from './menu.service';

/** Черновик граммовки в окне фиксации. */
interface FixItemDraft {
  sourceId: string;
  name: string;
  grams: string;
  unit: string;
}

/** Один прием в окне фиксации: у дня их несколько, у приема - один. */
interface FixSection {
  meal: MenuMeal;
  title: string;
  items: FixItemDraft[];
}

type FixMode = 'meal' | 'day';

interface MealGroup {
  meal: MenuMeal;
  dishes: MenuMealEntry[];
}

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
  private readonly route = inject(ActivatedRoute);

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

  /** Приемы, которые человек ест: остальные генератор пропускает. */
  protected readonly selectedMeals = signal<MenuMeal[]>([
    'Breakfast',
    'MorningSnack',
    'Lunch',
    'AfternoonSnack',
    'Dinner',
    'EveningSnack',
  ]);

  protected readonly days = signal(1);

  protected readonly menu = signal<MenuResponse | null>(null);
  protected readonly busy = signal(false);
  protected readonly error = signal<string | null>(null);

  /** Seed последней сборки: с ним день и неделя начинаются с одного меню. */
  private seed = 0;
  protected readonly customOpen = signal(false);
  protected readonly customMode = signal(false);

  /** Сохранённый снимок текущего меню: прогресс и фиксация работают только с ним. */
  protected readonly saved = signal<SavedMenu | null>(null);
  protected readonly savedBusy = signal(false);
  protected readonly saveNotice = signal<string | null>(null);

  /**
   * Прогресс по меню, которого ещё нет в истории: первый день - сегодня. Нужен,
   * чтобы шкала была видна сразу после сборки, а не только после «Сохранить».
   */
  private readonly previewProgress = signal<MenuProgress | null>(null);

  /** Не удалось посчитать прогресс: шкала остается, но не врёт нулем. */
  private readonly previewProgressFailed = signal(false);

  /** Что показать в шкале: у сохранённого меню прогресс с сервера приходит вместе с ним. */
  protected readonly progress = computed(() => this.saved()?.progress ?? this.previewProgress());

  /** Подпись процента: пока считаем - 0%, при ошибке - прочерк. */
  protected readonly progressLabel = computed(() => {
    const value = this.progress()?.percent;

    if (value !== undefined) {
      return `${value}%`;
    }

    return this.previewProgressFailed() ? '—' : '0%';
  });

  /** Подсказка у шкалы: счет совпадений и оговорка про граммовки. */
  protected readonly progressHint = computed(() => {
    const progress = this.progress();
    const matches = progress
      ? `Совпадений с дневником: ${progress.matchedItems} из ${progress.totalItems}.`
      : this.previewProgressFailed()
        ? 'Не удалось посчитать прогресс по дневнику.'
        : 'Совпадения с дневником ещё считаются.';
    const grams = 'Могут быть небольшие расхождения в граммовках.';
    const unsaved = this.saved()
      ? ''
      : ' Меню пока не сохранено в историю, поэтому прогресс считается от сегодняшнего дня.';

    return `${matches} ${grams}${unsaved}`;
  });

  /** Подсказка открыта кликом: на телефоне наведения нет. */
  protected readonly progressHintOpen = signal(false);

  /** Меню открыто из истории/по ссылке у пользователя без профиля: пересборка недоступна. */
  protected readonly previewOnly = signal(false);

  protected readonly historyOpen = signal(false);
  protected readonly historyLoading = signal(false);
  protected readonly history = signal<SavedMenuSummary[]>([]);

  /** Окно фиксации: прием или целый день, блюда и граммовки можно поправить. */
  protected readonly fixOpen = signal(false);
  protected readonly fixMode = signal<FixMode>('meal');
  protected readonly fixDay = signal(1);
  protected readonly fixMeal = signal<MenuMeal>('Breakfast');
  protected readonly fixSections = signal<FixSection[]>([]);
  protected readonly fixBusy = signal(false);
  protected readonly fixError = signal<string | null>(null);

  /** Заголовок окна: «Завтрак · 22 дек.» или «День 1 · 22 дек.». */
  protected readonly fixTitle = computed(() => {
    const date = this.dayDateLabel(this.fixDay());
    const suffix = date ? ` · ${date}` : '';

    return this.fixMode() === 'day'
      ? `День ${this.fixDay()}${suffix}`
      : `${this.mealTitle(this.fixMeal())}${suffix}`;
  });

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

        const menuId = this.route.snapshot.queryParamMap.get('menu');

        if (menuId) {
          this.loadSaved(menuId);
        } else {
          this.generate();
        }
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
    // Тот же seed: первый день недели и дневное меню остаются одним и тем же.
    this.generate(false);
  }

  protected toggleAllergen(code: string): void {
    this.selectedAllergens.update((current) =>
      current.includes(code) ? current.filter((item) => item !== code) : [...current, code],
    );
  }

  protected isAllergenSelected(code: string): boolean {
    return this.selectedAllergens().includes(code);
  }

  protected toggleMeal(meal: MenuMeal): void {
    this.selectedMeals.update((current) =>
      current.includes(meal)
        ? current.filter((item) => item !== meal)
        : [...current, meal],
    );
  }

  protected isMealSelected(meal: MenuMeal): boolean {
    return this.selectedMeals().includes(meal);
  }

  protected toggleProgressHint(): void {
    this.progressHintOpen.update((open) => !open);
  }

  protected closeProgressHint(): void {
    this.progressHintOpen.set(false);
  }

  /**
   * Собирает меню. `regenerate` = true для кнопки «Пересобрать»: новый seed даст
   * другой вариант. Переключение «День/Неделя» идет с тем же seed, поэтому
   * первый день не меняется.
   */
  protected generate(regenerate = true): void {
    if (this.busy() || this.plan() === null) {
      return;
    }

    if (regenerate || this.seed === 0) {
      this.seed = this.nextSeed();
    }

    this.customMode.set(false);
    this.busy.set(true);
    this.error.set(null);
    this.previewOnly.set(false);
    this.saved.set(null);
    this.previewProgress.set(null);
    this.previewProgressFailed.set(false);
    this.saveNotice.set(null);

    this.menus.generate(this.days(), this.selectedAllergens(), this.selectedMeals(), this.seed).subscribe({
      next: (menu) => {
        this.busy.set(false);
        this.menu.set(menu);
        this.saved.set(null);
        this.refreshProgress(menu.days);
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
    this.previewOnly.set(false);
    this.menu.set(menu);
    this.saved.set(null);
    this.previewProgress.set(null);
    this.previewProgressFailed.set(false);
    this.saveNotice.set(null);
    this.refreshProgress(menu.days);
  }

  /** Считает прогресс для меню, которого ещё нет в истории: шкала видна сразу. */
  private refreshProgress(days: MenuDay[]): void {
    this.menus.progress(days).subscribe({
      next: (progress) => {
        this.previewProgressFailed.set(false);
        this.previewProgress.set(progress);
      },
      error: () => {
        this.previewProgressFailed.set(true);
        this.previewProgress.set(null);
      },
    });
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
  protected groups(day: MenuDay): MealGroup[] {
    return this.mealOrder
      .map((meal) => {
        const dishes = day.meals.filter((item) => item.meal === meal);

        return { meal, dishes };
      })
      .filter((group) => group.dishes.length > 0);
  }

  /** Сохраняет текущее меню в историю; после этого работает прогресс. */
  protected saveMenu(): void {
    if (this.saved() || !this.menu()) {
      return;
    }

    this.withSaved(() => this.saveNotice.set('Меню сохранено в историю.'));
  }

  /** Ссылка на меню: меню сохраняется, если его еще нет в истории. */
  protected shareMenu(): void {
    if (!this.menu()) {
      return;
    }

    this.withSaved((saved) => {
      this.menus.shareSaved(saved.id).subscribe({
        next: (response) => {
          const url = `${location.origin}/shared/menu/${response.token}`;

          this.applySaved({ ...saved, hasShareLink: true });
          this.copyShareLink(url);
        },
        error: (error: HttpErrorResponse) => this.error.set(describeProblem(error)),
      });
    });
  }

  protected openHistory(): void {
    this.historyOpen.set(true);
    this.historyLoading.set(true);

    this.menus.history().subscribe({
      next: (response) => {
        this.history.set(response.items);
        this.historyLoading.set(false);
      },
      error: (error: HttpErrorResponse) => {
        this.historyLoading.set(false);
        this.error.set(describeProblem(error));
      },
    });
  }

  protected closeHistory(): void {
    this.historyOpen.set(false);
  }

  protected loadHistoryItem(item: SavedMenuSummary): void {
    this.historyOpen.set(false);
    this.loadSaved(item.id);
  }

  /** Открывает сохранённое меню: из истории или по ссылке «menu=...». */
  protected loadSaved(id: string): void {
    this.savedBusy.set(true);
    this.error.set(null);

    this.menus.saved(id).subscribe({
      next: (saved) => {
        this.savedBusy.set(false);

        // Получатель может быть без профиля: меню все равно должно открыться,
        // просто без цели и кнопки «Пересобрать».
        if (this.plan() === null) {
          this.previewOnly.set(true);
          this.needsSetup.set(false);
          this.planError.set(null);
          this.plan.set(this.previewPlan(saved));
        } else {
          this.previewOnly.set(false);
        }

        this.applySaved(saved);
      },
      error: (error: HttpErrorResponse) => {
        this.savedBusy.set(false);
        this.error.set(describeProblem(error));
      },
    });
  }

  protected mealFixed(dayNumber: number, meal: MenuMeal): boolean {
    return (
      this.saved()?.progress.meals.find(
        (item) => item.dayNumber === dayNumber && item.meal === meal,
      )?.fixed ?? false
    );
  }

  /** Открывает окно фиксации всего дня: все приемы и блюда с граммовками. */
  protected fixWholeDay(day: MenuDay): void {
    if (this.savedBusy()) {
      return;
    }

    this.withSaved(() => {
      this.fixMode.set('day');
      this.fixDay.set(day.dayNumber);
      this.fixMeal.set('Breakfast');
      this.fixSections.set(this.groups(day).map((group) => this.fixSection(group)));
      this.fixError.set(null);
      this.fixOpen.set(true);
    });
  }

  /** Открывает окно фиксации приема: название приема и его блюда. */
  protected startFix(day: MenuDay, group: MealGroup): void {
    this.withSaved(() => {
      this.fixMode.set('meal');
      this.fixDay.set(day.dayNumber);
      this.fixMeal.set(group.meal);
      this.fixSections.set([this.fixSection(group)]);
      this.fixError.set(null);
      this.fixOpen.set(true);
    });
  }

  private fixSection(group: MealGroup): FixSection {
    return {
      meal: group.meal,
      title: this.mealTitle(group.meal),
      items: group.dishes.map((dish) => ({
        sourceId: dish.recipeId,
        name: dish.recipeName,
        grams: String(Math.round(dish.grams)),
        unit: dish.unit,
      })),
    };
  }

  protected closeFix(): void {
    this.fixOpen.set(false);
  }

  protected onFixGram(sectionIndex: number, itemIndex: number, raw: string): void {
    this.fixSections.update((sections) =>
      sections.map((section, position) =>
        position === sectionIndex
          ? {
              ...section,
              items: section.items.map((item, itemPosition) =>
                itemPosition === itemIndex ? { ...item, grams: raw } : item,
              ),
            }
          : section,
      ),
    );
  }

  protected submitFix(): void {
    const saved = this.saved();

    if (!saved || this.fixBusy()) {
      return;
    }

    const meals: MenuFixMealPayload[] = [];

    for (const section of this.fixSections()) {
      const items: MenuFixItem[] = [];

      for (const item of section.items) {
        const grams = parseDecimal(item.grams);

        if (grams === null || grams < 1 || grams > 5000) {
          this.fixError.set(`Граммовка должна быть от 1 до 5000: ${item.name}.`);
          return;
        }

        items.push({ sourceId: item.sourceId, grams });
      }

      if (items.length === 0) {
        this.fixError.set(`В приеме «${section.title}» нет блюд.`);
        return;
      }

      meals.push({ meal: section.meal, items });
    }

    if (meals.length === 0) {
      this.fixError.set('В дне нет блюд - фиксировать нечего.');
      return;
    }

    const mode = this.fixMode();
    const dayNumber = this.fixDay();
    const meal = this.fixMeal();
    const request =
      mode === 'day'
        ? this.menus.fixDay(saved.id, dayNumber, meals)
        : this.menus.fixMeal(saved.id, dayNumber, meal, meals[0].items);

    this.fixBusy.set(true);
    this.fixError.set(null);

    request.subscribe({
      next: (updated) => {
        this.fixBusy.set(false);
        this.fixOpen.set(false);
        this.applySaved(updated);
        this.saveNotice.set(
          mode === 'day'
            ? `Рацион дня ${dayNumber} записан в Питание - прогресс обновился.`
            : 'Прием зафиксирован в дневнике - прогресс обновился.',
        );
      },
      error: (error: HttpErrorResponse) => {
        this.fixBusy.set(false);
        this.fixError.set(describeProblem(error));
      },
    });
  }

  /** Подпись даты дня меню: «22.12». */
  protected dayDateLabel(dayNumber: number): string | null {
    const saved = this.saved();

    if (!saved) {
      return null;
    }

    const date = new Date(`${saved.startDate}T00:00:00`);
    date.setDate(date.getDate() + dayNumber - 1);

    return date.toLocaleDateString('ru-RU', { day: 'numeric', month: 'short' });
  }

  /** Короткая дата в истории: «22 дек.». */
  protected dateLabel(value: string): string {
    return new Date(`${value}T00:00:00`).toLocaleDateString('ru-RU', {
      day: 'numeric',
      month: 'short',
    });
  }

  private withSaved(action: (saved: SavedMenu) => void): void {
    const existing = this.saved();

    if (existing) {
      action(existing);
      return;
    }

    const current = this.menu();

    if (!current) {
      return;
    }

    this.savedBusy.set(true);
    this.error.set(null);

    this.menus.save(current).subscribe({
      next: (saved) => {
        this.savedBusy.set(false);
        this.applySaved(saved);
        action(saved);
      },
      error: (error: HttpErrorResponse) => {
        this.savedBusy.set(false);
        this.error.set(describeProblem(error));
      },
    });
  }

  private applySaved(saved: SavedMenu): void {
    const current = this.menu();
    const next = this.menuFromSaved(saved);

    // Только что сохранённое меню уже посчитало список покупок и вердикт -
    // не теряем их, когда заменяем меню снимком.
    if (
      current &&
      current.days.length === saved.days.length &&
      current.days.every(
        (day, index) =>
          day.kcal === saved.days[index].kcal && day.meals.length === saved.days[index].meals.length,
      )
    ) {
      next.shoppingList = current.shoppingList;
      next.distinctRecipes = current.distinctRecipes;
      next.varietyTarget = current.varietyTarget;
      next.fitsCorridor = current.fitsCorridor;
      next.meetsVariety = current.meetsVariety;
      next.message = current.message;
    }

    this.saved.set(saved);
    this.menu.set(next);
    this.customMode.set(false);
    this.days.set(saved.daysCount);
  }

  /** Восстанавливает форму ответа из снимка: карточки и прогресс знают только дни. */
  private menuFromSaved(saved: SavedMenu): MenuResponse {
    const days = saved.days;
    const average = (pick: (day: MenuDay) => number) =>
      days.length === 0 ? 0 : Math.round(days.reduce((sum, day) => sum + pick(day), 0) / days.length);

    return {
      fitsCorridor: true,
      meetsVariety: true,
      message: null,
      days,
      shoppingList: [],
      averageKcal: average((day) => day.kcal),
      averageProteinG: average((day) => day.proteinG),
      averageFatG: average((day) => day.fatG),
      averageCarbsG: average((day) => day.carbsG),
      distinctRecipes: 0,
      varietyTarget: 0,
    };
  }

  /** Цель-заглушка, чтобы экран меню открылся без профиля. */
  private previewPlan(saved: SavedMenu): Plan {
    const menu = this.menuFromSaved(saved);

    return {
      bmr: 0,
      tdee: 0,
      targetKcal: menu.averageKcal,
      paceAchievable: true,
      belowBmr: false,
      macros: {
        proteinG: menu.averageProteinG,
        fatG: menu.averageFatG,
        carbsG: menu.averageCarbsG,
      },
    };
  }

  private copyShareLink(url: string): void {
    if (!navigator.clipboard) {
      this.saveNotice.set(`Скопируй ссылку вручную: ${url}`);
      return;
    }

    navigator.clipboard
      .writeText(url)
      .then(() => this.saveNotice.set(`Ссылка на меню скопирована: ${url}`))
      .catch(() => this.saveNotice.set(`Скопируй ссылку вручную: ${url}`));
  }
}
