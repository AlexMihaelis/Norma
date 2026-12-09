import { HttpErrorResponse } from '@angular/common/http';
import { Component, OnInit, computed, inject, signal } from '@angular/core';
import { FormControl, FormGroup, ReactiveFormsModule } from '@angular/forms';
import { RouterLink } from '@angular/router';
import {
  ActivityLevel,
  Goal,
  Sex,
  WeightEntry,
  activityTitles,
  goalTitles,
  sexTitles,
} from '../../core/api.models';
import { describeProblem } from '../../core/problem';
import { parseDecimal } from '../../core/number';
import { toLocalIso } from '../../core/date';
import { AccountService } from '../../core/account.service';
import { WeightService } from '../../core/weight.service';
import { ProfileService } from './profile.service';

/** Прогресс к цели: что делаем с весом и сколько уже пройдено. */
interface GoalPlan {
  title: string;
  percent: number;
  remaining: number;
  achieved: boolean;
}

/**
 * Экран профиля: данные, из которых считается цель и БЖУ, плюс аккаунт (ник и
 * аватар). Текущий вес здесь только показывается - он ведется замерами на
 * экране «Мой прогресс».
 */
@Component({
  selector: 'app-profile-page',
  imports: [ReactiveFormsModule, RouterLink],
  templateUrl: './profile.page.html',
  styleUrl: './profile.page.scss',
})
export class ProfilePage implements OnInit {
  private readonly profiles = inject(ProfileService);
  private readonly weights = inject(WeightService);
  protected readonly account = inject(AccountService);

  protected readonly busy = signal(false);
  protected readonly error = signal<string | null>(null);
  protected readonly saved = signal(false);
  protected readonly missingGoal = signal(false);
  protected readonly onboarding = signal(false);

  /** Замеры от новых к старым: первый - текущий, последний - старт наблюдения. */
  protected readonly weightEntries = signal<WeightEntry[]>([]);
  protected readonly weightInput = signal('');

  protected readonly weightBusy = signal(false);
  protected readonly weightError = signal<string | null>(null);

  protected readonly nicknameInput = signal('');
  protected readonly nicknameEditing = signal(false);
  protected readonly nicknameBusy = signal(false);
  protected readonly accountError = signal<string | null>(null);
  protected readonly accountSaved = signal(false);

  /** Сохраненные цель и желаемый вес - для карточки прогресса, а не черновика формы. */
  protected readonly profileGoal = signal<Goal | null>(null);
  protected readonly profileTarget = signal<number | null>(null);

  /** Потолок как на сервере: 256 КБ на картинку. */
  private readonly maxAvatarBytes = 256 * 1024;

  protected readonly sexTitles = sexTitles;
  protected readonly activityTitles = activityTitles;
  protected readonly goalTitles = goalTitles;

  protected readonly sexes: Sex[] = ['Female', 'Male'];
  protected readonly activities: ActivityLevel[] = [
    'Sedentary',
    'Light',
    'Moderate',
    'Active',
    'VeryActive',
  ];
  protected readonly goals: Goal[] = ['Lose', 'Maintain', 'Gain'];

  protected readonly form = new FormGroup({
    sex: new FormControl<Sex | null>(null),
    birthDate: new FormControl(''),
    heightCm: new FormControl<number | null>(null),
    activity: new FormControl<ActivityLevel | null>(null),
    goal: new FormControl<Goal | null>(null),
    // Текстовые поля: «56,5» и «56.5» должны приниматься одинаково.
    targetWeightKg: new FormControl('', { nonNullable: true }),
    kgPerWeek: new FormControl('', { nonNullable: true }),
  });

  protected readonly currentWeight = computed(() => this.weightEntries()[0] ?? null);

  /** Полоса «О целях»: от первого замера к желаемому весу. */
  protected readonly goalPlan = computed<GoalPlan | null>(() => {
    const entries = this.weightEntries();
    const target = this.profileTarget();
    const goal = this.profileGoal();

    if (entries.length === 0 || target === null) {
      return null;
    }

    const current = entries[0].kg;
    const start = entries[entries.length - 1].kg;
    const total = Math.abs(start - target);
    const done = Math.abs(start - current);
    const percent = total === 0 ? 100 : Math.min(100, Math.max(0, Math.round((done / total) * 100)));

    const title =
      goal === 'Gain'
        ? `Набор веса на ${this.formatShort(total)} кг`
        : goal === 'Lose'
          ? `Снижение веса на ${this.formatShort(total)} кг`
          : 'Поддержание веса';

    return {
      title,
      percent,
      remaining: Math.abs(Math.round((current - target) * 10) / 10),
      achieved: percent >= 100,
    };
  });

  /** Сколько всего килограммов отделяет первый замер от желаемого веса. */
  protected readonly goalTotal = computed(() => {
    const entries = this.weightEntries();
    const target = this.profileTarget();

    if (entries.length === 0 || target === null) {
      return null;
    }

    return Math.abs(entries[entries.length - 1].kg - target);
  });

  ngOnInit(): void {
    this.account.load().subscribe((me) => this.nicknameInput.set(me?.nickname ?? ''));

    this.profiles.get().subscribe({
      next: (profile) => {
        if (profile === null) {
          this.onboarding.set(true);
          return;
        }

        this.form.patchValue({
          sex: profile.sex,
          birthDate: profile.birthDate ?? '',
          heightCm: profile.heightCm,
          activity: profile.activity,
          goal: profile.goal,
          targetWeightKg: this.formatInput(profile.targetWeightKg),
          kgPerWeek: this.formatInput(profile.kgPerWeek, 2),
        });

        this.profileGoal.set(profile.goal);
        this.profileTarget.set(profile.targetWeightKg);
      },
      error: (error: HttpErrorResponse) => this.error.set(describeProblem(error)),
    });

    this.reloadWeight();
  }

  /** Первый замер можно записать прямо здесь: без веса цель не посчитать. */
  protected saveWeight(): void {
    const kg = parseDecimal(this.weightInput());

    if (kg === null) {
      this.weightError.set('Введи вес числом, например 68,5 или 68.5.');
      return;
    }

    if (kg < 20 || kg > 500) {
      this.weightError.set('Вес должен быть в диапазоне 20-500 кг.');
      return;
    }

    this.weightBusy.set(true);
    this.weightError.set(null);

    this.weights.add(kg, toLocalIso(new Date())).subscribe({
      next: () => {
        this.weightBusy.set(false);
        this.weightInput.set('');
        this.reloadWeight();
      },
      error: (error: HttpErrorResponse) => {
        this.weightBusy.set(false);
        this.weightError.set(describeProblem(error));
      },
    });
  }

  protected onWeightInput(raw: string): void {
    this.weightInput.set(raw);
  }

  protected startNicknameEdit(): void {
    this.nicknameInput.set(this.account.nickname() ?? this.account.displayName());
    this.nicknameEditing.set(true);
    this.accountError.set(null);
  }

  protected cancelNickname(): void {
    this.nicknameEditing.set(false);
    this.accountError.set(null);
  }

  protected saveNickname(): void {
    this.nicknameBusy.set(true);
    this.accountSaved.set(false);
    this.accountError.set(null);

    this.account.updateNickname(this.nicknameInput().trim()).subscribe({
      next: () => {
        this.nicknameBusy.set(false);
        this.nicknameEditing.set(false);
        this.accountSaved.set(true);
      },
      error: (error: HttpErrorResponse) => {
        this.nicknameBusy.set(false);
        this.accountError.set(describeProblem(error));
      },
    });
  }

  protected onAvatarSelected(event: Event): void {
    const input = event.target as HTMLInputElement;
    const file = input.files?.[0];

    if (file === undefined) {
      return;
    }

    if (file.size > this.maxAvatarBytes) {
      this.accountError.set('Картинка должна быть не больше 256 КБ.');
      input.value = '';
      return;
    }

    const reader = new FileReader();

    reader.onload = () => {
      const dataUrl = reader.result;

      if (typeof dataUrl !== 'string') {
        return;
      }

      this.accountError.set(null);

      this.account.uploadAvatar(dataUrl).subscribe({
        next: () => this.accountSaved.set(true),
        error: (error: HttpErrorResponse) => this.accountError.set(describeProblem(error)),
      });
    };

    reader.readAsDataURL(file);
    input.value = '';
  }

  protected removeAvatar(): void {
    this.accountError.set(null);

    this.account.removeAvatar().subscribe({
      next: () => this.accountSaved.set(true),
      error: (error: HttpErrorResponse) => this.accountError.set(describeProblem(error)),
    });
  }

  private reloadWeight(): void {
    this.weights.list().subscribe({
      next: (list) => this.weightEntries.set(list.items),
      error: () => this.weightEntries.set([]),
    });
  }

  protected submit(): void {
    const value = this.form.getRawValue();
    const targetWeightKg = parseDecimal(value.targetWeightKg);
    const kgPerWeek = parseDecimal(value.kgPerWeek);

    if (value.targetWeightKg.trim() !== '' && targetWeightKg === null) {
      this.error.set('Желаемый вес - число, например 56,5.');
      return;
    }

    if (value.kgPerWeek.trim() !== '' && kgPerWeek === null) {
      this.error.set('Темп - число, например 0,25.');
      return;
    }

    if (targetWeightKg !== null && (targetWeightKg < 20 || targetWeightKg > 500)) {
      this.error.set('Желаемый вес должен быть в диапазоне 20-500 кг.');
      return;
    }

    if (kgPerWeek !== null && (kgPerWeek < 0 || kgPerWeek > 1.5)) {
      this.error.set('Темп должен быть от 0 до 1,5 кг в неделю.');
      return;
    }

    this.busy.set(true);
    this.saved.set(false);
    this.error.set(null);

    // Пустая дата приходит строкой '', на сервер уходит null - иначе не пройдет
    // разбор DateOnly.
    this.profiles
      .save({
        sex: value.sex,
        birthDate: value.birthDate === '' ? null : value.birthDate,
        heightCm: value.heightCm,
        activity: value.activity,
        goal: value.goal,
        targetWeightKg,
        kgPerWeek,
      })
      .subscribe({
        next: () => {
          this.busy.set(false);
          this.saved.set(true);
          this.missingGoal.set(value.goal === null);
          this.onboarding.set(false);
          this.profileGoal.set(value.goal);
          this.profileTarget.set(targetWeightKg);
        },
        error: (error: HttpErrorResponse) => {
          this.busy.set(false);
          this.error.set(describeProblem(error));
        },
      });
  }

  protected format(value: number | null | undefined): string {
    return value === null || value === undefined ? '—' : value.toFixed(1).replace('.', ',');
  }

  /** Короткая запись без хвостового нуля: 5,0 -> «5», 2,5 -> «2,5». */
  protected formatShort(value: number | null | undefined): string {
    return value === null || value === undefined
      ? '—'
      : String(Number(value.toFixed(1))).replace('.', ',');
  }

  /** Значение для текстового поля: без хвостовых нулей, с запятой. */
  protected formatInput(value: number | null | undefined, digits = 1): string {
    return value === null || value === undefined ? '' : String(Number(value.toFixed(digits))).replace('.', ',');
  }

  /** Возраст из даты рождения: показываем рядом с датой, чтобы не считать в голове. */
  protected ageLabel(): string | null {
    const birthDate = this.form.controls.birthDate.value;

    if (!birthDate) {
      return null;
    }

    const birth = new Date(birthDate);
    const now = new Date();
    let age = now.getFullYear() - birth.getFullYear();
    const monthDiff = now.getMonth() - birth.getMonth();

    if (monthDiff < 0 || (monthDiff === 0 && now.getDate() < birth.getDate())) {
      age -= 1;
    }

    if (age < 0) {
      return null;
    }

    const lastDigit = age % 10;
    const lastTwo = age % 100;
    const word =
      lastDigit === 1 && lastTwo !== 11
        ? 'год'
        : lastDigit >= 2 && lastDigit <= 4 && (lastTwo < 12 || lastTwo > 14)
          ? 'года'
          : 'лет';

    return `${age} ${word}`;
  }
}
