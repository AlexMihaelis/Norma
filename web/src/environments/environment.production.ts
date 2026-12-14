/** Настройки для сборки в контейнере: API доступен по тому же адресу через nginx-прокси. */
export const environment = {
  apiUrl: '/api/v1',
} as const;

/** Ключи localStorage, вынесены сюда, чтобы сервис и interceptor не разъезжались. */
export const storageKeys = {
  token: 'norma.token',
  email: 'norma.email',
  theme: 'norma.theme',
} as const;
