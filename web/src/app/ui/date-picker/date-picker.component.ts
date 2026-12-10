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

  /**
   * Ввод по маске дд.мм.гггг: пользователь набирает только цифры, точки ставим
   * сами. Каретку возвращаем после того же количества цифр, иначе она прыгала бы
   * в конец, когда маска добавляет разделитель.
   */
  protected onInput(event: Event): void {
    const input = event.target as HTMLInputElement;
    const caret = input.selectionStart ?? input.value.length;
    const digitsBefore = input.value.slice(0, caret).replace(/\D/g, '').length;
    const formatted = this.mask(input.value);

    this.text.set(formatted);
    this.invalid.set(formatted !== '' && this.parseText(formatted) === null);

    const position = this.caretPosition(formatted, digitsBefore);

    // Angular перерисует поле своим значением - возвращаем каретку после этого.
    setTimeout(() => {
      input.value = formatted;
      input.setSelectionRange(position, position);
    });
  }

  /** Backspace по авто-точке убирает ещё и цифру перед ней, иначе шаг «залипает». */
  protected onKeydown(event: KeyboardEvent): void {
    if (event.key !== 'Backspace') {
      return;
    }

    const input = event.target as HTMLInputElement;

    if (input.selectionStart !== input.selectionEnd || input.selectionStart === 0) {
      return;
    }

    const caret = input.selectionStart ?? 0;

    if (!input.value.slice(0, caret).endsWith('.')) {
      return;
    }

    event.preventDefault();

    const digits = input.value.replace(/\D/g, '');
    const digitsBefore = input.value.slice(0, caret - 1).replace(/\D/g, '').length;
    const next = digits.slice(0, Math.max(0, digitsBefore - 1)) + digits.slice(digitsBefore);
    const formatted = this.mask(next);

    this.text.set(formatted);
    this.invalid.set(formatted !== '' && this.parseText(formatted) === null);

    const position = this.caretPosition(formatted, Math.max(0, digitsBefore - 1));

    setTimeout(() => {
      input.value = formatted;
      input.setSelectionRange(position, position);
    });
  }

  /** Только цифры, максимум 8, точки после дня и месяца. */
  private mask(raw: string): string {
    const digits = raw.replace(/\D/g, '').slice(0, 8);

    if (digits.length <= 2) {
      return digits;
    }

    if (digits.length <= 4) {
      return `${digits.slice(0, 2)}.${digits.slice(2)}`;
    }

    return `${digits.slice(0, 2)}.${digits.slice(2, 4)}.${digits.slice(4)}`;
  }

  /** Позиция каретки после `digits` цифр в уже отформатированной строке. */
  private caretPosition(formatted: string, digits: number): number {
    if (digits <= 0) {
      return 0;
    }

    let seen = 0;

    for (let index = 0; index < formatted.length; index += 1) {
      if (/\d/.test(formatted[index])) {
        seen += 1;

        if (seen === digits) {
          return index + 1;
        }
      }
    }

    return formatted.length;
  }

  /** Значение фиксируем на blur или Enter - тогда поле можно переформатировать. */
  protected commit(): void {
    const raw = this.text().trim();

    if (raw === '') {
      this.invalid.set(false);

      if (this.value() !== null) {
        this.valueChange.emit(null);
      }

      return;
    }

    const iso = this.parseText(raw);

    if (iso === null) {
      this.onBlur();

      return;
    }

    this.invalid.set(false);

    if (iso !== this.value()) {
      this.valueChange.emit(iso);
    }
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

  /** Формат поля - только для честного ISO; иначе пустая строка, а не «undefined». */
  private formatInput(iso: string): string {
    const match = /^(\d{4})-(\d{2})-(\d{2})$/.exec(iso);

    return match === null ? '' : `${match[3]}.${match[2]}.${match[1]}`;
  }

  /**
   * Ручной разбор: «10.11.2001», «10,11,2001», «10/11/01», «10-11-2001»,
   * «2001-11-10». Двузначный год считаем 20xx, год ограничен 1900 - текущим.
   */
  private parseText(raw: string): string | null {
    const normalized = raw.trim().replace(/[,\s]+/g, '.').replace(/[/-]/g, '.');
    const parts = normalized.split('.').filter((part) => part !== '');

    if (parts.length !== 3 || parts.some((part) => !/^\d{1,4}$/.test(part))) {
      return null;
    }

    let day: number;
    let month: number;
    let year: number;

    if (parts[0].length === 4) {
      year = Number(parts[0]);
      month = Number(parts[1]);
      day = Number(parts[2]);
    } else {
      day = Number(parts[0]);
      month = Number(parts[1]);
      year = Number(parts[2]);
    }

    if (parts[0].length === 4 && (parts[1].length > 2 || parts[2].length > 2)) {
      return null;
    }

    if (parts[0].length !== 4 && (parts[0].length > 2 || parts[1].length > 2)) {
      return null;
    }

    if (year < 100) {
      year += 2000;
    }

    // Год должен быть настоящим: «20200» и «+020200» - не дата.
    if (year < 1900 || year > new Date().getFullYear()) {
      return null;
    }

    if (day < 1 || day > 31 || month < 1 || month > 12) {
      return null;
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
