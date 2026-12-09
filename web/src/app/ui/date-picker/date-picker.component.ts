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
 * Поле даты: можно набрать руками («10.11.2001», «10/11/01», «2001-11-10») или
 * выбрать в календаре. Месяц и год в календаре выбираются списками, чтобы дату
 * рождения не приходилось листать десятки раз.
 */
@Component({
  selector: 'app-date-picker',
  templateUrl: './date-picker.component.html',
  styleUrl: './date-picker.component.scss',
})
export class DatePickerComponent {
  /** Значение в ISO (yyyy-MM-dd) или null. */
  readonly value = input<string | null>(null);

  /** Верхняя граница: даты позже не принимаются (например, дата не в будущем). */
  readonly max = input<string | null>(null);

  readonly placeholder = input('дд.мм.гггг');

  readonly valueChange = output<string | null>();

  protected readonly open = signal(false);
  protected readonly month = signal(this.startOfMonth(new Date()));
  protected readonly todayIso = toLocalIso(new Date());

  /** Что человек набрал руками: показываем ровно это, пока он печатает. */
  protected readonly text = signal('');
  protected readonly invalid = signal(false);

  protected readonly months = MONTHS;

  /** Года для выбора: от текущего назад на 100 лет. */
  protected readonly years = (() => {
    const current = new Date().getFullYear();

    return Array.from({ length: 101 }, (_, index) => current - index);
  })();

  constructor() {
    // Значение поменяли снаружи (календарь, форма) - обновляем текст поля.
    effect(() => {
      const value = this.value();

      this.text.set(value === null ? '' : this.formatInput(value));
      this.invalid.set(false);

      if (value !== null) {
        this.month.set(this.startOfMonth(this.parseIso(value)));
      }
    });
  }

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

  /** Ручной ввод: принимаем дату, когда она сложилась в полную и допустимую. */
  protected onInput(raw: string): void {
    this.text.set(raw);

    if (raw.trim() === '') {
      this.invalid.set(false);
      this.valueChange.emit(null);

      return;
    }

    const iso = this.parseText(raw);

    if (iso === null) {
      this.invalid.set(true);

      return;
    }

    this.invalid.set(false);
    this.valueChange.emit(iso);
  }

  /** Ушли из поля с недописанной датой - возвращаем последнее нормальное значение. */
  protected onBlur(): void {
    if (!this.invalid()) {
      return;
    }

    const value = this.value();

    this.text.set(value === null ? '' : this.formatInput(value));
    this.invalid.set(false);
  }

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

  private formatInput(iso: string): string {
    const [year, month, day] = iso.split('-');

    return `${day}.${month}.${year}`;
  }

  /**
   * Ручной разбор: «10.11.2001», «10,11,2001», «10/11/01», «10-11-2001»,
   * «2001-11-10». Двузначный год считаем 20xx.
   */
  private parseText(raw: string): string | null {
    const normalized = raw.trim().replace(/[,\s]+/g, '.').replace(/[/-]/g, '.');
    const parts = normalized.split('.').filter((part) => part !== '');

    let day: number;
    let month: number;
    let year: number;

    if (parts.length !== 3) {
      return null;
    }

    if (parts[0].length === 4) {
      year = Number(parts[0]);
      month = Number(parts[1]);
      day = Number(parts[2]);
    } else {
      day = Number(parts[0]);
      month = Number(parts[1]);
      year = Number(parts[2]);
    }

    if (!Number.isInteger(day) || !Number.isInteger(month) || !Number.isInteger(year)) {
      return null;
    }

    if (year < 100) {
      year += 2000;
    }

    const date = new Date(year, month - 1, day);

    // Проверка «30 февраля»: Date молча переносит день в следующий месяц.
    if (date.getFullYear() !== year || date.getMonth() !== month - 1 || date.getDate() !== day) {
      return null;
    }

    const iso = toLocalIso(date);

    return iso > this.todayIso || (this.max() !== null && iso > this.max()!) ? null : iso;
  }
}
