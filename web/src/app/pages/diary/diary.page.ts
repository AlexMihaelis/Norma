import { HttpErrorResponse } from '@angular/common/http';
import { Component, HostListener, OnInit, computed, inject, signal } from '@angular/core';
import { RouterLink, ActivatedRoute, Router } from '@angular/router';
import { DiaryDay, DiaryMeal, DiaryTotals, FoodSummary, MealKind, Plan, StatsDay, mealTitles } from '../../core/api.models';
import { toLocalIso } from '../../core/date';
import { describeProblem } from '../../core/problem';
import { PlanService } from '../../core/plan.service';
import { NutritionRingComponent } from '../../ui/nutrition-ring/nutrition-ring.component';
import { StatsService } from '../stats/stats.service';
import { AddEntryComponent } from './add-entry.component';
import { CreateFoodComponent } from './create-food.component';
import { DiaryService } from './diary.service';

interface CalendarDay {
  iso: string;
  number: number;
  inMonth: boolean;
  isToday: boolean;
  isSelected: boolean;
  isFuture: boolean;
}

/** День недели в полосе калорий: сколько съедено и выбран ли он сейчас. */
interface WeekDay {
  iso: string;
  label: string;
  kcal: number;
  isSelected: boolean;
  isToday: boolean;
  isFuture: boolean;
}

/**
 * Экран дня: кольцо КБЖУ, шесть приемов и стрелки по датам. День и цель
 * грузятся независимо: без профиля и веса цель не посчитать, но дневник
 * должен открываться.
 */
@Component({
  selector: 'app-diary-page',
  imports: [AddEntryComponent, CreateFoodComponent, RouterLink, NutritionRingComponent],
  templateUrl: './diary.page.html',
  styleUrl: './diary.page.scss',
})
export class DiaryPage implements OnInit {
  private readonly diary = inject(DiaryService);
  private readonly stats = inject(StatsService);
  private readonly plans = inject(PlanService);
  private readonly route = inject(ActivatedRoute);
  private readonly router = inject(Router);

  protected readonly day = signal<DiaryDay | null>(null);
  protected readonly plan = signal<Plan | null>(null);
  protected readonly error = signal<string | null>(null);
  protected readonly planError = signal<string | null>(null);
  protected readonly needsSetup = signal(false);

  /** Какой прием сейчас пополняем: null - окно добавления закрыто. */
  protected readonly addMeal = signal<MealKind | null>(null);

  /** Окно «Свой продукт» поверх окна приема и созданный продукт для подстановки. */
  protected readonly createFoodOpen = signal(false);
  protected readonly createdFood = signal<FoodSummary | null>(null);

  /** «Повторить день»: подтверждение в модалке, итог показываем строкой под шапкой. */
  protected readonly repeatOpen = signal(false);
  protected readonly repeatBusy = signal(false);
  protected readonly repeatError = signal<string | null>(null);
  protected readonly repeatNotice = signal<string | null>(null);

  protected readonly previousLabel = computed(() => {
    const date = new Date(this.selected());
    date.setDate(date.getDate() - 1);

    return this.formatDateLabel(date);
  });

  /** Раскрытые приемы: по умолчанию раскрыты те, где уже что-то есть. */
  protected readonly mealOpen = signal<Partial<Record<MealKind, boolean>>>({});

  protected readonly titles = mealTitles;

  /** Дни текущей недели из статистики: по ним рисуется полоса калорий. */
  protected readonly weekStats = signal<StatsDay[]>([]);

  /** Выбранная дата: из ?date=, иначе сегодня; стрелки ходят в прошлое. */
  protected readonly selected = signal<Date>(this.initialDate());
  protected readonly dateIso = computed(() => toLocalIso(this.selected()));
  protected readonly dateLabel = computed(() => this.formatDateLabel(this.selected()));
  protected readonly isToday = computed(() => this.dateIso() === toLocalIso(this.startOfToday()));

  /** Верхняя граница календаря: будущие дни выбирать незачем. */
  protected readonly maxDateIso = toLocalIso(this.startOfToday());

  /** Календарь: открыт/закрыт и какой месяц показан. */
  protected readonly calendarOpen = signal(false);
  protected readonly viewMonth = signal<Date>(this.firstOfMonth(this.startOfToday()));

  protected readonly monthLabel = computed(() => {
    const date = this.viewMonth();
    const month = date.toLocaleDateString('ru-RU', { month: 'long' });

    return `${month.charAt(0).toUpperCase()}${month.slice(1)} ${date.getFullYear()}`;
  });

  protected readonly isCurrentMonth = computed(
    () => this.viewMonth().getTime() >= this.firstOfMonth(this.startOfToday()).getTime(),
  );

  /** Сетка 6 недель с понедельника, чтобы месяцы не прыгали по высоте. */
  protected readonly calendarDays = computed<CalendarDay[]>(() => {
    const first = this.viewMonth();
    const offset = (first.getDay() + 6) % 7;
    const start = new Date(first);

    start.setDate(start.getDate() - offset);

    const todayIso = toLocalIso(this.startOfToday());
    const selectedIso = this.dateIso();
    const days: CalendarDay[] = [];

    for (let index = 0; index < 42; index += 1) {
      const date = new Date(start);
      date.setDate(start.getDate() + index);

      const iso = toLocalIso(date);

      days.push({
        iso,
        number: date.getDate(),
        inMonth: date.getMonth() === first.getMonth(),
        isToday: iso === todayIso,
        isSelected: iso === selectedIso,
        isFuture: iso > todayIso,
      });
    }

    return days;
  });

  protected readonly eaten = computed(() => this.day()?.totals.kcal ?? 0);

  /** Съеденное за день целиком: из этих граммов собирается кольцо БЖУ. */
  protected readonly totals = computed<DiaryTotals>(
    () => this.day()?.totals ?? { kcal: 0, protein: 0, fat: 0, carbs: 0 },
  );

  protected readonly remainingKcal = computed(() => {
    const target = this.plan()?.targetKcal;

    return target === null || target === undefined ? null : Math.round(target - this.eaten());
  });

  protected readonly remainingMacros = computed(() => {
    const macros = this.plan()?.macros;
    const totals = this.day()?.totals;

    if (!macros || !totals) {
      return null;
    }

    return {
      protein: Math.max(0, Math.round(macros.proteinG - totals.protein)),
      fat: Math.max(0, Math.round(macros.fatG - totals.fat)),
      carbs: Math.max(0, Math.round(macros.carbsG - totals.carbs)),
    };
  });

  /** Дни недели выбранного дня: понедельник - воскресенье. */
  protected readonly weekDays = computed<WeekDay[]>(() => {
    const monday = this.mondayOf(this.selected());
    const byDate = new Map(this.weekStats().map((day) => [day.date, day]));
    const todayIso = toLocalIso(this.startOfToday());
    const selectedIso = this.dateIso();
    const labels = ['Пн', 'Вт', 'Ср', 'Чт', 'Пт', 'Сб', 'Вс'];

    return labels.map((label, index) => {
      const date = new Date(monday);
      date.setDate(monday.getDate() + index);
      const iso = toLocalIso(date);

      return {
        iso,
        label,
        kcal: Math.round(byDate.get(iso)?.kcal ?? 0),
        isSelected: iso === selectedIso,
        isToday: iso === todayIso,
        isFuture: iso > todayIso,
      };
    });
  });

  protected readonly weekTarget = computed(() => this.plan()?.targetKcal ?? null);

  /** Верхняя граница полосы: цель или самый калорийный день недели. */
  protected readonly weekMax = computed(() => {
    const values = this.weekDays().map((day) => day.kcal);

    return Math.max(1, this.weekTarget() ?? 0, ...values);
  });

  ngOnInit(): void {
    this.load();
  }

  protected load(): void {
    this.error.set(null);

    this.diary.day(this.dateIso()).subscribe({
      next: (day) => this.day.set(day),
      error: (error: HttpErrorResponse) => this.error.set(describeProblem(error)),
    });

    this.plans.load().subscribe((result) => {
      if (result.status === 'ready') {
        this.plan.set(result.plan);
        this.planError.set(null);
        this.needsSetup.set(false);
      } else if (result.status === 'setup') {
        // Профиль или вес не заполнены - сервер бы ответил 400 и написал бы
        // это в консоль браузера, но пользователю полезнее ссылка на профиль.
        this.plan.set(null);
        this.needsSetup.set(true);
        this.planError.set('Цель не рассчитана: заполни профиль и запиши вес.');
      } else {
        this.plan.set(null);
        this.needsSetup.set(false);
        this.planError.set(describeProblem(result.error));
      }
    });

    this.loadWeek();
  }

  /** Неделя вокруг выбранного дня: сегодняшний и будущие дни не запрашиваем. */
  private loadWeek(): void {
    const monday = this.mondayOf(this.selected());
    const sunday = new Date(monday);
    sunday.setDate(monday.getDate() + 6);

    const todayIso = toLocalIso(this.startOfToday());
    const from = toLocalIso(monday);
    const sundayIso = toLocalIso(sunday);
    const to = sundayIso > todayIso ? todayIso : sundayIso;

    this.stats.get(from, to).subscribe({
      next: (stats) => this.weekStats.set(stats.days),
      error: () => this.weekStats.set([]),
    });
  }

  protected previousDay(): void {
    const date = new Date(this.selected());
    date.setDate(date.getDate() - 1);
    this.selectDate(date);
  }

  /** Клик по дате открывает календарь: за неделю-две так быстрее, чем стрелками. */
  protected toggleCalendar(event: MouseEvent): void {
    event.stopPropagation();
    this.viewMonth.set(this.firstOfMonth(this.selected()));
    this.calendarOpen.update((open) => !open);
  }

  @HostListener('document:click')
  protected closeCalendar(): void {
    this.calendarOpen.set(false);
  }

  @HostListener('document:keydown.escape')
  protected closeOnEscape(): void {
    this.calendarOpen.set(false);

    if (this.createFoodOpen()) {
      this.closeCreateFood();
      return;
    }

    if (this.addMeal() !== null) {
      this.closeAdd();
    }
  }

  protected previousMonth(): void {
    const date = new Date(this.viewMonth());
    date.setMonth(date.getMonth() - 1);
    this.viewMonth.set(date);
  }

  protected nextMonth(): void {
    if (this.isCurrentMonth()) {
      return;
    }

    const date = new Date(this.viewMonth());
    date.setMonth(date.getMonth() + 1);
    this.viewMonth.set(date);
  }

  protected pickDay(day: CalendarDay, event: MouseEvent): void {
    event.stopPropagation();

    if (day.isFuture) {
      return;
    }

    const [year, month, date] = day.iso.split('-').map(Number);

    this.selectDate(new Date(year, month - 1, date));
    this.calendarOpen.set(false);
  }

  protected pickToday(event: MouseEvent): void {
    event.stopPropagation();
    this.selectDate(this.startOfToday());
    this.calendarOpen.set(false);
  }

  protected nextDay(): void {
    if (this.isToday()) {
      return;
    }

    const date = new Date(this.selected());
    date.setDate(date.getDate() + 1);
    this.selectDate(date);
  }

  protected today(): void {
    this.selectDate(this.startOfToday());
  }

  protected openAdd(kind: MealKind): void {
    this.createdFood.set(null);
    this.addMeal.set(kind);
  }

  protected closeAdd(): void {
    this.addMeal.set(null);
    this.createFoodOpen.set(false);
  }

  protected openRepeat(): void {
    this.repeatError.set(null);
    this.repeatOpen.set(true);
  }

  protected closeRepeat(): void {
    this.repeatOpen.set(false);
  }

  /** Копируем позиции предыдущего дня в выбранный: API уже умеет, нужен только UI. */
  protected confirmRepeat(): void {
    if (this.repeatBusy()) {
      return;
    }

    const target = this.dateIso();
    const source = new Date(this.selected());
    source.setDate(source.getDate() - 1);

    this.repeatBusy.set(true);
    this.repeatError.set(null);

    this.diary.repeat(toLocalIso(source), target).subscribe({
      next: (result) => {
        this.repeatBusy.set(false);
        this.repeatOpen.set(false);
        this.day.set(result);
        this.loadWeek();

        const notice =
          result.copiedCount === 0
            ? result.hint ?? 'В предыдущем дне нечего повторять.'
            : `Скопировано позиций: ${result.copiedCount}.`;

        this.repeatNotice.set(notice);
        setTimeout(() => this.repeatNotice.set(null), 5000);
      },
      error: (error: HttpErrorResponse) => {
        this.repeatBusy.set(false);
        this.repeatError.set(describeProblem(error));
      },
    });
  }

  protected openCreateFood(): void {
    this.createFoodOpen.set(true);
  }

  protected closeCreateFood(): void {
    this.createFoodOpen.set(false);
  }

  /** Продукт создан: закрываем форму, окно приема подставит его само. */
  protected onFoodCreated(food: FoodSummary): void {
    this.createFoodOpen.set(false);
    this.createdFood.set(food);
  }

  /** Прием раскрыт? Явный выбор пользователя важнее значения по умолчанию. */
  protected isMealOpen(meal: DiaryMeal): boolean {
    const explicit = this.mealOpen()[meal.kind];

    return explicit ?? meal.items.length > 0;
  }

  protected toggleMeal(kind: MealKind): void {
    const meal = this.day()?.meals.find((item) => item.kind === kind);
    const current = meal === undefined ? false : (this.mealOpen()[kind] ?? meal.items.length > 0);

    this.mealOpen.update((state) => ({ ...state, [kind]: !current }));
  }

  /** Позиция добавлена: закрываем окно, разворачиваем прием и перечитываем день. */
  protected onAddedEntry(): void {
    const kind = this.addMeal();

    if (kind !== null) {
      this.mealOpen.update((state) => ({ ...state, [kind]: true }));
    }

    this.addMeal.set(null);
    this.load();
  }

  /** Клик по дню в полосе недели: переходим на этот день и показываем его. */
  protected pickWeekDay(day: WeekDay): void {
    if (day.isFuture) {
      return;
    }

    const [year, month, date] = day.iso.split('-').map(Number);

    this.selectDate(new Date(year, month - 1, date));
  }

  protected barHeight(day: WeekDay): number {
    return Math.round((day.kcal / this.weekMax()) * 100);
  }

  protected targetLineTop(): number {
    const target = this.weekTarget();

    return target === null ? 0 : Math.round((target / this.weekMax()) * 100);
  }

  protected remove(entryId: string): void {
    this.diary.remove(entryId).subscribe({
      next: () => this.load(),
      error: (error: HttpErrorResponse) => this.error.set(describeProblem(error)),
    });
  }

  protected unitLabel(unit: 'Gram' | 'Milliliter'): string {
    return unit === 'Milliliter' ? 'мл' : 'г';
  }

  protected formatNumber(value: number | null | undefined): string {
    return value === null || value === undefined ? '—' : value.toLocaleString('ru-RU');
  }

  /** Круглые граммы и килокалории для строк приема. */
  protected round(value: number | null | undefined): string {
    return value === null || value === undefined ? '—' : Math.round(value).toLocaleString('ru-RU');
  }

  /** «Среда, 25 ноября»: день недели в макете с большой буквы. */
  private formatDateLabel(date: Date): string {
    const weekday = date.toLocaleDateString('ru-RU', { weekday: 'long' });
    const rest = date.toLocaleDateString('ru-RU', { day: 'numeric', month: 'long' });

    return `${weekday.charAt(0).toUpperCase()}${weekday.slice(1)}, ${rest}`;
  }

  /**
   * Дата из адреса: `?date=2026-12-10` открывает этот день, чтобы ссылкой
   * можно было поделиться или вернуться на него из другого экрана. Будущие
   * даты и мусор игнорируются - откроется сегодня.
   */
  private initialDate(): Date {
    const today = this.startOfToday();
    const raw = this.route.snapshot.queryParamMap.get('date');

    if (raw === null) {
      return today;
    }

    const match = /^(\d{4})-(\d{2})-(\d{2})$/.exec(raw);

    if (match === null) {
      return today;
    }

    const year = Number(match[1]);
    const month = Number(match[2]);
    const day = Number(match[3]);
    const date = new Date(year, month - 1, day);

    if (
      date.getFullYear() !== year ||
      date.getMonth() !== month - 1 ||
      date.getDate() !== day ||
      date.getTime() > today.getTime()
    ) {
      return today;
    }

    return date;
  }

  /** Единая точка смены дня: обновляем сигнал, адрес и перечитываем день. */
  private selectDate(date: Date): void {
    this.selected.set(date);
    this.syncUrl();
    this.load();
  }

  /** Сегодняшний день адрес не утяжеляет; выбранное прошлое попадает в ?date=. */
  private syncUrl(): void {
    const iso = this.dateIso();
    const isToday = iso === toLocalIso(this.startOfToday());

    void this.router.navigate([], {
      relativeTo: this.route,
      queryParams: { date: isToday ? null : iso },
      queryParamsHandling: 'merge',
      replaceUrl: true,
    });
  }

  private startOfToday(): Date {
    const now = new Date();

    return new Date(now.getFullYear(), now.getMonth(), now.getDate());
  }

  private firstOfMonth(date: Date): Date {
    return new Date(date.getFullYear(), date.getMonth(), 1);
  }

  /** Понедельник недели, в которую попадает дата. */
  private mondayOf(date: Date): Date {
    const offset = (date.getDay() + 6) % 7;

    return new Date(date.getFullYear(), date.getMonth(), date.getDate() - offset);
  }
}
