import { Component, HostListener, computed, input, output, signal } from '@angular/core';

export interface SelectOption {
  value: string;
  label: string;
}

/**
 * Выпадающий список в стиле макета вместо нативного `select`: поле-пилюля,
 * стрелка с отступом от края и свой список с фиолетовой подсветкой.
 *
 * Значение приходит и уходит вручную (`value` + `valueChange`) - так же, как у
 * компонента даты, поэтому одинаково работает и с формами, и с сигналами.
 */
@Component({
  selector: 'app-select-field',
  templateUrl: './select-field.component.html',
  styleUrl: './select-field.component.scss',
})
export class SelectFieldComponent {
  readonly options = input<SelectOption[]>([]);
  readonly value = input<string | null>(null);
  readonly placeholder = input('Выбери значение');

  readonly valueChange = output<string | null>();

  protected readonly open = signal(false);

  protected readonly currentLabel = computed(() => {
    const value = this.value() ?? '';
    const option = this.options().find((candidate) => candidate.value === value);

    return option?.label ?? this.placeholder();
  });

  protected toggle(): void {
    this.open.update((open) => !open);
  }

  protected choose(option: SelectOption): void {
    this.valueChange.emit(option.value === '' ? null : option.value);
    this.open.set(false);
  }

  protected isSelected(option: SelectOption): boolean {
    return (this.value() ?? '') === option.value;
  }

  @HostListener('document:click')
  protected onDocumentClick(): void {
    this.open.set(false);
  }

  @HostListener('document:keydown.escape')
  protected onEscape(): void {
    this.open.set(false);
  }

  @HostListener('window:scroll')
  protected onScroll(): void {
    this.open.set(false);
  }
}
