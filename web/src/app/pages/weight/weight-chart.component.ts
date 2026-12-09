import { Component, computed, effect, input, output, signal } from '@angular/core';
import { WeightEntry } from '../../core/api.models';

interface ChartPoint {
  index: number;
  x: number;
  y: number;
  entry: WeightEntry;
  deltaKg: number | null;
}

interface YTick {
  value: number;
  top: number;
  label: string;
}

interface XTick {
  x: number;
  label: string;
}

/**
 * График веса по фактическим замерам: линия идет вверх и вниз вслед за весом.
 * Точки кликабельны - показывают дату, вес и разницу с прошлым замером.
 */
@Component({
  selector: 'app-weight-chart',
  templateUrl: './weight-chart.component.html',
  styleUrl: './weight-chart.component.scss',
})
export class WeightChartComponent {
  /** Замеры в любом порядке: компонент сам сортирует по дате. */
  readonly entries = input.required<WeightEntry[]>();

  /** Выбранная точка: родитель переключает на нее показатели тренда. */
  readonly picked = output<WeightEntry | null>();

  protected readonly selected = signal<number | null>(null);

  constructor() {
    // После нового замера список меняется - сбрасываем выбор и возвращаем
    // показатели к текущему весу.
    effect(() => {
      this.entries();
      this.selected.set(null);
      this.picked.emit(null);
    });
  }

  protected readonly points = computed<ChartPoint[]>(() => {
    // Окно графика - последние 30 замеров, как подписано в макете.
    const sorted = [...this.entries()]
      .sort((left, right) => left.date.localeCompare(right.date) || left.id.localeCompare(right.id))
      .slice(-30);

    if (sorted.length === 0) {
      return [];
    }

    const span = this.scale(sorted);

    return sorted.map((entry, index) => {
      const x = sorted.length === 1 ? 50 : (index / (sorted.length - 1)) * 100;
      const previous = index === 0 ? null : sorted[index - 1];

      return {
        index,
        x,
        y: span.y(entry.kg),
        entry,
        deltaKg: previous === null ? null : Math.round((entry.kg - previous.kg) * 10) / 10,
      };
    });
  });

  /** Поля шкалы: чуть воздуха сверху и снизу, чтобы линия не липла к краям. */
  private scale(entries: WeightEntry[]): { low: number; high: number; y: (kg: number) => number } {
    const values = entries.map((entry) => entry.kg);
    const min = Math.min(...values);
    const max = Math.max(...values);
    const low = min - Math.max(0.5, (max - min) * 0.15);
    const high = max + Math.max(0.5, (max - min) * 0.15);
    const span = high - low;

    return { low, high, y: (kg: number) => 100 - ((kg - low) / span) * 90 - 5 };
  }

  /** Деления оси Y: круглые числа, чтобы подписи были читаемыми. */
  protected readonly yTicks = computed<YTick[]>(() => {
    const source = this.entries();

    if (source.length === 0) {
      return [];
    }

    const sorted = [...source].sort((left, right) => left.date.localeCompare(right.date)).slice(-30);
    const { low, high, y } = this.scale(sorted);
    const rawStep = (high - low) / 3;
    const magnitude = 10 ** Math.floor(Math.log10(rawStep));
    const normalized = rawStep / magnitude;
    const step = (normalized <= 1 ? 1 : normalized <= 2 ? 2 : normalized <= 5 ? 5 : 10) * magnitude;
    const digits = step < 1 ? 1 : 0;
    const ticks: YTick[] = [];

    for (let value = Math.ceil(low / step) * step; value <= high; value += step) {
      ticks.push({
        value,
        top: y(value),
        label: value.toFixed(digits).replace('.', ','),
      });
    }

    return ticks;
  });

  /** Подписи оси X: примерно шесть дат, включая последнюю. */
  protected readonly xTicks = computed<XTick[]>(() => {
    const points = this.points();

    if (points.length === 0) {
      return [];
    }

    const step = Math.max(1, Math.ceil(points.length / 6));
    const ticks: XTick[] = [];

    for (let index = 0; index < points.length; index += step) {
      ticks.push({ x: points[index].x, label: this.formatAxisDate(points[index].entry.date) });
    }

    const last = points[points.length - 1];

    if (ticks[ticks.length - 1]?.x !== last.x) {
      ticks.push({ x: last.x, label: this.formatAxisDate(last.entry.date) });
    }

    return ticks;
  });

  /** Плашка с текущим весом у последней точки. */
  protected readonly badge = computed(() => {
    const points = this.points();

    if (points.length === 0) {
      return null;
    }

    const last = points[points.length - 1];

    return {
      x: last.x,
      y: last.y,
      label: `${this.formatKg(last.entry.kg)} кг`,
      flip: last.x > 76,
    };
  });

  /** Ломаная по точкам: именно она «прыгает» вверх и вниз вместе с весом. */
  protected readonly polyline = computed(() =>
    this.points()
      .map((point) => `${point.x.toFixed(1)},${point.y.toFixed(1)}`)
      .join(' '),
  );

  /** Заливка под линией, как в макете: от первой точки до последней. */
  protected readonly area = computed(() => {
    const points = this.points();

    if (points.length < 2) {
      return '';
    }

    const body = points.map((point) => `${point.x.toFixed(1)},${point.y.toFixed(1)}`).join(' L ');

    return `M ${points[0].x.toFixed(1)},100 L ${body} L ${points[points.length - 1].x.toFixed(1)},100 Z`;
  });

  protected readonly selectedPoint = computed(() => {
    const index = this.selected();

    return index === null ? null : (this.points()[index] ?? null);
  });

  protected toggle(index: number): void {
    const next = this.selected() === index ? null : index;
    this.selected.set(next);
    this.picked.emit(next === null ? null : this.points()[next].entry);
  }

  protected formatDate(iso: string): string {
    return new Date(iso).toLocaleDateString('ru-RU', { day: 'numeric', month: 'short' });
  }

  /** Подпись оси X: короткая дата «25.11». */
  protected formatAxisDate(iso: string): string {
    return new Date(iso).toLocaleDateString('ru-RU', { day: '2-digit', month: '2-digit' });
  }

  protected formatDateLong(iso: string): string {
    return new Date(iso).toLocaleDateString('ru-RU', {
      day: 'numeric',
      month: 'long',
      year: 'numeric',
    });
  }

  protected formatKg(value: number): string {
    return value.toFixed(1).replace('.', ',');
  }

  protected deltaLabel(delta: number | null): string {
    if (delta === null) {
      return 'первый замер';
    }

    const sign = delta > 0 ? '+' : '';

    return `${sign}${this.formatKg(delta)} кг к прошлому`;
  }
}
