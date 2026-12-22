import { Injectable, inject, signal } from '@angular/core';
import { Router } from '@angular/router';
import { firstValueFrom, forkJoin } from 'rxjs';
import { toLocalIso } from './date';
import { AccountService } from './account.service';
import { WeightService } from './weight.service';
import { ProfileService } from '../pages/profile/profile.service';
import { isProfileFilled } from './profile-status';

type Slot = 'morning' | 'evening';

interface ReminderState {
  incomplete: boolean;
  hasWeight: boolean;
}

/**
 * Напоминание о недозаполненном профиле: карточка справа сверху, показывается
 * два раза в день (утреннее окно 10:00-17:59, вечернее 18:00-23:59). Повторно
 * в то же окно не появляется - отметка лежит в localStorage по email.
 *
 * Клик по напоминанию ведет в профиль с открытой формой онбординга.
 */
@Injectable({ providedIn: 'root' })
export class ProfileReminderService {
  private readonly profiles = inject(ProfileService);
  private readonly weights = inject(WeightService);
  private readonly account = inject(AccountService);
  private readonly router = inject(Router);

  readonly visible = signal(false);
  readonly title = signal('Профиль заполнен не до конца');
  readonly text = signal('Без пола, даты рождения, роста и цели не посчитать норму калорий.');

  /** Есть ли что показать в колокольчике: профиль или вес недозаполнены. */
  readonly pending = signal(false);

  private timer: ReturnType<typeof setInterval> | null = null;

  start(): void {
    this.stop();

    if (this.account.email() === null) {
      return;
    }

    // Раз в пять минут достаточно: окна длинные, а лишние запросы ни к чему.
    this.timer = setInterval(() => void this.tick(), 5 * 60 * 1000);
    void this.tick();
  }

  stop(): void {
    if (this.timer !== null) {
      clearInterval(this.timer);
      this.timer = null;
    }

    this.visible.set(false);
    this.pending.set(false);
  }

  /** Проверить состояние сейчас: колокольчик и панель уведомлений просят свежие данные. */
  async refresh(): Promise<void> {
    const state = await this.loadState();

    if (state === null) {
      return;
    }

    const needs = (state.incomplete || !state.hasWeight) && !this.cleared();
    this.pending.set(needs);

    if (!needs) {
      // Профиль и вес дозаполнили: висевшая карточка больше не актуальна.
      this.visible.set(false);

      return;
    }

    if (state.incomplete) {
      this.title.set('Профиль заполнен не до конца');
      this.text.set('Без пола, даты рождения, роста и цели не посчитать норму калорий.');
    } else {
      this.title.set('Не хватает веса');
      this.text.set('Запиши текущий вес - норма воды и калорий считается от него.');
    }
  }

  dismiss(): void {
    this.markShown();
    this.visible.set(false);
  }

  /**
   * «Удалить все уведомления»: чистим панель и колокольчик до следующего окна.
   * Если профиль так и не заполнен, напоминание вернется - это не «выключить навсегда».
   */
  dismissAll(): void {
    const key = this.clearKey();

    if (key !== null) {
      localStorage.setItem(key, this.windowKey());
    }

    this.markShown();
    this.visible.set(false);
    this.pending.set(false);
  }

  /** Клик по карточке: открываем профиль сразу с формой дозаполнения. */
  open(): void {
    this.markShown();
    this.visible.set(false);
    void this.router.navigate(['/profile'], { queryParams: { fill: 1 } });
  }

  private async tick(): Promise<void> {
    const state = await this.loadState();

    if (state === null) {
      return;
    }

    // Колокольчик показывает недозаполненный профиль в любое время суток,
    // кроме окна, в котором уведомления уже удалили вручную.
    this.pending.set((state.incomplete || !state.hasWeight) && !this.cleared());

    if (!state.incomplete && state.hasWeight) {
      // Профиль дозаполнили - убираем карточку, даже если она уже висела.
      this.visible.set(false);

      return;
    }

    if (this.cleared()) {
      this.visible.set(false);

      return;
    }

    const slot = this.slotNow();

    // Всплывающая карточка - только в дневных окнах и один раз за окно.
    if (slot === null || (this.shown(slot) && !this.visible()) || this.visible()) {
      return;
    }

    if (state.incomplete) {
      this.title.set('Профиль заполнен не до конца');
      this.text.set('Без пола, даты рождения, роста и цели не посчитать норму калорий.');
    } else {
      this.title.set('Не хватает веса');
      this.text.set('Запиши текущий вес - норма воды и калорий считается от него.');
    }

    this.visible.set(true);
  }

  private async loadState(): Promise<ReminderState | null> {
    try {
      const result = await firstValueFrom(
        forkJoin({ profile: this.profiles.get(), weights: this.weights.list() }),
      );

      const profile = result.profile;

      const incomplete = !isProfileFilled(profile);

      return { incomplete, hasWeight: result.weights.items.length > 0 };
    } catch {
      return null;
    }
  }

  /** Утро - с 10:00, вечер - с 18:00; ночью и рано утром не напоминаем. */
  private slotNow(): Slot | null {
    const hour = new Date().getHours();

    if (hour >= 10 && hour < 18) {
      return 'morning';
    }

    return hour >= 18 ? 'evening' : null;
  }

  private shown(slot: Slot): boolean {
    const key = this.storageKey();

    return key !== null && localStorage.getItem(key) === `${toLocalIso(new Date())}:${slot}`;
  }

  private markShown(): void {
    const key = this.storageKey();
    const slot = this.slotNow();

    if (key !== null && slot !== null) {
      localStorage.setItem(key, `${toLocalIso(new Date())}:${slot}`);
    }
  }

  private storageKey(): string | null {
    const email = this.account.email();

    return email === null ? null : `norma.reminder.${email}`;
  }

  /** Отметка «уведомления удалены» живет в пределах текущего окна. */
  private clearKey(): string | null {
    const email = this.account.email();

    return email === null ? null : `norma.reminder.cleared.${email}`;
  }

  private cleared(): boolean {
    const key = this.clearKey();

    return key !== null && localStorage.getItem(key) === this.windowKey();
  }

  private windowKey(): string {
    return `${toLocalIso(new Date())}:${this.slotNow() ?? 'night'}`;
  }
}
