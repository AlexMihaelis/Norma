import { Component, HostListener, computed, effect, input, output, signal } from '@angular/core';
import { toLocalIso } from '../../core/date';

interface DayCell {
  iso: string;
  day: number;
  disabled: boolean;
}

/** Месяцы для быстрого выбора: листать по одному до 2001 года слишком долго. */
const MONTHS = [
  'январь',
  'февраль',
  'март',
  'апрель',
  'май',
  'июнь',
  'июль',
  'август',
  'сентябрь',
  'октябрь',
  'ноябрь',
  'декабрь',
];

/**
 * Поле даты с календарем в стиле макета: показывает «14 августа 1994», по клику
 * раскрывает месяц. Месяц и год выбираются списками - чтобы ввести дату
 * рождения, не нужно листать сотню месяцев стрелками.
 */
@Component({
  selector: 'app-date-picker',
  templateUrl: './date-picker.component.html',
  styleUrl: './date-picker.component.scss',
})
export class DatePickerComponent {
  /** Значение в ISO (yyyy-MM-dd) или null. */
  readonly value = input<string | null>(null);

  /** Верхняя граница: дни позже не выбираются (например, дата не в будущем). */
  readonly max = input<string | null>(null);

  readonly placeholder = input('Выбери дату');

  readonly valueChange = output<string | null>();

  protected readonly open = signal(false);
  protected readonly month = signal(this.startOfMonth(new Date()));
  protected readonly todayIso = toLocalIso(new Date());

  protected readonly months = MONTHS;

  /** Года для выбора: от текущего назад на 100 лет. */
  protected readonly years = (() => {
    const current = new Date().getFullYear();

    return Array.from({ length: 101 }, (_, index) => current - index);
  })();

  constructor() {
    // Открыли календарь - показываем месяц выбранной даты, а не текущий.
    effect(() => {
      const value = this.value();

      if (value) {
        this.month.set(this.startOfMonth(this.parseIso(value)));
      }
    });
  }

  protected readonly label = computed(() => {
    const value = this.value();

    return value ? this.formatLong(value) : this.placeholder();
  });

  protected readonly monthLabel = computed(() =>
    this.month().toLocaleDateString('ru-RU', { month: 'long', year: 'numeric' }),
  );

  protected readonly monthValue = computed(() => this.month().getMonth());
  protected readonly yearValue = computed(() => this.month().getFullYear());

  /** Дни месяца с пустыми клетками до понедельника первой недели. */
  protected readonly days = computed<DayCell[]>(() => {
    const month = this.month();
    const year = month.getFullYear();
    const monthIndex = month.getMonth();
    const first = new Date(year, monthIndex, 1);
    const daysInMonth = new Date(year, monthIndex + 1, 0).getDate();
    const leading = (first.getDay() + 6) % 7;
    const max = this.max();

    const cells: DayCell[] = [];

    for (let index = 0; index < leading; index += 1) {
      cells.push({ iso: `empty-${index}`, day: 0, disabled: true });
    }

    for (let day = 1; day <= daysInMonth; day += 1) {
      const iso = toLocalIso(new Date(year, monthIndex, day));
      cells.push({ iso, day, disabled: max !== null && iso > max });
    }

    return cells;
  });

  protected toggle(): void {
    this.open.update((open) => !open);
  }

  protected close(): void {
    this.open.set(false);
  }

  protected previousMonth(): void {
    const month = this.month();
    this.month.set(new Date(month.getFullYear(), month.getMonth() - 1, 1));
  }

  protected nextMonth(): void {
    const month = this.month();
    this.month.set(new Date(month.getFullYear(), month.getMonth() + 1, 1));
  }

  protected onMonthSelect(raw: string): void {
    const month = this.month();
    this.month.set(new Date(month.getFullYear(), Number(raw), 1));
  }

  protected onYearSelect(raw: string): void {
    const month = this.month();
    this.month.set(new Date(Number(raw), month.getMonth(), 1));
  }

  protected select(iso: string): void {
    this.valueChange.emit(iso);
    this.close();
  }

  protected clear(): void {
    this.valueChange.emit(null);
    this.close();
  }

  protected isSelected(iso: string): boolean {
    return this.value() === iso;
  }

  protected isToday(iso: string): boolean {
    return this.todayIso === iso;
  }

  /** Клик вне поля закрывает календарь, но не мешает другим полям страницы. */
  @HostListener('document:click')
  protected onDocumentClick(): void {
    this.close();
  }

  @HostListener('document:keydown.escape')
  protected onEscape(): void {
    this.close();
  }

  /** Прокрутка уводит поле вверх - календарь без привязки к нему только мешает. */
  @HostListener('window:scroll')
  protected onScroll(): void {
    this.close();
  }

  private startOfMonth(date: Date): Date {
    return new Date(date.getFullYear(), date.getMonth(), 1);
  }

  private parseIso(iso: string): Date {
    const [year, month, day] = iso.split('-').map(Number);

    return new Date(year, month - 1, day);
  }

  private formatLong(iso: string): string {
    return this.parseIso(iso).toLocaleDateString('ru-RU', {
      day: 'numeric',
      month: 'long',
      year: 'numeric',
    });
  }
}
