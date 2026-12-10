import { HttpErrorResponse } from '@angular/common/http';
import { Component, OnInit, computed, inject, signal } from '@angular/core';
import { FormControl, FormGroup, ReactiveFormsModule } from '@angular/forms';
import { RouterLink } from '@angular/router';
import { Router } from '@angular/router';
import { map, of, switchMap } from 'rxjs';
import {
  ActivityLevel,
  Goal,
  Profile,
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
import { DatePickerComponent } from '../../ui/date-picker/date-picker.component';
import { ProfileService } from './profile.service';

/** Прогресс к цели: что делаем с весом и сколько уже пройдено. */
interface GoalPlan {
  title: string;
  percent: number;
  remaining: number;
  achieved: boolean;
}

/**
 * Экран профиля: шапка с фото, именем и датой рождения, две карточки данных
 * (основное и цель) и прогресс к цели. Пока не нажат карандаш в правом верхнем
 * углу, все поля только показываются - случайно ничего не поменять.
 */
@Component({
  selector: 'app-profile-page',
  imports: [ReactiveFormsModule, RouterLink, DatePickerComponent],
  templateUrl: './profile.page.html',
  styleUrl: './profile.page.scss',
})
export class ProfilePage implements OnInit {
  private readonly profiles = inject(ProfileService);
  private readonly weights = inject(WeightService);
  private readonly router = inject(Router);
  protected readonly account = inject(AccountService);

  protected readonly busy = signal(false);
  protected readonly error = signal<string | null>(null);
  protected readonly saved = signal(false);
  protected readonly missingGoal = signal(false);
  protected readonly onboarding = signal(false);

  /** Режим просмотра или правки: включается карандашом. */
  protected readonly editing = signal(false);

  /** Онбординг после регистрации: шаги в модальном окне, а не длинная форма. */
  protected readonly step = signal(1);
  protected readonly totalSteps = 3;
  private readonly completeOnboarding = signal(false);

  /** Последний сохраненный профиль - источник цифр для режима просмотра. */
  protected readonly profile = signal<Profile | null>(null);

  /** Замеры от новых к старым: первый - текущий, последний - старт наблюдения. */
  protected readonly weightEntries = signal<WeightEntry[]>([]);
  protected readonly weightInput = signal('');

  protected readonly weightBusy = signal(false);
  protected readonly weightError = signal<string | null>(null);

  protected readonly nicknameInput = signal('');
  protected readonly nicknameBusy = signal(false);
  protected readonly accountError = signal<string | null>(null);
  protected readonly accountSaved = signal(false);

  protected readonly avatarModal = signal(false);

  /** Потолок как на сервере: 256 КБ на картинку. */
  private readonly maxAvatarBytes = 256 * 1024;

  protected readonly todayIso = toLocalIso(new Date());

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
    birthDate: new FormControl('', { nonNullable: true }),
    heightCm: new FormControl<number | null>(null),
    activity: new FormControl<ActivityLevel | null>(null),
    goal: new FormControl<Goal | null>(null),
    // Текстовые поля: «56,5» и «56.5» должны приниматься одинаково.
    targetWeightKg: new FormControl('', { nonNullable: true }),
    kgPerWeek: new FormControl('', { nonNullable: true }),
  });

  protected readonly currentWeight = computed(() => this.weightEntries()[0] ?? null);

  /** Дата рождения и возраст для шапки: «14 августа 1994 · 31 год». */
  protected readonly birthLabel = computed(() => {
    const birthDate = this.profile()?.birthDate;

    if (!birthDate) {
      return null;
    }

    const date = this.parseIso(birthDate);
    const formatted = date.toLocaleDateString('ru-RU', {
      day: 'numeric',
      month: 'long',
      year: 'numeric',
    });
    const age = this.ageOf(date);

    return age === null ? formatted : `${formatted} · ${age}`;
  });

  /** Полоса «О целях»: от первого замера к желаемому весу. */
  protected readonly goalPlan = computed<GoalPlan | null>(() => {
    const entries = this.weightEntries();
    const profile = this.profile();

    if (entries.length === 0 || profile === null || profile.targetWeightKg === null) {
      return null;
    }

    const target = profile.targetWeightKg;
    const current = entries[0].kg;
    const start = entries[entries.length - 1].kg;
    const total = Math.abs(start - target);
    const done = Math.abs(start - current);
    const percent = total === 0 ? 100 : Math.min(100, Math.max(0, Math.round((done / total) * 100)));

    const title =
      profile.goal === 'Gain'
        ? `Набор веса на ${this.formatShort(total)} кг`
        : profile.goal === 'Lose'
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
    const target = this.profile()?.targetWeightKg ?? null;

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
          // Профиля еще нет - сразу открываем правку, иначе нечего заполнять.
          this.onboarding.set(true);
          this.editing.set(true);
          return;
        }

        this.profile.set(profile);
        this.fillForm(profile);
      },
      error: (error: HttpErrorResponse) => this.error.set(describeProblem(error)),
    });

    this.reloadWeight();
  }

  /** Карандаш в правом верхнем углу: поля становятся редактируемыми. */
  protected startEdit(): void {
    const profile = this.profile();

    if (profile !== null) {
      this.fillForm(profile);
    }

    this.nicknameInput.set(this.account.nickname() ?? '');
    this.saved.set(false);
    this.editing.set(true);
  }

  protected cancelEdit(): void {
    const profile = this.profile();

    if (profile !== null) {
      this.fillForm(profile);
    }

    this.editing.set(false);
    this.error.set(null);
    this.weightError.set(null);
  }

  protected onBirthDate(iso: string | null): void {
    this.form.controls.birthDate.setValue(iso ?? '');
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
        next: () => {
          this.accountSaved.set(true);
          this.avatarModal.set(false);
        },
        error: (error: HttpErrorResponse) => this.accountError.set(describeProblem(error)),
      });
    };

    reader.readAsDataURL(file);
    input.value = '';
  }

  protected openAvatar(): void {
    this.avatarModal.set(true);
  }

  protected closeAvatar(): void {
    this.avatarModal.set(false);
  }

  protected removeAvatar(): void {
    this.accountError.set(null);

    this.account.removeAvatar().subscribe({
      next: () => {
        this.accountSaved.set(true);
        this.avatarModal.set(false);
      },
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
    const request = {
      sex: value.sex,
      birthDate: value.birthDate === '' ? null : value.birthDate,
      heightCm: value.heightCm,
      activity: value.activity,
      goal: value.goal,
      targetWeightKg,
      kgPerWeek,
    };

    const nickname = this.nicknameInput().trim();
    const nicknameChanged = nickname !== (this.account.nickname() ?? '');
    const finishesOnboarding = this.completeOnboarding();

    // Ник живет в отдельном эндпоинте: сохраняем его следом, чтобы одна кнопка
    // «Сохранить» записывала и профиль, и имя.
    this.profiles
      .save(request)
      .pipe(
        switchMap((profile) =>
          nicknameChanged
            ? this.account.updateNickname(nickname).pipe(map(() => profile))
            : of(profile),
        ),
      )
      .subscribe({
        next: (profile) => {
          this.busy.set(false);
          this.saved.set(true);
          this.editing.set(false);
          this.missingGoal.set(value.goal === null);
          this.onboarding.set(false);
          this.completeOnboarding.set(false);
          this.profile.set(profile);
          this.fillForm(profile);

          // Онбординг закончился: пишем стартовый вес (если его ввели) и уходим на главную.
          if (finishesOnboarding) {
            this.finishAfterOnboarding();
          }
        },
        error: (error: HttpErrorResponse) => {
          this.busy.set(false);
          this.error.set(describeProblem(error));
        },
      });
  }

  /** Стрелки у темпа: шаг 0,05 кг/нед, без выхода за 0-1,5. */
  protected bumpPace(delta: number): void {
    const current = parseDecimal(this.form.controls.kgPerWeek.value) ?? 0.25;
    const next = Math.min(1.5, Math.max(0, Math.round((current + delta) * 100) / 100));
    const text = String(Number(next.toFixed(2))).replace('.', ',');

    this.form.controls.kgPerWeek.setValue(text);
  }

  protected nextStep(): void {
    if (this.step() < this.totalSteps) {
      this.step.update((value) => value + 1);
    }
  }

  protected prevStep(): void {
    if (this.step() > 1) {
      this.step.update((value) => value - 1);
    }
  }

  /** «Заполню позже»: не запираем в онбординге, профиль можно дозаполнить позже. */
  protected skipOnboarding(): void {
    this.router.navigateByUrl('/');
  }

  /** «Готово» на последнем шаге: сохраняем профиль и открываем главную. */
  protected finishOnboarding(): void {
    this.completeOnboarding.set(true);
    this.submit();
  }

  /** Стартовый вес из онбординга: необязателен, ошибка не мешает открыть главную. */
  private finishAfterOnboarding(): void {
    const kg = parseDecimal(this.weightInput());

    if (kg === null || kg < 20 || kg > 500) {
      this.router.navigateByUrl('/');

      return;
    }

    this.weights.add(kg, toLocalIso(new Date())).subscribe({
      next: () => this.router.navigateByUrl('/'),
      error: () => this.router.navigateByUrl('/'),
    });
  }

  /** Значения для режима просмотра: пустое поле честно показываем прочерком. */
  protected sexLabel(): string {
    const sex = this.profile()?.sex;

    return sex ? this.sexTitles[sex] : '—';
  }

  protected heightLabel(): string {
    const height = this.profile()?.heightCm;

    return height === null || height === undefined ? '—' : `${height} см`;
  }

  protected activityLabel(): string {
    const activity = this.profile()?.activity;

    return activity ? this.activityTitles[activity] : '—';
  }

  protected goalLabel(): string {
    const goal = this.profile()?.goal;

    return goal ? this.goalTitles[goal] : '—';
  }

  protected targetLabel(): string {
    const target = this.profile()?.targetWeightKg;

    return target === null || target === undefined ? '—' : `${this.formatShort(target)} кг`;
  }

  protected paceLabel(): string {
    const pace = this.profile()?.kgPerWeek;

    return pace === null || pace === undefined ? '—' : `${this.formatInput(pace, 2)} кг/нед`;
  }

  protected format(value: number | null | undefined): string {
    return value === null || value === undefined ? '—' : value.toFixed(1).replace('.', ',');
  }

  /** Дата замера: «10 ноября». */
  protected formatDate(iso: string): string {
    return new Date(iso).toLocaleDateString('ru-RU', { day: 'numeric', month: 'long' });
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

  private fillForm(profile: Profile): void {
    this.form.patchValue({
      sex: profile.sex,
      birthDate: profile.birthDate ?? '',
      heightCm: profile.heightCm,
      activity: profile.activity,
      goal: profile.goal,
      targetWeightKg: this.formatInput(profile.targetWeightKg),
      kgPerWeek: this.formatInput(profile.kgPerWeek, 2),
    });
  }

  private parseIso(iso: string): Date {
    const [year, month, day] = iso.split('-').map(Number);

    return new Date(year, month - 1, day);
  }

  /** Возраст словами: «31 год», «22 года», «25 лет». */
  private ageOf(birth: Date): string | null {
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
