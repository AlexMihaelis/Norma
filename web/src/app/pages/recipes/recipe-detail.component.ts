import { HttpErrorResponse } from '@angular/common/http';
import { DecimalPipe } from '@angular/common';
import { Component, computed, effect, inject, input, output, signal } from '@angular/core';
import { RouterLink } from '@angular/router';
import { Recipe } from '../../core/api.models';
import { describeProblem } from '../../core/problem';
import { AddToDiaryComponent } from './add-to-diary.component';
import { RecipeNutritionComponent } from './recipe-nutrition.component';
import { RecipePhotoComponent } from './recipe-photo.component';
import { RecipesService } from './recipes.service';

/**
 * Карточка рецепта: фото, КБЖУ, состав, инструкция и кнопки. Открывается поверх
 * списка, поэтому не теряет место прокрутки под ним.
 */
@Component({
  selector: 'app-recipe-detail',
  imports: [DecimalPipe, RecipePhotoComponent, RecipeNutritionComponent, AddToDiaryComponent, RouterLink],
  templateUrl: './recipe-detail.component.html',
  styleUrl: './recipe-detail.component.scss',
})
export class RecipeDetailComponent {
  private readonly recipes = inject(RecipesService);

  readonly recipe = input.required<Recipe>();
  /** Подписи меток: код с сервера на русский переводит только справочник. */
  readonly titles = input.required<Record<string, string>>();
  /** Страница по ссылке только смотрит: редактирование и удаление скрыты. */
  readonly allowManagement = input(true);

  /** Список изменился: избранное, правка или удаление. */
  readonly changed = output<void>();
  readonly edited = output<Recipe>();
  readonly closed = output<void>();
  /** Блюдо записано в дневник. */
  readonly added = output<void>();

  protected readonly current = signal<Recipe | null>(null);
  protected readonly addOpen = signal(false);
  protected readonly addedNotice = signal(false);
  /** Какой день открыть в дневнике по ссылке из уведомления. */
  protected readonly diaryDate = signal<string | null>(null);
  protected readonly confirmDelete = signal(false);
  protected readonly busy = signal(false);
  protected readonly error = signal<string | null>(null);
  protected readonly shareBusy = signal(false);
  protected readonly shareNotice = signal<string | null>(null);

  /** Может ли текущий пользователь записать блюдо в дневник. */
  protected readonly canUse = computed(() => {
    const recipe = this.current();

    return recipe !== null && (recipe.isOwn || recipe.isPublic);
  });

  protected readonly tagList = computed(() => {
    const recipe = this.current();

    if (!recipe) {
      return [];
    }

    const titles = this.titles();

    return [...recipe.autoTags, ...recipe.tags]
      .map((code) => titles[code])
      .filter((title): title is string => Boolean(title));
  });

  constructor() {
    // Внешний рецепт приходит из списка; после правки родитель присылает новый.
    effect(() => this.current.set(this.recipe()));
  }

  protected toggleFavorite(): void {
    const recipe = this.current();

    if (!recipe) {
      return;
    }

    this.busy.set(true);

    this.recipes.setFavorite(recipe.id, !recipe.isFavorite).subscribe({
      next: () => {
        this.current.set({ ...recipe, isFavorite: !recipe.isFavorite });
        this.busy.set(false);
        this.changed.emit();
      },
      error: (error: HttpErrorResponse) => {
        this.busy.set(false);
        this.error.set(describeProblem(error));
      },
    });
  }

  protected edit(): void {
    const recipe = this.current();

    if (recipe) {
      this.edited.emit(recipe);
    }
  }

  protected remove(): void {
    const recipe = this.current();

    if (!recipe) {
      return;
    }

    this.busy.set(true);

    this.recipes.remove(recipe.id).subscribe({
      next: () => {
        this.busy.set(false);
        this.changed.emit();
        this.closed.emit();
      },
      error: (error: HttpErrorResponse) => {
        this.busy.set(false);
        this.confirmDelete.set(false);
        this.error.set(describeProblem(error));
      },
    });
  }

  protected openAdd(): void {
    this.addOpen.set(true);
  }

  /** Ссылка «поделиться»: сервер отдает прежнюю или создает новую. */
  protected share(): void {
    const recipe = this.current();

    if (!recipe || this.shareBusy()) {
      return;
    }

    this.shareBusy.set(true);
    this.shareNotice.set(null);
    this.error.set(null);

    this.recipes.share(recipe.id).subscribe({
      next: (response) => {
        const url = `${location.origin}/shared/recipe/${response.token}`;

        this.current.set({ ...recipe, hasShareLink: true });
        this.copy(url);
        this.shareBusy.set(false);
      },
      error: (error: HttpErrorResponse) => {
        this.shareBusy.set(false);
        this.error.set(describeProblem(error));
      },
    });
  }

  /** Отзыв ссылки: старый адрес перестает открываться у всех. */
  protected revokeShare(): void {
    const recipe = this.current();

    if (!recipe || this.shareBusy()) {
      return;
    }

    this.shareBusy.set(true);
    this.shareNotice.set(null);

    this.recipes.revokeShare(recipe.id).subscribe({
      next: () => {
        this.current.set({ ...recipe, hasShareLink: false });
        this.shareBusy.set(false);
        this.shareNotice.set('Ссылка отозвана - по старому адресу рецепт больше не открыть.');
      },
      error: (error: HttpErrorResponse) => {
        this.shareBusy.set(false);
        this.error.set(describeProblem(error));
      },
    });
  }

  private copy(url: string): void {
    if (!navigator.clipboard) {
      this.shareNotice.set(`Скопируй ссылку вручную: ${url}`);
      return;
    }

    navigator.clipboard
      .writeText(url)
      .then(() => this.shareNotice.set(`Ссылка скопирована: ${url}`))
      .catch(() => this.shareNotice.set(`Скопируй ссылку вручную: ${url}`));
  }

  protected onAdded(date: string): void {
    this.addOpen.set(false);
    this.diaryDate.set(date);
    this.addedNotice.set(true);
    this.added.emit();
  }

  protected close(): void {
    this.closed.emit();
  }
}