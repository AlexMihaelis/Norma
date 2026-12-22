import { HttpErrorResponse } from '@angular/common/http';
import { Component, OnInit, inject, signal } from '@angular/core';
import { ActivatedRoute, Router, RouterLink } from '@angular/router';
import { Recipe } from '../../core/api.models';
import { describeProblem } from '../../core/problem';
import { RecipeDetailComponent } from '../recipes/recipe-detail.component';
import { RecipesService } from '../recipes/recipes.service';

/**
 * Рецепт по ссылке «поделиться». Открывается только вошедшему (это проверяет
 * authGuard), показывает карточку в режиме просмотра: чужие правки и удаление
 * недоступны, а публичный рецепт можно записать в дневник.
 */
@Component({
  selector: 'app-shared-recipe-page',
  imports: [RecipeDetailComponent, RouterLink],
  templateUrl: './shared-recipe.component.html',
  styleUrl: './shared-recipe.component.scss',
})
export class SharedRecipePage implements OnInit {
  private readonly recipes = inject(RecipesService);
  private readonly route = inject(ActivatedRoute);
  private readonly router = inject(Router);

  protected readonly recipe = signal<Recipe | null>(null);
  protected readonly titles = signal<Record<string, string>>({});
  protected readonly loading = signal(true);
  protected readonly error = signal<string | null>(null);

  ngOnInit(): void {
    const token = this.route.snapshot.paramMap.get('token') ?? '';

    this.recipes.tags().subscribe({
      next: (response) =>
        this.titles.set(Object.fromEntries(response.items.map((tag) => [tag.code, tag.title]))),
      error: () => this.titles.set({}),
    });

    this.recipes.getShared(token).subscribe({
      next: (recipe) => {
        this.recipe.set(recipe);
        this.loading.set(false);
      },
      error: (error: HttpErrorResponse) => {
        this.loading.set(false);
        this.error.set(
          error.status === 404
            ? 'Ссылка недействительна или её отозвали. Попроси автора прислать новую.'
            : describeProblem(error),
        );
      },
    });
  }

  protected close(): void {
    void this.router.navigateByUrl('/recipes');
  }
}
