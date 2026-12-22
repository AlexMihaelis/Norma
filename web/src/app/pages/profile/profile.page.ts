import { HttpErrorResponse } from '@angular/common/http';
import {
  Component,
  DestroyRef,
  OnInit,
  computed,
  effect,
  inject,
  signal,
} from '@angular/core';
import { takeUntilDestroyed } from '@angular/core/rxjs-interop';
import { FormControl, FormGroup, ReactiveFormsModule } from '@angular/forms';
import { ActivatedRoute, Router, RouterLink } from '@angular/router';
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
import { ProfileReminderService } from '../../core/profile-reminder.service';
import { WeightService } from '../../core/weight.service';
import { DatePickerComponent } from '../../ui/date-picker/date-picker.component';
import { SelectFieldComponent, SelectOption } from '../../ui/select-field/select-field.component';
import { ProfileService } from './profile.service';

/** Прогресс к цели: что делаем с весом и сколько уже пройдено. */
interface GoalPlan {
  title: string;
  percent: number;
  remaining: number;
  achieved: boolean;
}

/**
 * Черновик знакомства, переживающий закрытие вкладки: шаг, ник, вес и поля формы.
 */
interface OnboardingDraft {
  step: number;
  nickname: string;
  weight: string;
  form: Record<string, unknown>;
}

/**
 * Экран профиля: шапка с фото, именем и датой рождения, две карточки данных
 * (основное и цель) и прогресс к цели. Пока не нажат карандаш в правом верхнем
 * углу, все поля только показываются - случайно ничего не поменять.
 */
@Component({
  selector: 'app-profile-page',
  imports: [ReactiveFormsModule, RouterLink, DatePickerComponent, SelectFieldComponent],
  templateUrl: './profile.page.html',
  styleUrl: './profile.page.scss',
})
export class ProfilePage implements OnInit {
  private readonly profiles = inject(ProfileService);
  private readonly weights = inject(WeightService);
  private readonly router = inject(Router);
  private readonly route = inject(ActivatedRoute);
  private readonly destroyRef = inject(DestroyRef);
  private readonly reminder = inject(ProfileReminderService);
  protected readonly account = inject(AccountService);

  protected readonly busy = signal(false);
  protected readonly error = signal<string | null>(null);
  protected readonly saved = signal(false);
  protected readonly missingGoal = signal(false);

  /** Профиля еще нет: страницу прячем, сразу показываем шаги знакомства. */
  protected readonly firstRun = signal(false);

  /** Форма знакомства открыта: при первом входе сама, дальше - по кнопке или из напоминания. */
  protected readonly wizardOpen = signal(false);

  /** Режим просмотра или правки: включается карандашом. */
  protected readonly editing = signal(false);

  /** Онбординг после регистрации: шаги в модальном окне, а не длинная форма. */
  protected readonly step = signal(1);
  protected readonly totalSteps = 3;
  private readonly completeOnboarding = signal(false);

  /** Черновик знакомства: чтобы закрытие вкладки не стирало введенное. */
  private draftRestoring = false;
  private draftLoaded = false;
  private readonly draftPrefix = 'norma.onboarding';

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

  /** Варианты выпадающих списков: пустое значение - «не указано». */
  protected readonly sexOptions: SelectOption[] = [
    { value: '', label: 'не указан' },
    ...this.sexes.map((sex) => ({ value: sex, label: sexTitles[sex] })),
  ];

  protected readonly activityOptions: SelectOption[] = [
    { value: '', label: 'не указана' },
    ...this.activities.map((activity) => ({ value: activity, label: activityTitles[activity] })),
  ];

  protected readonly goalOptions: SelectOption[] = [
    { value: '', label: 'не указана' },
    ...this.goals.map((goal) => ({ value: goal, label: goalTitles[goal] })),
  ];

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

  /** Без этих полей не считается норма калорий и воды - напоминаем дозаполнить. */
  protected readonly incomplete = computed(() => {
    const profile = this.profile();

    if (profile === null) {
      return true;
    }

    return (
      profile.sex === null ||
      profile.birthDate === null ||
      profile.heightCm === null ||
      profile.activity === null ||
      profile.goal === null
    );
  });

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

  constructor() {
    // Черновик знакомства: пишем на каждое изменение, пока окно открыто.
    this.form.valueChanges
      .pipe(takeUntilDestroyed(this.destroyRef))
      .subscribe(() => this.saveDraft());

    effect(() => {
      this.step();
      this.nicknameInput();
      this.weightInput();
      this.saveDraft();
    });
  }

  ngOnInit(): void {
    this.account.load().subscribe((me) => {
      // Черновик важнее сохраненного ника: человек мог не дойти до «Готово».
      if (this.nicknameInput().trim() === '') {
        this.nicknameInput.set(me?.nickname ?? '');
      }

      this.restoreDraftIfNeeded();
    });

    this.profiles.get().subscribe({
      next: (profile) => {
        if (profile === null) {
          // Профиля еще нет - сразу показываем шаги знакомства.
          this.firstRun.set(true);
          this.editing.set(true);
          this.openWizard();
          return;
        }

        this.profile.set(profile);
        this.fillForm(profile);
      },
      error: (error: HttpErrorResponse) => this.error.set(describeProblem(error)),
    });

    this.reloadWeight();

    // Из напоминания приходим с ?fill=1: открываем форму и чистим адрес.
    this.route.queryParamMap.pipe(takeUntilDestroyed(this.destroyRef)).subscribe((params) => {
      if (params.get('fill') === '1') {
        this.openWizard();
        void this.router.navigate([], { queryParams: {}, replaceUrl: true });
      }
    });
  }

  /** Открыть форму знакомства: при первом входе или по кнопке «Дозаполнить». */
  protected openWizard(): void {
    this.restoreDraftIfNeeded();
    this.wizardOpen.set(true);
  }

  /** Закрыть форму знакомства: черновик остается, чтобы вернуться к нему позже. */
  protected closeWizard(): void {
    this.wizardOpen.set(false);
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

  /** Выбор из списка: пустое значение означает «не указано». */
  protected onSex(raw: string | null): void {
    this.form.controls.sex.setValue((raw ?? null) as Sex | null);
  }

  protected onActivity(raw: string | null): void {
    this.form.controls.activity.setValue((raw ?? null) as ActivityLevel | null);
  }

  protected onGoal(raw: string | null): void {
    this.form.controls.goal.setValue((raw ?? null) as Goal | null);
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

        // Колокольчик и напоминание должны сразу увидеть новый вес.
        void this.reminder.refresh();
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
          const wasFirstRun = this.firstRun();

          this.busy.set(false);
          this.saved.set(true);
          this.editing.set(false);
          this.missingGoal.set(value.goal === null);
          this.firstRun.set(false);
          this.completeOnboarding.set(false);
          this.profile.set(profile);
          this.fillForm(profile);

          // Профиль дозаполнили - старый черновик знакомства больше не нужен.
          if (!this.incomplete()) {
            this.clearDraft();
          }

          // Сохранение могло закрыть напоминание: не ждем пятиминутного тика.
          void this.reminder.refresh();

          // Знакомство закончилось: сохраняем стартовый вес и закрываем шаги.
          if (finishesOnboarding) {
            this.finishWizard(wasFirstRun);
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

  /** «Заполню позже»: закрываем шаги, черновик остается - вернемся к нему позже. */
  protected skipOnboarding(): void {
    this.wizardOpen.set(false);

    if (this.firstRun()) {
      void this.router.navigateByUrl('/');
    }
  }

  /** «Готово»: пустую форму не сохраняем, иначе останется пустой профиль. */
  protected finishOnboarding(): void {
    if (!this.hasAnyInput()) {
      this.skipOnboarding();

      return;
    }

    this.completeOnboarding.set(true);
    this.submit();
  }

  /** После сохранения: закрываем шаги, чистим черновик, пишем стартовый вес. */
  private finishWizard(navigateHome: boolean): void {
    const kg = parseDecimal(this.weightInput());

    const done = () => {
      this.clearDraft();
      this.wizardOpen.set(false);

      // Вес записался уже после сохранения профиля - обновляем напоминание здесь.
      void this.reminder.refresh();

      if (navigateHome) {
        void this.router.navigateByUrl('/');
      }
    };

    if (kg !== null && kg >= 20 && kg <= 500) {
      this.weights.add(kg, toLocalIso(new Date())).subscribe({ next: done, error: done });

      return;
    }

    done();
  }

  /** Есть ли хоть что-то, что стоит сохранять. */
  private hasAnyInput(): boolean {
    const value = this.form.getRawValue();

    return (
      this.nicknameInput().trim() !== '' ||
      this.weightInput().trim() !== '' ||
      value.sex !== null ||
      value.birthDate !== '' ||
      value.heightCm !== null ||
      value.activity !== null ||
      value.goal !== null ||
      value.targetWeightKg.trim() !== '' ||
      value.kgPerWeek.trim() !== ''
    );
  }

  /** Черновик знакомства: свой ключ на каждый аккаунт. */
  private draftKey(): string | null {
    const email = this.account.email();

    return email === null ? null : `${this.draftPrefix}.${email}`;
  }

  private saveDraft(): void {
    if (!this.wizardOpen() || this.draftRestoring || this.busy()) {
      return;
    }

    const key = this.draftKey();

    if (key === null) {
      return;
    }

    const draft: OnboardingDraft = {
      step: this.step(),
      nickname: this.nicknameInput(),
      weight: this.weightInput(),
      form: this.form.getRawValue() as unknown as Record<string, unknown>,
    };

    localStorage.setItem(key, JSON.stringify(draft));
  }

  /** Вернуть черновик один раз за открытие страницы, до первого сохранения. */
  private restoreDraftIfNeeded(): void {
    if (this.draftLoaded) {
      return;
    }

    const key = this.draftKey();

    if (key === null) {
      return;
    }

    this.draftLoaded = true;
    const raw = localStorage.getItem(key);

    if (raw === null) {
      return;
    }

    try {
      const draft = JSON.parse(raw) as OnboardingDraft;
      const form = draft.form ?? {};

      this.draftRestoring = true;
      this.form.patchValue({
        sex: (form['sex'] as Sex | null) ?? null,
        birthDate: typeof form['birthDate'] === 'string' ? form['birthDate'] : '',
        heightCm: typeof form['heightCm'] === 'number' ? form['heightCm'] : null,
        activity: (form['activity'] as ActivityLevel | null) ?? null,
        goal: (form['goal'] as Goal | null) ?? null,
        targetWeightKg:
          typeof form['targetWeightKg'] === 'string' ? form['targetWeightKg'] : '',
        kgPerWeek: typeof form['kgPerWeek'] === 'string' ? form['kgPerWeek'] : '',
      });
      this.nicknameInput.set(draft.nickname ?? '');
      this.weightInput.set(draft.weight ?? '');
      this.step.set(Math.min(this.totalSteps, Math.max(1, draft.step ?? 1)));
    } catch {
      localStorage.removeItem(key);
    } finally {
      this.draftRestoring = false;
    }
  }

  private clearDraft(): void {
    const key = this.draftKey();

    if (key !== null) {
      localStorage.removeItem(key);
    }

    this.draftLoaded = false;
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
