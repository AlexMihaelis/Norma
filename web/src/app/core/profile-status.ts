import { Profile } from './api.models';

/**
 * Хватает ли полей профиля, чтобы посчитать норму. Вес проверяется отдельно:
 * план считается от последнего замера, а не из профиля.
 */
export function isProfileFilled(profile: Profile | null): boolean {
  return (
    profile !== null &&
    profile.sex !== null &&
    profile.birthDate !== null &&
    profile.heightCm !== null &&
    profile.activity !== null &&
    profile.goal !== null
  );
}
