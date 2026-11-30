import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'location_picker.dart';

abstract final class _Colors {
  static const background = Color(0xfff8f5ee);
  static const surface = Color(0xfffffdf8);
  static const forest = Color(0xff214d41);
  static const text = Color(0xff20352e);
  static const muted = Color(0xff596e65);
  static const outline = Color(0xffe8e6da);
}

ThemeData _conceptTheme() => ThemeData(
  colorScheme: ColorScheme.fromSeed(seedColor: _Colors.forest).copyWith(
    primary: _Colors.forest,
    onPrimary: Colors.white,
    surface: _Colors.surface,
    onSurface: _Colors.text,
  ),
  scaffoldBackgroundColor: _Colors.background,
  navigationBarTheme: const NavigationBarThemeData(
    backgroundColor: _Colors.surface,
    indicatorColor: Color(0xffdcebe1),
  ),
  useMaterial3: true,
  splashFactory: InkRipple.splashFactory,
);

/// 명시적으로 켠 디버그 빌드에서만 기존 앱과 시안을 선택한다.
class UxComparisonScreen extends StatelessWidget {
  const UxComparisonScreen({required this.existing, super.key});
  final Widget existing;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('화면 비교')),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Text(
              '두 가지 흐름을 비교해 보세요',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 12),
            const Text(
              '기존 앱과 새 시안은 별도 데이터를 사용합니다. 새 시안의 자동 감지와 알림은 아직 동작하지 않습니다.',
            ),
            const SizedBox(height: 28),
            FilledButton.icon(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const MorningConceptScreen(),
                ),
              ),
              icon: const Icon(Icons.auto_awesome_outlined),
              label: const Text('새 UX 시안 보기'),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () =>
                  Navigator.of(context)
                      .push(MaterialPageRoute<void>(builder: (_) => existing)),
              icon: const Icon(Icons.phone_android_outlined),
              label: const Text('기존 앱 보기'),
            ),
          ],
        ),
      ),
    ),
  );
}

class _Place {
  _Place(this.id, this.name, this.location, {this.latitude, this.longitude});
  final int id;
  final String name;
  final String location;
  final double? latitude;
  final double? longitude;
}

class _Routine {
  _Routine(
    this.id,
    this.name,
    this.origin,
    this.destination,
    this.deadline,
    this.days, {
    this.wake,
  });
  final int id;
  final String name;
  final int origin;
  final int destination;
  final TimeOfDay deadline;
  final Set<int> days;
  final TimeOfDay? wake;
}

class _Trip {
  const _Trip(
    this.routineId,
    this.origin,
    this.destination,
    this.name,
    this.departure,
    this.arrival, {
    this.wake,
    this.excluded = false,
  });

  factory _Trip.fromJson(Map<String, dynamic> data) => _Trip(
    data['routineId'] as int,
    data['origin'] as int,
    data['destination'] as int,
    data['name'] as String,
    DateTime.fromMillisecondsSinceEpoch(data['departure'] as int),
    data['arrival'] == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(data['arrival'] as int),
    excluded: data['excluded'] == true,
    wake: data['wake'] == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(data['wake'] as int),
  );

  final int routineId;
  final int origin;
  final int destination;
  final String name;
  final DateTime departure;
  final DateTime? arrival;
  final DateTime? wake;
  final bool excluded;

  Map<String, Object?> toJson() => {
    'routineId': routineId,
    'origin': origin,
    'destination': destination,
    'name': name,
    'departure': departure.millisecondsSinceEpoch,
    'arrival': arrival?.millisecondsSinceEpoch,
    'wake': wake?.millisecondsSinceEpoch,
    'excluded': excluded,
  };
}

class _MockRecord {
  const _MockRecord(
    this.routine,
    this.sleep,
    this.wake,
    this.departure,
    this.arrival,
  );
  final _Routine routine;
  final DateTime sleep;
  final DateTime wake;
  final DateTime departure;
  final DateTime arrival;
}

const _days = ['월', '화', '수', '목', '금', '토', '일'];
String _dayText(Set<int> days) => [
  for (var i = 1; i <= 7; i++)
    if (days.contains(i)) _days[i - 1],
].join(' · ');

/// 앱 제품 저장소와 분리된 UX 시안이다.
class MorningConceptScreen extends StatefulWidget {
  const MorningConceptScreen({
    super.key,
    this.now,
    this.persist = true,
    this.existing,
    this.developerOptions = false,
  });
  final DateTime? now;
  final bool persist;
  final Widget? existing;
  final bool developerOptions;
  @override
  State<MorningConceptScreen> createState() => _MorningConceptScreenState();
}

class _MorningConceptScreenState extends State<MorningConceptScreen>
    with WidgetsBindingObserver {
  static const _tripPreference = 'ux_trip_records_v1';
  List<_Trip> _trips = [];
  List<_Trip> _mockTrips = [];
  List<_Trip> get _visibleTrips => _mockActive ? _mockTrips : _trips;
  bool _tripSaving = false;
  final _places = <_Place>[];
  final _routines = <_Routine>[];
  int _nextId = 0;
  int _tab = 0;
  bool _started = false;
  bool _loading = true;
  bool _saving = false;
  String? _storageError;
  Timer? _clockTimer;
  bool _mockActive = false;
  String? _recordMonth;
  String _mockTodayStatus = 'pending';
  List<_Place>? _originalPlaces;
  List<_Routine>? _originalRoutines;
  int? _originalNextId;
  late final Future<SharedPreferences> _preferences =
      SharedPreferences.getInstance();

  static const _platform = MethodChannel('morning_routine/platform');
  static const _sleepGoalPreference = 'ux_sleep_goal_minutes';
  int _sleepGoalMinutes = 480;
  static const _bedtimeLeadPreference = 'ux_bedtime_lead_minutes';
  int _bedtimeLeadMinutes = 60;
  static const _summaryPreference = 'ux_routine_summary_enabled';
  bool _summaryEnabled = false;
  static const _wakeAlarmPreference = 'ux_wake_alarm_enabled';
  bool _wakeAlarmEnabled = false;
  String? _wakeAlarmStatus;
  bool _summaryReady = false;
  DateTime? _confirmedHomeWake;

  Future<void> _simulateBedtimeSleep() async {
    var applied = false;
    try {
      applied =
          await _platform.invokeMethod<bool>('simulateBedtimeSleep') == true;
    } on PlatformException {
      // A device error is reported with the same retry guidance below.
    } on MissingPluginException {
      // This action requires a rebuilt Android app.
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(applied ? '취침 감지 이벤트를 적용했어요.' : '활성 취침 알림을 먼저 띄워 주세요.'),
      ),
    );
  }

  Future<void> _importDepartureConfirmations() async {
    if (_mockActive || _tripSaving) return;
    _tripSaving = true;
    try {
      final raw = await _platform.invokeMethod<String>(
        'pendingDepartureConfirmations',
      );
      final pending = (jsonDecode(raw ?? '[]') as List)
          .cast<Map<String, dynamic>>();
      if (pending.isEmpty || !mounted) return;
      final trips = [..._trips];
      final acknowledged = <int>[];
      for (final entry in pending) {
        final timestamp = entry['at'] as int;
        final at = DateTime.fromMillisecondsSinceEpoch(timestamp);
        final id = entry['id'] as int;
        if (!trips.any(
          (trip) =>
              trip.routineId == id && DateUtils.isSameDay(trip.departure, at),
        )) {
          if (trips.any((trip) => trip.arrival == null)) continue;
          final wakeMinute = entry['wakeMinute'] as int;
          final wake = wakeMinute < 0
              ? null
              : TimeOfDay(hour: wakeMinute ~/ 60, minute: wakeMinute % 60);
          final route = _Routine(
            id,
            entry['name'] as String,
            entry['origin'] as int,
            entry['destination'] as int,
            const TimeOfDay(hour: 0, minute: 0),
            {},
            wake: wake,
          );
          final confirmed = await _confirmedWake(route, at);
          trips.add(
            _Trip(
              id,
              route.origin,
              route.destination,
              route.name,
              at,
              null,
              wake: confirmed,
            ),
          );
        }
        acknowledged.add(timestamp);
      }
      if (!mounted || acknowledged.isEmpty) return;
      if (!await (await _preferences).setString(
        _tripPreference,
        jsonEncode(trips.map((trip) => trip.toJson()).toList()),
      )) {
        return;
      }
      if (mounted) setState(() => _trips = trips);
      await _platform.invokeMethod<void>(
        'acknowledgeDepartureConfirmations',
        acknowledged,
      );
    } finally {
      if (mounted) setState(() => _tripSaving = false);
    }
  }

  Future<void> _syncRoutineSummary({bool readLaunch = false}) async {
    if (!_summaryReady || !Platform.isAndroid) return;
    try {
      if (readLaunch &&
          await _platform.invokeMethod<bool>('takeRoutineSummaryLaunch') ==
              true &&
          mounted) {
        setState(() => _tab = 0);
      }
      if (readLaunch) await _importDepartureConfirmations();
      final realRoutines = _mockActive ? _originalRoutines! : _routines;
      final localNow = DateTime.now();
      final todayRoutine = realRoutines
          .where((route) => route.days.contains(localNow.weekday))
          .firstOrNull;
      final todayWake = todayRoutine?.wake;
      final planned = todayWake == null
          ? null
          : DateTime(
              localNow.year,
              localNow.month,
              localNow.day,
              todayWake.hour,
              todayWake.minute,
            );
      final confirmed = planned == null
          ? null
          : await _platform.invokeMethod<int>('takeWakeConfirmationTime', {
              'wakeAt': planned.millisecondsSinceEpoch,
            });
      final confirmedWake = confirmed == null ? null : planned;
      if (mounted && _confirmedHomeWake != confirmedWake) {
        setState(() => _confirmedHomeWake = confirmedWake);
      }
      final wakeRoutes = [
        for (final route in realRoutines)
          if (route.wake case final wake? when route.days.isNotEmpty)
            {
              'name': route.name,
              'days': route.days.toList()..sort(),
              'hour': wake.hour,
              'minute': wake.minute,
            },
      ];
      try {
        final status = await _platform.invokeMethod<String>(
          'configureRoutineWakeAlarm',
          jsonEncode({'enabled': _wakeAlarmEnabled, 'routes': wakeRoutes}),
        );
        if (mounted && _wakeAlarmStatus != status) {
          setState(() => _wakeAlarmStatus = status);
        }
      } on PlatformException {
        if (mounted) setState(() => _wakeAlarmStatus = 'error');
      } on MissingPluginException {
        // The Android side can be older during development.
      }
      await _platform.invokeMethod<void>(
        'configureBedtimeReminders',
        jsonEncode({
          'enabled': _summaryEnabled,
          'goalMinutes': _sleepGoalMinutes,
          'leadMinutes': _bedtimeLeadMinutes,
          'routes': wakeRoutes,
        }),
      );
      final realPlaces = _mockActive ? _originalPlaces! : _places;
      final departureRoutes = <Map<String, Object>>[];
      for (final route in realRoutines.where(
        (route) => route.days.isNotEmpty,
      )) {
        final travelMinutes = _typicalTripMinutes(route, useMock: false);

        final destination = realPlaces
            .where((place) => place.id == route.destination)
            .firstOrNull;
        if (destination == null) continue;
        departureRoutes.add({
          'days': route.days.toList()..sort(),
          'hour': route.deadline.hour,
          'minute': route.deadline.minute,
          'travelMinutes': ?travelMinutes,
          if (route.wake case final wake?)
            'wakeMinute': wake.hour * 60 + wake.minute,
          'destination': destination.name,
          'id': route.id,
          'name': route.name,
          'origin': route.origin,
          'destinationId': route.destination,
        });
      }
      final today = DateUtils.dateOnly(DateTime.now());
      await _platform.invokeMethod<void>(
        'configureDepartureReminder',
        jsonEncode({
          'enabled': _summaryEnabled,
          'routes': departureRoutes,
          'departed': [
            if (_trips.any(
              (trip) => DateUtils.isSameDay(trip.departure, today),
            ))
              '${today.year}-${today.month}-${today.day}',
          ],
        }),
      );
      final now = DateTime.now();
      final (routine, day) = _homeRoutine(now, useMock: false);
      if (!_summaryEnabled || routine == null) {
        await _platform.invokeMethod<void>('clearRoutineSummary');
        return;
      }
      String time(TimeOfDay value) =>
          '${value.hour.toString().padLeft(2, '0')}:${value.minute.toString().padLeft(2, '0')}';
      final places = _mockActive ? _originalPlaces! : _places;
      final destination = places
          .where((place) => place.id == routine.destination)
          .firstOrNull;
      final wake = routine.wake;
      await _platform.invokeMethod<void>('showRoutineSummary', {
        'title': routine.name,
        'body':
            '${day.month}/${day.day} · ${destination?.name ?? "도착지"} '
            '${time(routine.deadline)}까지${wake == null ? "" : " · 기상 ${time(wake)}"}',
        'expiresAt': DateTime(
          day.year,
          day.month,
          day.day + 1,
        ).millisecondsSinceEpoch,
      });
    } on PlatformException {
      // The home card remains available if the system cannot post the summary.
    } on MissingPluginException {
      // This host does not provide Android notifications.
    }
  }

  Future<void> _setRoutineSummary(bool enabled) async {
    try {
      if (!await (await _preferences).setBool(_summaryPreference, enabled) ||
          !mounted) {
        return;
      }
      setState(() => _summaryEnabled = enabled);
      if (enabled && Platform.isAndroid) {
        await _platform.invokeMethod<void>('requestNotificationPermission');
      }
      await _syncRoutineSummary();
    } on PlatformException {
      // The switch can be changed again after resolving the platform issue.
    } on MissingPluginException {
      // This host does not provide Android notifications.
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.now == null) {
      _clockTimer = Timer.periodic(const Duration(minutes: 1), (_) {
        if (mounted) setState(() {});
      });
    }
    _load();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      setState(() {});
      unawaited(_syncRoutineSummary(readLaunch: true));
    } else if (state == AppLifecycleState.paused) {
      unawaited(_syncRoutineSummary());
    }
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    unawaited(_locationUpdates?.cancel());
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _load() async {
    try {
      if (widget.persist) {
        final trips = (await _preferences).getString(_tripPreference);
        if (trips != null) {
          _trips = (jsonDecode(trips) as List)
              .map((value) => _Trip.fromJson(value as Map<String, dynamic>))
              .toList();
        }
        _wakeAlarmEnabled =
            (await _preferences).getBool(_wakeAlarmPreference) ?? false;
        _bedtimeLeadMinutes =
            (await _preferences).getInt(_bedtimeLeadPreference) ?? 60;
        _sleepGoalMinutes =
            (await _preferences).getInt(_sleepGoalPreference) ?? 480;
      }
      final raw = widget.persist
          ? (await _preferences).getString('ux_location_draft_v1')
          : null;
      if (raw != null) {
        final data = jsonDecode(raw) as Map<String, dynamic>;
        final places = (data['places'] as List)
            .map(
              (e) => _Place(
                e['id'] as int,
                e['name'] as String,
                e['location'] as String,
                latitude: (e['lat'] as num?)?.toDouble(),
                longitude: (e['lng'] as num?)?.toDouble(),
              ),
            )
            .toList();
        final routines = (data['routines'] as List)
            .map(
              (e) => _Routine(
                e['id'] as int,
                e['name'] as String,
                e['origin'] as int,
                e['destination'] as int,
                TimeOfDay(hour: e['hour'] as int, minute: e['minute'] as int),
                (e['days'] as List).cast<int>().toSet(),
                wake: e['wakeHour'] == null
                    ? null
                    : TimeOfDay(
                        hour: e['wakeHour'] as int,
                        minute: e['wakeMinute'] as int,
                      ),
              ),
            )
            .toList();
        _places.addAll(places);
        _routines.addAll(routines);
        _nextId = data['nextId'] as int;
        _started = true;
      }
    } catch (_) {
      _storageError = '저장된 시안 데이터를 불러오지 못했어요. 다시 실행해 주세요.';
    }
    if (!mounted) return;
    if (widget.persist && Platform.isAndroid) {
      _summaryEnabled =
          (await _preferences).getBool(_summaryPreference) ?? false;
      _summaryReady = true;
    }
    if (!mounted) return;
    setState(() => _loading = false);
    unawaited(_syncRoutineSummary(readLaunch: true));
  }

  Future<bool> _save(List<_Place> places, List<_Routine> routines) async {
    if (!widget.persist || _mockActive) return true;
    if (_saving) return false;
    _saving = true;
    try {
      final saved = await (await _preferences).setString(
        'ux_location_draft_v1',
        jsonEncode({
          'nextId': _nextId,
          'places': [
            for (final p in places)
              {
                'id': p.id,
                'name': p.name,
                'location': p.location,
                'lat': p.latitude,
                'lng': p.longitude,
              },
          ],
          'routines': [
            for (final r in routines)
              {
                'id': r.id,
                'name': r.name,
                'origin': r.origin,
                'destination': r.destination,
                'hour': r.deadline.hour,
                'minute': r.deadline.minute,
                'days': r.days.toList(),
                'wakeHour': r.wake?.hour,
                'wakeMinute': r.wake?.minute,
              },
          ],
        }),
      );
      if (!saved) throw StateError('저장 실패');
      return true;
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('저장하지 못했어요. 다시 시도해 주세요.')));
      }
      return false;
    } finally {
      _saving = false;
    }
  }

  String _placeName(int id) =>
      _places.where((p) => p.id == id).firstOrNull?.name ?? '알 수 없는 장소';

  Future<void> _placeEditor([_Place? existing]) async {
    final result = await Navigator.of(context).push<_Place>(
      MaterialPageRoute(
        builder: (_) => Theme(
          data: _conceptTheme(),
          child: _PlaceEditor(
            existing: existing,
            id: existing?.id ?? _nextId++,
          ),
        ),
      ),
    );
    if (result == null || !mounted) return;
    final updated = [..._places];
    final found = updated.indexWhere((p) => p.id == result.id);
    if (found < 0) {
      updated.add(result);
    } else {
      updated[found] = result;
    }
    if (!await _save(updated, _routines) || !mounted) return;
    setState(() {
      final index = _places.indexWhere((p) => p.id == result.id);
      if (index < 0) {
        _places.add(result);
      } else {
        _places[index] = result;
      }
    });
    unawaited(_syncRoutineSummary());
  }

  List<int> _recentPlaceIds() {
    final visits = [
      for (final trip in _visibleTrips) (trip.origin, trip.departure),
      for (final trip in _visibleTrips)
        if (trip.arrival case final arrival?) (trip.destination, arrival),
      if (_mockActive)
        for (final record in _mockRecords()) ...[
          (record.routine.origin, record.departure),
          (record.routine.destination, record.arrival),
        ],
    ]..sort((a, b) => b.$2.compareTo(a.$2));
    return visits.map((visit) => visit.$1).toSet().take(5).toList();
  }

  Future<void> _routineEditor({
    _Routine? existing,
    bool schedule = false,
  }) async {
    final result = await Navigator.of(context).push<_Routine>(
      MaterialPageRoute(
        builder: (_) => Theme(
          data: _conceptTheme(),
          child: _RoutineEditor(
            existing: existing,
            schedule: schedule,
            id: existing?.id ?? _nextId++,
            places: _places,
            routines: _routines,
            addPlace: _placeEditor,
            recentPlaceIds: _recentPlaceIds(),
          ),
        ),
      ),
    );
    if (result == null || !mounted) return;
    final updated = [..._routines];
    final found = updated.indexWhere((r) => r.id == result.id);
    if (found < 0) {
      updated.add(result);
    } else {
      updated[found] = result;
    }
    if (!await _save(_places, updated) || !mounted) return;
    setState(() {
      final index = _routines.indexWhere((r) => r.id == result.id);
      if (index < 0) {
        _routines.add(result);
      } else {
        _routines[index] = result;
      }
      _tab = 2;
    });
    unawaited(_syncRoutineSummary());
  }

  Widget _card(String title, List<Widget> children, {Widget? action}) =>
      Container(
        margin: const EdgeInsets.only(bottom: 16),
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: _Colors.surface,
          border: Border.all(color: _Colors.outline),
          borderRadius: BorderRadius.circular(22),
        ),
        child: Material(
          color: Colors.transparent,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 17,
                      ),
                    ),
                  ),
                  ?action,
                ],
              ),
              const SizedBox(height: 12),
              ...children,
            ],
          ),
        ),
      );

  Widget _intro() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const SizedBox(height: 24),
      const Text(
        '나의 아침을\n가볍게 준비해요',
        style: TextStyle(
          fontSize: 30,
          fontWeight: FontWeight.w800,
          height: 1.25,
        ),
      ),
      const SizedBox(height: 14),
      const Text(
        '자주 가는 장소와 아침 루틴을 한 번 정해두면, 요일에 맞는 흐름을 살펴볼 수 있어요.',
        style: TextStyle(color: _Colors.muted, height: 1.6),
      ),
      const SizedBox(height: 32),
      _card('시작하기 전에', const [
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(Icons.place_outlined),
          title: Text('자주 사용하는 장소 추가'),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(Icons.route_outlined),
          title: Text('장소를 조합해 아침 루틴 만들기'),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(Icons.calendar_month_outlined),
          title: Text('루틴을 적용할 요일 선택'),
        ),
      ]),
      const SizedBox(height: 8),
      FilledButton(
        onPressed: () => setState(() {
          _started = true;
          _tab = 2;
        }),
        child: const Text('시작하기'),
      ),
    ],
  );

  _Routine? _routineOn(DateTime day) =>
      _routines.where((r) => r.days.contains(day.weekday)).firstOrNull;

  Future<void> _chooseWake(_Routine routine) async {
    final selected = await showTimePicker(
      context: context,
      initialTime: routine.wake ?? const TimeOfDay(hour: 7, minute: 0),
      builder: (_, child) => Theme(data: _conceptTheme(), child: child!),
    );
    if (selected == null || !mounted) return;
    final updated = [
      for (final r in _routines)
        if (r.id == routine.id)
          _Routine(
            r.id,
            r.name,
            r.origin,
            r.destination,
            r.deadline,
            r.days,
            wake: selected,
          )
        else
          r,
    ];
    if (!await _save(_places, updated) || !mounted) return;
    setState(() {
      _routines
        ..clear()
        ..addAll(updated);
    });
    unawaited(_syncRoutineSummary());
  }

  static const _mockLimit = 20;
  int _mockPlaceCount = 4;
  int _mockRoutineCount = 3;

  bool _comparisonActive = false;
  int? _demoStage;
  bool _demoAdvancing = false;
  DateTime? _scenarioStart;
  Stopwatch? _scenarioClock;

  DateTime get _now =>
      _scenarioStart?.add(_scenarioClock!.elapsed) ??
      widget.now ??
      DateTime.now();

  void _mockExample({
    bool rest = false,
    bool tripScenario = false,
    bool evening = false,
    bool guided = false,
  }) {
    if (!_mockActive) {
      _originalPlaces = [..._places];
      _originalRoutines = [..._routines];
      _originalNextId = _nextId;
    }
    // Only the mock UI uses this clock; Android scheduling uses device time.
    _scenarioStart = tripScenario
        ? (evening ? DateTime(2026, 11, 8, 22) : DateTime(2026, 11, 9, 8))
        : null;
    _scenarioClock = tripScenario ? (Stopwatch()..start()) : null;
    final now = _now;
    final later = DateTime(now.year, now.month, now.day + 2);
    setState(() {
      _mockActive = true;
      _demoStage = guided ? 0 : null;
      _comparisonActive = false;
      _observedOrigin = null;
      _mockTrips = [];
      _recordMonth = null;
      _mockTodayStatus = 'pending';
      final places = <_Place>[
        _Place(0, '집', '예시 위치', latitude: 37.5, longitude: 127),
        _Place(1, '학교', '예시 위치', latitude: 37.6, longitude: 127.1),
        _Place(2, '실습실', '예시 위치', latitude: 37.59, longitude: 127.08),
        _Place(3, '카페', '예시 위치', latitude: 37.57, longitude: 127.03),
        for (var i = 0; i < 16; i++)
          _Place(
            i + 4,
            const [
              '도서관',
              '학생회관',
              '체육관',
              '기숙사',
              '스터디룸',
              '연구실',
              '미술관',
              '서점',
              '시청',
              '공연장',
              '수영장',
              '공방',
              '지하철역',
              '버스터미널',
              '공원',
              '봉사센터',
            ][i],
            '예시 위치',
            latitude: 37.51 + i * 0.004,
            longitude: 127.01 + i * 0.005,
          ),
      ].take(tripScenario ? 4 : _mockPlaceCount).toList();
      final routines = <_Routine>[
        _Routine(
          20,
          '오전 강의',
          0,
          1,
          const TimeOfDay(hour: 9, minute: 0),
          rest ? {later.weekday} : {1, 3, 5},
          wake: const TimeOfDay(hour: 7, minute: 0),
        ),
        _Routine(
          21,
          '전공 실습',
          0,
          2,
          const TimeOfDay(hour: 10, minute: 0),
          rest ? {DateTime(now.year, now.month, now.day + 3).weekday} : {2, 4},
          wake: const TimeOfDay(hour: 7, minute: 0),
        ),
        _Routine(
          22,
          '주말 아르바이트',
          0,
          3,
          const TimeOfDay(hour: 11, minute: 0),
          rest ? {DateTime(now.year, now.month, now.day + 4).weekday} : {6},
          wake: const TimeOfDay(hour: 8, minute: 0),
        ),
        for (var i = 3; i < _mockLimit; i++)
          _Routine(
            20 + i,
            const [
              '도서관 공부',
              '동아리 모임',
              '아침 운동',
              '기숙사 방문',
              '조별 과제',
              '연구 미팅',
              '전시 관람',
              '교재 구매',
              '시청 방문',
              '공연 리허설',
              '수영 강습',
              '공방 수업',
              '지하철 환승',
              '시외버스 탑승',
              '공원 산책',
              '봉사 활동',
              '오후 강의',
            ][i - 3],
            0,
            1 + i % (_mockLimit - 1),
            const TimeOfDay(hour: 9, minute: 0),
            {},
          ),
      ];
      _places
        ..clear()
        ..addAll(places);
      _routines
        ..clear()
        ..addAll([
          if (places.length >= 2)
            for (final routine in routines.take(
              tripScenario ? 3 : _mockRoutineCount,
            ))
              _Routine(
                routine.id,
                routine.name,
                routine.origin,
                1 + (routine.destination - 1) % (places.length - 1),
                routine.deadline,
                routine.days,
                wake: routine.wake,
              ),
        ]);
      _nextId = _mockLimit * 2;
      _tab = 0;
    });
  }

  void _restoreOriginal() {
    if (!_mockActive) return;
    setState(() {
      _places
        ..clear()
        ..addAll(_originalPlaces!);
      _routines
        ..clear()
        ..addAll(_originalRoutines!);
      _nextId = _originalNextId!;
      _mockActive = false;
      _demoStage = null;
      _comparisonActive = false;
      _scenarioStart = null;
      _scenarioClock = null;
      _mockTrips = [];
      _recordMonth = null;
      _originalPlaces = null;
      _originalRoutines = null;
      _originalNextId = null;
    });
  }

  _Trip? get _activeTrip =>
      _visibleTrips.where((trip) => trip.arrival == null).firstOrNull;

  Future<DateTime?> _confirmedWake(_Routine routine, DateTime departure) async {
    if (_mockActive) {
      return _demoStage == null
          ? _scenarioStart?.subtract(const Duration(minutes: 40))
          : DateTime(2026, 11, 9, 7);
    }
    final wake = routine.wake;
    if (!Platform.isAndroid || wake == null) return null;
    final planned = DateTime(
      departure.year,
      departure.month,
      departure.day,
      wake.hour,
      wake.minute,
    );
    try {
      final millis = await _platform.invokeMethod<int>(
        'takeWakeConfirmationTime',
        {'wakeAt': planned.millisecondsSinceEpoch},
      );
      if (millis == null) return null;
      final confirmed = DateTime.fromMillisecondsSinceEpoch(millis);
      return DateUtils.isSameDay(confirmed, departure) &&
              !confirmed.isAfter(departure)
          ? confirmed
          : null;
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  Future<void> _recordTrip({_Routine? routine}) async {
    if (_tripSaving) return;
    final isMock = _mockActive;
    final active = _activeTrip;
    final now = _now;
    if (active != null && !now.isAfter(active.departure)) return;
    if (active == null && routine == null) return;
    setState(() => _tripSaving = true);
    try {
      final updated = [..._visibleTrips];
      if (active != null) {
        updated[updated.indexOf(active)] = _Trip(
          active.routineId,
          active.origin,
          active.destination,
          active.name,
          active.departure,
          now,
          wake: active.wake,
        );
      } else if (routine != null) {
        final confirmed = await _confirmedWake(routine, now);
        if (!mounted || isMock != _mockActive) return;
        updated.add(
          _Trip(
            routine.id,
            routine.origin,
            routine.destination,
            routine.name,
            now,
            null,
            wake: confirmed,
          ),
        );
      }
      await _saveTrips(updated, isMock: isMock);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('이동 기록을 저장하지 못했어요.')));
      }
    } finally {
      if (mounted) setState(() => _tripSaving = false);
    }
  }

  Future<void> _saveTrips(List<_Trip> trips, {required bool isMock}) async {
    if (isMock) {
      setState(() => _mockTrips = trips);
      return;
    }
    if (widget.persist &&
        !await (await _preferences).setString(
          _tripPreference,
          jsonEncode(trips.map((trip) => trip.toJson()).toList()),
        )) {
      throw StateError('저장 실패');
    }
    if (mounted) {
      setState(() => _trips = trips);
      await _syncRoutineSummary();
    }
  }

  Future<void> _toggleTripExclusion(_Trip trip) async {
    if (_tripSaving) return;
    final trips = [..._visibleTrips];
    final index = trips.indexOf(trip);
    if (index < 0) return;
    trips[index] = _Trip(
      trip.routineId,
      trip.origin,
      trip.destination,
      trip.name,
      trip.departure,
      trip.arrival,
      wake: trip.wake,
      excluded: !trip.excluded,
    );
    setState(() => _tripSaving = true);
    try {
      await _saveTrips(trips, isMock: _mockActive);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('추천 설정을 저장하지 못했어요.')));
      }
    } finally {
      if (mounted) setState(() => _tripSaving = false);
    }
  }

  List<int> _tripSamples(
    _Routine route, {
    bool preparation = false,
    bool useMock = true,
  }) {
    return [
          for (final trip in (useMock ? _visibleTrips : _trips).reversed)
            if (!trip.excluded &&
                trip.origin == route.origin &&
                trip.destination == route.destination &&
                trip.arrival != null)
              if (!preparation)
                trip.arrival!.difference(trip.departure).inSeconds
              else if (trip.wake case final wake?)
                trip.departure.difference(wake).inSeconds,
          if (_mockActive && useMock && !_comparisonActive)
            for (final record in _mockRecords())
              if (record.routine.origin == route.origin &&
                  record.routine.destination == route.destination)
                preparation
                    ? record.departure.difference(record.wake).inSeconds
                    : record.arrival.difference(record.departure).inSeconds,
        ]
        .where((seconds) => seconds > 0 && seconds < 24 * 60 * 60)
        .take(5)
        .toList();
  }

  int? _typicalTripMinutes(
    _Routine route, {
    bool preparation = false,
    bool useMock = true,
  }) {
    final durations = _tripSamples(
      route,
      preparation: preparation,
      useMock: useMock,
    );
    final samples = [...durations]..sort();
    if (samples.length < 3) return null;
    return ((samples[(samples.length - 1) ~/ 2] +
                samples[samples.length ~/ 2]) /
            120)
        .ceil();
  }

  bool _completedTrip(_Routine route, DateTime day, List<_Trip> trips) =>
      trips.any(
        (trip) =>
            trip.routineId == route.id &&
            trip.arrival != null &&
            DateUtils.isSameDay(trip.departure, day),
      );

  (_Routine?, DateTime) _homeRoutine(DateTime now, {bool useMock = true}) {
    final routines = !useMock && _mockActive ? _originalRoutines! : _routines;
    _Routine? onDay(DateTime day) =>
        routines.where((r) => r.days.contains(day.weekday)).firstOrNull;
    final today = onDay(now);
    final done = useMock && _mockActive
        ? _mockTodayStatus != 'pending' ||
              (today != null && _completedTrip(today, now, _mockTrips))
        : today != null && _completedTrip(today, now, _trips);
    if (today != null && !done) return (today, now);
    final tomorrow = DateTime(now.year, now.month, now.day + 1);
    return (onDay(tomorrow), tomorrow);
  }

  Widget _tripMenu({_Routine? routine, Color? iconColor}) =>
      PopupMenuButton<void>(
        tooltip: '이동 기록 더보기',
        icon: Icon(Icons.more_horiz, color: iconColor),
        enabled: !_tripSaving,
        itemBuilder: (_) => [
          PopupMenuItem<void>(
            onTap: () => _recordTrip(routine: routine),
            child: Text(routine == null ? '도착했어요' : '출발했어요'),
          ),
        ],
      );

  void _startComparison() {
    _mockExample(tripScenario: true);
    setState(() => _comparisonActive = true);
  }

  void _setComparisonHistory(bool enabled) {
    final route = _routines.first;
    setState(() {
      _mockTrips = [
        if (enabled)
          for (final (index, minutes) in [30, 35, 90].indexed)
            _Trip(
              route.id,
              route.origin,
              route.destination,
              route.name,
              DateTime(
                2026,
                11,
                6 - index,
                8,
              ).subtract(Duration(minutes: minutes)),
              DateTime(2026, 11, 6 - index, 8),
              wake: DateTime(2026, 11, 6 - index, 6),
            ),
      ];
    });
  }

  void _showRecommendation(_Routine route, DateTime day) {
    final samples = _tripSamples(route);
    final estimate = _typicalTripMinutes(route);
    final deadline = DateTime(
      day.year,
      day.month,
      day.day,
      route.deadline.hour,
      route.deadline.minute,
    );
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('출발 안내의 근거', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 20),
              Text(
                '${_placeName(route.origin)} → ${_placeName(route.destination)}',
              ),
              const SizedBox(height: 12),
              Text('${_time(deadline)}까지 도착'),
              if (samples.isNotEmpty) ...[
                const SizedBox(height: 16),
                Text('최근 이동 ${samples.length}건'),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final seconds in samples)
                      Chip(label: Text('${(seconds / 60).ceil()}분')),
                  ],
                ),
              ],
              const SizedBox(height: 16),
              if (estimate == null)
                const Text(
                  '같은 경로의 완료 기록이 3건 쌓이면 출발 시각을 안내해요. 지금은 도착 마감을 알려드려요.',
                )
              else ...[
                Text(
                  '이동 예상 $estimate분',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 8),
                Text('최근 최대 5건의 중앙값을 사용해요. 추천에서 제외한 기록은 계산에 포함하지 않아요.'),
                const SizedBox(height: 16),
                Text(
                  '${_time(deadline)} − $estimate분 = ${_time(deadline.subtract(Duration(minutes: estimate)))} 출발',
                ),
              ],
              const SizedBox(height: 20),
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('닫기'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _tripOutcome(_Trip trip) {
    final route = _routines
        .where((route) => route.id == trip.routineId)
        .firstOrNull;
    final arrival = trip.arrival;
    final deadline = route == null
        ? null
        : DateTime(
            trip.departure.year,
            trip.departure.month,
            trip.departure.day,
            route.deadline.hour,
            route.deadline.minute,
          );
    final slack = arrival == null || deadline == null
        ? null
        : deadline.difference(arrival);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (trip.wake case final wake?)
          Text('준비 ${_duration(trip.departure.difference(wake))}'),
        if (arrival != null)
          Text('이동 ${_duration(arrival.difference(trip.departure))}'),
        if (slack != null)
          Text(
            slack.isNegative
                ? '현재 설정한 마감보다 ${_duration(slack.abs())} 늦게 도착'
                : '현재 설정한 마감보다 ${_duration(slack)} 여유 있게 도착',
            style: const TextStyle(
              color: _Colors.forest,
              fontWeight: FontWeight.w600,
            ),
          ),
      ],
    );
  }

  Future<void> _advanceDemo() async {
    final stage = _demoStage;
    if (_demoAdvancing || stage == null) return;
    if (stage == 4) {
      setState(() => _tab = 1);
      return;
    }
    setState(() => _demoAdvancing = true);
    try {
      final morning = DateTime(2026, 11, 9, 7);
      if (stage == 2) {
        final routine = _routineOn(morning);
        if (routine == null) return;
        final minutes = _typicalTripMinutes(routine) ?? 35;
        _scenarioStart = DateTime(
          2026,
          11,
          9,
          9,
        ).subtract(Duration(minutes: minutes));
        _scenarioClock!.reset();
        await _recordTrip(routine: routine);
        if (!mounted || _activeTrip == null) return;
      } else if (stage == 3) {
        _scenarioStart = DateTime(2026, 11, 9, 8, 57);
        _scenarioClock!.reset();
        await _recordTrip();
        if (!mounted || _activeTrip != null) return;
      } else if (stage == 1) {
        _scenarioStart = morning;
        _scenarioClock!.reset();
      }
      if (mounted && _demoStage == stage) {
        setState(() => _demoStage = stage + 1);
      }
    } finally {
      if (mounted) setState(() => _demoAdvancing = false);
    }
  }

  Widget _demoControls(int stage) {
    const stages = ['취침 안내', '취침 감지', '기상 완료', '이동 중', '도착 완료'];
    const actions = ['취침 감지', '기상 확인', '출발 감지', '도착 감지', '기록 보기'];
    return _card('하루 시연', [
      LinearProgressIndicator(value: (stage + 1) / stages.length),
      const SizedBox(height: 14),
      Text(stages[stage], style: const TextStyle(fontWeight: FontWeight.w700)),
      const SizedBox(height: 8),
      FilledButton(
        onPressed: _demoAdvancing ? null : _advanceDemo,
        child: Text(actions[stage]),
      ),
      TextButton(onPressed: _restoreOriginal, child: const Text('시연 종료')),
    ]);
  }

  Widget _today() {
    final now = _now;
    final (active, day) = _homeRoutine(now);
    final showToday = DateUtils.isSameDay(day, now);
    final trip = _activeTrip;
    final completedToday = _visibleTrips
        .where(
          (trip) =>
              trip.arrival != null && DateUtils.isSameDay(trip.departure, now),
        )
        .lastOrNull;
    final travelMinutes = active == null ? null : _typicalTripMinutes(active);
    final leaveAt = active == null || travelMinutes == null
        ? null
        : DateTime(
            day.year,
            day.month,
            day.day,
            active.deadline.hour,
            active.deadline.minute,
          ).subtract(Duration(minutes: travelMinutes));
    final isDone = _mockActive && _mockTodayStatus != 'pending';
    final when = '${showToday ? '오늘' : '내일'} · ${_days[day.weekday - 1]}요일';
    final wake = active?.wake;
    final wakeAt = wake == null
        ? null
        : DateTime(day.year, day.month, day.day, wake.hour, wake.minute);
    final wakeConfirmed =
        (_demoStage == 2 && showToday) ||
        (!_mockActive && wakeAt != null && wakeAt == _confirmedHomeWake);
    final prepareMinutes = active == null
        ? null
        : _typicalTripMinutes(active, preparation: true);
    final suggestedWake = leaveAt == null || prepareMinutes == null
        ? null
        : leaveAt.subtract(Duration(minutes: prepareMinutes));
    final showWakeSuggestion =
        suggestedWake != null &&
        suggestedWake.isAfter(now) &&
        (wakeAt == null || suggestedWake.isBefore(wakeAt));
    final sleepWake = showWakeSuggestion ? suggestedWake : wakeAt;
    final bedtime = sleepWake?.subtract(Duration(minutes: _sleepGoalMinutes));
    final night =
        !wakeConfirmed &&
        (now.hour >= 18 || now.hour < 4) &&
        sleepWake != null &&
        sleepWake.isAfter(now) &&
        bedtime != null;
    final remaining = wakeAt?.difference(now);
    final minutes = remaining == null ? 0 : (remaining.inSeconds / 60).ceil();
    final duration =
        '${minutes ~/ 60 > 0 ? '${minutes ~/ 60}시간 ' : ''}${minutes % 60}분';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          '다가오는 아침',
          style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 16),
        if (_mockActive)
          const Padding(
            padding: EdgeInsets.only(bottom: 12),
            child: Text('예시 데이터 사용 중', style: TextStyle(color: _Colors.muted)),
          ),
        if (_scenarioStart != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              '가상 시각 · ${_date(now)} ${_time(now)}',
              style: const TextStyle(color: _Colors.muted),
            ),
          ),
        if (_locationIssue case final issue? when !_mockActive)
          _card(issue, [
            TextButton(
              onPressed: _startingLocation ? null : _toggleLocationTracking,
              child: const Text('위치 감지 다시 켜기'),
            ),
          ]),
        if (completedToday != null)
          _card('${_placeName(completedToday.destination)}에 도착했어요', [
            Text('${_time(completedToday.arrival!)} 도착 · 오늘 루틴 완료'),
            const SizedBox(height: 12),
            _tripOutcome(completedToday),
            TextButton(
              onPressed: () => setState(() => _tab = 1),
              child: const Text('오늘 기록 보기'),
            ),
          ]),
        if (_demoStage == 4)
          const SizedBox.shrink()
        else if (trip != null)
          _card('이동 중 · ${_placeName(trip.destination)}', [
            Row(
              children: [
                Expanded(child: Text('출발 ${_time(trip.departure)}')),
                if (_demoStage == null) _tripMenu(),
              ],
            ),
          ])
        else if (active == null)
          _card(
            _routines.isEmpty
                ? '아침 루틴이 없어요'
                : isDone
                ? '내일은 쉬는 날이에요'
                : '오늘과 내일은 쉬는 날이에요',
            [
              Text(
                _routines.isEmpty
                    ? '관리에서 아침 루틴을 만들어 주세요.'
                    : isDone
                    ? '내일 적용되는 루틴이 없어요.'
                    : '오늘과 내일 적용되는 루틴이 없어요.',
                style: const TextStyle(height: 1.5),
              ),
              if (_routines.isEmpty)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: () => setState(() => _tab = 2),
                    child: const Text('루틴 만들기'),
                  ),
                ),
            ],
          )
        else ...[
          Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              color: _Colors.forest,
              borderRadius: BorderRadius.circular(24),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        wakeConfirmed ? '기상 완료 · 출발 준비' : when,
                        style: const TextStyle(color: Color(0xffc2dccd)),
                      ),
                    ),
                    if (showToday && _demoStage == null)
                      _tripMenu(routine: active, iconColor: Colors.white),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  _demoStage == 1
                      ? '${_time(wakeAt!)}에 일어나요'
                      : night
                      ? (bedtime.isAfter(now)
                            ? '${_time(bedtime)} 취침 권장'
                            : '지금 취침 권장')
                      : leaveAt == null
                      ? '${active.deadline.format(context)}까지 도착'
                      : '${DateUtils.isSameDay(leaveAt, day) ? '' : '${leaveAt.month}/${leaveAt.day} '}${_time(leaveAt)}까지 출발 권장',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    fontSize: 27,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  _demoStage == 1
                      ? _placeName(active.destination)
                      : night
                      ? '${_time(sleepWake)} 기상${showWakeSuggestion ? ' 권장' : ''} · ${_placeName(active.destination)}'
                      : leaveAt == null
                      ? _placeName(active.destination)
                      : '${_placeName(active.destination)} · ${active.deadline.format(context)}까지 도착',
                  style: const TextStyle(
                    color: Color(0xffd5e6db),
                    fontSize: 15,
                  ),
                ),
              ],
            ),
          ),
          if (!night && _demoStage != 1)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () => _showRecommendation(active, day),
                child: Text(
                  travelMinutes == null
                      ? '언제부터 출발 시각을 알려주나요?'
                      : '이동 예상 $travelMinutes분 · 계산 근거',
                ),
              ),
            ),
          const SizedBox(height: 16),
          if (!wakeConfirmed && _demoStage == null)
            _card('기상 시간', [
              Text(
                active.wake == null
                    ? '원하는 기상 시간을 정해 주세요.'
                    : '${active.wake!.format(context)}에 일어나기',
                style: const TextStyle(fontSize: 16),
              ),
              if (showWakeSuggestion && !night)
                Text(
                  '${_time(suggestedWake)} 기상 권장 · 평소 준비 $prepareMinutes분',
                  style: const TextStyle(color: _Colors.muted),
                ),
              if (remaining != null) ...[
                const SizedBox(height: 8),
                Text(
                  remaining.isNegative || remaining == Duration.zero
                      ? '설정한 기상 시각이 지났어요.'
                      : '지금 잠들면 기상 시각까지 $duration 남아요.',
                  style: const TextStyle(color: _Colors.muted, fontSize: 13),
                ),
              ],
              const SizedBox(height: 8),
              if (!_mockActive &&
                  _wakeAlarmEnabled &&
                  (_wakeAlarmStatus == 'exact_required' ||
                      _wakeAlarmStatus == 'permission_required'))
                TextButton(
                  onPressed: _requestWakePermission,
                  child: const Text('기상 알람 권한 켜기'),
                )
              else if (!_mockActive && _wakeAlarmStatus == 'error')
                const Text('기상 알람을 예약하지 못했어요.'),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: () => _chooseWake(active),
                  child: Text(active.wake == null ? '기상 시간 정하기' : '기상 시간 변경'),
                ),
              ),
            ]),
        ],
        if (_comparisonActive)
          _card('기록에 따른 안내 비교', [
            const Text('같은 학교 · 오전 9시 도착 일정'),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              children: [
                ChoiceChip(
                  label: const Text('기록 없는 첫날'),
                  selected: _mockTrips.isEmpty,
                  onSelected: (_) => _setComparisonHistory(false),
                ),
                ChoiceChip(
                  label: const Text('기록 3건 이후'),
                  selected: _mockTrips.isNotEmpty,
                  onSelected: (_) => _setComparisonHistory(true),
                ),
              ],
            ),
            TextButton(onPressed: _restoreOriginal, child: const Text('비교 종료')),
          ]),
        if (_demoStage case final stage?) _demoControls(stage),
      ],
    );
  }

  List<_MockRecord> _mockRecords() {
    if (_comparisonActive) return [];
    final now = _now;
    final records = <_MockRecord>[];
    for (var offset = 1; offset <= 60; offset++) {
      final day = DateTime(now.year, now.month, now.day - offset);
      final routine = _routineOn(day);
      if (routine == null) continue;
      final deadline = DateTime(
        day.year,
        day.month,
        day.day,
        routine.deadline.hour,
        routine.deadline.minute,
      );
      final arrival = deadline.subtract(Duration(minutes: 5 + offset % 8));
      final departure = arrival.subtract(Duration(minutes: 28 + offset % 12));
      final wake = departure.subtract(Duration(minutes: 42 + offset % 18));
      final sleep = wake.subtract(Duration(minutes: 405 + offset % 65));
      records.add(_MockRecord(routine, sleep, wake, departure, arrival));
    }
    return records;
  }

  String _time(DateTime time) =>
      '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
  String _date(DateTime time) =>
      '${time.year}년 ${time.month}월 ${time.day}일 · ${_days[time.weekday - 1]}요일';
  String _duration(Duration value) => value.inHours > 0
      ? '${value.inHours}시간 ${value.inMinutes % 60}분'
      : '${value.inMinutes}분';

  void _showMockRecord(_MockRecord record) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${_date(record.arrival)} · ${record.routine.name}',
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              const Text('예시 기록', style: TextStyle(color: _Colors.muted)),
              const SizedBox(height: 18),
              Text('수면   ${_date(record.sleep)} ${_time(record.sleep)}'),
              const SizedBox(height: 10),
              Text('기상   ${_time(record.wake)}'),
              const SizedBox(height: 10),
              Text('출발   ${_time(record.departure)}'),
              const SizedBox(height: 10),
              Text('도착   ${_time(record.arrival)}'),
              const SizedBox(height: 16),
              const Text(
                '수면은 시작과 기상 사이의 구간이며, 중간에 깬 시간은 반영하지 않았어요.',
                style: TextStyle(color: _Colors.muted, fontSize: 12),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _editTrip([_Trip? existing]) async {
    if (_tripSaving) return;
    final isMock = _mockActive;
    final today = DateUtils.dateOnly(_now);
    var day = DateUtils.dateOnly(existing?.departure ?? today);
    var routine = _routines.firstOrNull;
    var departureText = existing == null ? '' : _time(existing.departure);
    var arrivalText = existing?.arrival == null
        ? ''
        : _time(existing!.arrival!);
    String? error;

    DateTime? parse(String text, DateTime date) {
      final match = RegExp(r'^([0-9]{1,2}):([0-9]{2})$')
          .firstMatch(text.trim());
      if (match == null) return null;
      final hour = int.parse(match[1]!);
      final minute = int.parse(match[2]!);
      if (hour > 23 || minute > 59) return null;
      return DateTime(date.year, date.month, date.day, hour, minute);
    }

    final result = await showDialog<_Trip>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, refresh) => AlertDialog(
          title: Text(existing == null ? '이동 기록 추가' : '이동 시각 수정'),
          scrollable: true,
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (existing == null) ...[
                DropdownButtonFormField<int>(
                  initialValue: routine?.id,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: '루틴'),
                  items: [
                    for (final route in _routines)
                      DropdownMenuItem(
                        value: route.id,
                        child: Text(route.name),
                      ),
                  ],
                  onChanged: (id) => refresh(() {
                    routine = _routines
                        .where((route) => route.id == id)
                        .firstOrNull;
                  }),
                ),
                TextButton(
                  onPressed: () async {
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: day,
                      firstDate: DateTime(2000),
                      lastDate: today,
                    );
                    if (picked != null && context.mounted) {
                      refresh(() => day = picked);
                    }
                  },
                  child: Text(_date(day)),
                ),
              ] else
                Text('${existing.name} · ${_date(day)}'),
              TextFormField(
                initialValue: departureText,
                decoration: const InputDecoration(labelText: '출발 시각 (HH:mm)'),
                keyboardType: TextInputType.datetime,
                onChanged: (value) => departureText = value,
              ),
              TextFormField(
                initialValue: arrivalText,
                decoration: InputDecoration(
                  labelText: '도착 시각 (HH:mm)',
                  helperText:
                      existing?.arrival != null &&
                          !DateUtils.isSameDay(day, existing!.arrival)
                      ? _date(existing.arrival!)
                      : null,
                ),
                keyboardType: TextInputType.datetime,
                onChanged: (value) => arrivalText = value,
              ),
              if (error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('취소'),
            ),
            FilledButton(
              onPressed: () {
                final departure = parse(departureText, day);
                final arrival = parse(arrivalText, existing?.arrival ?? day);
                final route = routine;
                if (departure == null ||
                    arrival == null ||
                    (existing == null && route == null)) {
                  refresh(() => error = '루틴과 출발·도착 시각을 확인해 주세요.');
                  return;
                }
                if (!arrival.isAfter(departure)) {
                  refresh(() => error = '도착 시각은 출발 시각보다 늦어야 해요.');
                  return;
                }
                if (arrival.isAfter(_now)) {
                  refresh(() => error = '아직 지나지 않은 시각은 기록할 수 없어요.');
                  return;
                }
                final wake = existing?.wake;
                if (wake != null && departure.isBefore(wake)) {
                  refresh(() => error = '출발 시각은 기상 시각보다 앞설 수 없어요.');
                  return;
                }
                final id = existing?.routineId ?? route!.id;
                if (_visibleTrips.any(
                  (trip) =>
                      trip != existing &&
                      trip.routineId == id &&
                      DateUtils.isSameDay(trip.departure, day),
                )) {
                  refresh(() => error = '이 날짜의 루틴 기록이 이미 있어요. 기존 기록을 수정해 주세요.');
                  return;
                }
                Navigator.pop(
                  dialogContext,
                  _Trip(
                    id,
                    existing?.origin ?? route!.origin,
                    existing?.destination ?? route!.destination,
                    existing?.name ?? route!.name,
                    departure,
                    arrival,
                    wake: wake,
                    excluded: existing?.excluded ?? false,
                  ),
                );
              },
              child: const Text('저장'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || result == null || _tripSaving || isMock != _mockActive) {
      return;
    }
    final trips = [..._visibleTrips];
    if (existing == null) {
      if (trips.any(
        (trip) =>
            trip.routineId == result.routineId &&
            DateUtils.isSameDay(trip.departure, result.departure),
      )) {
        return;
      }
      trips.add(result);
    } else {
      final index = trips.indexOf(existing);
      if (index < 0) return;
      trips[index] = result;
    }
    trips.sort((a, b) => a.departure.compareTo(b.departure));
    setState(() => _tripSaving = true);
    try {
      await _saveTrips(trips, isMock: isMock);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('이동 기록을 저장하지 못했어요.')));
      }
    } finally {
      if (mounted) setState(() => _tripSaving = false);
    }
  }

  Widget _records() {
    final records = _mockActive ? _mockRecords() : <_MockRecord>[];
    final months = records
        .map(
          (r) =>
              '${r.arrival.year}.${r.arrival.month.toString().padLeft(2, '0')}',
        )
        .toSet();
    final visible = _recordMonth == null
        ? records
        : records
              .where(
                (r) =>
                    '${r.arrival.year}.${r.arrival.month.toString().padLeft(2, '0')}' ==
                    _recordMonth,
              )
              .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          '나의 아침 기록',
          style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        if (_mockActive)
          Text(
            '예시 데이터 · 최근 60일 · ${records.length}건',
            style: const TextStyle(color: _Colors.muted),
          ),
        const SizedBox(height: 14),
        if (_routines.isNotEmpty)
          OutlinedButton.icon(
            onPressed: _tripSaving ? null : () => _editTrip(),
            icon: const Icon(Icons.add),
            label: const Text('이동 기록 추가'),
          ),
        const SizedBox(height: 12),
        for (final trip in _visibleTrips.reversed.where(
          (trip) =>
              !_mockActive ||
              _recordMonth == null ||
              '${trip.departure.year}.${trip.departure.month.toString().padLeft(2, '0')}' ==
                  _recordMonth,
        ))
          _card(trip.name, [
            Text(_date(trip.departure)),
            Text(
              '출발 ${_time(trip.departure)} · ${trip.arrival == null ? '도착 미기록' : '도착 ${_time(trip.arrival!)}'}',
            ),
            if (trip.wake case final wake?) ...[Text('기상 ${_time(wake)}')],
            _tripOutcome(trip),
            Wrap(
              children: [
                TextButton(
                  onPressed: _tripSaving ? null : () => _editTrip(trip),
                  child: const Text('시각 수정'),
                ),
                if (trip.arrival != null)
                  TextButton(
                    onPressed: _tripSaving
                        ? null
                        : () => _toggleTripExclusion(trip),
                    child: Text(trip.excluded ? '추천에 다시 포함' : '추천에서 제외'),
                  ),
              ],
            ),
          ]),
        if (!_mockActive && _trips.isEmpty)
          _card('아직 기록이 없어요', const [Text('홈에서 출발과 도착을 기록할 수 있어요.')]),
        if (_mockActive && records.isEmpty)
          _card('예시 기록이 없어요', const [Text('예시 루틴의 적용 요일을 확인해 주세요.')])
        else if (_mockActive) ...[
          Wrap(
            spacing: 8,
            children: [
              ChoiceChip(
                label: const Text('전체'),
                selected: _recordMonth == null,
                onSelected: (_) => setState(() => _recordMonth = null),
              ),
              for (final month in months)
                ChoiceChip(
                  label: Text(month),
                  selected: _recordMonth == month,
                  onSelected: (_) => setState(() => _recordMonth = month),
                ),
            ],
          ),
          const SizedBox(height: 12),
          const Padding(
            padding: EdgeInsets.only(bottom: 12),
            child: Text(
              '일정이 없는 날은 기록에서 제외했어요.',
              style: TextStyle(color: _Colors.muted, fontSize: 12),
            ),
          ),
          for (final record in visible)
            _card('${_date(record.arrival)} · ${record.routine.name}', [
              Text(
                '수면 구간 ${_duration(record.wake.difference(record.sleep))} · 준비 ${_duration(record.departure.difference(record.wake))} · 이동 ${_duration(record.arrival.difference(record.departure))}',
                style: const TextStyle(height: 1.5),
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: () => _showMockRecord(record),
                  child: const Text('자세히 보기'),
                ),
              ),
            ]),
        ],
      ],
    );
  }

  static const _testRoutineId = -1;

  Future<void> _configureTestRoutine(BuildContext routeContext) async {
    final selected = await showTimePicker(
      context: routeContext,
      helpText: '테스트 기상 시각',
      initialTime: TimeOfDay.fromDateTime(
        DateTime.now().add(const Duration(minutes: 5)),
      ),
    );
    if (selected == null || !routeContext.mounted || !mounted) return;
    final now = DateTime.now();
    var wake = DateTime(
      now.year,
      now.month,
      now.day,
      selected.hour,
      selected.minute,
    );
    if (!wake.isAfter(now)) {
      wake = DateTime(
        now.year,
        now.month,
        now.day + 1,
        selected.hour,
        selected.minute,
      );
    }
    final latestArrival = DateTime(wake.year, wake.month, wake.day, 23, 59);
    final proposedArrival = wake.add(const Duration(minutes: 45));
    final arrival = proposedArrival.isBefore(latestArrival)
        ? proposedArrival
        : latestArrival;
    final messenger = ScaffoldMessenger.of(routeContext);
    if (!arrival.isAfter(wake)) {
      messenger.showSnackBar(
        const SnackBar(content: Text('도착 시각을 잡을 수 있도록 11시 59분보다 일찍 설정해 주세요.')),
      );
      return;
    }
    final existing = _routines
        .where(
          (routine) =>
              routine.id != _testRoutineId &&
              routine.days.contains(wake.weekday),
        )
        .firstOrNull;
    if (existing != null) {
      messenger.showSnackBar(
        SnackBar(
          content: const Text('이 요일에 루틴이 이미 있어요.'),
          action: SnackBarAction(
            label: '기존 기상 시각 변경',
            onPressed: () => _chooseWake(existing),
          ),
        ),
      );
      return;
    }
    final places = [
      ..._places.where((place) => place.id != -2 && place.id != -3),
      _Place(-2, '테스트 출발지', ''),
      _Place(-3, '테스트 도착지', ''),
    ];
    final routines = [
      ..._routines.where((routine) => routine.id != _testRoutineId),
      _Routine(
        _testRoutineId,
        '알림 테스트 루틴',
        -2,
        -3,
        TimeOfDay.fromDateTime(arrival),
        {wake.weekday},
        wake: selected,
      ),
    ];
    if (!await _saveTestRoutineData(places, routines) ||
        !routeContext.mounted) {
      return;
    }
    messenger.showSnackBar(
      SnackBar(
        content: Text('테스트 루틴을 저장했어요. ${_date(wake)} ${_time(wake)} 기상'),
      ),
    );
  }

  Future<void> _removeTestRoutine(BuildContext routeContext) async {
    final routines = _routines
        .where((routine) => routine.id != _testRoutineId)
        .toList();
    if (routines.length == _routines.length) return;
    final places = _places
        .where(
          (place) =>
              (place.id != -2 && place.id != -3) ||
              routines.any(
                (routine) =>
                    routine.origin == place.id ||
                    routine.destination == place.id,
              ),
        )
        .toList();
    if (!await _saveTestRoutineData(places, routines) ||
        !routeContext.mounted) {
      return;
    }
    ScaffoldMessenger.of(routeContext)
        .showSnackBar(const SnackBar(content: Text('테스트 루틴을 삭제했어요.')));
  }

  Future<bool> _saveTestRoutineData(
    List<_Place> places,
    List<_Routine> routines,
  ) async {
    if (!await _save(places, routines) || !mounted) return false;
    setState(() {
      _places
        ..clear()
        ..addAll(places);
      _routines
        ..clear()
        ..addAll(routines);
    });
    await _syncRoutineSummary();
    return true;
  }

  void _openDeveloper() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (routeContext) => Theme(
          data: _conceptTheme(),
          child: StatefulBuilder(
            builder: (context, refresh) => Scaffold(
              appBar: AppBar(title: const Text('개발자 옵션')),
              body: ListView(
                padding: const EdgeInsets.all(24),
                children: [
                  if (Platform.isAndroid) ...[
                    OutlinedButton(
                      onPressed: _mockActive
                          ? null
                          : () => _configureTestRoutine(routeContext),
                      child: const Text('알림 테스트 루틴 설정'),
                    ),
                    TextButton(
                      onPressed: _mockActive
                          ? null
                          : () => _removeTestRoutine(routeContext),
                      child: const Text('알림 테스트 루틴 삭제'),
                    ),
                    OutlinedButton(
                      onPressed: () =>
                          _testBedtimeAlert(routeContext, delayed: true),
                      child: const Text('10초 뒤 취침 알림 테스트'),
                    ),
                    OutlinedButton(
                      onPressed: () => _testBedtimeAlert(
                        routeContext,
                        delayed: true,
                        departure: true,
                      ),
                      child: const Text('10초 뒤 출발 알림 테스트'),
                    ),
                    OutlinedButton(
                      onPressed: () => _testBedtimeAlert(
                        routeContext,
                        delayed: true,
                        departure: true,
                        verifySchedule: true,
                      ),
                      child: const Text('출발 예약 검증 시작 (10초)'),
                    ),
                    TextButton(
                      onPressed: _cancelDepartureVerification,
                      child: const Text('먼저 출발했다고 처리'),
                    ),
                    OutlinedButton(
                      onPressed: _previewWakeAlarm,
                      child: const Text('10초 뒤 기상 알람 테스트'),
                    ),
                    TextButton(
                      onPressed: _openWakeScreenPermission,
                      child: const Text('기상 알람 전체 화면 권한'),
                    ),
                    TextButton(
                      onPressed: _simulateBedtimeSleep,
                      child: const Text('취침 감지 이벤트 테스트'),
                    ),
                    const SizedBox(height: 16),
                  ],
                  DropdownButtonFormField<int>(
                    initialValue: _bedtimeLeadMinutes,
                    decoration: const InputDecoration(labelText: '취침 알림 시작'),
                    items: [
                      for (final hours in [1, 2, 3, 4, 5, 6])
                        DropdownMenuItem(
                          value: hours * 60,
                          child: Text('취침 $hours시간 전'),
                        ),
                    ],
                    onChanged: (value) async {
                      if (value == null) return;
                      if (widget.persist &&
                          !await (await _preferences).setInt(
                            _bedtimeLeadPreference,
                            value,
                          )) {
                        return;
                      }
                      if (!mounted) return;
                      _bedtimeLeadMinutes = value;
                      unawaited(_syncRoutineSummary());
                    },
                  ),
                  const SizedBox(height: 24),
                  const Text(
                    '예시 데이터',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    '선택한 개수만큼 목록 앞에서부터 불러와요. 첫 세 루틴에 예시 일정과 기록이 있고, 나머지는 일정 미설정으로 표시돼요.',
                    style: TextStyle(height: 1.5),
                  ),
                  const SizedBox(height: 16),
                  FilledButton.tonal(
                    onPressed: () {
                      _startComparison();
                      Navigator.pop(routeContext);
                    },
                    child: const Text('첫날과 기록 축적 후 비교'),
                  ),
                  FilledButton(
                    onPressed: () {
                      _mockExample(
                        tripScenario: true,
                        evening: true,
                        guided: true,
                      );
                      Navigator.pop(routeContext);
                    },
                    child: const Text('하루 흐름 시연'),
                  ),
                  FilledButton.tonal(
                    onPressed: () {
                      _mockExample(tripScenario: true);
                      Navigator.pop(routeContext);
                    },
                    child: const Text('출발·도착 테스트'),
                  ),
                  const SizedBox(height: 16),
                  FilledButton.tonal(
                    onPressed: () {
                      _mockExample(tripScenario: true, evening: true);
                      Navigator.pop(routeContext);
                    },
                    child: const Text('저녁 취침 안내 테스트'),
                  ),
                  const SizedBox(height: 16),
                  Text('장소 $_mockPlaceCount개'),
                  Slider(
                    value: _mockPlaceCount.toDouble(),
                    max: _mockLimit.toDouble(),
                    divisions: _mockLimit,
                    label: '$_mockPlaceCount개',
                    onChanged: (value) => refresh(() {
                      _mockPlaceCount = value.round();
                      if (_mockPlaceCount < 2) _mockRoutineCount = 0;
                    }),
                  ),
                  Text('루틴 $_mockRoutineCount개'),
                  Slider(
                    value: _mockRoutineCount.toDouble(),
                    max: _mockLimit.toDouble(),
                    divisions: _mockLimit,
                    label: '$_mockRoutineCount개',
                    onChanged: _mockPlaceCount < 2
                        ? null
                        : (value) =>
                              refresh(() => _mockRoutineCount = value.round()),
                  ),
                  if (_mockPlaceCount < 2)
                    const Text('루틴을 불러오려면 장소가 2개 이상 필요해요.'),
                  FilledButton(
                    onPressed: () {
                      _mockExample();
                      Navigator.pop(routeContext);
                    },
                    child: const Text('대학생 예시 데이터 불러오기'),
                  ),
                  OutlinedButton(
                    onPressed: () {
                      _mockExample(rest: true);
                      Navigator.pop(routeContext);
                    },
                    child: const Text('오늘·내일 휴식 예시 보기'),
                  ),
                  if (_mockActive) ...[
                    const SizedBox(height: 24),
                    const Text(
                      '오늘 루틴 상태 (예시)',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final entry in const [
                          ('pending', '미완료'),
                          ('completed', '완료'),
                          ('failed', '실패'),
                        ])
                          ChoiceChip(
                            label: Text(entry.$2),
                            selected: _mockTodayStatus == entry.$1,
                            onSelected: (_) {
                              setState(() {
                                _mockTodayStatus = entry.$1;
                                if (_mockTodayStatus != 'pending') {
                                  _mockTrips.removeWhere(
                                    (trip) => trip.arrival == null,
                                  );
                                }
                              });
                              refresh(() {});
                            },
                          ),
                      ],
                    ),
                    TextButton(
                      onPressed: () {
                        _restoreOriginal();
                        Navigator.pop(routeContext);
                      },
                      child: const Text('원래 데이터로 돌아가기'),
                    ),
                  ],
                  if (widget.existing != null) ...[
                    const SizedBox(height: 24),
                    const Divider(),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('기존 앱 화면 열기'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => widget.existing!,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _manage() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const Text(
        '아침 관리',
        style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800),
      ),
      const SizedBox(height: 16),
      FilledButton.icon(
        onPressed: _routineEditor,
        icon: const Icon(Icons.add),
        label: const Text('아침 루틴 만들기'),
      ),
      const SizedBox(height: 16),
      _card('아침 루틴', [
        if (_routines.isEmpty) const Text('만들어진 아침 루틴이 없어요.'),
        for (final r in _routines)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.wb_twilight_outlined),
            title: Text(r.name),
            subtitle: Text(
              '${_placeName(r.origin)} → ${_placeName(r.destination)}\n${r.days.isEmpty ? '일정 미설정' : '${r.deadline.format(context)} · ${_dayText(r.days)}'}',
            ),
            isThreeLine: true,
            onTap: () => _routineEditor(existing: r),
            trailing: TextButton(
              onPressed: () => _routineEditor(existing: r, schedule: true),
              child: const Text('일정 설정'),
            ),
          ),
      ]),
    ],
  );

  void _openPlaces() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => Theme(
          data: _conceptTheme(),
          child: StatefulBuilder(
            builder: (context, refresh) {
              Future<void> edit([_Place? place]) async {
                await _placeEditor(place);
                if (context.mounted) refresh(() {});
              }

              return Scaffold(
                appBar: AppBar(title: const Text('장소 관리')),
                body: SafeArea(
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 560),
                      child: ListView(
                        padding: const EdgeInsets.all(20),
                        children: [
                          FilledButton.icon(
                            onPressed: edit,
                            icon: const Icon(Icons.add),
                            label: const Text('장소 추가'),
                          ),
                          const SizedBox(height: 16),
                          if (_places.isEmpty) const Text('아직 추가한 장소가 없어요.'),
                          for (final place in _places)
                            ListTile(
                              leading: const Icon(Icons.place_outlined),
                              title: Text(place.name),
                              subtitle: Text(
                                place.location.isEmpty
                                    ? '주소 확인 불가'
                                    : place.location,
                              ),
                              trailing: const Icon(Icons.chevron_right),
                              onTap: () => edit(place),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  StreamSubscription<Position>? _locationUpdates;
  (int, int, int, DateTime)? _observedOrigin;
  bool _startingLocation = false;
  String? _locationIssue;

  Future<void> _toggleLocationTracking() async {
    if (_startingLocation) return;
    if (_locationUpdates != null) {
      final subscription = _locationUpdates;
      setState(() {
        _locationUpdates = null;
        _observedOrigin = null;
      });
      await subscription?.cancel();
      return;
    }
    setState(() => _startingLocation = true);
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        throw StateError('기기의 위치 서비스를 켜 주세요.');
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission != LocationPermission.always &&
          permission != LocationPermission.whileInUse) {
        throw StateError('Android 설정에서 위치 접근을 허용해 주세요.');
      }
      if (!mounted) return;
      final subscription =
          Geolocator.getPositionStream(
            locationSettings: AndroidSettings(
              accuracy: LocationAccuracy.high,
              distanceFilter: 30,
              intervalDuration: const Duration(seconds: 15),
              foregroundNotificationConfig: const ForegroundNotificationConfig(
                notificationTitle: '아침 루틴 위치 감지',
                notificationText: '출발과 도착을 확인하고 있어요.',
                notificationChannelName: '루틴 위치 감지',
                setOngoing: true,
              ),
            ),
          ).listen(
            _onPosition,
            onError: (Object error) {
              if (!mounted) return;
              final failed = _locationUpdates;
              setState(() {
                _locationUpdates = null;
                _observedOrigin = null;
                _locationIssue = '위치 감지가 중단됐어요.';
              });
              unawaited(failed?.cancel());
            },
          );
      setState(() {
        _locationUpdates = subscription;
        _locationIssue = null;
      });
    } on StateError catch (error) {
      if (mounted) {
        setState(() => _locationIssue = error.message);
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    } catch (_) {
      if (mounted) {
        setState(() => _locationIssue = '위치 감지를 시작하지 못했어요.');
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('위치 감지를 시작하지 못했어요.')));
      }
    } finally {
      if (mounted) setState(() => _startingLocation = false);
    }
  }

  void _onPosition(Position position) {
    if (!mounted ||
        _mockActive ||
        _locationUpdates == null ||
        _tripSaving ||
        position.accuracy <= 0 ||
        position.accuracy > 70) {
      return;
    }
    final now = DateTime.now();
    final trip = _activeTrip;
    final (routine, day) = _homeRoutine(now, useMock: false);

    double? distanceTo(int id) {
      final place = _places.where((place) => place.id == id).firstOrNull;
      final lat = place?.latitude;
      final lng = place?.longitude;
      if (lat == null || lng == null) return null;
      return Geolocator.distanceBetween(
        position.latitude,
        position.longitude,
        lat,
        lng,
      );
    }

    if (trip != null) {
      final distance = distanceTo(trip.destination);
      if (distance != null && distance + position.accuracy <= 120) {
        unawaited(_recordTrip());
      }
      return;
    }
    if (routine == null || !DateUtils.isSameDay(day, now)) {
      _observedOrigin = null;
      return;
    }
    final origin = distanceTo(routine.origin);
    final destination = distanceTo(routine.destination);
    if (origin == null || destination == null) return;
    final key = (
      routine.id,
      routine.origin,
      routine.destination,
      DateUtils.dateOnly(day),
    );
    if (origin + position.accuracy <= 120) {
      _observedOrigin = key;
    } else if (_observedOrigin == key && origin - position.accuracy >= 200) {
      _observedOrigin = null;
      unawaited(_recordTrip(routine: routine));
    }
  }

  Future<void> _cancelDepartureVerification() async {
    var message = '테스트 출발 예약을 취소했어요.';
    try {
      await _platform.invokeMethod<void>('cancelDepartureVerification');
    } on PlatformException {
      message = '테스트 예약을 취소하지 못했어요.';
    } on MissingPluginException {
      message = 'Android 앱을 다시 빌드해 주세요.';
    }
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<void> _testBedtimeAlert(
    BuildContext dialogContext, {
    bool delayed = false,
    bool departure = false,
    bool verifySchedule = false,
  }) async {
    String? status;
    String message;
    try {
      status = await _platform.invokeMethod<String>(
        verifySchedule
            ? 'scheduleDepartureVerification'
            : departure
            ? 'scheduleDeparturePreview'
            : delayed
            ? 'scheduleBedtimePreview'
            : 'showBedtimePreview',
      );
      message = switch (status) {
        'scheduled' =>
          '10초 뒤에 ${departure ? '출발' : '취침'} 알림이 와요. 지금 화면을 잠가 보세요.',
        'scheduled_inexact' => '10초 뒤로 예약했어요. 정확한 알람 권한이 없어 조금 늦을 수 있어요.',
        'posted' => '테스트 알림을 보냈어요. 상단 배너나 알림창을 확인해 주세요.',
        'permission_required' => '알림 권한을 허용한 뒤 테스트를 다시 눌러 주세요.',
        'blocked' =>
          'Android 설정에서 앱 알림과 ${departure ? '출발 안내' : '취침 알림 테스트'} 채널을 켜 주세요.',
        _ => '테스트 알림을 보내지 못했어요.',
      };
    } on PlatformException {
      message = '테스트 알림을 보내지 못했어요.';
    } on MissingPluginException {
      message = 'Android 앱을 다시 빌드한 뒤 테스트해 주세요.';
    }
    if (!dialogContext.mounted || !mounted) return;
    if (status == 'posted') Navigator.pop(dialogContext);
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _requestWakePermission() async {
    try {
      final permissions = await _platform.invokeMapMethod<String, bool>(
        'getPermissions',
      );
      if (!mounted || permissions == null) return;
      if (permissions['notifications'] != true) {
        await _platform.invokeMethod<void>('requestNotificationPermission');
      } else if (permissions['exactAlarm'] != true) {
        await _platform.invokeMethod<void>('requestExactAlarmPermission');
      }
    } on PlatformException {
      if (mounted) setState(() => _wakeAlarmStatus = 'error');
    } on MissingPluginException {
      if (mounted) setState(() => _wakeAlarmStatus = 'error');
    }
  }

  Future<void> _setWakeAlarm(bool enabled) async {
    try {
      if (!await (await _preferences).setBool(_wakeAlarmPreference, enabled) ||
          !mounted) {
        return;
      }
      setState(() => _wakeAlarmEnabled = enabled);
      await _syncRoutineSummary();
      if (enabled) await _requestWakePermission();
    } catch (_) {
      if (mounted) setState(() => _wakeAlarmStatus = 'error');
    }
  }

  Future<void> _openWakeScreenPermission() async {
    var message = '전체 화면 권한 설정을 열지 못했어요.';
    try {
      final result = await _platform.invokeMethod<String>(
        'openWakeScreenPermission',
      );
      if (result == 'opened') return;
      if (result == 'allowed') message = '전체 화면 기상 알람을 사용할 수 있어요.';
    } on PlatformException {
      // Show the failure below.
    } on MissingPluginException {
      message = 'Android 앱을 다시 빌드해 주세요.';
    }
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<void> _previewWakeAlarm() async {
    var message = '기상 테스트 알람을 예약하지 못했어요.';
    try {
      final status = await _platform.invokeMethod<String>(
        'scheduleRoutineWakePreview',
      );
      message = switch (status) {
        'scheduled' => '10초 뒤 기상 알람이 울려요. 지금 화면을 잠가 보세요.',
        'exact_required' => '정확한 알람 권한을 켠 뒤 테스트를 다시 눌러 주세요.',
        'permission_required' => '앱 알림을 허용한 뒤 테스트를 다시 눌러 주세요.',
        _ => message,
      };
    } on PlatformException {
      // Show the failure below.
    } on MissingPluginException {
      message = 'Android 앱을 다시 빌드해 주세요.';
    }
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<void> _openNotificationSettings() async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, refresh) => AlertDialog(
          title: const Text('알림'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('잠금화면·알림창 루틴 표시'),
                subtitle: const Text('루틴 요약과 예약된 취침·출발 안내를 표시해요.'),
                value: _summaryEnabled,
                onChanged: _summaryReady
                    ? (value) async {
                        await _setRoutineSummary(value);
                        if (context.mounted) refresh(() {});
                      }
                    : null,
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('루틴 기상 알람'),
                subtitle: const Text('루틴에 정한 시각에 기상 알람을 울려요.'),
                value: _wakeAlarmEnabled,
                onChanged: _summaryReady
                    ? (value) async {
                        await _setWakeAlarm(value);
                        if (context.mounted) refresh(() {});
                      }
                    : null,
              ),
            ],
          ),
          actions: [
            if (widget.developerOptions && Platform.isAndroid)
              TextButton(
                onPressed: () => _testBedtimeAlert(dialogContext),
                child: const Text('강조 알림 테스트'),
              ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('닫기'),
            ),
          ],
        ),
      ),
    );
  }

  String get _sleepGoalLabel {
    final hours = _sleepGoalMinutes ~/ 60;
    final minutes = _sleepGoalMinutes % 60;
    return minutes == 0 ? '$hours시간' : '$hours시간 $minutes분';
  }

  Future<void> _openSleepGoal() async {
    var hours = _sleepGoalMinutes ~/ 60;
    var minutes = _sleepGoalMinutes % 60;
    final goal = await showDialog<int>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('수면 목표'),
        content: Row(
          children: [
            Expanded(
              child: DropdownButtonFormField<int>(
                initialValue: hours,
                decoration: const InputDecoration(labelText: '시간'),
                items: [
                  for (var hour = 1; hour < 24; hour++)
                    DropdownMenuItem(value: hour, child: Text('$hour시간')),
                ],
                onChanged: (value) => hours = value ?? hours,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: DropdownButtonFormField<int>(
                initialValue: minutes,
                decoration: const InputDecoration(labelText: '분'),
                items: [
                  for (var minute = 0; minute < 60; minute += 5)
                    DropdownMenuItem(value: minute, child: Text('$minute분')),
                ],
                onChanged: (value) => minutes = value ?? minutes,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('취소'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, hours * 60 + minutes),
            child: const Text('저장'),
          ),
        ],
      ),
    );
    if (goal == null || !mounted) return;
    try {
      if (widget.persist &&
          !await (await _preferences).setInt(_sleepGoalPreference, goal)) {
        throw StateError('저장 실패');
      }
      if (mounted) {
        setState(() => _sleepGoalMinutes = goal);
        unawaited(_syncRoutineSummary());
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('수면 목표를 저장하지 못했어요.')));
      }
    }
  }

  Widget _settings() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const Text(
        '설정',
        style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800),
      ),
      const SizedBox(height: 16),
      ListTile(
        leading: const Icon(Icons.place_outlined),
        title: const Text('장소 관리'),
        trailing: const Icon(Icons.chevron_right),
        onTap: _openPlaces,
      ),
      ListTile(
        leading: const Icon(Icons.notifications_outlined),
        title: const Text('알림'),
        trailing: const Icon(Icons.chevron_right),
        onTap: _openNotificationSettings,
      ),
      ListTile(
        leading: const Icon(Icons.bedtime_outlined),
        title: const Text('수면 목표'),
        subtitle: Text(_sleepGoalLabel),
        trailing: const Icon(Icons.chevron_right),
        onTap: _openSleepGoal,
      ),
      SwitchListTile(
        secondary: const Icon(Icons.location_searching),
        title: const Text('출발·도착 자동 감지'),
        subtitle: const Text('감지 중에는 Android 위치 알림이 표시돼요.'),
        value: _locationUpdates != null,
        onChanged: Platform.isAndroid && !_startingLocation
            ? (_) => _toggleLocationTracking()
            : null,
      ),
      if (widget.developerOptions)
        ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 4),
          title: const Text('개발자 옵션'),
          trailing: const Icon(Icons.chevron_right),
          onTap: _openDeveloper,
        ),
    ],
  );

  @override
  Widget build(BuildContext context) => Theme(
    data: _conceptTheme(),
    child: Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: ListView(
              key: ValueKey(_tab),
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
              children: [
                if (_loading)
                  const Center(child: CircularProgressIndicator())
                else if (_storageError != null)
                  Text(_storageError!)
                else if (!_started)
                  _intro()
                else if (_tab == 0)
                  _today()
                else if (_tab == 1)
                  _records()
                else if (_tab == 2)
                  _manage()
                else
                  _settings(),
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: _started
          ? NavigationBar(
              selectedIndex: _tab,
              onDestinationSelected: (i) => setState(() => _tab = i),
              destinations: const [
                NavigationDestination(
                  icon: Icon(Icons.wb_sunny_outlined),
                  label: '홈',
                ),
                NavigationDestination(
                  icon: Icon(Icons.calendar_month_outlined),
                  label: '기록',
                ),
                NavigationDestination(icon: Icon(Icons.list_alt), label: '관리'),
                NavigationDestination(
                  icon: Icon(Icons.settings_outlined),
                  label: '설정',
                ),
              ],
            )
          : null,
    ),
  );
}

class _PlaceEditor extends StatefulWidget {
  const _PlaceEditor({required this.id, this.existing});
  final int id;
  final _Place? existing;
  @override
  State<_PlaceEditor> createState() => _PlaceEditorState();
}

class _PlaceEditorState extends State<_PlaceEditor> {
  late final TextEditingController name = TextEditingController(
    text: widget.existing?.name,
  );
  late String address = widget.existing?.location ?? '';
  String? error;
  double? latitude;
  double? longitude;
  @override
  void initState() {
    super.initState();
    latitude = widget.existing?.latitude;
    longitude = widget.existing?.longitude;
  }

  Future<void> _chooseLocation({required bool current}) async {
    final selected = await Navigator.of(context).push<SelectedLocation>(
      MaterialPageRoute(
        builder: (_) => LocationPickerScreen(
          useCurrentLocation: current,
          initialLatitude: latitude,
          initialLongitude: longitude,
        ),
      ),
    );
    if (!mounted || selected == null) return;
    setState(() {
      latitude = selected.latitude;
      longitude = selected.longitude;
      address = selected.address ?? '';
      error = null;
    });
  }

  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.existing == null ? '장소 추가' : '장소 수정')),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          OutlinedButton.icon(
            onPressed: () => _chooseLocation(current: true),
            icon: const Icon(Icons.my_location),
            label: const Text('현재 위치 사용'),
          ),
          OutlinedButton.icon(
            onPressed: () => _chooseLocation(current: false),
            icon: const Icon(Icons.map_outlined),
            label: const Text('지도에서 선택'),
          ),
          const SizedBox(height: 16),
          const Text('주소'),
          const SizedBox(height: 4),
          InputDecorator(
            isEmpty: address.isEmpty,
            decoration: const InputDecoration(border: OutlineInputBorder()),
            child: Text(address),
          ),
          if (latitude != null && address.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 4),
              child: Text('주소를 확인할 수 없어요.'),
            ),
          const SizedBox(height: 16),
          TextField(
            controller: name,
            decoration: const InputDecoration(
              labelText: '장소 이름',
              hintText: '예: 집',
            ),
          ),
          if (error != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(error!, style: const TextStyle(color: Colors.red)),
            ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: () {
              if ((latitude == null || longitude == null) && address.isEmpty) {
                setState(() => error = '위치를 선택해 주세요.');
                return;
              }
              if (name.text.trim().isEmpty) {
                setState(() => error = '장소 이름을 입력해 주세요.');
                return;
              }
              Navigator.pop(
                context,
                _Place(
                  widget.id,
                  name.text.trim(),
                  address,
                  latitude: latitude,
                  longitude: longitude,
                ),
              );
            },
            child: const Text('장소 저장'),
          ),
        ],
      ),
    ),
  );
}

class _RoutineEditor extends StatefulWidget {
  const _RoutineEditor({
    required this.id,
    required this.places,
    required this.routines,
    required this.addPlace,
    required this.recentPlaceIds,
    this.existing,
    required this.schedule,
  });
  final int id;
  final List<_Place> places;
  final List<_Routine> routines;
  final Future<void> Function() addPlace;
  final List<int> recentPlaceIds;
  final _Routine? existing;
  final bool schedule;
  @override
  State<_RoutineEditor> createState() => _RoutineEditorState();
}

class _RoutineEditorState extends State<_RoutineEditor> {
  late final TextEditingController name = TextEditingController(
    text: widget.existing?.name,
  );
  late int? origin = widget.existing?.origin;
  late int? destination = widget.existing?.destination;
  late TimeOfDay? wake = widget.existing?.wake;
  late TimeOfDay deadline =
      widget.existing?.deadline ?? const TimeOfDay(hour: 9, minute: 0);
  late Set<int> days = {...?widget.existing?.days};
  String? error;
  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  Future<void> _pickPlace({required bool isOrigin}) async {
    final label = isOrigin ? '출발지' : '도착지';
    final current = isOrigin ? origin : destination;
    const addPlace = -1;
    final byId = {for (final place in widget.places) place.id: place};
    final recent = widget.recentPlaceIds
        .map((id) => byId[id])
        .nonNulls
        .toList();
    final ordered = [
      ...recent,
      ...widget.places.where((place) => !recent.contains(place)),
    ];
    final choice = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: _Colors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) => SafeArea(
        top: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.72,
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '$label 선택',
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          color: _Colors.text,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: '닫기',
                      onPressed: () => Navigator.pop(sheetContext),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
                if (widget.places.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 16),
                    child: Text(
                      '저장된 장소가 없어요.',
                      style: TextStyle(color: _Colors.muted),
                    ),
                  )
                else
                  Flexible(
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: ordered.length,
                      separatorBuilder: (_, _) =>
                          const Divider(height: 1, color: _Colors.outline),
                      itemBuilder: (_, index) {
                        final place = ordered[index];
                        final selected = place.id == current;
                        final showAddress =
                            place.location.isNotEmpty &&
                            place.location != '예시 위치';
                        return ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 8,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          selected: selected,
                          selectedTileColor: const Color(0xffe4efe8),
                          selectedColor: _Colors.forest,
                          title: Text(
                            place.name,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          subtitle: showAddress || index < recent.length
                              ? Text(
                                  index < recent.length
                                      ? '최근 이용한 장소'
                                      : place.location,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(color: _Colors.muted),
                                )
                              : null,
                          trailing: selected ? const Icon(Icons.check) : null,
                          onTap: () => Navigator.pop(sheetContext, place.id),
                        );
                      },
                    ),
                  ),
                const SizedBox(height: 8),
                const Divider(height: 1, color: _Colors.outline),
                const SizedBox(height: 8),
                TextButton.icon(
                  onPressed: () => Navigator.pop(sheetContext, addPlace),
                  icon: const Icon(Icons.add),
                  label: const Text('새 장소 추가'),
                  style: TextButton.styleFrom(
                    alignment: Alignment.centerLeft,
                    minimumSize: const Size(0, 48),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (!mounted || choice == null) return;
    var selected = choice;
    if (choice == addPlace) {
      final previousIds = widget.places.map((place) => place.id).toSet();
      await widget.addPlace();
      if (!mounted) return;
      final added = widget.places
          .where((place) => !previousIds.contains(place.id))
          .firstOrNull;
      if (added == null) return;
      selected = added.id;
    }
    setState(() {
      if (isOrigin) {
        origin = selected;
      } else {
        destination = selected;
      }
      error = null;
    });
  }

  Widget _placeField(String label, int? id, {required bool isOrigin}) {
    final place = widget.places.where((place) => place.id == id).firstOrNull;
    return OutlinedButton(
      onPressed: () => _pickPlace(isOrigin: isOrigin),
      child: Row(
        children: [
          Text(label),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              place?.name ?? '선택',
              textAlign: TextAlign.end,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const Icon(Icons.expand_more),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final conflicts = <int, String>{
      for (final routine in widget.routines.where((r) => r.id != widget.id))
        for (final day in routine.days) day: routine.name,
    };
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.schedule
              ? '일정 설정'
              : widget.existing == null
              ? '아침 루틴 만들기'
              : '아침 루틴 수정',
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            if (!widget.schedule) ...[
              const Text(
                '어떤 아침을 준비할까요?',
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 20),
              TextField(
                controller: name,
                decoration: const InputDecoration(
                  labelText: '루틴 이름',
                  hintText: '예: 출근',
                ),
              ),
              const SizedBox(height: 20),
              _placeField('출발지', origin, isOrigin: true),
              const SizedBox(height: 8),
              _placeField('도착지', destination, isOrigin: false),
              const SizedBox(height: 16),
            ] else ...[
              Text(widget.existing!.name),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('도착 마감 시각'),
                trailing: TextButton(
                  onPressed: () async {
                    final value = await showTimePicker(
                      context: context,
                      initialTime: deadline,
                    );
                    if (value != null && mounted) {
                      setState(() => deadline = value);
                    }
                  },
                  child: Text(deadline.format(context)),
                ),
              ),
              const SizedBox(height: 16),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('기상 시각'),
                trailing: TextButton(
                  onPressed: () async {
                    final value = await showTimePicker(
                      context: context,
                      initialTime: wake ?? const TimeOfDay(hour: 7, minute: 0),
                    );
                    if (value != null && mounted) {
                      setState(() {
                        wake = value;
                        error = null;
                      });
                    }
                  },
                  child: Text(wake?.format(context) ?? '시간 정하기'),
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                '어느 요일에 적용할까요?',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
              ),
              const SizedBox(height: 6),
              const Text(
                '같은 요일에는 하나의 루틴만 적용할 수 있어요.',
                style: TextStyle(color: _Colors.muted),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                children: [
                  for (var i = 1; i <= 7; i++)
                    FilterChip(
                      label: Text(_days[i - 1]),
                      selected: days.contains(i),
                      onSelected: (selected) {
                        if (selected && conflicts.containsKey(i)) {
                          setState(
                            () => error =
                                '${_days[i - 1]}요일은 ‘${conflicts[i]}’ 루틴에 적용 중이에요.',
                          );
                          return;
                        }
                        setState(() {
                          if (selected) {
                            days.add(i);
                          } else {
                            days.remove(i);
                          }
                          error = null;
                        });
                      },
                    ),
                ],
              ),
              if (conflicts.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  [
                    for (final i in conflicts.keys.toList()..sort())
                      '${_days[i - 1]}: ${conflicts[i]}',
                  ].join(' · '),
                  style: const TextStyle(color: _Colors.muted, fontSize: 12),
                ),
              ],
            ],
            if (error != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(error!, style: const TextStyle(color: Colors.red)),
              ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: () {
                if (name.text.trim().isEmpty ||
                    origin == null ||
                    destination == null) {
                  setState(() => error = '이름, 출발지, 도착지를 모두 입력해 주세요.');
                  return;
                }
                if (origin == destination) {
                  setState(() => error = '출발지와 도착지는 서로 다르게 선택해 주세요.');
                  return;
                }
                if (widget.schedule && wake == null) {
                  setState(() => error = '기상 시각을 정해 주세요.');
                  return;
                }
                Navigator.pop(
                  context,
                  _Routine(
                    widget.id,
                    name.text.trim(),
                    origin!,
                    destination!,
                    deadline,
                    {...days},
                    wake: wake,
                  ),
                );
              },
              child: Text(widget.schedule ? '일정 저장' : '루틴 저장'),
            ),
          ],
        ),
      ),
    );
  }
}
