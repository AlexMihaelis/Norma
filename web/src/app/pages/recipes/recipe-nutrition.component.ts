import { DecimalPipe } from '@angular/common';
import { Component, input } from '@angular/core';

/**
 * КБЖУ на 100 г в форме рецепта: считает родитель, компонент только показывает.
 * Держим отдельно, чтобы форма не разрасталась.
 */
@Component({
  selector: 'app-recipe-nutrition',
  imports: [DecimalPipe],
  templateUrl: './recipe-nutrition.component.html',
  styleUrl: './recipe-nutrition.component.scss',
})
export class RecipeNutritionComponent {
  readonly grams = input(0);
  readonly kcalPer100 = input(0);
  readonly proteinPer100 = input(0);
  readonly fatPer100 = input(0);
  readonly carbsPer100 = input(0);
  readonly hasNutrition = input(false);
  readonly manualActive = input(false);
}
