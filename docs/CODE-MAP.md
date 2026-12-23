# Карта кода: где что лежит и где читать описания

Короткий ответ: **единого файла «все методы» нет и не должно быть**. Описание
живет рядом с кодом, а этот файл - навигация по крупным узлам. Если нужен метод,
его контракт и правило - сначала смотри XML/JSDoc в самом файле, потом таблицу
ниже.

| Что нужно | Где смотреть |
|---|---|
| Зачем проект и какие решения приняты | [PROJECT.md](PROJECT.md) |
| Как запустить и что уже готово | [../README.md](../README.md) |
| Короткая память для ИИ-агента | [../AGENTS.md](../AGENTS.md) |
| Ветки, коммиты, комментарии | [WORKFLOW.md](WORKFLOW.md) |
| Учебные разборы для джуна | `journal/` (не коммитится) |
| Контракт API вживую | `/swagger`, `/scalar/v1` на запущенном API |

## Бэкенд: вертикальные срезы

Один сценарий - одна папка в `src/Norma.Api/Features/`. Внутри: контракты,
эндпоинт, валидация и ответ. Срез не вызывает обработчик другого среза.

| Модуль | Папка | Что делает | Ключевые точки |
|---|---|---|---|
| Health | `Features/Health` | Проверка живости | `GET /health` |
| Plan | `Features/Plan` | Норма КБЖУ по профилю и весу | `GET /plan` |
| Profile | `Features/Profiles` | Профиль и его снимки | `GET/PUT /me/profile` |
| Auth | `Features/Auth` | Вход, регистрация и сброс по коду | `POST /auth/*`, `GET /me` |
| Account | `Features/Account` | Ник, аватар, выгрузка, удаление | `PUT /me/*`, `GET /me/export`, `DELETE /me` |
| Weight | `Features/Weight` | Вес, история, тренд | `POST/GET/PUT /weight*` |
| Body | `Features/BodyMeasurements` | Обхваты | `POST /body-measurements`, `GET /body-measurements/latest` |
| Water | `Features/Water` | Вода за день | `POST/GET/DELETE /water*` |
| Activity | `Features/Activity` | Активность и расход | `POST/GET /activity*` |
| Diary | `Features/Diary` | Приемы, позиции, повтор дня | `POST/GET/DELETE /diary*`, `POST /diary/repeat` |
| Foods | `Features/Foods` | Поиск, свои продукты, порции, штрихкод | `GET /foods/search`, `GET /foods/barcode/{code}`, `POST /foods` |
| Favorites | `Features/Favorites` | Избранные продукты | `GET/POST/DELETE /favorites*` |
| Recipes | `Features/Recipes` | Рецепты, состав, метки, фото, ссылка | `GET/POST/PUT/DELETE /recipes*` |
| Menu | `Features/Menu` | Генератор, приёмы пищи, аллергены, своё меню | `POST /menu`, `POST /menu/custom`, `GET /menu/allergens`, `GET /menu/foods` |
| Saved menus | `Features/Menu/SavedMenus` | История, ссылка, прогресс, фиксация | `POST/GET /menus*`, `POST /menus/progress`, `POST /menus/{id}/fix*` |
| Stats | `Features/Stats` | Статистика за период | `GET /stats` |

Общие помощники срезов:

- `Features/Auth/UserTime.cs` - «сегодня» по часовому поясу из `X-TimeZone`.
- `Features/Diary/DiaryDayReader.cs`, `MealItemNutrition.cs` - сборка дня и КБЖУ.
- `Features/Menu/MenuProgressCalculator.cs` - совпадение меню с дневником.
- `Features/Menu/SavedMenus/MenuFixWriter.cs` - запись приема/дня в дневник.
- `Features/Foods/OpenFoodFacts/OpenFoodFactsClient.cs` - внешний каталог.
- `Features/Auth/Email/*` - SMTP и лог-отправитель кодов.

## Функциональное ядро `src/Norma.Core`

Чистые функции: без EF, DI и `DateTime.Now`. Все даты и «сейчас» приходят
параметрами, поэтому тесты быстрые и детерминированные.

| Файл | Что считает | Основные методы |
|---|---|---|
| `Energy/EnergyMath.cs` | BMR, TDEE, целевые ккал | `BasalMetabolicRate`, `TotalDailyEnergyExpenditure`, `Plan` |
| `Energy/MacroMath.cs` | БЖУ под цель | `ForTarget` |
| `Energy/ProfileBuilder.cs` | Профиль из полей API | `From` |
| `Bmi/BmiMath.cs` | ИМТ и норма веса | `Value`, `CategoryFor`, `ForMeasurement` |
| `Bmi/NormalWeightMath.cs` | Норма веса по возрасту | `For`, `CategoryFor` |
| `Trend/TrendMath.cs` | Сглаживание веса, темп, прогноз | `Smooth`, `RatePerWeek`, `ForecastGoalDate`, `Analyze` |
| `Water/WaterMath.cs` | Дневная норма воды | `ForProfile`, `ActivityBonus` |
| `Activity/ActivityMath.cs` | Ккал по MET | `Met`, `Calories`, `TotalCalories` |
| `Nutrition/NutritionMath.cs` | КБЖУ на количество | `ForQuantity` |
| `Recipes/RecipeMath.cs` | КБЖУ рецепта из состава | `Compute` |
| `Recipes/RecipeTagMath.cs` | Автоматические метки | `Detect` |
| `Menu/MenuMath.cs` | Генератор и своё меню | `Generate`, `BuildDraft` |
| `Stats/StatsMath.cs` | Средние и отклонение | `Average`, `Deviation` |
| `Age/AgeMath.cs` | Полных лет | `Years` |
| `Auth/PasswordPolicy.cs` | Правила пароля | `Validate` |

## Данные и фон

- `Data/NormaDbContext.cs` - контекст EF Core.
- `Data/Entities/` - сущности: пользователь, профиль, еда, дневник, рецепт,
  сохраненное меню и т.д.
- `Data/Configurations/` - ограничения, индексы, каскады.
- `Data/Migrations/` - миграции; в Development применяются на старте.
- `Data/Seeding/` - 431 продукт (кураторские + USDA) и 43 стартовых рецепта.
- `Jobs/` - место для фоновых задач (пока пусто).
- `Program.cs` - DI, CORS, JWT, подключение срезов.

## Веб-клиент `web/src/app`

| Файл / папка | Ответственность |
|---|---|
| `core/api.models.ts` | Типы запросов и ответов API |
| `core/auth.service.ts` | Токен, вход, выход, сессия |
| `core/auth.interceptor.ts` | `Authorization` и `X-TimeZone` |
| `core/auth.guard.ts` | Защита маршрутов |
| `core/account.service.ts`, `account-data.service.ts` | Ник, аватар, экспорт, удаление |
| `core/plan.service.ts` | Норма КБЖУ с учетом готовности профиля |
| `core/profile-reminder.service.ts` | Напоминание о профиле и колокольчик |
| `core/theme.service.ts` | Светлая/темная тема по аккаунту |
| `core/weight.service.ts` | Вес и тренд |
| `core/number.ts`, `date.ts`, `problem.ts`, `barcode.ts`, `password.ts` | Разбор чисел, дат, ошибок, штрихкодов, пароля |
| `pages/home/home.service.ts` | Вода и активность |
| `pages/diary/diary.service.ts` | День, поиск, порции, штрихкод, запись |
| `pages/menu/menu.service.ts` | Генератор, своё меню, история, прогресс, фиксация |
| `pages/recipes/recipes.service.ts` | Рецепты, метки, ссылка, фото, запись в дневник |
| `pages/stats/stats.service.ts` | Статистика и план |
| `ui/date-picker`, `ui/select-field`, `ui/nutrition-ring`, `ui/logo`, `ui/reminder-toast` | Переиспользуемые компоненты |
| `pages/*` | Экраны: home, diary, menu, recipes, weight, stats, profile, settings, login, shared-* |

Правило: HTTP - через сервис экрана, компонент только решает, что показать.
Стили - на токенах из `web/src/styles/_theme.scss`; цвета руками не пишем.

## Мобильный клиент `mobile/lib`

| Файл / папка | Ответственность |
|---|---|
| `core/api_client.dart` | HTTP-клиент, базовый адрес, токен |
| `core/api_service.dart` | Все методы API для экранов |
| `core/app_state.dart` | Сессия, профиль, тема, вход/выход |
| `core/models.dart` | Модели ответов |
| `core/dates.dart`, `password_rules.dart`, `theme.dart` | Даты, правила пароля, тема |
| `screens/auth` | Вход, регистрация и сброс по коду |
| `screens/shell` | Нижние вкладки и профиль по аватарке |
| `screens/home`, `diary`, `menu`, `recipes`, `stats`, `progress`, `profile` | Экраны |
| `widgets` | Кольцо КБЖУ, графики, аватар |

## Как поддерживать карту

1. Добавила срез, сервис или экран - добавь строку в таблицу и короткий
   XML/JSDoc-комментарий в самом файле.
2. Появилось устойчивое решение или ограничение - строка в `AGENTS.md` с датой.
3. Изменился запуск, стек или статус - правь `README.md`, а не этот файл.
4. Разбирали что-то учебное - подглава в `journal/`, сюда не дублируем.
