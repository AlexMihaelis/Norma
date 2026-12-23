# Веб-клиент «Нормы» (Angular 20)

Одностраничное приложение для браузера. Ходит в тот же API, что и мобильный
клиент: `src/Norma.Api`, префикс `/api/v1`. Авторизация - JWT, часовой пояс -
заголовок `X-TimeZone`.

## Запуск

Нужен запущенный API на `http://localhost:5150` (см. корневой README).

```powershell
npm install   # один раз
npm start     # http://localhost:4200
```

Дев-сервер слушает `127.0.0.1:4200` (задано в `angular.json`), а не IPv6 `[::1]`:
иначе браузер, идущий на `localhost` через IPv4, получает `ERR_CONNECTION_REFUSED`.

## Сборка и проверки

```powershell
npm run build   # production-сборка в dist/web
npm test        # Karma + Jasmine
```

## Устройство

```
src/app/
  core/        сервисы, модели, интерцепторы, разбор чисел и дат
  pages/       экраны: home, diary, menu, recipes, weight, stats, profile, settings, login
  ui/          переиспользуемые компоненты: date-picker, select-field, nutrition-ring, logo
src/styles/    SCSS-токены и светлая/тёмная темы
```

- HTTP - через сервисы `pages/<экран>/*.service.ts`; компонент только решает,
  что показать.
- Цвета - только через `var(--color-*)` из `src/styles/_theme.scss`; иначе
  ломается тёмная тема.
- Экран «Меню»: `pages/menu/menu.page.ts` (состояние и прогресс) и
  `menu-editor.component.ts` (своё меню).

Подробная карта сервисов - в [../docs/CODE-MAP.md](../docs/CODE-MAP.md).
