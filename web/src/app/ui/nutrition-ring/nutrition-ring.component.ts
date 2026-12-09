import { Component, computed, input } from '@angular/core';

interface RingArc {
  color: string;
  dash: string;
  offset: number;
}

/**
 * Кольцо БЖУ. Окружность делят три макроса по доле калорий съеденного за день
 * (белок 4 ккал/г, жир 9, углеводы 4), а не по проценту выполнения цели: иначе
 * в день, когда съедено мало, все сектора превращаются в тонкие штрихи и белка
 * на кольце просто не видно.
 */
@Component({
  selector: 'app-nutrition-ring',
  templateUrl: './nutrition-ring.component.html',
  styleUrl: './nutrition-ring.component.scss',
  host: { '[class.large]': "size() === 'lg'" },
})
export class NutritionRingComponent {
  readonly kcal = input.required<number>();
  readonly protein = input.required<number>();
  readonly fat = input.required<number>();
  readonly carbs = input.required<number>();

  /** Размер: обычный для главной, крупный - в дневнике. */
  readonly size = input<'md' | 'lg'>('md');

  /** Кольцо 108x108, обводка 15: радиус 46 оставляет по 10 пикселей с каждой стороны. */
  protected readonly radius = 46;

  /**
   * Зазор между секторами в процентах длины окружности (у круга pathLength=100).
   * Тонкий зазор убирает «шов» на стыке и делает доли различимыми глазом.
   */
  private readonly gap = 1;

  protected readonly arcs = computed<RingArc[]>(() => {
    const parts = [
      { color: 'var(--color-protein)', kcal: this.protein() * 4 },
      { color: 'var(--color-fat-pastel)', kcal: this.fat() * 9 },
      { color: 'var(--color-carbs-pastel)', kcal: this.carbs() * 4 },
    ].filter((part) => part.kcal > 0);

    const total = parts.reduce((sum, part) => sum + part.kcal, 0);

    if (total <= 0) {
      return [];
    }

    // Один макрос - ровное кольцо без зазоров; несколько - с зазором.
    const gap = parts.length > 1 ? this.gap : 0;
    const usable = 100 - gap * parts.length;
    let sent = 0;

    return parts.map((part) => {
      // Совсем маленькая доля все равно должна быть видна, а не исчезать в шве.
      const length = Math.max(0.8, (part.kcal / total) * usable);
      const arc = {
        color: part.color,
        dash: `${length.toFixed(2)} ${(100 - length).toFixed(2)}`,
        offset: -sent,
      };

      sent += length + gap;

      return arc;
    });
  });

  protected readonly kcalText = computed(() => Math.round(this.kcal()).toLocaleString('ru-RU'));
}
