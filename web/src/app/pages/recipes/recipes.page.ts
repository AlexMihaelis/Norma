import { HttpErrorResponse } from '@angular/common/http';
import { DecimalPipe } from '@angular/common';
import {
  Component,
  DestroyRef,
  HostListener,
  OnInit,
  computed,
  inject,
  signal,
} from '@angular/core';
import { takeUntilDestroyed } from '@angular/core/rxjs-interop';
import { Subject, debounceTime, distinctUntilChanged } from 'rxjs';
import { Recipe, RecipeSummary, RecipeTag } from '../../core/api.models';
import { describeProblem } from '../../core/problem';
import { RecipeDetailComponent } from './recipe-detail.component';
import { RecipeFormComponent } from './recipe-form.component';
import { RecipePhotoComponent } from './recipe-photo.component';
import { RecipesService } from './recipes.service';

/**
 * Экран рецептов: поиск, быстрые чипсы, панель фильтров, список карточек и
 * модалки формы и карточки рецепта. Автоматические метки приходят с сервера,
 * ручные ставит человек в форме.
 */
@Component({
  selector: 'app-recipes-page',
  imports: [DecimalPipe, RecipeDetailComponent, RecipeFormComponent, RecipePhotoComponent],
  templateUrl: './recipes.page.html',
  styleUrl: './recipes.page.scss',
})
export class RecipesPage implements OnInit {
  private readonly recipes = inject(RecipesService);
  private readonly destroyRef = inject(DestroyRef);

  /** Сколько минут считается «быстро»: так помечены быстрые рецепты в макете. */
  protected readonly quickMinutes = 20;

  protected readonly catalog = signal<RecipeTag[]>([]);
  protected readonly items = signal<RecipeSummary[]>([]);
  protected readonly loading = signal(true);
  protected readonly error = signal<string | null>(null);
  protected readonly notice = signal<string | null>(null);

  protected readonly query = signal('');
  /** «Мои» - собственные рецепты, «Общие» - публичные рецепты других. */
  protected readonly scope = signal<'mine' | 'public'>('mine');
  protected readonly favoritesOnly = signal(false);
  protected readonly quickOnly = signal(false);
  protected readonly activeFilter = signal<RecipeTag | null>(null);
  protected readonly filterOpen = signal(false);

  protected readonly formOpen = signal(false);
  protected readonly editing = signal<Recipe | null>(null);
  protected readonly detail = signal<Recipe | null>(null);
  protected readonly detailOpen = signal(false);
  protected readonly detailBusy = signal(false);

  protected readonly titles = computed<Record<string, string>>(() =>
    Object.fromEntries(this.catalog().map((tag) => [tag.code, tag.title])),
  );

  /** Чипсы как в макете: четыре приема пищи, духовка и «Быстро». */
  private readonly chipCodes = ['Breakfast', 'Lunch', 'Dinner', 'Snack', 'Oven'] as const;

  protected readonly chips = computed(() =>
    this.chipCodes.map((code) => ({ code, title: this.chipTitle(code) })),
  );

  /** Остальные метки живут в панели фильтров, чтобы не растягивать строку чипсов. */
  protected readonly manualTags = computed(() => this.catalog().filter((tag) => !tag.auto));

  protected readonly tagGroups = computed(() => {
    const groups = new Map<string, RecipeTag[]>();

    for (const tag of this.manualTags()) {
      const tags = groups.get(tag.group) ?? [];
      tags.push(tag);
      groups.set(tag.group, tags);
    }

    return [...groups].map(([title, tags]) => ({ title, tags }));
  });

  /** «Быстро» режем на клиенте: сервер не знает про такой фильтр. */
  protected readonly visibleItems = computed(() => {
    if (!this.quickOnly()) {
      return this.items();
    }

    return this.items().filter(
      (item) => item.cookingMinutes !== null && item.cookingMinutes <= this.quickMinutes,
    );
  });

  protected readonly hasFilter = computed(
    () => this.favoritesOnly() || this.quickOnly() || this.activeFilter() !== null,
  );

  protected readonly allActive = computed(() => !this.hasFilter());

  /** Метка из панели не входит в быстрые чипсы: показываем ее отдельно и даем снять. */
  protected readonly extraChip = computed(() => {
    const active = this.activeFilter();

    if (!active || (this.chipCodes as readonly string[]).includes(active.code)) {
      return null;
    }

    return { code: active.code, title: this.chipTitle(active.code) };
  });

  private readonly queries = new Subject<string>();

  ngOnInit(): void {
    this.recipes.tags().subscribe({
      next: (response) => this.catalog.set(response.items),
      error: () => this.catalog.set([]),
    });

    this.queries
      .pipe(debounceTime(300), distinctUntilChanged(), takeUntilDestroyed(this.destroyRef))
      .subscribe(() => this.load());

    this.load();
  }

  protected onQuery(value: string): void {
    this.query.set(value);
    this.queries.next(value.trim());
  }

  /** Панель фильтров закрывается кликом мимо и по Escape. */
  @HostListener('document:click')
  protected closeFilters(): void {
    this.filterOpen.set(false);
  }

  @HostListener('document:keydown.escape')
  protected closeFiltersOnEscape(): void {
    this.filterOpen.set(false);
  }

  protected toggleFilters(event: MouseEvent): void {
    event.stopPropagation();
    this.filterOpen.update((open) => !open);
  }

  protected toggleFavorites(): void {
    this.favoritesOnly.update((value) => !value);
    this.load();
  }

  protected setScope(scope: 'mine' | 'public'): void {
    if (this.scope() === scope) {
      return;
    }

    this.scope.set(scope);

    // Избранное - личная отметка автора, в «Общих» она ни о чем не говорит.
    if (scope === 'public') {
      this.favoritesOnly.set(false);
    }

    this.load();
  }

  protected toggleQuick(): void {
    this.quickOnly.update((value) => !value);
  }

  protected toggleTag(tag: RecipeTag): void {
    this.activeFilter.update((current) => (current?.code === tag.code ? null : tag));
    this.filterOpen.set(false);
    this.load();
  }

  /** Чипсы знают только код метки: саму метку берем из справочника. */
  protected toggleChip(code: string): void {
    const tag = this.manualTags().find((item) => item.code === code) ?? {
      code,
      title: this.chipTitle(code),
      group: '',
      auto: false,
    };

    this.toggleTag(tag);
  }

  protected clearFilter(): void {
    this.activeFilter.set(null);
    this.quickOnly.set(false);
    this.favoritesOnly.set(false);
    this.load();
  }

  /** Снять метку, выбранную в панели фильтров. */
  protected clearTagFilter(): void {
    this.activeFilter.set(null);
    this.load();
  }

  protected resetFilters(): void {
    this.clearFilter();
    this.filterOpen.set(false);
  }

  /** Подписи чипсов во множественном числе, как в макете: «Обеды», а не «обед». */
  protected chipTitle(code: string): string {
    const plural: Record<string, string> = {
      Breakfast: 'Завтраки',
      Lunch: 'Обеды',
      Dinner: 'Ужины',
      Snack: 'Перекусы',
      Salad: 'Салаты',
      Soup: 'Супы',
      Baking: 'Выпечка',
      Appetizer: 'Закуски',
      AirFryer: 'Аэрогриль',
      SlowCooker: 'Мультиварка',
      Oven: 'Духовка',
      Pan: 'Сковорода',
    };

    if (plural[code]) {
      return plural[code];
    }

    const title = this.catalog().find((tag) => tag.code === code)?.title ?? code;

    return title.charAt(0).toUpperCase() + title.slice(1);
  }

  protected load(): void {
    this.recipes.list(this.filter()).subscribe({
      next: (response) => {
        this.items.set(response.items);
        this.loading.set(false);
        this.error.set(null);
      },
      error: (error: HttpErrorResponse) => {
        this.loading.set(false);
        this.error.set(describeProblem(error));
      },
    });
  }

  protected openDetail(item: RecipeSummary): void {
    this.detailBusy.set(true);

    this.recipes.get(item.id).subscribe({
      next: (recipe) => {
        this.detailBusy.set(false);
        this.detail.set(recipe);
        this.detailOpen.set(true);
      },
      error: (error: HttpErrorResponse) => {
        this.detailBusy.set(false);
        this.error.set(describeProblem(error));
      },
    });
  }

  protected toggleFavorite(item: RecipeSummary, event: Event): void {
    event.stopPropagation();

    this.recipes.setFavorite(item.id, !item.isFavorite).subscribe({
      next: () => {
        this.items.update((list) =>
          list.map((recipe) =>
            recipe.id === item.id ? { ...recipe, isFavorite: !item.isFavorite } : recipe,
          ),
        );

        const open = this.detail();

        if (open?.id === item.id) {
          this.detail.set({ ...open, isFavorite: !item.isFavorite });
        }
      },
      error: (error: HttpErrorResponse) => this.error.set(describeProblem(error)),
    });
  }

  /** Кнопка ссылки на карточке: не открывает карточку, а сразу копирует адрес. */
  protected shareRecipe(item: RecipeSummary, event: Event): void {
    event.stopPropagation();

    this.recipes.share(item.id).subscribe({
      next: (response) => {
        const url = `${location.origin}/shared/recipe/${response.token}`;

        this.items.update((list) =>
          list.map((recipe) =>
            recipe.id === item.id ? { ...recipe, hasShareLink: true } : recipe,
          ),
        );

        this.copyShareLink(url);
      },
      error: (error: HttpErrorResponse) => this.error.set(describeProblem(error)),
    });
  }

  protected openCreate(): void {
    this.editing.set(null);
    this.formOpen.set(true);
  }

  protected openEdit(recipe: Recipe): void {
    this.editing.set(recipe);
    this.detailOpen.set(false);
    this.formOpen.set(true);
  }

  protected onSaved(recipe: Recipe): void {
    this.formOpen.set(false);
    this.editing.set(null);
    this.notice.set(`Рецепт «${recipe.name}» сохранен.`);
    this.detail.set(recipe);
    this.detailOpen.set(true);
    this.load();
  }

  protected closeForm(): void {
    this.formOpen.set(false);
    this.editing.set(null);
  }

  protected closeDetail(): void {
    this.detailOpen.set(false);
    this.detail.set(null);
  }

  protected onDetailChanged(): void {
    this.load();
  }

  protected onRecipeAdded(): void {
    this.notice.set('Блюдо записано в дневник.');
  }

  private copyShareLink(url: string): void {
    if (!navigator.clipboard) {
      this.notice.set(`Скопируй ссылку вручную: ${url}`);
      return;
    }

    navigator.clipboard
      .writeText(url)
      .then(() => this.notice.set(`Ссылка скопирована: ${url}`))
      .catch(() => this.notice.set(`Скопируй ссылку вручную: ${url}`));
  }

  private filter(): {
    q?: string;
    favorite?: boolean;
    tag?: string;
    autoTag?: string;
    scope?: 'mine' | 'public' | 'all';
  } {
    const active = this.activeFilter();

    return {
      q: this.query().trim() || undefined,
      favorite: this.favoritesOnly() || undefined,
      tag: active && !active.auto ? active.code : undefined,
      autoTag: active?.auto ? active.code : undefined,
      scope: this.scope(),
    };
  }
}
