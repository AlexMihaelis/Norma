# Норма — мобильный клиент (Flutter)

Папка `mobile/` — отдельное приложение на Flutter для Android и iOS. Оно
разговаривает с тем же API, что и веб: `src/Norma.Api`.

## Что уже есть

- Вход и регистрация, токен хранится в `shared_preferences`.
- Тема: системная, светлая или тёмная (выбор в профиле).
- Нижняя навигация: Главная, Питание, Меню, Рецепты, Статистика, Прогресс.
- Профиль открывается по аватарке справа сверху; внутри него настройки темы и выход.
- Главная: цель КБЖУ, съедено за день, текущий вес, вода, активность.
- Питание: день дневника с шестью приёмами, листание по дням, удаление записи.
- Меню: генерация на день/неделю, аллергены, список блюд и покупок.
- Рецепты: список с поиском.
- Прогресс: текущий вес, ИМТ и история; можно записать вес.
- Статистика пока заглушка — графики следующим шагом.

## Запуск на компьютере (Chrome)

Это быстрый способ посмотреть интерфейс без Android Studio.

1. Запусти API: в Rider кнопкой Run или из терминала:
   ```powershell
   dotnet run --project src/Norma.Api
   ```
   API должен отвечать на `http://localhost:5150/api/v1/health`. После изменения
   `appsettings.json` или CORS API нужно перезапустить. В Development разрешен
   любой порт на `localhost`/`127.0.0.1`, поэтому Flutter web можно запускать
   не только на 4300.
2. В терминале из папки `mobile`:
   ```powershell
   flutter pub get
   flutter run -d chrome --web-port 4300
   ```
   Либо в VS Code открой папку `mobile`, выбери устройство Chrome и нажми F5.
3. Откроется окно Chrome с приложением. Войти можно тем же аккаунтом, что и на сайте.

Flutter на Windows должен быть в `PATH` (`C:\Users\elina\flutter\bin`), иначе
используй полный путь или добавь его в PATH.

## Android-эмулятор

Сейчас `flutter doctor` пишет, что Android SDK не найден. Нужно поставить
Android Studio, при первом запуске она предложит установить SDK и эмулятор.
После этого:

```powershell
flutter doctor
flutter emulators
flutter run -d emulator-5554
```

На эмуляторе приложение само ходит на `http://10.0.2.2:5150/api/v1` — это
`localhost` компьютера. Разрешение на интернет и HTTP для разработки уже
добавлено в `android/app/src/main/AndroidManifest.xml`.

Телефон по проводу или Wi-Fi потребует, чтобы API слушал не только localhost, и
адрес компьютера в локальной сети через `--dart-define=API_BASE_URL=...`.

## Структура кода

- `lib/core/api_client.dart` — HTTP-клиент, токен, разбор ошибок и `ApiConfig`.
- `lib/core/api_service.dart` — методы API для экранов.
- `lib/core/models.dart` — модели ответов API.
- `lib/core/app_state.dart` — сессия, тема, `AppState` и `AppScope`.
- `lib/core/theme.dart` — светлая и тёмная темы, общий `AppCard`.
- `lib/screens/...` — экраны по разделам.

## Проверки

```powershell
flutter analyze
flutter test
flutter build web
```

`flutter build web` собирает предпросмотр для браузера. Сборка под Android
проверяется через `flutter build apk` после установки Android SDK.
