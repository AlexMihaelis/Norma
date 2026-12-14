/**
 * Штрихкод товара: только цифры, не больше 14. Допустимые длины - EAN-8,
 * UPC-A, EAN-13 и GTIN-14. Контрольная цифра отсекает случайные наборы вроде
 * «1111111111111» еще до запроса в Open Food Facts.
 */
export function barcodeDigits(raw: string): string {
  return raw.replace(/\D/g, '').slice(0, 14);
}

export function isBarcodeLengthValid(digits: string): boolean {
  return [8, 12, 13, 14].includes(digits.length);
}

export function isBarcodeChecksumValid(digits: string): boolean {
  if (digits.length < 2 || !/^\d+$/.test(digits)) {
    return false;
  }

  let sum = 0;
  let weight = 3;

  for (let index = digits.length - 2; index >= 0; index -= 1) {
    sum += Number(digits[index]) * weight;
    weight = weight === 3 ? 1 : 3;
  }

  return Number(digits[digits.length - 1]) === (10 - (sum % 10)) % 10;
}
