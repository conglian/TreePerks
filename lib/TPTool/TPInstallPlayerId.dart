import 'dart:math';

import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'TPText.dart';

/// The player's local display ID. The leaderboard has its own daily identities.
class TPInstallPlayerId {
  static const _key = 'tp_install_player_id';
  static Future<String>? _pending;

  static Future<String> load() =>
      _pending ??= _readOrCreate().whenComplete(() => _pending = null);

  static Future<String> _readOrCreate() async {
    final preferences = await SharedPreferences.getInstance();
    final saved = preferences.getString(_key);
    if (saved != null && saved.isNotEmpty) return saved;

    final random = Random.secure();
    final digits = List.generate(
      16,
      (index) => index == 0 ? 1 + random.nextInt(9) : random.nextInt(10),
    ).join();
    if (!await preferences.setString(_key, digits)) {
      throw StateError('Unable to save the local player ID');
    }
    return digits;
  }
}

class TPPlayerIdLabel extends StatefulWidget {
  const TPPlayerIdLabel({super.key});

  @override
  State<TPPlayerIdLabel> createState() => _TPPlayerIdLabelState();
}

class _TPPlayerIdLabelState extends State<TPPlayerIdLabel> {
  late final _playerId = TPInstallPlayerId.load();

  @override
  Widget build(BuildContext context) => FutureBuilder<String>(
    future: _playerId,
    builder: (context, snapshot) {
      final id = snapshot.data;
      return id == null
          ? const SizedBox.shrink()
          : TPText(
              text: 'ID: $id',
              size: 12,
              color: const Color(0xFFF9F9F9),
              weight: FontWeight.w400,
              align: TextAlign.start,
            );
    },
  );
}
