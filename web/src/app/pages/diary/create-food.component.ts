import { HttpErrorResponse } from '@angular/common/http';
import { Component, inject, output, signal } from '@angular/core';
import { FoodSummary } from '../../core/api.models';
import { parseDecimal } from '../../core/number';
import { describeProblem } from '../../core/problem';
import { SelectFieldComponent, SelectOption } from '../../ui/select-field/select-field.component';
import { DiaryService } from './diary.service';

/**
 * Свой продукт в отдельном окне: название, единица и КБЖУ на 100 г или 100 мл.
 * После создания продукт попадает в общий каталог и сразу выбирается в приеме.
 */
@Component({
  selector: 'app-create-food',
  imports: [SelectFieldComponent],
  templateUrl: './create-food.component.html',
  styleUrl: './create-food.component.scss',
})
export class CreateFoodComponent {
  private readonly diary = inject(DiaryService);

  /** Созданный продукт - родитель закроет окно и подставит его в прием. */
  readonly created = output<FoodSummary>();

  readonly closed = output<void>();

  protected readonly name = signal('');
  protected readonly unit = signal<'Gram' | 'Milliliter'>('Gram');
  protected readonly unitOptions: SelectOption[] = [
    { value: 'Gram', label: 'граммы' },
    { value: 'Milliliter', label: 'миллилитры' },
  ];
  protected readonly kcal = signal('');
  protected readonly protein = signal('');
  protected readonly fat = signal('');
  protected readonly carbs = signal('');
  protected readonly busy = signal(false);
  protected readonly error = signal<string | null>(null);

  protected onName(raw: string): void {
    this.name.set(raw);
  }

  protected onUnit(raw: string): void {
    this.unit.set(raw === 'Milliliter' ? 'Milliliter' : 'Gram');
  }

  protected onNumber(field: 'kcal' | 'protein' | 'fat' | 'carbs', raw: string): void {
    switch (field) {
      case 'kcal':
        this.kcal.set(raw);
        break;
      case 'protein':
        this.protein.set(raw);
        break;
      case 'fat':
        this.fat.set(raw);
        break;
      case 'carbs':
        this.carbs.set(raw);
        break;
    }
  }

  protected submit(): void {
    const name = this.name().trim();

    if (name.length < 2) {
      this.error.set('Название должно быть от 2 до 100 символов.');
      return;
    }

    const kcal = parseDecimal(this.kcal()) ?? 0;
    const protein = parseDecimal(this.protein()) ?? 0;
    const fat = parseDecimal(this.fat()) ?? 0;
    const carbs = parseDecimal(this.carbs()) ?? 0;

    if (kcal < 0 || kcal > 950) {
      this.error.set('Калорийность на 100 г должна быть от 0 до 950 ккал.');
      return;
    }

    if ([protein, fat, carbs].some((value) => value < 0 || value > 100)) {
      this.error.set('Каждый макронутриент на 100 г должен быть от 0 до 100 г.');
      return;
    }

    if (protein + fat + carbs > 100) {
      this.error.set('Сумма белков, жиров и углеводов на 100 г не может быть больше 100 г.');
      return;
    }

    this.busy.set(true);
    this.error.set(null);

    this.diary
      .createFood({
        name,
        state: 'Unknown',
        baseUnit: this.unit(),
        kcalPer100: kcal,
        proteinPer100: protein,
        fatPer100: fat,
        carbsPer100: carbs,
      })
      .subscribe({
        next: (food) => {
          this.busy.set(false);
          this.created.emit(food);
        },
        error: (error: HttpErrorResponse) => {
          this.busy.set(false);
          this.error.set(describeProblem(error));
        },
      });
  }

  protected cancel(): void {
    this.closed.emit();
  }
}
