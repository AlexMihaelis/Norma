/**
 * Разбор чисел, которые пользователь вводит руками.
 *
 * Русская раскладка дает запятую («72,2»), английская - точку («72.2»), и
 * пользователь не должен думать, какую клавишу нажал. `type="number"` такой
 * ввод не принимает вовсе, поэтому поля сделаны текстовыми, а число собираем
 * здесь: одна точка замены на запятую и пробелы (в том числе неразрывные).
 */
export function parseDecimal(raw: string | null | undefined): number | null {
  if (raw === null || raw === undefined) {
    return null;
  }

  const normalized = raw.replace(/[\s\u00a0]/g, '').replace(',', '.').trim();

  if (normalized === '' || normalized === '.' || normalized === '-' || normalized === '-.') {
    return null;
  }

  const value = Number(normalized);

  return Number.isFinite(value) ? value : null;
}
