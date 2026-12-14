import 'dart:convert';
import 'dart:typed_data';

import 'package:encrypt/encrypt.dart';

class TPQuizQuestion {
  const TPQuizQuestion({
    required this.prompt,
    required this.options,
    required this.correctIndex,
  });

  final String prompt;
  final List<String> options;
  final int correctIndex;
}

class TPQuizQuestionBank {
  static const asset = 'assets/File/tp_quiz_bank.enc';
  static const _nonceLength = 12;
  static const _tagLength = 16;
  // The bundled key keeps the asset out of plaintext and enables offline play.
  static final _cipher = Encrypter(
    AES(
      Key.fromBase64('qHFt/kPNBRBL2wRcjUFvJ4+61KlBc4JlytALCpw22cc='),
      mode: AESMode.gcm,
    ),
  );

  static Uint8List encode(String json) {
    _parse(json);
    final nonce = IV.fromSecureRandom(_nonceLength);
    final encrypted = _cipher.encrypt(json, iv: nonce);
    return Uint8List.fromList([...nonce.bytes, ...encrypted.bytes]);
  }

  static List<TPQuizQuestion> decode(Uint8List data) {
    if (data.length <= _nonceLength + _tagLength) {
      throw const FormatException('The encrypted Quiz bank is incomplete.');
    }
    final nonce = IV(Uint8List.sublistView(data, 0, _nonceLength));
    final encrypted = Encrypted(Uint8List.sublistView(data, _nonceLength));
    return _parse(_cipher.decrypt(encrypted, iv: nonce));
  }

  static List<TPQuizQuestion> _parse(String json) {
    final records = jsonDecode(json);
    if (records is! List || records.isEmpty) {
      throw const FormatException('The Quiz bank must contain questions.');
    }
    return List.unmodifiable(
      records.map((record) {
        if (record
            case {
              'question': final String prompt,
              'a': final String first,
              'b': final String second,
              'answer': final String answer,
            }
            when prompt.trim().isNotEmpty &&
                first.trim().isNotEmpty &&
                second.trim().isNotEmpty &&
                (answer == 'a' || answer == 'b')) {
          return TPQuizQuestion(
            prompt: prompt,
            options: List.unmodifiable([first, second]),
            correctIndex: answer == 'a' ? 0 : 1,
          );
        }
        throw const FormatException('Invalid question in the Quiz bank.');
      }),
    );
  }
}
