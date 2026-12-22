import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api_client.dart';
import 'api_service.dart';
import 'models.dart';

enum AppThemeMode { system, light, dark }

/// Состояние приложения: сессия, тема и текущий пользователь.
class AppState extends ChangeNotifier {
  AppState({ApiClient? apiClient}) : apiClient = apiClient ?? ApiClient() {
    api = NormaApi(this.apiClient);
  }

  static const _tokenKey = 'norma.mobile.token';
  static const _emailKey = 'norma.mobile.email';
  static const _themeKey = 'norma.mobile.theme';

  final ApiClient apiClient;
  late final NormaApi api;

  bool initialized = false;
  bool busy = false;
  Me? me;
  AppThemeMode themeMode = AppThemeMode.system;

  /// После регистрации предлагаем заполнить профиль; «Заполню позже» выключает.
  bool needsOnboarding = false;

  /// Данные для уведомлений в шапке.
  bool profileIncomplete = true;
  bool hasWeight = false;

  bool get signedIn => me != null;

  Future<void> initialize() async {
    final prefs = await SharedPreferences.getInstance();
    themeMode = switch (prefs.getString(_themeKey)) {
      'light' => AppThemeMode.light,
      'dark' => AppThemeMode.dark,
      _ => AppThemeMode.system,
    };

    final token = prefs.getString(_tokenKey);
    if (token != null && token.isNotEmpty) {
      apiClient.token = token;
      try {
        me = await api.me();
        await refreshStatus();
      } on ApiException catch (error) {
        if (error.isUnauthorized) {
          await _clearSession();
        }
      } catch (_) {
        // Если сети нет, оставляем токен: приложение покажет экран входа
        // после явного выхода или успешной повторной загрузки.
        apiClient.token = token;
      }
    }

    initialized = true;
    notifyListeners();
  }

  Future<void> login(String email, String password) async {
    final response = AuthResponse.fromJson(
      Map<String, dynamic>.from(
        await apiClient.post(
          '/auth/login',
          body: {'email': email.trim(), 'password': password},
        ) as Map,
      ),
    );
    await _storeSession(response, onboarding: false);
  }

  /// Регистрация по билету: аккаунт создаётся только после кода с почты.
  Future<void> register(String ticket, String password) async {
    final response = await api.register(ticket, password);
    await _storeSession(response, onboarding: true);
  }

  Future<void> requestRegisterCode(String email) =>
      api.requestRegisterCode(email);

  Future<String> confirmRegisterCode(String email, String code) =>
      api.confirmRegisterCode(email, code);

  Future<void> requestPasswordCode(String email) =>
      api.requestPasswordCode(email);

  Future<String> confirmPasswordCode(String email, String code) =>
      api.confirmPasswordCode(email, code);

  Future<void> resetPassword(String ticket, String password) =>
      api.resetPassword(ticket, password);

  Future<void> logout() async {
    await _clearSession();
    notifyListeners();
  }

  Future<void> setThemeMode(AppThemeMode mode) async {
    themeMode = mode;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_themeKey, mode.name);
    notifyListeners();
  }

  Future<void> reloadMe() async {
    me = await api.me();
    notifyListeners();
  }

  Future<void> refreshStatus() async {
    try {
      final profile = await api.profile();
      final weights = await api.weights();
      profileIncomplete = profile == null || !profile.isFilled;
      hasWeight = weights.items.isNotEmpty;
      notifyListeners();
    } catch (_) {
      // Уведомления не должны ронять приложение при сетевой ошибке.
    }
  }

  void finishOnboarding() {
    needsOnboarding = false;
    notifyListeners();
  }

  Future<void> _storeSession(
    AuthResponse response, {
    required bool onboarding,
  }) async {
    apiClient.token = response.token;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_tokenKey, response.token);
    await prefs.setString(_emailKey, response.email);

    me = await api.me();
    needsOnboarding = onboarding;
    await refreshStatus();
    notifyListeners();
  }

  Future<void> _clearSession() async {
    apiClient.token = null;
    me = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_tokenKey);
    await prefs.remove(_emailKey);
  }
}

/// Ссылка на состояние через InheritedNotifier: экраны получают его без пакетов.
class AppScope extends InheritedNotifier<AppState> {
  const AppScope({
    super.key,
    required AppState super.notifier,
    required super.child,
  });

  static AppState of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AppScope>();
    assert(scope != null, 'AppScope не найден над виджетом');
    return scope!.notifier!;
  }
}
