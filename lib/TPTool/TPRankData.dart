import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'TPLogger.dart';
import 'TPPaymentConfig.dart';

const _rankGroupSize = 10;
const _stealsPerGroup = 6;

class TPUserData {
  static const avatarCount = 64;

  final int id;
  final String username;
  final double totalEarning;
  final int adsWatched;
  final int? avatarIndex;
  final bool canSteal;

  const TPUserData({
    required this.id,
    required this.username,
    required this.totalEarning,
    required this.adsWatched,
    this.avatarIndex,
    this.canSteal = false,
  });

  String get avatarAsset {
    final index = avatarIndex;
    if (index == null || index < 1 || index > avatarCount) {
      return 'assets/image/home/tp_home_rank_avatar.png';
    }
    final suffix = index.toString().padLeft(2, '0');
    return 'assets/image/rank_avatars/tp_rank_avatar_$suffix.png';
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'username': username,
    'totalEarning': totalEarning,
    'adsWatched': adsWatched,
    'avatarIndex': avatarIndex,
    'canSteal': canSteal,
  };

  factory TPUserData.fromJson(Map<String, dynamic> json) {
    return TPUserData(
      id: json['id'] is int ? json['id'] : int.parse(json['id'].toString()),
      username: json['username'].toString(),
      totalEarning: json['totalEarning'] is double
          ? json['totalEarning']
          : double.parse(json['totalEarning'].toString()),
      adsWatched: json['adsWatched'] is int
          ? json['adsWatched']
          : int.parse(json['adsWatched'].toString()),
      avatarIndex: json['avatarIndex'] as int?,
      canSteal:
          json['canSteal'] as bool? ??
          ((json['availableRewardCents'] as num? ?? 0) > 0),
    );
  }
}

class TPUserDataManager {
  static const _userCount = 56;
  static const _nameCharacters =
      'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
  static const String _lastUpdateKey = 'lastUpdate';
  static const String _dataKey = 'TPUserData';
  static const String _dayKey = 'tp_rank_day';
  static Future<List<TPUserData>>? _pending;

  static String dayKey(DateTime date) =>
      '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
  static DateTime nextRefreshAt(DateTime now) =>
      DateTime(now.year, now.month, now.day + 1);
  static final Random _random = Random();

  /// 生成随机用户数据
  static List<TPUserData> generatePSUserData() {
    final avatars = List.generate(TPUserData.avatarCount, (i) => i + 1)
      ..shuffle(_random);
    final usernames = <String>{};
    final withdrawalCents = (TPPaymentConfig.firstWithdrawalAmount * 100)
        .round();
    final earningCents = List.generate(
      _userCount,
      (index) => index < 3
          ? withdrawalCents + 1 + _random.nextInt(10000)
          : 6000 + _random.nextInt(withdrawalCents - 6000 + 1),
    )..sort((a, b) => b.compareTo(a));
    final ads = List.generate(
      _userCount,
      (index) =>
          index < 3 ? 101 + _random.nextInt(100) : 30 + _random.nextInt(69),
    )..sort((a, b) => b.compareTo(a));
    final stealable = <int>{0};
    for (var start = 0; start < _userCount; start += _rankGroupSize) {
      final end = min(start + _rankGroupSize, _userCount);
      final first = start == 0 ? 1 : start;
      final group = List.generate(end - first, (index) => first + index)
        ..shuffle(_random);
      final quota = (end - start) * _stealsPerGroup ~/ _rankGroupSize;
      stealable.addAll(group.take(quota - (start == 0 ? 1 : 0)));
    }

    return List.generate(_userCount, (index) {
      final cents = earningCents[index];
      return TPUserData(
        id: index,
        username: _nextUsername(usernames),
        totalEarning: cents / 100,
        adsWatched: ads[index],
        avatarIndex: avatars[index],
        canSteal: stealable.contains(index),
      );
    });
  }

  static String _nextUsername(Set<String> used) {
    String username;
    do {
      final suffix = List.generate(
        6,
        (_) => _nameCharacters[_random.nextInt(_nameCharacters.length)],
      ).join();
      username = 'Player_$suffix';
    } while (!used.add(username));
    return username;
  }

  /// 保存数据到本地
  static Future<void> savePSUserData(
    List<TPUserData> data, {
    DateTime? now,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    List<String> jsonList = data.map((e) => jsonEncode(e.toJson())).toList();
    await prefs.setStringList(_dataKey, jsonList);
    final timestamp = now ?? DateTime.now();
    await prefs.setString(_lastUpdateKey, timestamp.toIso8601String());
    await prefs.setString(_dayKey, dayKey(timestamp));
  }

  /// 加载本地数据
  static Future<List<TPUserData>> loadPSUserData() async {
    final prefs = await SharedPreferences.getInstance();
    List<String>? jsonList = prefs.getStringList(_dataKey);
    if (jsonList == null) return [];

    return jsonList.map((e) {
      Map<String, dynamic> map = jsonDecode(e);
      return TPUserData.fromJson(map);
    }).toList();
  }

  /// 按设备当地日期刷新；冷启动、回前台、零点回调共享同一份当天数据。
  /// 串行处理并发请求，避免零点或重新进入首页时生成两份排行榜。
  static Future<List<TPUserData>> getPSUserData({DateTime? now}) {
    Future<List<TPUserData>> read() => _loadDaily(now ?? DateTime.now());
    final previous = _pending;
    final readResult = previous == null
        ? read()
        : previous.then((_) => read(), onError: (_) => read());
    late final Future<List<TPUserData>> pending;
    pending = readResult.whenComplete(() {
      if (identical(_pending, pending)) _pending = null;
    });
    _pending = pending;
    return pending;
  }

  static Future<List<TPUserData>> _loadDaily(DateTime now) async {
    final prefs = await SharedPreferences.getInstance();
    final lastUpdate = DateTime.tryParse(prefs.getString(_lastUpdateKey) ?? '');
    final savedDay =
        prefs.getString(_dayKey) ??
        (lastUpdate == null ? null : dayKey(lastUpdate.toLocal()));
    if (savedDay == dayKey(now)) {
      try {
        final saved = await loadPSUserData();
        final avatarIndexes = saved.map((user) => user.avatarIndex).toSet();
        if (saved.length == _userCount &&
            avatarIndexes.length == _userCount &&
            avatarIndexes.every(
              (index) =>
                  index != null &&
                  index >= 1 &&
                  index <= TPUserData.avatarCount,
            )) {
          return saved;
        }
      } catch (_) {
        // 损坏或不完整的缓存按当天重新生成，避免首页索引越界。
      }
    }
    final data = generatePSUserData();
    await savePSUserData(data, now: now);
    return data;
  }
}

/// 在当天榜单内记录偷取名额，按 App 前台经过的秒数补位。
class TPRankStealSchedule {
  static const _storageKey = 'tp_rank_steals';
  static const _checkpointSeconds = 30;
  static const _minimumCooldown = 300;
  static const _maximumCooldown = 420;
  final List<TPUserData> players;
  final SharedPreferences _preferences;
  final _random = Random();
  final Set<int> _available;
  final List<({int index, int readyAt})> _refills = [];
  int _elapsed = 0;
  int _savedAt = 0;

  TPRankStealSchedule._(this.players, this._preferences)
    : _available = {
        for (final (index, player) in players.indexed)
          if (index == 0 || player.canSteal) index,
      };

  static Future<TPRankStealSchedule> load(List<TPUserData> players) async {
    final preferences = await SharedPreferences.getInstance();
    final schedule = TPRankStealSchedule._(players, preferences);
    schedule._restore();
    return schedule;
  }

  bool canSteal(TPUserData player) => _available.contains(_indexOf(player));

  /// 普通名额用掉后暂时隐藏。榜首固定保留入口，计时到期时轮换同组其他名额。
  bool use(TPUserData player) {
    final index = _indexOf(player);
    if (!_available.contains(index)) return false;
    if (index != 0) _available.remove(index);
    _refills.add((
      index: index,
      readyAt:
          _elapsed +
          _minimumCooldown +
          _random.nextInt(_maximumCooldown - _minimumCooldown + 1),
    ));
    _save();
    return true;
  }

  void advance(int foregroundSeconds) {
    if (_refills.isEmpty || foregroundSeconds <= 0) return;
    _elapsed += foregroundSeconds;
    final due = _refills.where((entry) => entry.readyAt <= _elapsed).toList()
      ..sort((a, b) => a.readyAt.compareTo(b.readyAt));
    for (final entry in due) {
      _refills.remove(entry);
      _refill(entry.index);
    }
    if (due.isNotEmpty || _elapsed - _savedAt >= _checkpointSeconds) _save();
  }

  void checkpoint() {
    if (_elapsed != _savedAt) _save();
  }

  int _indexOf(TPUserData player) =>
      players.indexWhere((entry) => entry.username == player.username);

  void _refill(int used) {
    final start = (used ~/ _rankGroupSize) * _rankGroupSize;
    final end = min(start + _rankGroupSize, players.length);
    final waiting = _refills.map((entry) => entry.index).toSet();
    final group = List.generate(end - start, (index) => start + index);
    final candidates = group
        .where(
          (index) =>
              index != used &&
              !_available.contains(index) &&
              !waiting.contains(index),
        )
        .toList();
    if (used == 0) {
      final active = group
          .where((index) => index != 0 && _available.contains(index))
          .toList();
      if (active.isEmpty || candidates.isEmpty) return;
      _available.remove(active[_random.nextInt(active.length)]);
    }
    _available.add(
      candidates.isEmpty
          ? used
          : candidates[_random.nextInt(candidates.length)],
    );
  }

  void _restore() {
    final saved = _preferences.getString(_storageKey);
    if (saved == null || players.isEmpty) return;
    try {
      final data = jsonDecode(saved) as Map<String, dynamic>;
      if (data['leader'] != players.first.username) return;
      final available = (data['available'] as List).cast<int>();
      final refills = (data['refills'] as List)
          .map(
            (entry) => (
              index: entry['index'] as int,
              readyAt: entry['seconds'] as int,
            ),
          )
          .toList();
      if (available.any((index) => index < 0 || index >= players.length) ||
          refills.any(
            (entry) =>
                entry.index < 0 ||
                entry.index >= players.length ||
                entry.readyAt <= 0 ||
                entry.readyAt > _maximumCooldown,
          )) {
        return;
      }
      _available
        ..clear()
        ..addAll(available)
        ..add(0);
      _refills.addAll(refills);
    } catch (_) {
      // 损坏的偷取快照回退至当天榜单初始名额。
    }
  }

  void _save() {
    _savedAt = _elapsed;
    unawaited(
      _preferences
          .setString(
            _storageKey,
            jsonEncode({
              'leader': players.first.username,
              'available': _available.toList(),
              'refills': [
                for (final entry in _refills)
                  {'index': entry.index, 'seconds': entry.readyAt - _elapsed},
              ],
            }),
          )
          .then<void>(
            (saved) {
              if (!saved) {
                ASLogger.instance.warning('Unable to save rank steal progress');
              }
            },
            onError: (Object error) {
              ASLogger.instance.warning(
                'Unable to save rank steal progress: $error',
              );
            },
          ),
    );
  }
}

/// 前台精确计时到下一个当地零点；后台停止计时，返回时补做日期检查。
class TPDailyRankRefresher with WidgetsBindingObserver {
  final Future<void> Function() onRefresh;
  final DateTime Function() now;
  Timer? _timer;
  String? _shownDay;
  bool _active = false;
  bool _disposed = false;
  Future<void> _pending = Future.value();

  TPDailyRankRefresher({required this.onRefresh, DateTime Function()? now})
    : now = now ?? DateTime.now;

  void start() {
    WidgetsBinding.instance.addObserver(this);
    _active = true;
    _refreshAndPlan();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _active = state == AppLifecycleState.resumed;
    _timer?.cancel();
    if (_active) _refreshAndPlan();
  }

  void _refreshAndPlan() {
    _pending = _pending
        .then((_) async {
          if (_disposed || !_active) return;
          final day = TPUserDataManager.dayKey(now());
          if (_shownDay != day) {
            await onRefresh();
            if (_disposed || !_active) return;
            _shownDay = day;
            if (TPUserDataManager.dayKey(now()) != day) {
              _refreshAndPlan();
              return;
            }
          }
          _timer?.cancel();
          final current = now();
          _timer = Timer(
            TPUserDataManager.nextRefreshAt(current).difference(current),
            _refreshAndPlan,
          );
        })
        .catchError((Object error, StackTrace stack) {
          if (!_disposed && _active) {
            _timer = Timer(const Duration(seconds: 1), _refreshAndPlan);
          }
          FlutterError.reportError(
            FlutterErrorDetails(
              exception: error,
              stack: stack,
              library: 'TreePerks daily rankings',
            ),
          );
        });
  }

  void dispose() {
    _disposed = true;
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
  }
}
