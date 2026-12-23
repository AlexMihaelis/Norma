# Норма (Norma)

![.NET](https://img.shields.io/badge/.NET-9-512BD4?logo=dotnet&logoColor=white)
![Angular](https://img.shields.io/badge/Angular-20-DD0031?logo=angular&logoColor=white)
![Flutter](https://img.shields.io/badge/Flutter-3.50-02569B?logo=flutter&logoColor=white)
![PostgreSQL](https://img.shields.io/badge/PostgreSQL-16-4169E1?logo=postgresql&logoColor=white)
![Docker](https://img.shields.io/badge/Docker-Compose-2496ED?logo=docker&logoColor=white)

**Дневник питания, веса и активности, который сначала планирует, а потом считает.**

«Норма» собирает профиль, норму КБЖУ, дневник, вес, воду и активность в одном
месте. Но главная фишка - не считать съеденное, а собрать меню на день или
неделю под твою норму: с аллергенами, списком покупок и честной оценкой, если в
коридор попасть не удалось.

```powershell
docker compose up -d --build --wait
# сайт: http://localhost:4200
```

## Что умеет

- **Профиль и норма.** Пол, возраст, рост, активность, цель и темп; BMR по
  Mifflin-St Jeor, TDEE, целевые ккал и БЖУ.
- **Дневник.** Шесть приемов, поиск продуктов, свои продукты и порции, штрихкод
  Open Food Facts, повтор предыдущего дня, история по датам.
- **Меню.** Генератор на день/неделю с коридором ±10% по ккал и ±20% по макросам,
  аллергены fail-closed, выбор нужных приемов пищи, список покупок, «Моё меню»,
  история, ссылка, прогресс и фиксация приема или целого дня в дневник с правкой
  граммовок.
- **Рецепты.** Состав, автоматические и ручные метки, фото, избранное, приватные
  и публичные, ссылка на рецепт, запись в дневник.
- **Прогресс.** Вес и тренд, обхваты, ИМТ и норма веса, вода, активность,
  статистика за период.
- **Аккаунт.** Вход и регистрация с кодом на почту, сброс пароля, темы, экспорт и
  удаление данных.

## Почему это интересно

- **Вертикальные срезы + функциональное ядро**, а не CQRS/MediatR. Один сценарий -
  одна папка; все расчеты - чистые функции без EF, DI и `DateTime.Now`.
- **Генератор меню проверяется тестами**, а не глазами: коридор, разнообразие,
  лимиты порций, детерминированный seed и property-based проверки.
- **Аллергены fail-closed.** Нет данных о составе - блюдо не предлагаем. Пропустить
  аллерген хуже, чем не предложить блюдо.
- **Настоящие интеграционные тесты** на `WebApplicationFactory` + Testcontainers:
  поднимается PostgreSQL, проверяются срезы и изоляция по `userId`.
- **Один API - два клиента.** Angular для браузера и Flutter для телефона, общие
  контракты и сценарии.

## Стек

| Слой | Технологии |
|---|---|
| Backend | .NET 9, ASP.NET Core minimal API, EF Core, PostgreSQL, JWT, SMTP/Mailpit |
| Web | Angular 20, TypeScript, SCSS-токены, светлая и темная темы |
| Mobile | Flutter 3.50, Material 3, http, shared_preferences |
| Инфраструктура | Docker Compose, nginx, Testcontainers, Swagger/Scalar |
| Тесты | xUnit, FluentAssertions, FsCheck/CsCheck, юнит + интеграционные |

## Архитектура

```mermaid
flowchart LR
    Web[Angular web] --> API[ASP.NET Core minimal API]
    Mobile[Flutter mobile] --> API
    API --> Core[Norma.Core<br/>чистые функции]
    API --> DB[(PostgreSQL)]
    API --> OFF[Open Food Facts]
```

- `Features/` - вертикальные срезы: HTTP-контракт, обработчик, валидация, ответ.
- `Core/` - расчеты: энергия, БЖУ, тренд, вода, активность, рецепты, меню.
- `Data/` - EF Core, конфигурации, миграции, сидеры.
- `web/` и `mobile/` - клиенты; бизнес-правил в них нет, только отображение.

Подробная карта модулей, сервисов и методов - в [docs/CODE-MAP.md](docs/CODE-MAP.md).

## Быстрый старт

### Весь стек в Docker

Нужен запущенный Docker Desktop. Одна команда собирает образы и поднимает базу,
API, почтовый ящик и сайт:

```powershell
docker compose up -d --build --wait
```

`--wait` возвращается, когда все контейнеры стали healthy. Первый запуск качает
образы .NET, Node и nginx - нужен интернет и несколько минут.

После старта:

- сайт - http://localhost:4200
- API - http://localhost:5150 (Swagger `/swagger`, Scalar `/scalar/v1`)
- Mailpit - http://localhost:8025 (коды регистрации и сброса пароля)
- PostgreSQL - `localhost:5432`, данные в томе `db-data`

В контейнере письма не уходят на настоящую почту: SMTP смотрит в Mailpit. API
запущен в `Development`, поэтому сам применяет миграции и загружает 431 продукт
и 43 стартовых рецепта. Для продакшена окружение меняется на `Production`, а
миграции выполняются отдельным шагом деплоя.

Полезные команды:

```powershell
docker compose logs -f api    # что происходит в API
docker compose down           # остановить; база в томе остаётся
docker compose down -v        # остановить и стереть базу
```

### Разработка

Горячая перезагрузка Angular: подними базу, API и Mailpit, а фронтенд запусти
локально.

```powershell
docker compose up -d db mailpit api

cd web
npm install   # один раз
npm start     # http://localhost:4200
```

API без контейнеров:

```powershell
docker compose up -d db
dotnet run --project src/Norma.Api
```

Миграции вручную (вне Development автоматики нет):

```powershell
dotnet tool install --global dotnet-ef   # один раз
dotnet ef database update --project src/Norma.Api
```

Мобильный клиент:

```powershell
cd mobile
flutter pub get
flutter run -d chrome --web-port 4300
```

API по умолчанию - `localhost:5150`; для Android-эмулятора - `10.0.2.2:5150`.
CORS в Development разрешает любой localhost-порт.

## Структура

```
src/Norma.Api/Features/   вертикальные срезы: одна папка = один сценарий
src/Norma.Api/Data/       DbContext, EF-конфигурации, миграции, сидеры
src/Norma.Core/           чистые функции: без EF, DI и DateTime.Now
web/                      Angular-клиент
mobile/                   Flutter-клиент
tests/Norma.Core.Tests/   юнит-тесты ядра
tests/Norma.Api.Tests/    интеграционные тесты через Testcontainers
```

Правила, которые держат структуру: срез не вызывает обработчик другого среза;
бизнес-правило живет в `Core`, а не в эндпоинте; generic-репозиториев нет - EF
Core и есть доступ к данным.

## Тесты

```powershell
dotnet test
```

Интеграционным тестам нужен Docker: они поднимают PostgreSQL через Testcontainers.
Сейчас 346 тестов (на 2026-12-22): юнит-тесты `Core` и интеграционные на
`WebApplicationFactory`.

```powershell
cd mobile
flutter test
```

## Документация

| Документ | О чем |
|---|---|
| [docs/PROJECT.md](docs/PROJECT.md) | Продукт, домен, архитектура, критерии приемки |
| [docs/CODE-MAP.md](docs/CODE-MAP.md) | Карта модулей, сервисов и методов |
| [docs/WORKFLOW.md](docs/WORKFLOW.md) | Ветки, коммиты, комментарии, мерж |
| [AGENTS.md](AGENTS.md) | Короткая память проекта для ИИ-агентов |
| [mobile/README.md](mobile/README.md) | Запуск и устройство мобильного клиента |
| `/swagger`, `/scalar/v1` | API вживую |

## Статус

- Бэкенд закрыт по v1 и v2: профиль, план, вес и обхваты, вода, активность,
  дневник, продукты и порции, рецепты, генератор и сохраненные меню, статистика,
  экспорт и удаление аккаунта, вход и сброс по коду.
- Веб-клиент повторяет все экраны; мобильный догнал веб, кроме загрузки фото
  рецепта.
- Дальше: общий проход по дизайну, мелочи и мобильные детали.

## Данные

- База продуктов: USDA FoodData Central (CC0), русские названия - своя
  локализация.
- Бренды и штрихкоды: Open Food Facts (ODbL), запросы по требованию с кэшем и
  атрибуцией.
