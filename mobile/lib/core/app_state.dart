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
        me = Me.fromJson(Map<String, dynamic>.from(await api.me() as Map));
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
    await _storeSession(response);
  }

  Future<void> register(String email, String password) async {
    final response = AuthResponse.fromJson(
      Map<String, dynamic>.from(
        await apiClient.post(
          '/auth/register',
          body: {'email': email.trim(), 'password': password},
        ) as Map,
      ),
    );
    await _storeSession(response);
  }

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
    final payload = await api.me();
    me = Me.fromJson(Map<String, dynamic>.from(payload as Map));
    notifyListeners();
  }

  Future<void> _storeSession(AuthResponse response) async {
    apiClient.token = response.token;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_tokenKey, response.token);
    await prefs.setString(_emailKey, response.email);

    final payload = await api.me();
    me = Me.fromJson(Map<String, dynamic>.from(payload as Map));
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
