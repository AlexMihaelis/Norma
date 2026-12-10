import { HttpErrorResponse } from '@angular/common/http';
import { Component, OnInit, computed, inject, signal } from '@angular/core';
import { Stats, StatsDay } from '../../core/api.models';
import { toLocalIso } from '../../core/date';
import { describeProblem } from '../../core/problem';
import { StatsService } from './stats.service';

interface PeriodOption {
  days: number;
  title: string;
}

interface Range {
  from: Date;
  to: Date;
}

interface ChartDay {
  iso: string;
  weekday: string;
  kcal: number | null;
  protein: number | null;
  fat: number | null;
  carbs: number | null;
  diffKcal: number | null;
}

interface ChartSeries {
  key: string;
  title: string;
  color: string;
  paths: string[];
  dots: { x: number; y: number }[];
}

interface YTick {
  value: number;
  y: number;
  percent: number;
  label: string;
}

interface XTick {
  x: number;
  percent: number;
  label: string;
}

interface ChartModel {
  series: ChartSeries[];
  yTicks: YTick[];
  xTicks: XTick[];
  targetY: number | null;
  targetKcal: number | null;
}

/** Экран статистики: KPI, динамика по дням и история с весом и КБЖУ. */
@Component({
  selector: 'app-stats-page',
  templateUrl: './stats.page.html',
  styleUrl: './stats.page.scss',
})
export class StatsPage implements OnInit {
  private static readonly PlotWidth = 1000;
  private static readonly PlotHeightTotal = 300;
  private static readonly PlotTop = 10;
  private static readonly PlotHeight = 280;

  private readonly stats = inject(StatsService);

  protected readonly periods: PeriodOption[] = [
    { days: 7, title: 'Неделя' },
    { days: 30, title: 'Месяц' },
    { days: 365, title: 'Год' },
  ];

  protected readonly period = signal(7);
  protected readonly page = signal(0);
  protected readonly data = signal<Stats | null>(null);
  protected readonly error = signal<string | null>(null);

  protected readonly days = computed(() => this.data()?.days ?? []);

  /** Период с учётом листания назад: страница 0 - самая свежая. */
  protected readonly range = computed<Range>(() => {
    const to = new Date();
    to.setHours(12, 0, 0, 0);
    to.setDate(to.getDate() - this.page() * this.period());

    const from = new Date(to);
    from.setDate(to.getDate() - this.period() + 1);

    return { from, to };
  });

  protected readonly rangeLabel = computed(() => this.formatRange(this.range()));

  protected readonly hasData = computed(() => this.days().length > 0);

  /** Суммы за период: в карточках показываем именно их, как в макете. */
  protected readonly totals = computed(() => {
    return this.days().reduce(
      (total, day) => ({
        kcal: total.kcal + day.kcal,
        protein: total.protein + day.protein,
        fat: total.fat + day.fat,
        carbs: total.carbs + day.carbs,
      }),
      { kcal: 0, protein: 0, fat: 0, carbs: 0 },
    );
  });

  /** История сверху вниз: свежие дни первыми. */
  protected readonly historyDays = computed(() =>
    [...this.days()].sort((left, right) => right.date.localeCompare(left.date)),
  );

  /**
   * Все дни периода, включая пустые: иначе линия рвётся на пропусках, а
   * подписи дат съезжают.
   */
  protected readonly chartDays = computed<ChartDay[]>(() => {
    const value = this.data();

    if (!value) {
      return [];
    }

    const byDate = new Map(value.days.map((day) => [day.date, day]));
    const result: ChartDay[] = [];
    const cursor = new Date(`${value.from}T00:00:00`);
    const end = new Date(`${value.to}T00:00:00`);

    while (cursor <= end) {
      const iso = toLocalIso(cursor);
      const day = byDate.get(iso);

      result.push({
        iso,
        weekday: capitalize(cursor.toLocaleDateString('ru-RU', { weekday: 'short' })),
        kcal: day?.kcal ?? null,
        protein: day?.protein ?? null,
        fat: day?.fat ?? null,
        carbs: day?.carbs ?? null,
        diffKcal: day?.diffKcal ?? null,
      });

      cursor.setDate(cursor.getDate() + 1);
    }

    return result;
  });

  protected readonly chart = computed<ChartModel | null>(() => {
    const days = this.chartDays();
    const value = this.data();

    if (days.length === 0 || !value) {
      return null;
    }

    const targetKcal = value.averages.targetKcal;
    const definitions = [
      { key: 'kcal', title: 'Калории', color: '#ef8a7e', value: (day: ChartDay) => day.kcal },
      {
        key: 'protein',
        title: 'Белки',
        color: '#7cc39a',
        value: (day: ChartDay) => (day.protein === null ? null : day.protein * 4),
      },
      {
        key: 'fat',
        title: 'Жиры',
        color: '#f2c94c',
        value: (day: ChartDay) => (day.fat === null ? null : day.fat * 9),
      },
      {
        key: 'carbs',
        title: 'Углеводы',
        color: '#9b8cf0',
        value: (day: ChartDay) => (day.carbs === null ? null : day.carbs * 4),
      },
    ];

    const values = days.flatMap((day) =>
      definitions
        .map((definition) => definition.value(day))
        .filter((item): item is number => item !== null),
    );
    const rawMax = Math.max(1, targetKcal ?? 0, ...values) * 1.05;
    const step = rawMax <= 600 ? 100 : rawMax <= 1200 ? 200 : 500;
    const max = Math.ceil(rawMax / step) * step;

    const xFor = (index: number) =>
      days.length === 1
        ? StatsPage.PlotWidth / 2
        : (index / (days.length - 1)) * StatsPage.PlotWidth;
    const yFor = (value: number) =>
      StatsPage.PlotTop + (1 - value / max) * StatsPage.PlotHeight;

    const series: ChartSeries[] = definitions.map((definition) => {
      const points: { x: number; y: number }[] = [];

      days.forEach((day, index) => {
        const item = definition.value(day);

        if (item === null) {
          return;
        }

        points.push({ x: xFor(index), y: yFor(item) });
      });

      const paths =
        points.length > 1
          ? [`M ${points.map((point) => `${point.x.toFixed(1)} ${point.y.toFixed(1)}`).join(' L ')}`]
          : [];

      return {
        key: definition.key,
        title: definition.title,
        color: definition.color,
        paths,
        dots: points,
      };
    });

    const yTicks: YTick[] = [];

    for (let value = 0; value <= max; value += step) {
      const y = yFor(value);
      yTicks.push({
        value,
        y,
        percent: (1 - y / StatsPage.PlotHeightTotal) * 100,
        label: this.formatNumber(value),
      });
    }

    const xTicks: XTick[] = [];
    const addTick = (index: number, label: string) => {
      const x = xFor(index);

      if (xTicks.every((tick) => Math.abs(tick.x - x) > 1)) {
        xTicks.push({ x, percent: (x / StatsPage.PlotWidth) * 100, label });
      }
    };

    if (days.length <= 7) {
      days.forEach((day, index) => addTick(index, day.weekday));
    } else if (days.length <= 31) {
      for (let index = 0; index < days.length; index += 5) {
        addTick(index, String(new Date(`${days[index].iso}T00:00:00`).getDate()));
      }
      addTick(days.length - 1, String(new Date(`${days[days.length - 1].iso}T00:00:00`).getDate()));
    } else {
      days.forEach((day, index) => {
        if (day.iso.endsWith('-01')) {
          addTick(
            index,
            capitalize(
              new Date(`${day.iso}T00:00:00`)
                .toLocaleDateString('ru-RU', { month: 'short' })
                .replace('.', ''),
            ),
          );
        }
      });
      addTick(0, capitalize(new Date(`${days[0].iso}T00:00:00`).toLocaleDateString('ru-RU', { month: 'short' }).replace('.', '')));
      addTick(
        days.length - 1,
        capitalize(
          new Date(`${days[days.length - 1].iso}T00:00:00`)
            .toLocaleDateString('ru-RU', { month: 'short' })
            .replace('.', ''),
        ),
      );
    }

    xTicks.sort((left, right) => left.x - right.x);

    return {
      series,
      yTicks,
      xTicks,
      targetY: targetKcal === null ? null : yFor(targetKcal),
      targetKcal,
    };
  });

  ngOnInit(): void {
    this.load();
  }

  protected setPeriod(days: number): void {
    this.period.set(days);
    this.page.set(0);
    this.load();
  }

  protected goBack(): void {
    this.page.update((page) => page + 1);
    this.load();
  }

  protected goForward(): void {
    if (this.page() === 0) {
      return;
    }

    this.page.update((page) => page - 1);
    this.load();
  }

  protected goToday(): void {
    this.page.set(0);
    this.load();
  }

  protected load(): void {
    const { from, to } = this.range();
    this.error.set(null);

    this.stats.get(toLocalIso(from), toLocalIso(to)).subscribe({
      next: (stats) => this.data.set(stats),
      error: (error: HttpErrorResponse) => this.error.set(describeProblem(error)),
    });
  }

  protected formatDate(iso: string): string {
    return new Date(`${iso}T00:00:00`).toLocaleDateString('ru-RU', {
      day: 'numeric',
      month: 'short',
    });
  }

  protected format(value: number | null | undefined, digits = 0): string {
    if (value === null || value === undefined) {
      return '—';
    }

    return value.toFixed(digits).replace('.', ',');
  }

  protected formatNumber(value: number | null | undefined): string {
    return value === null || value === undefined ? '—' : Math.round(value).toLocaleString('ru-RU');
  }

  protected signed(value: number | null | undefined): string {
    if (value === null || value === undefined) {
      return '—';
    }

    const rounded = Math.round(value);
    return `${rounded > 0 ? '+' : ''}${rounded.toLocaleString('ru-RU')}`;
  }

  protected deviationClass(day: StatsDay): string {
    if (day.diffKcal === null) {
      return '';
    }

    return day.diffKcal > 0 ? 'over' : 'under';
  }

  protected bju(day: StatsDay): string {
    return `${Math.round(day.protein)} / ${Math.round(day.fat)} / ${Math.round(day.carbs)}`;
  }

  private formatRange(range: Range): string {
    const from = range.from;
    const to = range.to;
    const month = (date: Date) =>
      date.toLocaleDateString('ru-RU', { month: 'long' }).replace(' г.', '');
    const short = (date: Date) =>
      date
        .toLocaleDateString('ru-RU', { day: 'numeric', month: 'short', year: 'numeric' })
        .replace(' г.', '');

    if (from.getFullYear() !== to.getFullYear()) {
      return `${short(from)} - ${short(to)}`;
    }

    const sameMonth = from.getMonth() === to.getMonth();
    const suffix = to.getFullYear() === new Date().getFullYear() ? '' : ` ${to.getFullYear()}`;

    if (sameMonth) {
      return `${from.getDate()}-${to.getDate()} ${month(to)}${suffix}`;
    }

    return `${from.getDate()} ${month(from)} - ${to.getDate()} ${month(to)}${suffix}`;
  }
}

/** «пн» -> «Пн»: подписи оси как в макете. */
function capitalize(value: string): string {
  return value.charAt(0).toUpperCase() + value.slice(1);
}
