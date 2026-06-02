import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'avatar_picker.dart';

final themeModeNotifier = ValueNotifier<ThemeMode>(ThemeMode.dark);
final liveClockNotifier = ValueNotifier<DateTime>(DateTime.now().toUtc());
final liveWeatherNotifier = ValueNotifier<LiveWeather>(
  const LiveWeather(
    tempC: 0,
    description: 'Загрузка...',
    precipitation: 0,
    icon: Icons.cloud_rounded,
  ),
);
final selectedZoneNotifier = ValueNotifier<int>(0);
final currentUserNotifier = ValueNotifier<AppUser?>(null);

String get _apiOrigin =>
    kIsWeb ? Uri.base.origin : 'https://mishpol.panfilius.ru';

Uri _mobileApiUri(String path) => Uri.parse('$_apiOrigin/api/mobile$path');

class TimeZoneOption {
  const TimeZoneOption(this.title, this.offsetHours);
  final String title;
  final int offsetHours;
}

const timeZoneOptions = <TimeZoneOption>[
  TimeZoneOption('Москва (UTC+3)', 3),
  TimeZoneOption('Екатеринбург (UTC+5)', 5),
  TimeZoneOption('Омск (UTC+6)', 6),
  TimeZoneOption('Красноярск (UTC+7)', 7),
  TimeZoneOption('Иркутск (UTC+8)', 8),
  TimeZoneOption('Якутск (UTC+9)', 9),
  TimeZoneOption('Владивосток (UTC+10)', 10),
  TimeZoneOption('Магадан (UTC+11)', 11),
  TimeZoneOption('Камчатка (UTC+12)', 12),
];

const alarmWeekdayLabels = <int, String>{
  1: 'Пн',
  2: 'Вт',
  3: 'Ср',
  4: 'Чт',
  5: 'Пт',
  6: 'Сб',
  7: 'Вс',
};

class LiveWeather {
  const LiveWeather({
    required this.tempC,
    required this.description,
    required this.precipitation,
    required this.icon,
  });

  final int tempC;
  final String description;
  final int precipitation;
  final IconData icon;
}

String _formatClock(DateTime value) {
  final hh = value.hour.toString().padLeft(2, '0');
  final mm = value.minute.toString().padLeft(2, '0');
  return '$hh:$mm';
}

DateTime _zonedNowUtc(DateTime utcNow) {
  final offset = timeZoneOptions[selectedZoneNotifier.value].offsetHours;
  return utcNow.add(Duration(hours: offset));
}

String _formatFullDateRu(DateTime dt) {
  const months = [
    'января',
    'февраля',
    'марта',
    'апреля',
    'мая',
    'июня',
    'июля',
    'августа',
    'сентября',
    'октября',
    'ноября',
    'декабря',
  ];
  return '${dt.day} ${months[dt.month - 1]} ${dt.year}';
}

String _weekdayRu(DateTime dt) {
  const days = ['Пн', 'Вт', 'Ср', 'Чт', 'Пт', 'Сб', 'Вс'];
  return days[dt.weekday - 1];
}

String _alarmDaysLabel(List<int> days) {
  final normalized = days.toSet().toList()..sort();
  if (normalized.length == 7) return 'Каждый день';
  if (normalized.length == 5 && normalized.join(',') == '1,2,3,4,5')
    return 'Пн–Пт';
  if (normalized.length == 2 && normalized.join(',') == '6,7') return 'Сб–Вс';
  if (normalized.isEmpty) return 'По выбору';
  return normalized.map((day) => alarmWeekdayLabels[day] ?? '?').join(', ');
}

void _startLiveData() {
  Timer.periodic(const Duration(seconds: 1), (_) {
    liveClockNotifier.value = DateTime.now().toUtc();
  });
  _refreshWeather();
  Timer.periodic(const Duration(minutes: 20), (_) {
    _refreshWeather();
  });
}

Future<void> _refreshWeather() async {
  try {
    final uri = Uri.parse(
      'https://api.open-meteo.com/v1/forecast?latitude=55.7558&longitude=37.6173&current=temperature_2m,weather_code,precipitation_probability&timezone=Europe%2FMoscow',
    );
    final response = await http.get(uri);
    if (response.statusCode != 200) return;
    final body = jsonDecode(response.body) as Map<String, dynamic>;
    final current = body['current'] as Map<String, dynamic>;
    final code = (current['weather_code'] as num?)?.toInt() ?? 0;
    final temp = (current['temperature_2m'] as num?)?.round() ?? 0;
    final precipitation =
        (current['precipitation_probability'] as num?)?.toInt() ?? 0;

    var description = 'Облачно';
    var icon = Icons.cloud_rounded;
    if (code == 0) {
      description = 'Ясно';
      icon = Icons.wb_sunny_rounded;
    } else if ((code >= 51 && code <= 67) || (code >= 80 && code <= 82)) {
      description = 'Дождь';
      icon = Icons.grain_rounded;
    } else if (code >= 71 && code <= 77) {
      description = 'Снег';
      icon = Icons.ac_unit_rounded;
    } else if (code >= 95) {
      description = 'Гроза';
      icon = Icons.thunderstorm_rounded;
    }

    liveWeatherNotifier.value = LiveWeather(
      tempC: temp,
      description: description,
      precipitation: precipitation,
      icon: icon,
    );
  } catch (_) {}
}

// Точка входа приложения.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  _startLiveData();
  await AuthService.bootstrap();
  runApp(const MyApp());
}

// Корневой виджет приложения: тема и стартовый экран.
class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: themeModeNotifier,
      builder: (context, mode, _) => MaterialApp(
        debugShowCheckedModeBanner: false,
        title: 'Главная',
        themeMode: mode,
        theme: ThemeData(
          useMaterial3: true,
          brightness: Brightness.light,
          scaffoldBackgroundColor: const Color(0xFFF3F4F8),
        ),
        darkTheme: ThemeData(
          useMaterial3: true,
          brightness: Brightness.dark,
          scaffoldBackgroundColor: const Color(0xFF1B1F33),
        ),
        home: const AuthGate(),
      ),
    );
  }
}

class AppUser {
  const AppUser({
    required this.id,
    required this.name,
    required this.email,
    this.avatarUrl,
  });

  final int id;
  final String name;
  final String email;
  final String? avatarUrl;

  factory AppUser.fromJson(Map<String, dynamic> json) {
    return AppUser(
      id: (json['id'] as num?)?.toInt() ?? 0,
      name: json['name'] as String? ?? 'Пользователь',
      email: json['email'] as String? ?? '',
      avatarUrl: json['avatar_url'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'email': email,
    'avatar_url': avatarUrl,
  };
}

class AuthService {
  static const _tokenKey = 'mishpol_auth_token';
  static const _userKey = 'mishpol_auth_user';
  static String? _token;

  static Future<void> bootstrap() async {
    final prefs = await SharedPreferences.getInstance();
    _token = prefs.getString(_tokenKey);
    final userRaw = prefs.getString(_userKey);
    if (_token == null || userRaw == null) {
      currentUserNotifier.value = null;
      return;
    }

    try {
      currentUserNotifier.value = AppUser.fromJson(
        Map<String, dynamic>.from(jsonDecode(userRaw) as Map),
      );
      final refreshed = await me();
      await _persist(refreshed, _token!);
    } catch (_) {
      await clearSession();
    }
  }

  static Future<AppUser> register({
    required String name,
    required String email,
    required String password,
  }) async {
    final response = await http.post(
      _mobileApiUri('/auth/register'),
      headers: {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
      },
      body: jsonEncode({'name': name, 'email': email, 'password': password}),
    );
    return _handleAuthResponse(response);
  }

  static Future<AppUser> login({
    required String email,
    required String password,
  }) async {
    final response = await http.post(
      _mobileApiUri('/auth/login'),
      headers: {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
      },
      body: jsonEncode({'email': email, 'password': password}),
    );
    return _handleAuthResponse(response);
  }

  static Future<AppUser> me() async {
    if (_token == null) throw Exception('Нет активной сессии');
    final response = await http.get(
      _mobileApiUri('/auth/me'),
      headers: {'Authorization': 'Bearer $_token'},
    );
    if (response.statusCode != 200)
      throw Exception('Не удалось проверить сессию');
    final data =
        jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
    return AppUser.fromJson(Map<String, dynamic>.from(data['user'] as Map));
  }

  static Future<void> logout() async {
    final token = _token;
    if (token != null) {
      try {
        await http.post(
          _mobileApiUri('/auth/logout'),
          headers: {'Authorization': 'Bearer $token'},
        );
      } catch (_) {}
    }
    await clearSession();
  }

  static Future<void> clearSession() async {
    _token = null;
    currentUserNotifier.value = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_tokenKey);
    await prefs.remove(_userKey);
  }

  static Future<Map<String, String>> authHeaders() async {
    if (_token == null || currentUserNotifier.value == null) {
      await clearSession();
      throw Exception('Требуется авторизация');
    }
    return {'Authorization': 'Bearer ${_token!}', 'Accept': 'application/json'};
  }

  static Future<Map<String, String>> jsonHeaders() async {
    final headers = await authHeaders();
    headers['Content-Type'] = 'application/json';
    return headers;
  }

  static Future<AppUser> updateAvatar(PickedAvatarFile imageFile) async {
    if (_token == null) throw Exception('Нет активной сессии');
    debugPrint(
      'avatar: upload start ${imageFile.name} (${imageFile.bytes.length} bytes)',
    );

    final request = http.MultipartRequest(
      'POST',
      _mobileApiUri('/auth/avatar'),
    );
    request.headers['Authorization'] = 'Bearer $_token';
    request.headers['Accept'] = 'application/json';

    request.files.add(
      http.MultipartFile.fromBytes(
        'avatar',
        imageFile.bytes,
        filename: imageFile.name,
      ),
    );

    final streamed = await request.send();
    final response = await http.Response.fromStream(streamed);
    debugPrint('avatar: upload response ${response.statusCode}');
    final data =
        jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;

    if (response.statusCode != 200) {
      final errors = data['errors'];
      if (errors is Map) {
        for (final value in errors.values) {
          if (value is List && value.isNotEmpty) {
            throw Exception(value.first.toString());
          }
        }
      }
      throw Exception(
        data['message'] as String? ?? 'Не удалось обновить аватар',
      );
    }

    final user = AppUser.fromJson(
      Map<String, dynamic>.from(data['user'] as Map),
    );
    await _persist(user, _token!);
    return user;
  }

  static Future<void> _persist(AppUser user, String token) async {
    _token = token;
    currentUserNotifier.value = user;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_tokenKey, token);
    await prefs.setString(_userKey, jsonEncode(user.toJson()));
  }

  static Future<AppUser> _handleAuthResponse(http.Response response) async {
    Map<String, dynamic> data;
    try {
      data =
          jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
    } catch (_) {
      throw Exception('Сервер вернул некорректный ответ. Попробуй ещё раз');
    }
    if (response.statusCode != 200 && response.statusCode != 201) {
      final errors = data['errors'];
      if (errors is Map) {
        for (final value in errors.values) {
          if (value is List && value.isNotEmpty) {
            throw Exception(value.first.toString());
          }
        }
      }
      throw Exception(data['message'] as String? ?? 'Ошибка авторизации');
    }

    final token = data['token'] as String?;
    final user = AppUser.fromJson(
      Map<String, dynamic>.from(data['user'] as Map),
    );
    if (token == null || token.isEmpty) {
      throw Exception('Сервер не вернул токен');
    }
    await _persist(user, token);
    return user;
  }
}

class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<AppUser?>(
      valueListenable: currentUserNotifier,
      builder: (context, user, _) {
        if (user == null) return const AuthScreen();
        return const HomeScreen();
      },
    );
  }
}

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _isRegister = false;
  bool _isLoading = false;
  String? _error;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      if (_isRegister) {
        await AuthService.register(
          name: _nameController.text.trim(),
          email: _emailController.text.trim(),
          password: _passwordController.text,
        );
      } else {
        await AuthService.login(
          email: _emailController.text.trim(),
          password: _passwordController.text,
        );
      }
    } catch (e) {
      setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: isDark
                      ? const Color(0xFF2C3354)
                      : const Color(0xFFE9EDF8),
                  borderRadius: BorderRadius.circular(24),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      _isRegister ? 'Регистрация в Mishpol' : 'Вход в Mishpol',
                      style: const TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      _isRegister
                          ? 'Создай аккаунт, и приложение будет понимать, кто ты: автор головоломок и ответов.'
                          : 'Войди, чтобы работать с головоломками и сохранять свои ответы под своим именем.',
                      style: TextStyle(
                        color: isDark
                            ? const Color(0xFFCAD5F8)
                            : const Color(0xFF5A6A96),
                        height: 1.35,
                      ),
                    ),
                    const SizedBox(height: 18),
                    if (_isRegister) ...[
                      TextField(
                        controller: _nameController,
                        decoration: const InputDecoration(labelText: 'Имя'),
                      ),
                      const SizedBox(height: 12),
                    ],
                    TextField(
                      controller: _emailController,
                      decoration: const InputDecoration(labelText: 'Email'),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _passwordController,
                      obscureText: true,
                      decoration: const InputDecoration(labelText: 'Пароль'),
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 12),
                      Text(
                        _error!,
                        style: const TextStyle(
                          color: Colors.redAccent,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                    const SizedBox(height: 18),
                    FilledButton.icon(
                      onPressed: _isLoading ? null : _submit,
                      icon: _isLoading
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Icon(
                              _isRegister
                                  ? Icons.person_add_alt_1_rounded
                                  : Icons.login_rounded,
                            ),
                      label: Text(
                        _isLoading
                            ? 'Подождите...'
                            : (_isRegister ? 'Зарегистрироваться' : 'Войти'),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextButton(
                      onPressed: _isLoading
                          ? null
                          : () => setState(() {
                              _isRegister = !_isRegister;
                              _error = null;
                            }),
                      child: Text(
                        _isRegister
                            ? 'Уже есть аккаунт? Войти'
                            : 'Нет аккаунта? Зарегистрироваться',
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  void _openSection(BuildContext context, Widget screen) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));
  }

  @override
  Widget build(BuildContext context) {
    // Компоновка главного (стартового) экрана.
    return Scaffold(
      drawer: const _MainDrawer(),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
          child: Column(
            children: [
              _TopRow(
                onOpenTime: () =>
                    _openSection(context, const ClockSectionScreen()),
                onOpenWeather: () =>
                    _openSection(context, const WeatherSectionScreen()),
              ),
              const SizedBox(height: 14),
              _NotesCard(
                onTap: () => _openSection(context, const NotesSectionScreen()),
              ),
              const SizedBox(height: 14),
              _AlarmBlock(
                onOpenAlarm: () =>
                    _openSection(context, const AlarmSectionScreen()),
                onOpenTimer: () =>
                    _openSection(context, const TimerSectionScreen()),
                onOpenStopwatch: () =>
                    _openSection(context, const StopwatchSectionScreen()),
              ),
              const SizedBox(height: 14),
              _SleepStatsCard(
                onTap: () => _openSection(context, const SleepSectionScreen()),
              ),
              const SizedBox(height: 14),
              _PuzzleHubCard(
                onTap: () => _openSection(context, const PuzzleSectionScreen()),
              ),
              const SizedBox(height: 14),
              ValueListenableBuilder<AppUser?>(
                valueListenable: currentUserNotifier,
                builder: (context, user, _) => _AppInfoCard(
                  onTap: () =>
                      _openSection(context, const ProfileSectionScreen()),
                  title: user == null
                      ? 'Профиль и настройки'
                      : 'Профиль: ${user.name}',
                  subtitle: user?.email,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// Боковое меню для быстрой навигации и настроек.
class _MainDrawer extends StatelessWidget {
  const _MainDrawer();

  @override
  Widget build(BuildContext context) {
    return Drawer(
      backgroundColor: const Color(0xFFF3F4F8),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: ValueListenableBuilder<AppUser?>(
            valueListenable: currentUserNotifier,
            builder: (context, user, _) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Меню',
                  style: TextStyle(
                    fontSize: 30,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFF1F2338),
                  ),
                ),
                const SizedBox(height: 18),
                if (user != null) ...[
                  Text(
                    user.name,
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF223052),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    user.email,
                    style: const TextStyle(color: Color(0xFF5A6A96)),
                  ),
                  const SizedBox(height: 18),
                ],
                _MenuTile(
                  text: 'Профиль',
                  icon: Icons.person_rounded,
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const ProfileSectionScreen(),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                _MenuTile(
                  text: 'Настройки',
                  icon: Icons.settings_rounded,
                  onTap: () => _showSettingsDialog(context),
                ),
                const Spacer(),
                if (user != null)
                  FilledButton.icon(
                    onPressed: () async {
                      await AuthService.logout();
                    },
                    icon: const Icon(Icons.logout_rounded),
                    label: const Text('Выйти'),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// Адаптивный верхний блок: профиль + карточки времени и погоды.
class _TopRow extends StatelessWidget {
  const _TopRow({required this.onOpenTime, required this.onOpenWeather});

  final VoidCallback onOpenTime;
  final VoidCallback onOpenWeather;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isNarrow = constraints.maxWidth < 760;

        final profileBlock = Builder(
          builder: (context) => Column(
            children: [
              IconButton.filledTonal(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const ProfileSectionScreen(),
                  ),
                ),
                icon: const Icon(Icons.person_rounded),
                style: IconButton.styleFrom(
                  backgroundColor: const Color(0xFF4A5A8C),
                  foregroundColor: Colors.white,
                  fixedSize: const Size(48, 48),
                ),
              ),
            ],
          ),
        );

        if (isNarrow) {
          return Column(
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  profileBlock,
                  const SizedBox(width: 10),
                  Expanded(child: _TimeCard(onTap: onOpenTime)),
                ],
              ),
              const SizedBox(height: 12),
              _WeatherCard(onTap: onOpenWeather),
            ],
          );
        }

        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            profileBlock,
            const SizedBox(width: 10),
            Expanded(child: _TimeCard(onTap: onOpenTime)),
            const SizedBox(width: 12),
            Expanded(child: _WeatherCard(onTap: onOpenWeather)),
          ],
        );
      },
    );
  }
}

class _TopCardTitle extends StatelessWidget {
  const _TopCardTitle({required this.text, required this.icon});
  final String text;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Row(
      children: [
        Icon(
          icon,
          color: isDark ? const Color(0xFFC8D4FF) : const Color(0xFF4E5E8A),
          size: 20,
        ),
        const SizedBox(width: 8),
        Text(
          text,
          style: TextStyle(
            fontSize: 26,
            fontWeight: FontWeight.w900,
            color: isDark ? Colors.white : const Color(0xFF223052),
          ),
        ),
      ],
    );
  }
}

class _TimeCard extends StatelessWidget {
  const _TimeCard({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardColor = isDark
        ? const Color(0xFF2F365E)
        : const Color(0xFFE3E9F8);
    final timeColor = isDark ? Colors.white : const Color(0xFF223052);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(26),
      child: Container(
        width: double.infinity,
        constraints: const BoxConstraints(minHeight: 220),
        padding: const EdgeInsets.fromLTRB(18, 18, 14, 18),
        decoration: BoxDecoration(
          color: cardColor,
          borderRadius: BorderRadius.circular(26),
          boxShadow: const [
            BoxShadow(
              color: Color(0x160E1327),
              blurRadius: 14,
              offset: Offset(0, 8),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _TopCardTitle(text: 'Время', icon: Icons.schedule_rounded),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: ValueListenableBuilder<DateTime>(
                      valueListenable: liveClockNotifier,
                      builder: (context, clock, _) {
                        final zoned = _zonedNowUtc(clock);
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _formatClock(zoned),
                              style: TextStyle(
                                fontSize: 44,
                                fontWeight: FontWeight.w900,
                                color: timeColor,
                              ),
                            ),
                            Text(
                              '${_weekdayRu(zoned)}, ${_formatFullDateRu(zoned)}',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: isDark
                                    ? const Color(0xFFC8D4FF)
                                    : const Color(0xFF4E5E8A),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                const _MiniClock(),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _MiniClock extends StatelessWidget {
  const _MiniClock();

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<DateTime>(
      valueListenable: liveClockNotifier,
      builder: (context, clock, _) {
        final zoned = _zonedNowUtc(clock);
        return SizedBox(
          width: 160,
          height: 160,
          child: _BigAnalogClock(
            dateTime: zoned,
            weekdayText: '',
            dateText: '',
            compact: true,
            showTicks: false,
          ),
        );
      },
    );
  }
}

class _WeatherCard extends StatelessWidget {
  const _WeatherCard({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = isDark ? const Color(0xFF394062) : const Color(0xFFDDE5F6);
    final weatherText = isDark ? Colors.white : const Color(0xFF223052);
    final weatherSub = isDark
        ? const Color(0xFFE3EAFF)
        : const Color(0xFF4E5E8A);

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(24),
      child: _CardShell(
        color: cardBg,
        child: ValueListenableBuilder<LiveWeather>(
          valueListenable: liveWeatherNotifier,
          builder: (context, weather, _) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _TopCardTitle(text: 'Погода', icon: Icons.cloud_rounded),
              const SizedBox(height: 12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        '${weather.tempC >= 0 ? '+' : ''}${weather.tempC}°C',
                        style: TextStyle(
                          fontSize: 34,
                          fontWeight: FontWeight.w900,
                          color: weatherText,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: isDark
                            ? const Color(0xFF2D3557)
                            : const Color(0xFFCCD7F0),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            weather.icon,
                            color: isDark
                                ? const Color(0xFFBFD5FF)
                                : const Color(0xFF4E5E8A),
                            size: 22,
                          ),
                          const SizedBox(width: 7),
                          Expanded(
                            child: Text(
                              '${weather.description}\nОсадки: ${weather.precipitation}%',
                              style: TextStyle(
                                color: weatherSub,
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                height: 1.15,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NotesCard extends StatelessWidget {
  const _NotesCard({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(24),
      child: _CardShell(
        color: const Color(0xFFE9EDF8),
        borderColor: const Color(0xFFCFD8EE),
        child: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.sticky_note_2_rounded,
                  color: Color(0xFF3B4871),
                  size: 22,
                ),
                SizedBox(width: 8),
                _DarkTitle('Заметки'),
                Spacer(),
                _RoundAction(icon: Icons.add_rounded),
              ],
            ),
            SizedBox(height: 10),
            Text(
              'Ближайшие',
              style: TextStyle(
                color: Color(0xFF323B5B),
                fontWeight: FontWeight.w700,
              ),
            ),
            SizedBox(height: 8),
            _NoteItem(
              icon: Icons.medication_rounded,
              title: 'Купить витамины',
              time: 'Сегодня',
            ),
            SizedBox(height: 6),
            _NoteItem(
              icon: Icons.call_rounded,
              title: 'Позвонить врачу',
              time: '14:00',
            ),
            SizedBox(height: 6),
            _NoteItem(
              icon: Icons.nightlight_round,
              title: 'План на вечер',
              time: '21:30',
            ),
          ],
        ),
      ),
    );
  }
}

class _NoteItem extends StatelessWidget {
  const _NoteItem({
    required this.icon,
    required this.title,
    required this.time,
  });
  final IconData icon;
  final String title;
  final String time;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      decoration: BoxDecoration(
        color: const Color(0xFFF5F7FE),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(icon, color: const Color(0xFF6573A4), size: 19),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              title,
              style: const TextStyle(
                color: Color(0xFF3F496A),
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Text(
            time,
            style: const TextStyle(
              color: Color(0xFF7A85AA),
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _AlarmBlock extends StatelessWidget {
  const _AlarmBlock({
    required this.onOpenAlarm,
    required this.onOpenTimer,
    required this.onOpenStopwatch,
  });
  final VoidCallback onOpenAlarm;
  final VoidCallback onOpenTimer;
  final VoidCallback onOpenStopwatch;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        InkWell(
          onTap: onOpenAlarm,
          borderRadius: BorderRadius.circular(24),
          child: const _CardShell(
            color: Color(0xFF2B3150),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.alarm_rounded,
                      color: Color(0xFFC8D4FF),
                      size: 22,
                    ),
                    SizedBox(width: 8),
                    _LightTitle('Будильник'),
                    Spacer(),
                    _RoundAction(icon: Icons.add_rounded),
                  ],
                ),
                SizedBox(height: 10),
                Text(
                  'Следующий: 08:00',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: InkWell(
                onTap: onOpenTimer,
                borderRadius: BorderRadius.circular(24),
                child: const _QuickAction(
                  title: 'Таймер',
                  subtitle: 'Последний: 12:00',
                  color: Color(0xFF7B89B7),
                  icon: Icons.hourglass_bottom_rounded,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: InkWell(
                onTap: onOpenStopwatch,
                borderRadius: BorderRadius.circular(24),
                child: const _QuickAction(
                  title: 'Секундомер',
                  subtitle: 'Быстрый старт',
                  color: Color(0xFF6573A4),
                  icon: Icons.timer_rounded,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _SleepStatsCard extends StatelessWidget {
  const _SleepStatsCard({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(24),
      child: _CardShell(
        color: const Color(0xFFEEF1FA),
        borderColor: const Color(0xFFC8D0E8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.bedtime_rounded, color: Color(0xFF3B4871), size: 22),
                SizedBox(width: 8),
                _DarkTitle('Статистика сна'),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                const SizedBox(
                  width: 26,
                  height: 240,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _AxisText('8ч'),
                      _AxisText('6ч'),
                      _AxisText('4ч'),
                      _AxisText('2ч'),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Container(
                    height: 240,
                    decoration: BoxDecoration(
                      color: const Color(0xFFDCE3F5),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFFBBC6E6)),
                    ),
                    child: CustomPaint(painter: _SleepLinePainter()),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            const Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _AxisText('Пн'),
                _AxisText('Вт'),
                _AxisText('Ср'),
                _AxisText('Чт'),
                _AxisText('Пт'),
                _AxisText('Сб'),
                _AxisText('Вс'),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _AxisText extends StatelessWidget {
  const _AxisText(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(
        fontSize: 12,
        color: Color(0xFF4B567A),
        fontWeight: FontWeight.w700,
      ),
    );
  }
}

class _PuzzleHubCard extends StatelessWidget {
  const _PuzzleHubCard({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(24),
      child: const _CardShell(
        color: Color(0xFF38426A),
        child: Row(
          children: [
            Icon(Icons.extension_rounded, color: Color(0xFFC9D7FF)),
            SizedBox(width: 10),
            Expanded(
              child: Text(
                'Головоломки и ответы',
                style: TextStyle(
                  color: Color(0xFFF3F4F8),
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            Icon(Icons.arrow_forward_rounded, color: Colors.white70),
          ],
        ),
      ),
    );
  }
}

class _AppInfoCard extends StatelessWidget {
  const _AppInfoCard({
    required this.onTap,
    this.title = 'Профиль и настройки',
    this.subtitle,
  });
  final VoidCallback onTap;
  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(24),
      child: _CardShell(
        color: const Color(0xFF2E3454),
        child: Row(
          children: [
            const Icon(Icons.info_outline_rounded, color: Color(0xFF92A2D8)),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      color: Color(0xFFF3F4F8),
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  if (subtitle != null)
                    Text(
                      subtitle!,
                      style: const TextStyle(
                        color: Color(0xFFB9C7EF),
                        fontSize: 13,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// Перечисления для навигации по секциям (низ и левая панель).
enum _SectionBottomTab { alarmHub, puzzle, notes, profile }

enum _SectionLeftTab { clock, alarm, timer, stopwatch }

// Общий scaffold для внутренних разделов (кроме главной).
class _SectionScaffold extends StatefulWidget {
  const _SectionScaffold({
    required this.initialBottom,
    this.initialLeft = _SectionLeftTab.clock,
  });

  final _SectionBottomTab initialBottom;
  final _SectionLeftTab initialLeft;

  @override
  State<_SectionScaffold> createState() => _SectionScaffoldState();
}

class _SectionScaffoldState extends State<_SectionScaffold> {
  late _SectionBottomTab _bottom = widget.initialBottom;
  late _SectionLeftTab _left = widget.initialLeft;
  int _puzzleStudioVersion = 0;
  bool _isAvatarUploading = false;

  void _openPuzzleEditorFromRail() {
    Navigator.of(context)
        .push<bool>(MaterialPageRoute(builder: (_) => const PuzzleEditorPage()))
        .then((changed) {
          if (changed == true && mounted) {
            setState(() => _puzzleStudioVersion++);
          }
        });
  }

  Future<void> _changeAvatar() async {
    if (_isAvatarUploading) return;

    try {
      debugPrint('avatar: change requested');
      final image = await pickAvatarFile();
      debugPrint(
        image == null
            ? 'avatar: no file selected'
            : 'avatar: file selected ${image.name} (${image.bytes.length} bytes)',
      );

      if (image == null || !mounted) return;

      setState(() => _isAvatarUploading = true);
      await AuthService.updateAvatar(image);
      if (!mounted) return;
      setState(() => _isAvatarUploading = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Аватар обновлен')));
    } catch (e) {
      if (!mounted) return;
      setState(() => _isAvatarUploading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pageBg = isDark ? const Color(0xFF1B1F33) : const Color(0xFFF3F5FB);
    final railBg = isDark ? const Color(0xFF252A46) : const Color(0xFFDDE4F5);
    final panelBg = isDark ? const Color(0xFF1B1F33) : Colors.white;
    final panelBorder = isDark
        ? const Color(0xFF44507D)
        : const Color(0xFFC8D2EA);
    final dividerColor = isDark
        ? const Color(0xFF44507D)
        : const Color(0xFFC8D2EA);
    final isPuzzle = _bottom == _SectionBottomTab.puzzle;
    final hideLeftMenu =
        _bottom == _SectionBottomTab.notes ||
        _bottom == _SectionBottomTab.profile;
    final isMobile = MediaQuery.of(context).size.width < 430;
    final railWidth = isMobile ? 58.0 : 96.0;
    // Компоновка главного контейнера внутреннего раздела.
    return Scaffold(
      backgroundColor: pageBg,
      body: SafeArea(
        child: Container(
          margin: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: pageBg,
            borderRadius: BorderRadius.circular(30),
          ),
          child: Row(
            children: [
              if (!hideLeftMenu) ...[
                Container(
                  width: railWidth,
                  decoration: BoxDecoration(
                    color: railBg,
                    borderRadius: BorderRadius.only(
                      topLeft: Radius.circular(30),
                      bottomLeft: Radius.circular(30),
                    ),
                  ),
                  child: Column(
                    children: [
                      SizedBox(height: isMobile ? 8 : 12),
                      _railItem(
                        icon: isPuzzle
                            ? Icons.calculate_rounded
                            : Icons.schedule_rounded,
                        label: isPuzzle ? 'Все' : 'Время',
                        active: _left == _SectionLeftTab.clock,
                        onTap: () =>
                            setState(() => _left = _SectionLeftTab.clock),
                        compact: isMobile,
                        width: railWidth,
                      ),
                      _railItem(
                        icon: isPuzzle
                            ? Icons.auto_awesome_mosaic_rounded
                            : Icons.alarm_rounded,
                        label: isPuzzle ? 'Избранные' : 'Будильник',
                        active: _left == _SectionLeftTab.alarm,
                        onTap: () =>
                            setState(() => _left = _SectionLeftTab.alarm),
                        compact: isMobile,
                        width: railWidth,
                      ),
                      _railItem(
                        icon: isPuzzle
                            ? Icons.brush_rounded
                            : Icons.hourglass_bottom_rounded,
                        label: isPuzzle ? 'С ответами' : 'Таймер',
                        active: _left == _SectionLeftTab.timer,
                        onTap: () =>
                            setState(() => _left = _SectionLeftTab.timer),
                        compact: isMobile,
                        width: railWidth,
                      ),
                      _railItem(
                        icon: isPuzzle
                            ? Icons.add_rounded
                            : Icons.timer_rounded,
                        label: isPuzzle ? 'Добавить' : 'Секундомер',
                        active: _left == _SectionLeftTab.stopwatch,
                        onTap: isPuzzle
                            ? _openPuzzleEditorFromRail
                            : () => setState(
                                () => _left = _SectionLeftTab.stopwatch,
                              ),
                        compact: isMobile,
                        width: railWidth,
                      ),
                    ],
                  ),
                ),
                VerticalDivider(width: 1, color: dividerColor),
              ],
              Expanded(
                child: Column(
                  children: [
                    Expanded(
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(
                          isMobile ? 8 : 14,
                          isMobile ? 10 : 14,
                          isMobile ? 8 : 14,
                          10,
                        ),
                        child: Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(18),
                            color: panelBg,
                            border: Border.all(color: panelBorder),
                          ),
                          child: Stack(
                            children: [
                              Positioned(
                                top: -40,
                                right: -30,
                                child: Container(
                                  width: 140,
                                  height: 140,
                                  decoration: const BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: Color(0x0F4D5B8F),
                                  ),
                                ),
                              ),
                              Positioned(
                                bottom: -50,
                                left: -20,
                                child: Container(
                                  width: 160,
                                  height: 160,
                                  decoration: const BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: Color(0x0A3D4670),
                                  ),
                                ),
                              ),
                              Padding(
                                padding: EdgeInsets.all(isMobile ? 8 : 12),
                                child: _buildSectionBody(),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    _bottomBar(context),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _railItem({
    required IconData icon,
    required String label,
    required bool active,
    required VoidCallback onTap,
    required bool compact,
    required double width,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final iconColor = isDark ? Colors.white : const Color(0xFF33406B);
    final activeBg = isDark ? const Color(0xFF4B588A) : const Color(0xFFB7C4E9);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: width,
        padding: EdgeInsets.symmetric(vertical: compact ? 10 : 12),
        decoration: BoxDecoration(
          color: active ? activeBg : Colors.transparent,
          borderRadius: const BorderRadius.only(
            topRight: Radius.circular(20),
            bottomRight: Radius.circular(20),
          ),
        ),
        child: Column(
          children: [
            Icon(icon, color: iconColor, size: compact ? 22 : 28),
            if (!compact) ...[
              const SizedBox(height: 6),
              SizedBox(
                width: width - 10,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    softWrap: false,
                    maxLines: 1,
                    overflow: TextOverflow.clip,
                    style: TextStyle(color: iconColor, fontSize: 10),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  // Нижняя панель переключения разделов.
  Widget _bottomBar(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final shellBg = isDark ? const Color(0xFF252A46) : const Color(0xFFDDE4F5);
    final activeBg = isDark ? const Color(0xFF4B588A) : const Color(0xFFB7C4E9);
    final iconColor = isDark ? Colors.white : const Color(0xFF33406B);
    final idleBorder = isDark
        ? const Color(0xFF44507D)
        : const Color(0xFFC1CCE8);

    Widget tab(IconData icon, _SectionBottomTab tab) {
      final active = _bottom == tab;
      return Expanded(
        child: GestureDetector(
          onTap: () => setState(() => _bottom = tab),
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 4),
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(
              color: active ? activeBg : Colors.transparent,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: active ? iconColor.withValues(alpha: 0.35) : idleBorder,
              ),
            ),
            child: Icon(icon, color: iconColor, size: 20),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: shellBg,
        borderRadius: BorderRadius.only(bottomRight: Radius.circular(30)),
      ),
      child: Row(
        children: [
          Expanded(
            child: GestureDetector(
              onTap: () => Navigator.pop(context),
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 4),
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(
                  color: Colors.transparent,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: idleBorder),
                ),
                child: Icon(Icons.home_rounded, color: iconColor, size: 20),
              ),
            ),
          ),
          tab(Icons.schedule_rounded, _SectionBottomTab.alarmHub),
          tab(Icons.extension_rounded, _SectionBottomTab.puzzle),
          tab(Icons.sticky_note_2_rounded, _SectionBottomTab.notes),
          tab(Icons.person_rounded, _SectionBottomTab.profile),
        ],
      ),
    );
  }

  // Роутер контента по выбранной вкладке снизу.
  Widget _buildSectionBody() {
    switch (_bottom) {
      case _SectionBottomTab.alarmHub:
        return _buildAlarmHubBody();
      case _SectionBottomTab.puzzle:
        return _buildPuzzleBody();
      case _SectionBottomTab.notes:
        return _buildNotesBody();
      case _SectionBottomTab.profile:
        return _buildProfileBody();
    }
  }

  // Раздел «Время»: часы, будильники, таймер, секундомер.
  Widget _buildAlarmHubBody() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final mainText = isDark ? const Color(0xFFE4EBFF) : const Color(0xFF223052);
    final subText = isDark ? const Color(0xFFB4BFDF) : const Color(0xFF5A6A96);
    final cardBg = isDark ? const Color(0xFF2E3454) : const Color(0xFFE2E8F7);
    final cardBorder = isDark
        ? const Color(0xFF44507D)
        : const Color(0xFFC1CCE8);
    if (_left == _SectionLeftTab.alarm) {
      return const AlarmBoardSection();
    }
    if (_left == _SectionLeftTab.timer) {
      return const _TimerStopwatchDesign(
        title: 'Таймер',
        value: '04:20.25',
        accentColor: Color(0xFF5AA7FF),
      );
    }
    if (_left == _SectionLeftTab.stopwatch) {
      return const _TimerStopwatchDesign(
        title: 'Секундомер',
        value: '01:32.74',
        accentColor: Color(0xFFF6A600),
      );
    }
    final isMobile = MediaQuery.of(context).size.width < 430;
    final timeFont = isMobile ? 64.0 : 86.0;
    final titleFont = isMobile ? 38.0 : 48.0;
    final weatherTempFont = isMobile ? 20.0 : 24.0;
    final weatherDescFont = isMobile ? 11.0 : 14.0;
    final clockSize = isMobile ? 210.0 : 300.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Время',
          style: TextStyle(
            color: mainText,
            fontSize: titleFont,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        ValueListenableBuilder<DateTime>(
          valueListenable: liveClockNotifier,
          builder: (context, clock, _) {
            final zoned = _zonedNowUtc(clock);
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _formatClock(zoned),
                  style: TextStyle(
                    fontSize: timeFont,
                    color: mainText,
                    fontWeight: FontWeight.w300,
                  ),
                ),
                Text(
                  '${_weekdayRu(zoned)}, ${_formatFullDateRu(zoned)}',
                  style: TextStyle(
                    color: subText,
                    fontSize: isMobile ? 12 : 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            );
          },
        ),
        const SizedBox(height: 8),
        ValueListenableBuilder<int>(
          valueListenable: selectedZoneNotifier,
          builder: (context, zoneIndex, _) => Container(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: const Color(0xFF2E3454),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFF44507D)),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<int>(
                value: zoneIndex,
                isExpanded: true,
                dropdownColor: const Color(0xFF2E3454),
                style: const TextStyle(color: Color(0xFFE4EBFF), fontSize: 14),
                items: List.generate(
                  timeZoneOptions.length,
                  (i) => DropdownMenuItem(
                    value: i,
                    child: Text(timeZoneOptions[i].title),
                  ),
                ),
                onChanged: (value) {
                  if (value != null) {
                    selectedZoneNotifier.value = value;
                  }
                },
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Container(
          padding: EdgeInsets.symmetric(
            horizontal: isMobile ? 10 : 14,
            vertical: isMobile ? 8 : 10,
          ),
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: cardBorder),
          ),
          child: Row(
            children: [
              Icon(
                Icons.cloud_rounded,
                color: isDark
                    ? const Color(0xFFC9D7FF)
                    : const Color(0xFF4A5A8C),
                size: isMobile ? 20 : 26,
              ),
              SizedBox(width: isMobile ? 6 : 10),
              ValueListenableBuilder<LiveWeather>(
                valueListenable: liveWeatherNotifier,
                builder: (context, weather, _) => Expanded(
                  child: Row(
                    children: [
                      Text(
                        '${weather.tempC >= 0 ? '+' : ''}${weather.tempC}°C',
                        style: TextStyle(
                          color: mainText,
                          fontSize: weatherTempFont,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      SizedBox(width: isMobile ? 6 : 10),
                      Expanded(
                        child: Text(
                          '${weather.description}, осадки ${weather.precipitation}%',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: subText,
                            fontSize: weatherDescFont,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Expanded(
          child: Center(
            child: ValueListenableBuilder<DateTime>(
              valueListenable: liveClockNotifier,
              builder: (context, clock, _) {
                final zoned = _zonedNowUtc(clock);
                return SizedBox(
                  width: clockSize,
                  height: clockSize,
                  child: _BigAnalogClock(
                    dateTime: zoned,
                    weekdayText: _weekdayRu(zoned),
                    dateText: _formatFullDateRu(zoned),
                  ),
                );
              },
            ),
          ),
        ),
      ],
    );
  }

  // Раздел «Головоломки»: основная игровая область.
  Widget _buildPuzzleBody() {
    return PuzzleStudioSection(
      key: ValueKey('$_puzzleStudioVersion-$_left'),
      filter: _left,
    );
  }

  // Раздел «Заметки»: теги и сетка карточек.
  Widget _buildNotesBody() {
    return const NotesBoardSection();
  }

  // Раздел «Профиль»: поля аккаунта и недельная статистика.
  Widget _buildProfileBody() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fieldBg = isDark ? const Color(0xFF3A446D) : const Color(0xFFE2E8F7);
    final fieldText = isDark
        ? const Color(0xFFE4EBFF)
        : const Color(0xFF223052);
    final fieldHint = isDark
        ? const Color(0xFFBFC9E6)
        : const Color(0xFF5A6A96);
    return ValueListenableBuilder<AppUser?>(
      valueListenable: currentUserNotifier,
      builder: (context, currentUser, _) => ListView(
        children: [
          Row(
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  CircleAvatar(
                    radius: 44,
                    backgroundColor: const Color(0xFF4A5A8C),
                    backgroundImage: currentUser?.avatarUrl != null
                        ? NetworkImage(currentUser!.avatarUrl!)
                        : null,
                    child: currentUser?.avatarUrl == null
                        ? const Icon(
                            Icons.person,
                            size: 48,
                            color: Colors.white,
                          )
                        : null,
                  ),
                  Positioned(
                    right: -4,
                    bottom: -4,
                    child: IconButton.filled(
                      onPressed: _isAvatarUploading ? null : _changeAvatar,
                      style: IconButton.styleFrom(
                        backgroundColor: const Color(0xFF4A5A8C),
                        foregroundColor: Colors.white,
                        fixedSize: const Size(34, 34),
                        padding: EdgeInsets.zero,
                      ),
                      icon: _isAvatarUploading
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.photo_camera_outlined, size: 18),
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFF3A446D),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    '${currentUser?.name ?? 'Пользователь'}\n${currentUser?.email ?? ''}',
                    style: const TextStyle(
                      color: Color(0xFFE4EBFF),
                      fontWeight: FontWeight.w700,
                      fontSize: 18,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            'Нажми на значок камеры, чтобы изменить аватар профиля.',
            style: TextStyle(
              color: fieldHint,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 10),
          Row(children: [const _ThemeTogglePill()]),
          const SizedBox(height: 12),
          TextField(
            controller: TextEditingController(text: currentUser?.name ?? ''),
            readOnly: true,
            style: TextStyle(color: fieldText),
            decoration: InputDecoration(
              labelText: 'Имя',
              labelStyle: TextStyle(color: fieldHint),
              filled: true,
              fillColor: fieldBg,
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: TextEditingController(text: currentUser?.email ?? ''),
            readOnly: true,
            style: TextStyle(color: fieldText),
            decoration: InputDecoration(
              labelText: 'Эл. почта',
              labelStyle: TextStyle(color: fieldHint),
              filled: true,
              fillColor: fieldBg,
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFF3A446D),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Text(
              'Статистика\nСон: 7ч 20м\nБудильники: 9\nЗаметки: 12',
              style: TextStyle(color: Color(0xFFD4DEFF), fontSize: 18),
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFEEF1FA),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFC8D0E8)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(
                      Icons.bedtime_rounded,
                      color: Color(0xFF3B4871),
                      size: 20,
                    ),
                    SizedBox(width: 8),
                    Text(
                      'График сна за неделю',
                      style: TextStyle(
                        color: Color(0xFF3A446D),
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    const SizedBox(
                      width: 26,
                      height: 220,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _AxisText('8ч'),
                          _AxisText('6ч'),
                          _AxisText('4ч'),
                          _AxisText('2ч'),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Container(
                        height: 220,
                        decoration: BoxDecoration(
                          color: const Color(0xFFDCE3F5),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: const Color(0xFFBBC6E6)),
                        ),
                        child: CustomPaint(painter: _SleepLinePainter()),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                const Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    _AxisText('Пн'),
                    _AxisText('Вт'),
                    _AxisText('Ср'),
                    _AxisText('Чт'),
                    _AxisText('Пт'),
                    _AxisText('Сб'),
                    _AxisText('Вс'),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ThemeTogglePill extends StatelessWidget {
  const _ThemeTogglePill();

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: themeModeNotifier,
      builder: (context, mode, _) {
        final dark = mode == ThemeMode.dark;
        return GestureDetector(
          onTap: () =>
              themeModeNotifier.value = dark ? ThemeMode.light : ThemeMode.dark,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            width: 56,
            height: 26,
            padding: const EdgeInsets.symmetric(horizontal: 3),
            decoration: BoxDecoration(
              color: dark ? const Color(0xFF0B3653) : const Color(0xFFE8DCA7),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Align(
              alignment: dark ? Alignment.centerRight : Alignment.centerLeft,
              child: Container(
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  color: dark
                      ? const Color(0xFF37B4F6)
                      : const Color(0xFFF1C53B),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  dark ? Icons.nightlight_round : Icons.wb_sunny_rounded,
                  size: 13,
                  color: dark ? Colors.white : const Color(0xFFFEF8DA),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class ClockSectionScreen extends StatelessWidget {
  const ClockSectionScreen({super.key});
  @override
  Widget build(BuildContext context) => const _SectionScaffold(
    initialBottom: _SectionBottomTab.alarmHub,
    initialLeft: _SectionLeftTab.clock,
  );
}

class WeatherSectionScreen extends StatelessWidget {
  const WeatherSectionScreen({super.key});
  @override
  Widget build(BuildContext context) => const _SectionScaffold(
    initialBottom: _SectionBottomTab.alarmHub,
    initialLeft: _SectionLeftTab.clock,
  );
}

class AlarmSectionScreen extends StatelessWidget {
  const AlarmSectionScreen({super.key});
  @override
  Widget build(BuildContext context) => const _SectionScaffold(
    initialBottom: _SectionBottomTab.alarmHub,
    initialLeft: _SectionLeftTab.alarm,
  );
}

class AlarmBoardSection extends StatefulWidget {
  const AlarmBoardSection({super.key});

  @override
  State<AlarmBoardSection> createState() => _AlarmBoardSectionState();
}

class _AlarmBoardSectionState extends State<AlarmBoardSection> {
  static const _gradients = <List<Color>>[
    [Color(0xFF4A5A8C), Color(0xFF3A446D)],
    [Color(0xFF5A6A9C), Color(0xFF45507D)],
    [Color(0xFF6170A7), Color(0xFF4F5E92)],
    [Color(0xFF55659A), Color(0xFF39446D)],
  ];

  final _labelController = TextEditingController();
  bool _isLoading = true;
  bool _isSaving = false;
  Set<int> _deletingIds = <int>{};
  Set<int> _updatingIds = <int>{};
  String? _error;
  String? _formError;
  List<AlarmData> _alarms = const [];
  int _hour = 6;
  int _minute = 30;
  bool _enabled = true;
  final Set<int> _selectedDays = {1, 2, 3, 4, 5};

  @override
  void initState() {
    super.initState();
    _loadAlarms();
  }

  @override
  void dispose() {
    _labelController.dispose();
    super.dispose();
  }

  Future<void> _loadAlarms() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final items = await MishpolAlarmsApi.fetchAlarms();
      if (!mounted) return;
      setState(() {
        _alarms = items;
        _isLoading = false;
      });
      await _syncNativeAlarms();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _isLoading = false;
      });
    }
  }

  Future<void> _syncNativeAlarms({bool requestPermissions = false}) async {
    final exact = await AndroidAlarmScheduler.sync(_alarms);
    if (requestPermissions && !exact) {
      await AndroidAlarmScheduler.requestRequiredPermissions();
    }
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: _hour, minute: _minute),
      helpText: 'Выбери время будильника',
    );
    if (picked == null || !mounted) return;
    setState(() {
      _hour = picked.hour;
      _minute = picked.minute;
    });
  }

  Future<void> _createAlarm() async {
    final label = _labelController.text.trim();
    if (label.isEmpty) {
      setState(() => _formError = 'Добавь название будильника');
      return;
    }
    if (_selectedDays.isEmpty) {
      setState(() => _formError = 'Выбери хотя бы один день');
      return;
    }

    setState(() {
      _isSaving = true;
      _formError = null;
    });

    try {
      final alarm = await MishpolAlarmsApi.createAlarm(
        label: label,
        hour: _hour,
        minute: _minute,
        enabled: _enabled,
        days: _selectedDays.toList()..sort(),
      );
      if (!mounted) return;
      setState(() {
        _alarms = [..._alarms, alarm]
          ..sort(
            (a, b) =>
                (a.hour * 60 + a.minute).compareTo(b.hour * 60 + b.minute),
          );
        _labelController.clear();
        _hour = 6;
        _minute = 30;
        _enabled = true;
        _selectedDays
          ..clear()
          ..addAll({1, 2, 3, 4, 5});
        _isSaving = false;
      });
      await _syncNativeAlarms(requestPermissions: true);
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Будильник добавлен')));
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _formError = e.toString().replaceFirst('Exception: ', '');
        _isSaving = false;
      });
    }
  }

  Future<void> _toggleAlarm(AlarmData alarm, bool enabled) async {
    setState(() => _updatingIds = {..._updatingIds, alarm.id});
    try {
      final updated = await MishpolAlarmsApi.updateAlarmEnabled(
        alarm.id,
        enabled,
      );
      if (!mounted) return;
      setState(() {
        _alarms = _alarms
            .map((item) => item.id == updated.id ? updated : item)
            .toList();
        _updatingIds = _updatingIds.where((id) => id != alarm.id).toSet();
      });
      await _syncNativeAlarms(requestPermissions: enabled);
    } catch (e) {
      if (!mounted) return;
      setState(
        () => _updatingIds = _updatingIds.where((id) => id != alarm.id).toSet(),
      );
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Ошибка изменения: $e')));
    }
  }

  Future<void> _deleteAlarm(AlarmData alarm) async {
    setState(() {
      _deletingIds = {..._deletingIds, alarm.id};
    });

    try {
      await MishpolAlarmsApi.deleteAlarm(alarm.id);
      if (!mounted) return;
      setState(() {
        _alarms = _alarms.where((item) => item.id != alarm.id).toList();
        _deletingIds = _deletingIds.where((id) => id != alarm.id).toSet();
      });
      await _syncNativeAlarms();
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Будильник удалён')));
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _deletingIds = _deletingIds.where((id) => id != alarm.id).toSet();
        _formError = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    return ListView(
      children: [
        if (_error != null) ...[
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFF4A2030),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _error!,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                FilledButton(
                  onPressed: _loadAlarms,
                  child: const Text('Повторить'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
        if (_alarms.isEmpty) ...[
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFF2E3454),
              borderRadius: BorderRadius.circular(20),
            ),
            child: const Text(
              'Пока нет будильников. Добавь первый ниже.',
              style: TextStyle(
                color: Color(0xFFE4EBFF),
                fontSize: 18,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(height: 12),
        ] else ...[
          for (var i = 0; i < _alarms.length; i++) ...[
            _AlarmCard(
              gradient: _gradients[i % _gradients.length],
              label: _alarms[i].label,
              days: _alarms[i].daysLabel,
              time: _alarms[i].timeLabel,
              enabled: _alarms[i].enabled,
              isDeleting: _deletingIds.contains(_alarms[i].id),
              isUpdating: _updatingIds.contains(_alarms[i].id),
              onToggle: (enabled) => _toggleAlarm(_alarms[i], enabled),
              onDelete: () => _deleteAlarm(_alarms[i]),
            ),
            const SizedBox(height: 12),
          ],
        ],
        AlarmFormCard(
          labelController: _labelController,
          hour: _hour,
          minute: _minute,
          enabled: _enabled,
          selectedDays: _selectedDays,
          isSaving: _isSaving,
          errorMessage: _formError,
          onPickTime: _pickTime,
          onToggleEnabled: (value) => setState(() => _enabled = value),
          onToggleDay: (day) => setState(() {
            if (_selectedDays.contains(day)) {
              _selectedDays.remove(day);
            } else {
              _selectedDays.add(day);
            }
          }),
          onSubmit: _createAlarm,
        ),
      ],
    );
  }
}

class _AlarmCard extends StatelessWidget {
  const _AlarmCard({
    required this.gradient,
    required this.label,
    required this.days,
    required this.time,
    required this.enabled,
    required this.isDeleting,
    required this.isUpdating,
    required this.onToggle,
    required this.onDelete,
  });

  final List<Color> gradient;
  final String label;
  final String days;
  final String time;
  final bool enabled;
  final bool isDeleting;
  final bool isUpdating;
  final ValueChanged<bool> onToggle;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: gradient),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(color: Colors.white, fontSize: 22),
                ),
                Text(
                  days,
                  style: const TextStyle(
                    color: Color(0xFFF2F6FF),
                    fontSize: 18,
                  ),
                ),
                Text(
                  time,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 42,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
          Column(
            children: [
              Switch(value: enabled, onChanged: isUpdating ? null : onToggle),
              const SizedBox(height: 8),
              IconButton.filledTonal(
                onPressed: isDeleting ? null : onDelete,
                icon: isDeleting
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.delete_outline_rounded),
                color: Colors.white,
                style: IconButton.styleFrom(
                  backgroundColor: const Color(0x1FFFFFFF),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class TimerSectionScreen extends StatelessWidget {
  const TimerSectionScreen({super.key});
  @override
  Widget build(BuildContext context) => const _SectionScaffold(
    initialBottom: _SectionBottomTab.alarmHub,
    initialLeft: _SectionLeftTab.timer,
  );
}

class StopwatchSectionScreen extends StatelessWidget {
  const StopwatchSectionScreen({super.key});
  @override
  Widget build(BuildContext context) => const _SectionScaffold(
    initialBottom: _SectionBottomTab.alarmHub,
    initialLeft: _SectionLeftTab.stopwatch,
  );
}

class SleepSectionScreen extends StatelessWidget {
  const SleepSectionScreen({super.key});
  @override
  Widget build(BuildContext context) => const _SectionScaffold(
    initialBottom: _SectionBottomTab.profile,
    initialLeft: _SectionLeftTab.clock,
  );
}

class NotesSectionScreen extends StatelessWidget {
  const NotesSectionScreen({super.key});
  @override
  Widget build(BuildContext context) => const _SectionScaffold(
    initialBottom: _SectionBottomTab.notes,
    initialLeft: _SectionLeftTab.clock,
  );
}

class ProfileSectionScreen extends StatelessWidget {
  const ProfileSectionScreen({super.key});
  @override
  Widget build(BuildContext context) => const _SectionScaffold(
    initialBottom: _SectionBottomTab.profile,
    initialLeft: _SectionLeftTab.clock,
  );
}

class PuzzleSectionScreen extends StatelessWidget {
  const PuzzleSectionScreen({super.key});
  @override
  Widget build(BuildContext context) => const _SectionScaffold(
    initialBottom: _SectionBottomTab.puzzle,
    initialLeft: _SectionLeftTab.clock,
  );
}

class _Tag extends StatelessWidget {
  const _Tag({required this.text, this.active = false});
  final String text;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: active ? const Color(0xFF4A5A8C) : const Color(0xFF2E3454),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        text,
        style: const TextStyle(
          color: Color(0xFFE4EBFF),
          fontSize: 18,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

// Карточка планировщика сна в сценарии будильников.
class AlarmFormCard extends StatelessWidget {
  const AlarmFormCard({
    super.key,
    required this.labelController,
    required this.hour,
    required this.minute,
    required this.enabled,
    required this.selectedDays,
    required this.isSaving,
    required this.errorMessage,
    required this.onPickTime,
    required this.onToggleEnabled,
    required this.onToggleDay,
    required this.onSubmit,
  });

  final TextEditingController labelController;
  final int hour;
  final int minute;
  final bool enabled;
  final Set<int> selectedDays;
  final bool isSaving;
  final String? errorMessage;
  final VoidCallback onPickTime;
  final ValueChanged<bool> onToggleEnabled;
  final ValueChanged<int> onToggleDay;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = isDark ? const Color(0xFF2B3150) : const Color(0xFFD7DEEF);
    final titleColor = isDark
        ? const Color(0xFFE4EBFF)
        : const Color(0xFF1C2050);
    final bodyColor = isDark
        ? const Color(0xFFC8D4FF)
        : const Color(0xFF40507C);
    final fieldBg = isDark ? const Color(0xFF1F2540) : const Color(0xFFF4F6FB);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Новый будильник',
            style: TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.w800,
              color: titleColor,
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: labelController,
            style: TextStyle(color: titleColor),
            decoration: InputDecoration(
              labelText: 'Название',
              labelStyle: TextStyle(color: bodyColor),
              filled: true,
              fillColor: fieldBg,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _MiniData(
                  title: 'Время',
                  value:
                      '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}',
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton.tonal(
                  onPressed: isSaving ? null : onPickTime,
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 18),
                    backgroundColor: fieldBg,
                    foregroundColor: titleColor,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  child: const Text('Выбрать'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            'Дни',
            style: TextStyle(
              fontSize: 18,
              color: titleColor,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: alarmWeekdayLabels.entries.map((entry) {
              final active = selectedDays.contains(entry.key);
              return FilterChip(
                label: Text(entry.value),
                selected: active,
                onSelected: isSaving ? null : (_) => onToggleDay(entry.key),
                selectedColor: const Color(0xFF4A5A8C),
                checkmarkColor: Colors.white,
                labelStyle: TextStyle(
                  color: active ? Colors.white : titleColor,
                  fontWeight: FontWeight.w700,
                ),
                backgroundColor: fieldBg,
                side: BorderSide.none,
              );
            }).toList(),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Включить сразу',
                  style: TextStyle(
                    fontSize: 18,
                    color: titleColor,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Switch(
                value: enabled,
                onChanged: isSaving ? null : onToggleEnabled,
                activeThumbColor: const Color(0xFF2F9E55),
                activeTrackColor: const Color(0xFFBFE7CC),
                inactiveThumbColor: isDark
                    ? const Color(0xFF9FB2E8)
                    : const Color(0xFF40507C),
                inactiveTrackColor: isDark
                    ? const Color(0xFF3A446D)
                    : const Color(0xFFC8D2EA),
              ),
            ],
          ),
          if (errorMessage != null) ...[
            const SizedBox(height: 8),
            Text(
              errorMessage!,
              style: const TextStyle(
                color: Color(0xFFFFD2D2),
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: isSaving ? null : onSubmit,
              icon: isSaving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.alarm_add_rounded),
              label: Text(isSaving ? 'Сохраняю...' : 'Добавить будильник'),
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 16),
                backgroundColor: const Color(0xFF4A5A8C),
                foregroundColor: Colors.white,
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            'Повтор: ${_alarmDaysLabel(selectedDays.toList())}',
            style: TextStyle(
              color: bodyColor,
              fontSize: 15,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _MiniData extends StatelessWidget {
  const _MiniData({required this.title, required this.value});
  final String title;
  final String value;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final tileBg = isDark ? const Color(0xFF3A446D) : const Color(0xFFE9EEF8);
    final titleColor = isDark
        ? const Color(0xFFBFC9E6)
        : const Color(0xFF5D6A92);
    final valueColor = isDark
        ? const Color(0xFFE4EBFF)
        : const Color(0xFF223052);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: tileBg,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: TextStyle(color: titleColor)),
          Text(
            value,
            style: TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.w700,
              color: valueColor,
            ),
          ),
        ],
      ),
    );
  }
}

// Декоративные аналоговые часы для раздела времени.
class _BigAnalogClock extends StatelessWidget {
  const _BigAnalogClock({
    required this.dateTime,
    required this.weekdayText,
    required this.dateText,
    this.compact = false,
    this.showTicks = true,
  });

  final DateTime dateTime;
  final String weekdayText;
  final String dateText;
  final bool compact;
  final bool showTicks;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      height: double.infinity,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.black,
        border: Border.all(color: const Color(0xFFE8E8E8), width: 5),
      ),
      child: CustomPaint(
        painter: _BigClockPainter(
          dateTime: dateTime,
          weekdayText: weekdayText,
          dateText: dateText,
          compact: compact,
          showTicks: showTicks,
        ),
      ),
    );
  }
}

class _BigClockPainter extends CustomPainter {
  const _BigClockPainter({
    required this.dateTime,
    required this.weekdayText,
    required this.dateText,
    required this.compact,
    required this.showTicks,
  });

  final DateTime dateTime;
  final String weekdayText;
  final String dateText;
  final bool compact;
  final bool showTicks;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2;

    final tickPaint = Paint()
      ..color = const Color(0xFFEAEAEA)
      ..strokeCap = StrokeCap.round;
    final majorPaint = Paint()
      ..color = const Color(0xFFEFEFEF)
      ..strokeCap = StrokeCap.round
      ..strokeWidth = radius * 0.015;

    if (showTicks) {
      for (int i = 0; i < 60; i++) {
        final angle = (i * 6 - 90) * 3.1415926535 / 180;
        final outer = Offset(
          center.dx + (radius - 10) * math.cos(angle),
          center.dy + (radius - 10) * math.sin(angle),
        );
        final innerLen = i % 5 == 0 ? 20.0 : 10.0;
        final innerPaint = i % 5 == 0
            ? majorPaint
            : (tickPaint..strokeWidth = radius * 0.009);
        final inner = Offset(
          center.dx + (radius - 10 - innerLen) * math.cos(angle),
          center.dy + (radius - 10 - innerLen) * math.sin(angle),
        );
        canvas.drawLine(inner, outer, innerPaint);
      }
    }

    final numberStyle = TextStyle(
      color: const Color(0xFFEDEDED),
      fontSize: compact ? radius * 0.26 : radius * 0.14,
      fontWeight: FontWeight.w500,
    );
    for (int n = 1; n <= 12; n++) {
      final angle = ((n * 30) - 90) * 3.1415926535 / 180;
      final text = TextPainter(
        text: TextSpan(text: '$n', style: numberStyle),
        textDirection: TextDirection.ltr,
      )..layout();
      final r = compact ? radius - 12 : radius - 46;
      final x = center.dx + r * math.cos(angle) - text.width / 2;
      final y = center.dy + r * math.sin(angle) - text.height / 2;
      text.paint(canvas, Offset(x, y));
    }

    final hourAngle = ((dateTime.hour % 12) + dateTime.minute / 60) * 30 - 90;
    final minuteAngle = (dateTime.minute + dateTime.second / 60) * 6 - 90;
    final secondAngle = dateTime.second * 6.0 - 90.0;
    _drawHand(
      canvas,
      center,
      radius * 0.36,
      hourAngle,
      const Color(0xFFE9E9E9),
      9.0,
    );
    _drawHand(
      canvas,
      center,
      radius * 0.50,
      minuteAngle,
      const Color(0xFFE9E9E9),
      6.0,
    );
    _drawHand(
      canvas,
      center,
      radius * 0.62,
      secondAngle,
      const Color(0xFFFF0000),
      3.0,
    );

    canvas.drawCircle(
      center,
      radius * 0.03,
      Paint()..color = const Color(0xFFFF0000),
    );

    if (!compact) {
      final midStyle = TextStyle(
        color: const Color(0xFFBFBFBF),
        fontSize: radius * 0.11,
        fontWeight: FontWeight.w500,
      );
      final dateStyle = TextStyle(
        color: const Color(0xFFBFBFBF),
        fontSize: radius * 0.1,
        fontWeight: FontWeight.w500,
      );
      final weekdayPainter = TextPainter(
        text: TextSpan(text: weekdayText, style: midStyle),
        textDirection: TextDirection.ltr,
      )..layout();
      final datePainter = TextPainter(
        text: TextSpan(text: dateText, style: dateStyle),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: radius * 1.4);
      weekdayPainter.paint(
        canvas,
        Offset(center.dx - weekdayPainter.width / 2, center.dy - radius * 0.22),
      );
      datePainter.paint(
        canvas,
        Offset(center.dx - datePainter.width / 2, center.dy + radius * 0.18),
      );
    }
  }

  void _drawHand(
    Canvas canvas,
    Offset center,
    double length,
    double angleDeg,
    Color color,
    double width,
  ) {
    final angle = angleDeg * 3.1415926535 / 180;
    final end = Offset(
      center.dx + length * math.cos(angle),
      center.dy + length * math.sin(angle),
    );
    final paint = Paint()
      ..color = color
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(center, end, paint);
  }

  @override
  bool shouldRepaint(covariant _BigClockPainter oldDelegate) {
    return oldDelegate.dateTime != dateTime ||
        oldDelegate.weekdayText != weekdayText ||
        oldDelegate.dateText != dateText ||
        oldDelegate.compact != compact ||
        oldDelegate.showTicks != showTicks;
  }
}

// Представление таймера/секундомера в стиле iPhone.
class _TimerStopwatchDesign extends StatefulWidget {
  const _TimerStopwatchDesign({
    required this.title,
    required this.value,
    required this.accentColor,
  });
  final String title;
  final String value;
  final Color accentColor;

  @override
  State<_TimerStopwatchDesign> createState() => _TimerStopwatchDesignState();
}

class _TimerStopwatchDesignState extends State<_TimerStopwatchDesign> {
  Timer? _ticker;
  DateTime? _lastTick;
  bool _running = false;
  Duration _timerRemaining = const Duration(minutes: 5);
  Duration _stopwatchElapsed = Duration.zero;
  final List<Duration> _laps = [];

  bool get _isStopwatch => widget.title == 'Секундомер';

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  void _toggle() {
    if (_running) {
      _ticker?.cancel();
      setState(() => _running = false);
      return;
    }
    if (!_isStopwatch && _timerRemaining == Duration.zero) return;
    _lastTick = DateTime.now();
    _ticker = Timer.periodic(const Duration(milliseconds: 100), (_) => _tick());
    setState(() => _running = true);
  }

  void _tick() {
    final now = DateTime.now();
    final delta = now.difference(_lastTick ?? now);
    _lastTick = now;
    if (!mounted) return;
    setState(() {
      if (_isStopwatch) {
        _stopwatchElapsed += delta;
      } else if (delta >= _timerRemaining) {
        _timerRemaining = Duration.zero;
        _ticker?.cancel();
        _running = false;
      } else {
        _timerRemaining -= delta;
      }
    });
  }

  void _reset() {
    _ticker?.cancel();
    setState(() {
      _running = false;
      _lastTick = null;
      if (_isStopwatch) {
        _stopwatchElapsed = Duration.zero;
        _laps.clear();
      } else {
        _timerRemaining = const Duration(minutes: 5);
      }
    });
  }

  void _setPreset(int minutes) {
    _ticker?.cancel();
    setState(() {
      _running = false;
      _lastTick = null;
      _timerRemaining = Duration(minutes: minutes);
    });
  }

  void _addLap() {
    if (!_running || !_isStopwatch) return;
    setState(() => _laps.insert(0, _stopwatchElapsed));
  }

  String _format(Duration value) {
    final minutes = value.inMinutes.remainder(60).toString().padLeft(2, '0');
    final seconds = value.inSeconds.remainder(60).toString().padLeft(2, '0');
    final hundredths = (value.inMilliseconds.remainder(1000) ~/ 10)
        .toString()
        .padLeft(2, '0');
    final hours = value.inHours;
    return hours > 0
        ? '${hours.toString().padLeft(2, '0')}:$minutes:$seconds'
        : '$minutes:$seconds.$hundredths';
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final panelBg = isDark ? const Color(0xFF1B1F33) : const Color(0xFFF4F7FF);
    final panelBorder = isDark
        ? const Color(0xFF3A446D)
        : const Color(0xFFC1CCE8);
    final mainText = isDark ? const Color(0xFFE4EBFF) : const Color(0xFF223052);
    final displayValue = _isStopwatch ? _stopwatchElapsed : _timerRemaining;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: panelBg,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: panelBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.title,
            style: TextStyle(
              color: mainText,
              fontSize: 34,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 12),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              _format(displayValue),
              style: TextStyle(
                color: mainText,
                fontSize: 76,
                fontWeight: FontWeight.w300,
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (!_isStopwatch)
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [1, 5, 10, 15]
                  .map(
                    (minutes) => OutlinedButton(
                      onPressed: () => _setPreset(minutes),
                      child: Text('$minutes мин'),
                    ),
                  )
                  .toList(),
            ),
          const SizedBox(height: 12),
          Expanded(
            child: _isStopwatch
                ? (_laps.isEmpty
                      ? Center(
                          child: Text(
                            'Кругов пока нет',
                            style: TextStyle(color: mainText),
                          ),
                        )
                      : ListView.separated(
                          itemCount: _laps.length,
                          separatorBuilder: (_, __) => const Divider(),
                          itemBuilder: (_, index) => Row(
                            children: [
                              Text(
                                'Круг ${_laps.length - index}',
                                style: TextStyle(color: mainText, fontSize: 20),
                              ),
                              const Spacer(),
                              Text(
                                _format(_laps[index]),
                                style: TextStyle(
                                  color: mainText,
                                  fontSize: 20,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ))
                : Center(
                    child: Text(
                      _running
                          ? 'Таймер запущен'
                          : (_timerRemaining == Duration.zero
                                ? 'Время вышло'
                                : 'Выбери время и нажми старт'),
                      style: TextStyle(color: mainText, fontSize: 18),
                    ),
                  ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              OutlinedButton.icon(
                onPressed: _reset,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Сброс'),
              ),
              if (_isStopwatch)
                OutlinedButton.icon(
                  onPressed: _running ? _addLap : null,
                  icon: const Icon(Icons.flag_rounded),
                  label: const Text('Круг'),
                ),
              FilledButton.icon(
                onPressed: !_isStopwatch && _timerRemaining == Duration.zero
                    ? null
                    : _toggle,
                icon: Icon(
                  _running ? Icons.pause_rounded : Icons.play_arrow_rounded,
                ),
                label: Text(_running ? 'Пауза' : 'Старт'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _NoteTile extends StatelessWidget {
  const _NoteTile({
    required this.color,
    required this.title,
    required this.body,
    required this.tag,
    this.onEdit,
    this.onDelete,
  });
  final Color color;
  final String title;
  final String body;
  final String tag;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFFE4EBFF),
                  ),
                ),
              ),
              if (onEdit != null)
                IconButton(
                  tooltip: 'Редактировать',
                  onPressed: onEdit,
                  icon: const Icon(
                    Icons.edit_rounded,
                    color: Color(0xFFE4EBFF),
                  ),
                ),
              if (onDelete != null)
                IconButton(
                  tooltip: 'Удалить',
                  onPressed: onDelete,
                  icon: const Icon(
                    Icons.delete_outline_rounded,
                    color: Color(0xFFE4EBFF),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Expanded(
            child: Text(
              body,
              style: const TextStyle(fontSize: 18, color: Color(0xFFD4DEFF)),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: const Color(0xFF2E3454),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              tag,
              style: const TextStyle(color: Color(0xFFE4EBFF), fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }
}

class _CardShell extends StatelessWidget {
  const _CardShell({
    required this.child,
    required this.color,
    this.borderColor,
  });
  final Widget child;
  final Color color;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: borderColor ?? Colors.transparent,
          width: 1.5,
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x160E1327),
            blurRadius: 14,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: child,
    );
  }
}

class _LightTitle extends StatelessWidget {
  const _LightTitle(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Text(
    text,
    style: const TextStyle(
      fontSize: 26,
      fontWeight: FontWeight.w900,
      color: Colors.white,
    ),
  );
}

class _DarkTitle extends StatelessWidget {
  const _DarkTitle(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Text(
    text,
    style: const TextStyle(
      fontSize: 26,
      fontWeight: FontWeight.w900,
      color: Color(0xFF242A44),
    ),
  );
}

class _QuickAction extends StatelessWidget {
  const _QuickAction({
    required this.title,
    required this.subtitle,
    required this.color,
    required this.icon,
  });
  final String title;
  final String subtitle;
  final Color color;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return _CardShell(
      color: color,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: const Color(0xFFDCE6FF), size: 20),
          const SizedBox(height: 6),
          Text(
            title,
            style: const TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w900,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 2),
          Text(subtitle, style: const TextStyle(color: Color(0xFFEAF0FF))),
        ],
      ),
    );
  }
}

class _RoundAction extends StatelessWidget {
  const _RoundAction({required this.icon});
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 40,
      height: 40,
      decoration: const BoxDecoration(
        color: Color(0xFF4A5A8C),
        shape: BoxShape.circle,
      ),
      child: Icon(icon, color: Colors.white, size: 22),
    );
  }
}

class _MenuTile extends StatelessWidget {
  const _MenuTile({
    required this.text,
    required this.icon,
    required this.onTap,
  });
  final String text;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: const Color(0xFFDCE2F3),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: [
            Icon(icon, color: const Color(0xFF2B3150)),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                text,
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w900,
                  color: Color(0xFF2B3150),
                ),
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: Color(0xFF6573A4)),
          ],
        ),
      ),
    );
  }
}

Future<void> _showSettingsDialog(BuildContext context) async {
  await showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Настройки'),
      content: ValueListenableBuilder<ThemeMode>(
        valueListenable: themeModeNotifier,
        builder: (context, mode, _) => SwitchListTile(
          value: mode == ThemeMode.dark,
          onChanged: (dark) =>
              themeModeNotifier.value = dark ? ThemeMode.dark : ThemeMode.light,
          title: const Text('Тёмная тема'),
          secondary: Icon(
            mode == ThemeMode.dark
                ? Icons.nightlight_round
                : Icons.wb_sunny_rounded,
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Готово'),
        ),
      ],
    ),
  );
}

class _SleepLinePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final grid = Paint()
      ..color = const Color(0xFFBBC6E6)
      ..strokeWidth = 1;
    for (var i = 1; i <= 4; i++) {
      final y = (size.height / 5) * i;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }

    final line = Paint()
      ..color = const Color(0xFF4B6FD6)
      ..strokeWidth = 4
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    final fill = Paint()..color = const Color(0x334B6FD6);

    final points = [
      Offset(size.width * 0.02, size.height * 0.72),
      Offset(size.width * 0.16, size.height * 0.48),
      Offset(size.width * 0.30, size.height * 0.58),
      Offset(size.width * 0.44, size.height * 0.34),
      Offset(size.width * 0.58, size.height * 0.40),
      Offset(size.width * 0.72, size.height * 0.24),
      Offset(size.width * 0.86, size.height * 0.30),
      Offset(size.width * 0.98, size.height * 0.22),
    ];

    final path = Path()..moveTo(points.first.dx, points.first.dy);
    for (final p in points.skip(1)) {
      path.lineTo(p.dx, p.dy);
    }

    final area = Path.from(path)
      ..lineTo(points.last.dx, size.height)
      ..lineTo(points.first.dx, size.height)
      ..close();
    canvas.drawPath(area, fill);
    canvas.drawPath(path, line);

    final dot = Paint()..color = const Color(0xFF2B3150);
    for (final p in points) {
      canvas.drawCircle(p, 3.2, dot);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class AndroidAlarmScheduler {
  static const _channel = MethodChannel('mishpol/android_alarms');

  static bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static Future<bool> sync(List<AlarmData> alarms) async {
    if (!_isAndroid) return true;
    return await _channel.invokeMethod<bool>('syncAlarms', {
          'alarms': jsonEncode(alarms.map((alarm) => alarm.toJson()).toList()),
        }) ??
        false;
  }

  static Future<void> requestRequiredPermissions() async {
    if (!_isAndroid) return;
    await _channel.invokeMethod<void>('requestNotificationPermission');
    final allowed =
        await _channel.invokeMethod<bool>('canScheduleExactAlarms') ?? false;
    if (!allowed) {
      await _channel.invokeMethod<void>('openExactAlarmSettings');
    }
  }
}

class AlarmData {
  const AlarmData({
    required this.id,
    required this.label,
    required this.hour,
    required this.minute,
    required this.enabled,
    required this.days,
    required this.createdAt,
  });

  final int id;
  final String label;
  final int hour;
  final int minute;
  final bool enabled;
  final List<int> days;
  final DateTime? createdAt;

  String get timeLabel =>
      '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';
  String get daysLabel => _alarmDaysLabel(days);

  Map<String, dynamic> toJson() => {
    'id': id,
    'label': label,
    'hour': hour,
    'minute': minute,
    'enabled': enabled,
    'days': days,
  };

  factory AlarmData.fromJson(Map<String, dynamic> json) {
    final daysRaw = json['days'] as List? ?? const [];
    return AlarmData(
      id: (json['id'] as num?)?.toInt() ?? 0,
      label: json['label'] as String? ?? 'Будильник',
      hour: (json['hour'] as num?)?.toInt() ?? 0,
      minute: (json['minute'] as num?)?.toInt() ?? 0,
      enabled: json['enabled'] as bool? ?? true,
      days: daysRaw.map((item) => (item as num).toInt()).toList(),
      createdAt: json['created_at'] == null
          ? null
          : DateTime.tryParse(json['created_at'] as String),
    );
  }
}

class MishpolAlarmsApi {
  static Uri _uri(String path) => _mobileApiUri(path);

  static Future<List<AlarmData>> fetchAlarms() async {
    final response = await http.get(
      _uri('/alarms'),
      headers: await AuthService.authHeaders(),
    );
    if (response.statusCode == 401) {
      await AuthService.clearSession();
      throw Exception('Сессия завершилась, войди снова');
    }
    if (response.statusCode != 200) {
      throw Exception('Не удалось загрузить будильники');
    }
    final data =
        jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
    final items = data['items'] as List? ?? const [];
    return items
        .map(
          (item) => AlarmData.fromJson(Map<String, dynamic>.from(item as Map)),
        )
        .toList();
  }

  static Future<AlarmData> createAlarm({
    required String label,
    required int hour,
    required int minute,
    required bool enabled,
    required List<int> days,
  }) async {
    final response = await http.post(
      _uri('/alarms'),
      headers: await AuthService.jsonHeaders(),
      body: jsonEncode({
        'label': label,
        'hour': hour,
        'minute': minute,
        'enabled': enabled,
        'days': days,
      }),
    );
    if (response.statusCode == 401) {
      await AuthService.clearSession();
      throw Exception('Сессия завершилась, войди снова');
    }
    final data =
        jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
    if (response.statusCode != 200 && response.statusCode != 201) {
      throw Exception(
        data['message'] as String? ?? 'Не удалось создать будильник',
      );
    }
    return AlarmData.fromJson(Map<String, dynamic>.from(data['item'] as Map));
  }

  static Future<AlarmData> updateAlarmEnabled(int id, bool enabled) async {
    final response = await http.patch(
      _uri('/alarms/$id'),
      headers: await AuthService.jsonHeaders(),
      body: jsonEncode({'enabled': enabled}),
    );
    if (response.statusCode == 401) {
      await AuthService.clearSession();
      throw Exception('Сессия завершилась, войди снова');
    }
    final data =
        jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
    if (response.statusCode != 200) {
      throw Exception(
        data['message'] as String? ?? 'Не удалось изменить будильник',
      );
    }
    return AlarmData.fromJson(Map<String, dynamic>.from(data['item'] as Map));
  }

  static Future<void> deleteAlarm(int id) async {
    final response = await http.delete(
      _uri('/alarms/$id'),
      headers: await AuthService.authHeaders(),
    );
    if (response.statusCode == 401) {
      await AuthService.clearSession();
      throw Exception('Сессия завершилась, войди снова');
    }
    if (response.statusCode != 200) {
      final data =
          jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
      throw Exception(
        data['message'] as String? ?? 'Не удалось удалить будильник',
      );
    }
  }
}

class NoteData {
  const NoteData({
    required this.id,
    required this.title,
    required this.body,
    required this.tag,
    required this.color,
    required this.createdAt,
  });

  final int id;
  final String title;
  final String body;
  final String tag;
  final String color;
  final DateTime? createdAt;

  factory NoteData.fromJson(Map<String, dynamic> json) {
    return NoteData(
      id: (json['id'] as num?)?.toInt() ?? 0,
      title: json['title'] as String? ?? 'Без названия',
      body: json['body'] as String? ?? '',
      tag: json['tag'] as String? ?? 'Главная',
      color: json['color'] as String? ?? '#45507D',
      createdAt: json['created_at'] == null
          ? null
          : DateTime.tryParse(json['created_at'] as String),
    );
  }
}

class MishpolNotesApi {
  static Uri _uri(String path) => _mobileApiUri(path);

  static Future<List<NoteData>> fetchNotes() async {
    final response = await http.get(
      _uri('/notes'),
      headers: await AuthService.authHeaders(),
    );
    if (response.statusCode == 401) {
      await AuthService.clearSession();
      throw Exception('Сессия завершилась, войди снова');
    }
    if (response.statusCode != 200) {
      throw Exception('Не удалось загрузить заметки');
    }
    final data =
        jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
    final items = data['items'] as List? ?? const [];
    return items
        .map(
          (item) => NoteData.fromJson(Map<String, dynamic>.from(item as Map)),
        )
        .toList();
  }

  static Future<NoteData> createNote({
    required String title,
    required String body,
    required String tag,
    required String color,
  }) async {
    final response = await http.post(
      _uri('/notes'),
      headers: await AuthService.jsonHeaders(),
      body: jsonEncode({
        'title': title,
        'body': body,
        'tag': tag,
        'color': color,
      }),
    );
    if (response.statusCode == 401) {
      await AuthService.clearSession();
      throw Exception('Сессия завершилась, войди снова');
    }
    final data =
        jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
    if (response.statusCode == 422) {
      final errors = data['errors'];
      if (errors is Map &&
          errors['title'] is List &&
          (errors['title'] as List).isNotEmpty) {
        throw Exception((errors['title'] as List).first.toString());
      }
      throw Exception(
        data['message'] as String? ?? 'Проверь заполнение заметки',
      );
    }
    if (response.statusCode != 200 && response.statusCode != 201) {
      throw Exception(
        data['message'] as String? ?? 'Не удалось создать заметку',
      );
    }
    return NoteData.fromJson(Map<String, dynamic>.from(data['item'] as Map));
  }

  static Future<NoteData> updateNote({
    required int id,
    required String title,
    required String body,
    required String tag,
    required String color,
  }) async {
    final response = await http.put(
      _uri('/notes/$id'),
      headers: await AuthService.jsonHeaders(),
      body: jsonEncode({
        'title': title,
        'body': body,
        'tag': tag,
        'color': color,
      }),
    );
    if (response.statusCode == 401) {
      await AuthService.clearSession();
      throw Exception('Сессия завершилась, войди снова');
    }
    final data =
        jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
    if (response.statusCode != 200) {
      throw Exception(
        data['message'] as String? ?? 'Не удалось изменить заметку',
      );
    }
    return NoteData.fromJson(Map<String, dynamic>.from(data['item'] as Map));
  }

  static Future<void> deleteNote(int id) async {
    final response = await http.delete(
      _uri('/notes/$id'),
      headers: await AuthService.authHeaders(),
    );
    if (response.statusCode == 401) {
      await AuthService.clearSession();
      throw Exception('Сессия завершилась, войди снова');
    }
    if (response.statusCode != 200) {
      throw Exception('Не удалось удалить заметку');
    }
  }
}

class NotesBoardSection extends StatefulWidget {
  const NotesBoardSection({super.key});

  @override
  State<NotesBoardSection> createState() => _NotesBoardSectionState();
}

class _NotesBoardSectionState extends State<NotesBoardSection> {
  bool _isLoading = true;
  String? _error;
  List<NoteData> _notes = const [];
  String _selectedTag = 'Все';

  static const List<String> _tags = [
    'Все',
    'Главная',
    'Работа',
    'Личное',
    'Дом',
    'Планы',
  ];
  static const List<String> _colors = [
    '#45507D',
    '#3F496F',
    '#4C5888',
    '#3A446D',
    '#5A6A9C',
  ];

  @override
  void initState() {
    super.initState();
    _loadNotes();
  }

  Future<void> _loadNotes() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final items = await MishpolNotesApi.fetchNotes();
      if (!mounted) return;
      setState(() {
        _notes = items;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _isLoading = false;
      });
    }
  }

  Future<void> _openNoteDialog({NoteData? note}) async {
    final titleController = TextEditingController(text: note?.title ?? '');
    final bodyController = TextEditingController(text: note?.body ?? '');
    String tag = note?.tag ?? 'Главная';
    String color = note?.color ?? _colors.first;
    final isEditing = note != null;

    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setLocalState) => AlertDialog(
          title: Text(isEditing ? 'Редактировать заметку' : 'Новая заметка'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: titleController,
                  decoration: const InputDecoration(labelText: 'Заголовок'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: bodyController,
                  maxLines: 4,
                  decoration: const InputDecoration(labelText: 'Текст заметки'),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: tag,
                  decoration: const InputDecoration(labelText: 'Тег'),
                  items: _tags
                      .where((value) => value != 'Все')
                      .map(
                        (value) =>
                            DropdownMenuItem(value: value, child: Text(value)),
                      )
                      .toList(),
                  onChanged: (value) =>
                      setLocalState(() => tag = value ?? 'Главная'),
                ),
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Цвет карточки',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: _colors.map((value) {
                    final selected = color == value;
                    return Tooltip(
                      message: 'Выбрать цвет',
                      child: InkWell(
                        onTap: () => setLocalState(() => color = value),
                        borderRadius: BorderRadius.circular(22),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 140),
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(
                            color: _parseHexColor(value),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: selected
                                  ? Colors.white
                                  : Colors.transparent,
                              width: 3,
                            ),
                          ),
                          child: selected
                              ? const Icon(
                                  Icons.check_rounded,
                                  color: Colors.white,
                                )
                              : null,
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Отмена'),
            ),
            FilledButton(
              onPressed: () async {
                try {
                  if (isEditing) {
                    await MishpolNotesApi.updateNote(
                      id: note.id,
                      title: titleController.text.trim(),
                      body: bodyController.text.trim(),
                      tag: tag,
                      color: color,
                    );
                  } else {
                    await MishpolNotesApi.createNote(
                      title: titleController.text.trim(),
                      body: bodyController.text.trim(),
                      tag: tag,
                      color: color,
                    );
                  }
                  if (context.mounted) Navigator.of(context).pop(true);
                } catch (e) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Ошибка сохранения: $e')),
                    );
                  }
                }
              },
              child: const Text('Сохранить'),
            ),
          ],
        ),
      ),
    );

    titleController.dispose();
    bodyController.dispose();
    if (saved == true) await _loadNotes();
  }

  Future<void> _deleteNote(NoteData note) async {
    try {
      await MishpolNotesApi.deleteNote(note.id);
      await _loadNotes();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Ошибка удаления: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _selectedTag == 'Все'
        ? _notes
        : _notes.where((note) => note.tag == _selectedTag).toList();
    return Column(
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: _tags
                .map(
                  (tag) => Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: GestureDetector(
                      onTap: () => setState(() => _selectedTag = tag),
                      child: _Tag(text: tag, active: _selectedTag == tag),
                    ),
                  ),
                )
                .toList(),
          ),
        ),
        const SizedBox(height: 10),
        Expanded(
          child: _isLoading
              ? const Center(child: CircularProgressIndicator())
              : _error != null
              ? Center(child: Text('Ошибка: $_error'))
              : filtered.isEmpty
              ? const Center(child: Text('Пока нет заметок'))
              : GridView.count(
                  crossAxisCount: 2,
                  crossAxisSpacing: 10,
                  mainAxisSpacing: 10,
                  childAspectRatio: 0.78,
                  children: filtered
                      .map(
                        (note) => _NoteTile(
                          color: _parseHexColor(note.color),
                          title: note.title,
                          body: note.body,
                          tag: note.tag,
                          onEdit: () => _openNoteDialog(note: note),
                          onDelete: () => _deleteNote(note),
                        ),
                      )
                      .toList(),
                ),
        ),
        const SizedBox(height: 10),
        Align(
          alignment: Alignment.centerRight,
          child: GestureDetector(
            onTap: _openNoteDialog,
            child: Container(
              width: 56,
              height: 56,
              decoration: const BoxDecoration(
                color: Color(0xFFF0A320),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.add_rounded,
                color: Colors.white,
                size: 34,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class PuzzleData {
  const PuzzleData({
    required this.id,
    required this.title,
    required this.slug,
    required this.status,
    required this.difficulty,
    required this.boardSize,
    required this.cellsCount,
    required this.boardData,
    required this.solutionData,
    required this.description,
    required this.isFeatured,
    required this.submissionsCount,
    required this.updatedAt,
  });

  final int id;
  final String title;
  final String slug;
  final String status;
  final int difficulty;
  final int boardSize;
  final int cellsCount;
  final List<int> boardData;
  final List<int> solutionData;
  final String description;
  final bool isFeatured;
  final int submissionsCount;
  final DateTime? updatedAt;

  bool get hasTemplate => boardData.any((cell) => cell == 1);

  factory PuzzleData.fromJson(Map<String, dynamic> json) {
    final boardSize = (json['board_size'] as num?)?.toInt() ?? 6;
    return PuzzleData(
      id: (json['id'] as num?)?.toInt() ?? 0,
      title: json['title'] as String? ?? 'Без названия',
      slug: json['slug'] as String? ?? '',
      status: json['status'] as String? ?? 'draft',
      difficulty: (json['difficulty'] as num?)?.toInt() ?? 1,
      boardSize: boardSize,
      cellsCount: (json['cells_count'] as num?)?.toInt() ?? 0,
      boardData: _extractCells(json['board_data'], boardSize),
      solutionData: _extractCells(json['solution_data'], boardSize),
      description: json['description'] as String? ?? '',
      isFeatured: json['is_featured'] as bool? ?? false,
      submissionsCount: (json['submissions_count'] as num?)?.toInt() ?? 0,
      updatedAt: json['updated_at'] == null
          ? null
          : DateTime.tryParse(json['updated_at'] as String),
    );
  }
}

class PuzzleSubmissionData {
  const PuzzleSubmissionData({
    required this.id,
    required this.authorName,
    required this.notes,
    required this.isCorrect,
    required this.answerData,
    required this.createdAt,
  });

  final int id;
  final String authorName;
  final String notes;
  final bool isCorrect;
  final List<int> answerData;
  final DateTime? createdAt;

  factory PuzzleSubmissionData.fromJson(
    Map<String, dynamic> json,
    int boardSize,
  ) {
    return PuzzleSubmissionData(
      id: (json['id'] as num?)?.toInt() ?? 0,
      authorName: json['author_name'] as String? ?? 'Гость',
      notes: json['notes'] as String? ?? '',
      isCorrect: json['is_correct'] as bool? ?? false,
      answerData: _extractCells(json['answer_data'], boardSize),
      createdAt: json['created_at'] == null
          ? null
          : DateTime.tryParse(json['created_at'] as String),
    );
  }
}

class PuzzleSavePayload {
  const PuzzleSavePayload({
    required this.title,
    required this.description,
    required this.boardSize,
    required this.boardData,
    required this.solutionData,
    required this.status,
    required this.difficulty,
    required this.isFeatured,
  });

  final String title;
  final String description;
  final int boardSize;
  final List<int> boardData;
  final List<int> solutionData;
  final String status;
  final int difficulty;
  final bool isFeatured;
}

class PuzzleSubmissionResult {
  const PuzzleSubmissionResult({required this.item, required this.isCorrect});

  final PuzzleSubmissionData item;
  final bool isCorrect;
}

class MishpolPuzzleApi {
  static Uri _uri(String path) => _mobileApiUri(path);

  static Future<List<PuzzleData>> fetchPuzzles() async {
    final response = await http.get(_uri('/puzzles'));
    if (response.statusCode != 200) {
      throw Exception('Не удалось загрузить головоломки');
    }
    final data =
        jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
    final items = data['items'] as List? ?? const [];
    return items
        .map(
          (item) => PuzzleData.fromJson(Map<String, dynamic>.from(item as Map)),
        )
        .toList();
  }

  static Future<PuzzleData> fetchPuzzle(int id) async {
    final response = await http.get(_uri('/puzzles/$id'));
    if (response.statusCode != 200) {
      throw Exception('Не удалось открыть головоломку');
    }
    final data =
        jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
    return PuzzleData.fromJson(Map<String, dynamic>.from(data['item'] as Map));
  }

  static Future<PuzzleData> savePuzzle(
    PuzzleSavePayload payload, {
    int? id,
  }) async {
    final body = jsonEncode({
      'title': payload.title,
      'description': payload.description,
      'board_size': payload.boardSize,
      'board_data': {'cells': payload.boardData},
      'solution_data': {'cells': payload.solutionData},
      'status': payload.status,
      'difficulty': payload.difficulty,
      'is_featured': payload.isFeatured,
    });

    final response = id == null
        ? await http.post(
            _uri('/puzzles'),
            headers: await AuthService.jsonHeaders(),
            body: body,
          )
        : await http.put(
            _uri('/puzzles/$id'),
            headers: await AuthService.jsonHeaders(),
            body: body,
          );

    if (response.statusCode != 200 && response.statusCode != 201) {
      throw Exception('Не удалось сохранить головоломку');
    }

    final data =
        jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
    return PuzzleData.fromJson(Map<String, dynamic>.from(data['item'] as Map));
  }

  static Future<List<PuzzleSubmissionData>> fetchSubmissions(
    PuzzleData puzzle,
  ) async {
    final response = await http.get(_uri('/puzzles/${puzzle.id}/submissions'));
    if (response.statusCode != 200) {
      throw Exception('Не удалось загрузить ответы');
    }
    final data =
        jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
    final items = data['items'] as List? ?? const [];
    return items
        .map(
          (item) => PuzzleSubmissionData.fromJson(
            Map<String, dynamic>.from(item as Map),
            puzzle.boardSize,
          ),
        )
        .toList();
  }

  static Future<PuzzleSubmissionResult> submitAnswer({
    required PuzzleData puzzle,
    required String authorName,
    required List<int> answerData,
    String notes = '',
  }) async {
    final response = await http.post(
      _uri('/puzzles/${puzzle.id}/submissions'),
      headers: await AuthService.jsonHeaders(),
      body: jsonEncode({
        'notes': notes,
        'answer_data': {'cells': answerData},
      }),
    );

    if (response.statusCode != 200 && response.statusCode != 201) {
      throw Exception('Не удалось отправить ответ');
    }

    final data =
        jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
    return PuzzleSubmissionResult(
      item: PuzzleSubmissionData.fromJson(
        Map<String, dynamic>.from(data['item'] as Map),
        puzzle.boardSize,
      ),
      isCorrect: data['is_correct'] as bool? ?? false,
    );
  }
}

class PuzzleStudioSection extends StatefulWidget {
  const PuzzleStudioSection({super.key, required this.filter});

  final _SectionLeftTab filter;

  @override
  State<PuzzleStudioSection> createState() => _PuzzleStudioSectionState();
}

class _PuzzleStudioSectionState extends State<PuzzleStudioSection> {
  bool _isLoading = true;
  String? _error;
  List<PuzzleData> _puzzles = const [];

  @override
  void initState() {
    super.initState();
    _loadPuzzles();
  }

  Future<void> _loadPuzzles() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final items = await MishpolPuzzleApi.fetchPuzzles();
      if (!mounted) return;
      setState(() {
        _puzzles = items;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _isLoading = false;
      });
    }
  }

  Future<void> _openEditor([PuzzleData? puzzle]) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => PuzzleEditorPage(initialPuzzle: puzzle),
      ),
    );
    if (changed == true) {
      await _loadPuzzles();
    }
  }

  Future<void> _openPuzzle(PuzzleData puzzle) async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => PuzzlePlayPage(initialPuzzle: puzzle)),
    );
    await _loadPuzzles();
  }

  Future<void> _openAnswers(PuzzleData puzzle) async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => PuzzleSubmissionsPage(puzzle: puzzle)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark
        ? const Color(0xFFE4EBFF)
        : const Color(0xFF223052);
    final mutedColor = isDark
        ? const Color(0xFFB4BFDF)
        : const Color(0xFF5A6A96);

    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_error != null) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              'Не удалось загрузить головоломки',
              style: TextStyle(
                color: textColor,
                fontSize: 20,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            Text(_error!, style: TextStyle(color: mutedColor)),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: _loadPuzzles,
              child: const Text('Повторить'),
            ),
          ],
        ),
      );
    }

    final visiblePuzzles = switch (widget.filter) {
      _SectionLeftTab.alarm =>
        _puzzles.where((puzzle) => puzzle.isFeatured).toList(),
      _SectionLeftTab.timer =>
        _puzzles.where((puzzle) => puzzle.submissionsCount > 0).toList(),
      _ => _puzzles,
    };
    final sectionTitle = switch (widget.filter) {
      _SectionLeftTab.alarm => 'Избранные',
      _SectionLeftTab.timer => 'С ответами',
      _ => 'Головоломки',
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final compact = constraints.maxWidth < 380;
            final title = Text(
              sectionTitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: textColor,
                fontSize: compact ? 24 : 30,
                fontWeight: FontWeight.w800,
              ),
            );
            final refreshButton = IconButton(
              onPressed: _loadPuzzles,
              icon: const Icon(Icons.refresh_rounded),
            );
            final addButton = FilledButton.icon(
              onPressed: () => _openEditor(),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Новая'),
            );

            if (compact) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(child: title),
                      refreshButton,
                    ],
                  ),
                  const SizedBox(height: 8),
                  addButton,
                ],
              );
            }

            return Row(
              children: [
                Expanded(child: title),
                refreshButton,
                const SizedBox(width: 6),
                addButton,
              ],
            );
          },
        ),
        const SizedBox(height: 8),
        Text(
          'Внутри приложения можно создать поле, задать правильный ответ, отправлять свои решения и смотреть чужие.',
          style: TextStyle(color: mutedColor, fontSize: 14),
        ),
        const SizedBox(height: 14),
        Expanded(
          child: visiblePuzzles.isEmpty
              ? Center(
                  child: Text(
                    widget.filter == _SectionLeftTab.clock
                        ? 'Пока нет ни одной головоломки. Создай первую.'
                        : 'В этом разделе пока ничего нет.',
                    style: TextStyle(color: mutedColor, fontSize: 18),
                  ),
                )
              : ListView.separated(
                  itemCount: visiblePuzzles.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 12),
                  itemBuilder: (context, index) {
                    final puzzle = visiblePuzzles[index];
                    return Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: isDark
                            ? const Color(0xFF2C3354)
                            : const Color(0xFFE9EDF8),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: isDark
                              ? const Color(0xFF46527D)
                              : const Color(0xFFC7D0EA),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  puzzle.title,
                                  style: TextStyle(
                                    color: textColor,
                                    fontSize: 22,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              if (puzzle.isFeatured)
                                const Icon(
                                  Icons.star_rounded,
                                  color: Colors.amber,
                                ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              _PuzzleChip(label: 'Статус: ${puzzle.status}'),
                              _PuzzleChip(
                                label:
                                    'Размер: ${puzzle.boardSize}×${puzzle.boardSize}',
                              ),
                              _PuzzleChip(
                                label: 'Сложность: ${puzzle.difficulty}',
                              ),
                              _PuzzleChip(
                                label: 'Ответов: ${puzzle.submissionsCount}',
                              ),
                            ],
                          ),
                          if (puzzle.description.isNotEmpty) ...[
                            const SizedBox(height: 10),
                            Text(
                              puzzle.description,
                              style: TextStyle(color: mutedColor, height: 1.35),
                            ),
                          ],
                          const SizedBox(height: 14),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              OutlinedButton.icon(
                                onPressed: () => _openEditor(puzzle),
                                icon: const Icon(Icons.edit_rounded),
                                label: const Text('Редактировать'),
                              ),
                              FilledButton.icon(
                                onPressed: () => _openPuzzle(puzzle),
                                icon: const Icon(Icons.brush_rounded),
                                label: const Text('Решать'),
                              ),
                              TextButton.icon(
                                onPressed: () => _openAnswers(puzzle),
                                icon: const Icon(Icons.people_alt_rounded),
                                label: const Text('Ответы'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class PuzzleEditorPage extends StatefulWidget {
  const PuzzleEditorPage({super.key, this.initialPuzzle});

  final PuzzleData? initialPuzzle;

  @override
  State<PuzzleEditorPage> createState() => _PuzzleEditorPageState();
}

class _PuzzleEditorPageState extends State<PuzzleEditorPage> {
  final _titleController = TextEditingController();
  final _descriptionController = TextEditingController();
  bool _isSaving = false;
  int _boardSize = 6;
  int _difficulty = 1;
  String _status = 'published';
  bool _isFeatured = false;
  late List<int> _templateCells;
  late List<int> _solutionCells;

  @override
  void initState() {
    super.initState();
    final puzzle = widget.initialPuzzle;
    if (puzzle != null) {
      _titleController.text = puzzle.title;
      _descriptionController.text = puzzle.description;
      _boardSize = puzzle.boardSize;
      _difficulty = puzzle.difficulty;
      _status = puzzle.status;
      _isFeatured = puzzle.isFeatured;
      _templateCells = List<int>.from(puzzle.boardData);
      _solutionCells = List<int>.from(
        puzzle.solutionData.isEmpty
            ? _blankCells(puzzle.boardSize)
            : puzzle.solutionData,
      );
    } else {
      _templateCells = _blankCells(_boardSize);
      _solutionCells = _blankCells(_boardSize);
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  void _resizeBoard(int size) {
    setState(() {
      _boardSize = size;
      _templateCells = _blankCells(size);
      _solutionCells = _blankCells(size);
    });
  }

  Future<void> _save() async {
    if (_titleController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Добавь название головоломки')),
      );
      return;
    }

    setState(() => _isSaving = true);
    try {
      await MishpolPuzzleApi.savePuzzle(
        PuzzleSavePayload(
          title: _titleController.text.trim(),
          description: _descriptionController.text.trim(),
          boardSize: _boardSize,
          boardData: _templateCells,
          solutionData: _solutionCells,
          status: _status,
          difficulty: _difficulty,
          isFeatured: _isFeatured,
        ),
        id: widget.initialPuzzle?.id,
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Ошибка сохранения: $e')));
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final panel = isDark ? const Color(0xFF2C3354) : const Color(0xFFE9EDF8);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.initialPuzzle == null
              ? 'Новая головоломка'
              : 'Редактировать головоломку',
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextField(
              controller: _titleController,
              decoration: const InputDecoration(labelText: 'Название'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _descriptionController,
              maxLines: 3,
              decoration: const InputDecoration(labelText: 'Описание'),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<int>(
                    value: _boardSize,
                    decoration: const InputDecoration(labelText: 'Размер поля'),
                    items: const [4, 5, 6, 8, 10, 12]
                        .map(
                          (size) => DropdownMenuItem(
                            value: size,
                            child: Text('$size × $size'),
                          ),
                        )
                        .toList(),
                    onChanged: (value) {
                      if (value != null) _resizeBoard(value);
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: DropdownButtonFormField<int>(
                    value: _difficulty,
                    decoration: const InputDecoration(labelText: 'Сложность'),
                    items: const [1, 2, 3, 4, 5]
                        .map(
                          (value) => DropdownMenuItem(
                            value: value,
                            child: Text('$value'),
                          ),
                        )
                        .toList(),
                    onChanged: (value) =>
                        setState(() => _difficulty = value ?? 1),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    value: _status,
                    decoration: const InputDecoration(labelText: 'Статус'),
                    items: const [
                      DropdownMenuItem(
                        value: 'published',
                        child: Text('Опубликована'),
                      ),
                      DropdownMenuItem(value: 'draft', child: Text('Черновик')),
                      DropdownMenuItem(value: 'archived', child: Text('Архив')),
                    ],
                    onChanged: (value) =>
                        setState(() => _status = value ?? 'published'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('На главной'),
                    value: _isFeatured,
                    onChanged: (value) => setState(() => _isFeatured = value),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: panel,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Шаблон поля',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: () => setState(
                          () => _templateCells = _blankCells(_boardSize),
                        ),
                        child: const Text('Очистить'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  PuzzleBoardEditor(
                    boardSize: _boardSize,
                    cells: _templateCells,
                    onChanged: (cells) =>
                        setState(() => _templateCells = cells),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: panel,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Правильный ответ',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: () => setState(
                          () => _solutionCells = _blankCells(_boardSize),
                        ),
                        child: const Text('Очистить'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  PuzzleBoardEditor(
                    boardSize: _boardSize,
                    cells: _solutionCells,
                    onChanged: (cells) =>
                        setState(() => _solutionCells = cells),
                    activeColor: const Color(0xFF3E8E65),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: _isSaving ? null : _save,
              icon: _isSaving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.save_rounded),
              label: Text(_isSaving ? 'Сохраняем...' : 'Сохранить головоломку'),
            ),
          ],
        ),
      ),
    );
  }
}

class PuzzlePlayPage extends StatefulWidget {
  const PuzzlePlayPage({super.key, required this.initialPuzzle});

  final PuzzleData initialPuzzle;

  @override
  State<PuzzlePlayPage> createState() => _PuzzlePlayPageState();
}

class _PuzzlePlayPageState extends State<PuzzlePlayPage> {
  final _notesController = TextEditingController();
  bool _isLoading = true;
  bool _isSubmitting = false;
  PuzzleData? _puzzle;
  List<int> _answerCells = const [];

  @override
  void initState() {
    super.initState();
    _loadPuzzle();
  }

  @override
  void dispose() {
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _loadPuzzle() async {
    try {
      final puzzle = await MishpolPuzzleApi.fetchPuzzle(
        widget.initialPuzzle.id,
      );
      if (!mounted) return;
      setState(() {
        _puzzle = puzzle;
        _answerCells = _blankCells(puzzle.boardSize);
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Ошибка загрузки: $e')));
      Navigator.of(context).pop();
    }
  }

  Future<void> _submit() async {
    final puzzle = _puzzle;
    if (puzzle == null) return;

    setState(() => _isSubmitting = true);
    try {
      final result = await MishpolPuzzleApi.submitAnswer(
        puzzle: puzzle,
        authorName: currentUserNotifier.value?.name ?? 'Гость',
        answerData: _answerCells,
        notes: _notesController.text.trim(),
      );
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(result.isCorrect ? 'Отлично!' : 'Ответ сохранён'),
          content: Text(
            result.isCorrect
                ? 'Это правильный ответ. Решение сохранено на сервере.'
                : 'Ответ сохранён. Его можно сравнить с другими в разделе ответов.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Понятно'),
            ),
          ],
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Ошибка отправки: $e')));
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading || _puzzle == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final puzzle = _puzzle!;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final panel = isDark ? const Color(0xFF2C3354) : const Color(0xFFE9EDF8);

    return Scaffold(
      appBar: AppBar(
        title: Text(puzzle.title, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => PuzzleSubmissionsPage(puzzle: puzzle),
                ),
              );
            },
            icon: const Icon(Icons.people_alt_rounded),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (puzzle.description.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  puzzle.description,
                  style: const TextStyle(fontSize: 16, height: 1.35),
                ),
              ),
            if (puzzle.hasTemplate) ...[
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: panel,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Шаблон / образец',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 8),
                    PuzzleBoardEditor(
                      boardSize: puzzle.boardSize,
                      cells: puzzle.boardData,
                      readOnly: true,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
            ],
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: panel,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      const Text(
                        'Нарисуй свой ответ',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      TextButton(
                        onPressed: () => setState(
                          () => _answerCells = _blankCells(puzzle.boardSize),
                        ),
                        child: const Text('Очистить'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  PuzzleBoardEditor(
                    boardSize: puzzle.boardSize,
                    cells: _answerCells,
                    onChanged: (cells) => setState(() => _answerCells = cells),
                    activeColor: const Color(0xFF6E5AE6),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            ValueListenableBuilder<AppUser?>(
              valueListenable: currentUserNotifier,
              builder: (context, user, _) => Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Theme.of(context).brightness == Brightness.dark
                      ? const Color(0xFF2C3354)
                      : const Color(0xFFE9EDF8),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.person_rounded),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        user == null
                            ? 'Неизвестный пользователь'
                            : '${user.name} · ${user.email}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _notesController,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Комментарий (необязательно)',
              ),
            ),
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: _isSubmitting ? null : _submit,
              icon: _isSubmitting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.cloud_upload_rounded),
              label: Text(_isSubmitting ? 'Сохраняем...' : 'Сохранить ответ'),
            ),
          ],
        ),
      ),
    );
  }
}

class PuzzleSubmissionsPage extends StatefulWidget {
  const PuzzleSubmissionsPage({super.key, required this.puzzle});

  final PuzzleData puzzle;

  @override
  State<PuzzleSubmissionsPage> createState() => _PuzzleSubmissionsPageState();
}

class _PuzzleSubmissionsPageState extends State<PuzzleSubmissionsPage> {
  bool _isLoading = true;
  String? _error;
  List<PuzzleSubmissionData> _items = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final items = await MishpolPuzzleApi.fetchSubmissions(widget.puzzle);
      if (!mounted) return;
      setState(() {
        _items = items;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final panel = isDark ? const Color(0xFF2C3354) : const Color(0xFFE9EDF8);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          'Ответы: ${widget.puzzle.title}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      body: SafeArea(
        child: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
            ? Center(child: Text('Ошибка: $_error'))
            : _items.isEmpty
            ? const Center(child: Text('Пока никто не отправил решение'))
            : ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: _items.length,
                separatorBuilder: (_, __) => const SizedBox(height: 12),
                itemBuilder: (context, index) {
                  final item = _items[index];
                  return Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: panel,
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                item.authorName,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: item.isCorrect
                                    ? const Color(0xFF3E8E65)
                                    : const Color(0xFF7B89B7),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                item.isCorrect ? 'Верно' : 'Сохранено',
                                style: const TextStyle(color: Colors.white),
                              ),
                            ),
                          ],
                        ),
                        if (item.createdAt != null) ...[
                          const SizedBox(height: 4),
                          Text(_formatSubmissionDate(item.createdAt!)),
                        ],
                        if (item.notes.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Text(item.notes),
                        ],
                        const SizedBox(height: 12),
                        PuzzleBoardEditor(
                          boardSize: widget.puzzle.boardSize,
                          cells: item.answerData,
                          readOnly: true,
                          activeColor: item.isCorrect
                              ? const Color(0xFF3E8E65)
                              : const Color(0xFF6E5AE6),
                        ),
                      ],
                    ),
                  );
                },
              ),
      ),
    );
  }
}

class PuzzleBoardEditor extends StatelessWidget {
  const PuzzleBoardEditor({
    super.key,
    required this.boardSize,
    required this.cells,
    this.onChanged,
    this.readOnly = false,
    this.activeColor = const Color(0xFF38426A),
  });

  final int boardSize;
  final List<int> cells;
  final ValueChanged<List<int>>? onChanged;
  final bool readOnly;
  final Color activeColor;

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 1,
      child: GridView.builder(
        physics: const NeverScrollableScrollPhysics(),
        itemCount: boardSize * boardSize,
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: boardSize,
          mainAxisSpacing: 2,
          crossAxisSpacing: 2,
        ),
        itemBuilder: (context, index) {
          final isActive = index < cells.length && cells[index] == 1;
          return GestureDetector(
            onTap: readOnly || onChanged == null
                ? null
                : () {
                    final next = List<int>.from(cells);
                    next[index] = isActive ? 0 : 1;
                    onChanged!(next);
                  },
            child: Container(
              decoration: BoxDecoration(
                color: isActive ? activeColor : const Color(0xFFF6F7FB),
                borderRadius: BorderRadius.circular(4),
                border: Border.all(color: const Color(0xFFB7C2DE)),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _PuzzleChip extends StatelessWidget {
  const _PuzzleChip({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Theme.of(context).brightness == Brightness.dark
            ? const Color(0xFF3A446D)
            : const Color(0xFFD7DEF1),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
      ),
    );
  }
}

List<int> _extractCells(dynamic raw, int boardSize) {
  final total = boardSize * boardSize;
  List<dynamic> source = const [];
  if (raw is Map && raw['cells'] is List) {
    source = raw['cells'] as List<dynamic>;
  } else if (raw is List) {
    source = raw;
  }

  final cells = source
      .map((value) => ((value as num?)?.toInt() ?? 0) > 0 ? 1 : 0)
      .take(total)
      .toList();
  if (cells.length < total) {
    cells.addAll(List.filled(total - cells.length, 0));
  }
  return cells;
}

List<int> _blankCells(int boardSize) =>
    List<int>.filled(boardSize * boardSize, 0);

String _formatSubmissionDate(DateTime value) {
  final local = value.toLocal();
  final hh = local.hour.toString().padLeft(2, '0');
  final mm = local.minute.toString().padLeft(2, '0');
  final dd = local.day.toString().padLeft(2, '0');
  final mo = local.month.toString().padLeft(2, '0');
  return '$dd.$mo.${local.year} $hh:$mm';
}

Color _parseHexColor(String value) {
  final normalized = value.replaceFirst('#', '');
  final hex = normalized.length == 6 ? 'FF$normalized' : normalized;
  return Color(int.parse(hex, radix: 16));
}
