import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'TPHomeProgress.dart';

class TPDiceRoll {
  const TPDiceRoll({
    required this.position,
    required this.destination,
    required this.face,
  });

  final int position;
  final int destination;
  final int face;

  bool get landedOnWheel => TPDiceProgress.wheelTiles.contains(destination);
}

typedef _DiceRecord = ({
  int throwsLeft,
  int position,
  int wheelSymbols,
  int wheelMisses,
  int quizCorrectAnswers,
});

/// Stores the board, inventory, and Quiz progress together for every action.
class TPDiceProgress extends ChangeNotifier {
  TPDiceProgress();

  static final instance = TPDiceProgress();
  static const storageKey = 'tp_dice_gameplay';
  static const quizDiceGuideSeenKey = 'tp_quiz_dice_guide_seen';
  static const wheelIntroSeenKey = 'tp_dice_wheel_intro_seen';
  static const initialThrows = 3;
  static const tileCount = 12;
  static const wheelTiles = {1, 5, 9};
  static const correctAnswersPerThrow = 3;
  static const _initial = (
    throwsLeft: initialThrows,
    position: 0,
    wheelSymbols: 0,
    wheelMisses: 0,
    quizCorrectAnswers: 0,
  );

  final _random = Random();
  Future<void>? _pending;
  _DiceRecord _record = _initial;

  int get throwsLeft => _record.throwsLeft;
  int get position => _record.position;
  int get wheelSymbols => _record.wheelSymbols;
  int get quizCorrectAnswers => _record.quizCorrectAnswers;

  Future<void> load() => _run((preferences, record) {});

  /// Restores confirmed tutorial answers without crediting them twice.
  Future<void> syncOnboardingQuizAnswers(int guidedCorrectAnswers) =>
      _run((preferences, record) async {
        if (record.quizCorrectAnswers >= guidedCorrectAnswers) return;
        await _save(preferences, (
          throwsLeft: record.throwsLeft,
          position: record.position,
          wheelSymbols: record.wheelSymbols,
          wheelMisses: record.wheelMisses,
          quizCorrectAnswers: guidedCorrectAnswers,
        ));
      });

  /// Award one throw at every multiple of three cumulative correct answers.
  Future<void> recordCorrectAnswer() => _run((preferences, record) async {
    final answers = record.quizCorrectAnswers + 1;
    final earnedThrow = answers % correctAnswersPerThrow == 0;
    await _save(preferences, (
      throwsLeft: record.throwsLeft + (earnedThrow ? 1 : 0),
      position: record.position,
      wheelSymbols: record.wheelSymbols,
      wheelMisses: record.wheelMisses,
      quizCorrectAnswers: answers,
    ));
  });

  /// On the guaranteed throw, only faces that reach a wheel tile are eligible.
  Future<TPDiceRoll?> roll(int threshold, {Random? random}) {
    _checkThreshold(threshold);
    return _run((preferences, record) async {
      if (record.throwsLeft == 0 || record.wheelSymbols >= threshold) {
        return null;
      }

      final mustFindWheel = record.wheelMisses + 1 >= threshold;
      final faces = [
        for (var face = 1; face <= 6; face++)
          if (!mustFindWheel ||
              wheelTiles.contains((record.position + face) % tileCount))
            face,
      ];
      final face = faces[(random ?? _random).nextInt(faces.length)];
      final roll = TPDiceRoll(
        position: record.position,
        destination: (record.position + face) % tileCount,
        face: face,
      );
      await _save(preferences, (
        throwsLeft: record.throwsLeft - 1,
        position: roll.destination,
        wheelSymbols: record.wheelSymbols + (roll.landedOnWheel ? 1 : 0),
        wheelMisses: roll.landedOnWheel ? 0 : record.wheelMisses + 1,
        quizCorrectAnswers: record.quizCorrectAnswers,
      ));
      return roll;
    });
  }

  /// Ends a wheel with no available reward.
  Future<void> finishWheel(int threshold) {
    _checkThreshold(threshold);
    return _run((preferences, record) async {
      if (record.wheelSymbols < threshold) return;
      await _save(preferences, _afterWheel(record, threshold));
    });
  }

  /// Commits the cleared wheel record alongside its reward in the claim journal.
  Future<bool> settleWheel(
    int threshold,
    Future<bool> Function(String key, List<String> updated) commit,
  ) {
    _checkThreshold(threshold);
    return _run((preferences, record) async {
      if (record.wheelSymbols < threshold) return false;
      if (!await commit(storageKey, _encode(_afterWheel(record, threshold)))) {
        return false;
      }
      _publish(_read(preferences));
      return true;
    });
  }

  static void _checkThreshold(int threshold) {
    if (threshold < 1) {
      throw RangeError.range(threshold, 1, null, 'threshold');
    }
  }

  _DiceRecord _afterWheel(_DiceRecord record, int threshold) => (
    throwsLeft: record.throwsLeft,
    position: record.position,
    wheelSymbols: record.wheelSymbols - threshold,
    wheelMisses: record.wheelMisses,
    quizCorrectAnswers: record.quizCorrectAnswers,
  );

  Future<T> _run<T>(
    FutureOr<T> Function(SharedPreferences preferences, _DiceRecord record)
    action,
  ) {
    Future<T> execute() async {
      final preferences = await SharedPreferences.getInstance();
      await TPHomeProgress.restorePendingClaim(preferences);
      final record = _read(preferences);
      _publish(record);
      return action(preferences, record);
    }

    final result = _pending?.then((_) => execute()) ?? execute();
    late final Future<void> pending;
    void clearQueue() {
      if (identical(_pending, pending)) _pending = null;
    }

    pending = result.then<void>(
      (_) => clearQueue(),
      onError: (Object _, StackTrace _) => clearQueue(),
    );
    _pending = pending;
    return result;
  }

  static _DiceRecord _read(SharedPreferences preferences) {
    final saved = preferences.getStringList(storageKey);
    if (saved == null || saved.length != 5) return _initial;
    final [throwsLeft, position, symbols, misses, quiz] = saved
        .map(int.tryParse)
        .toList();
    if (throwsLeft == null ||
        position == null ||
        symbols == null ||
        misses == null ||
        quiz == null ||
        throwsLeft < 0 ||
        position < 0 ||
        position >= tileCount ||
        symbols < 0 ||
        misses < 0 ||
        quiz < 0) {
      return _initial;
    }
    return (
      throwsLeft: throwsLeft,
      position: position,
      wheelSymbols: symbols,
      wheelMisses: misses,
      // Previous saves stored a 0–2 carry here, which becomes the starting count.
      quizCorrectAnswers: quiz,
    );
  }

  static List<String> _encode(_DiceRecord record) => [
    record.throwsLeft.toString(),
    record.position.toString(),
    record.wheelSymbols.toString(),
    record.wheelMisses.toString(),
    record.quizCorrectAnswers.toString(),
  ];

  Future<void> _save(SharedPreferences preferences, _DiceRecord record) async {
    if (!await preferences.setStringList(storageKey, _encode(record))) {
      await preferences.reload();
      throw StateError('Unable to save dice progress');
    }
    _publish(record);
  }

  void _publish(_DiceRecord record) {
    if (_record == record) return;
    _record = record;
    notifyListeners();
  }
}
