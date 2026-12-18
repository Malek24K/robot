import 'dart:convert';
import 'dart:typed_data';
import 'package:cryptography/cryptography.dart';
import 'package:pointycastle/export.dart' as pc;
import 'package:vimo/core/utils.dart';

/// Minimal bounded protobuf codec for Espressif's session.proto/sec1.proto.
/// No custom cryptographic scheme: Security 1 X25519 + SHA256(PoP) + AES-CTR.
class ProtoFields {
  ProtoFields(List<int> input) {
    if (input.length > 512) throw const FormatException('Oversized session');
    var i = 0;
    int readVarint() {
      var n = 0;
      for (var shift = 0; shift < 63; shift += 7) {
        if (i >= input.length) throw const FormatException('Truncated varint');
        final b = input[i++];
        n |= (b & 127) << shift;
        if (b < 128) return n;
      }
      throw const FormatException('Invalid varint');
    }

    while (i < input.length) {
      final tag = readVarint(), field = tag >> 3, type = tag & 7;
      if (field == 0 || values.containsKey(field))
        throw const FormatException('Invalid field');
      if (type == 0) {
        values[field] = readVarint();
      } else if (type == 2) {
        final n = readVarint();
        if (n > input.length - i)
          throw const FormatException('Truncated field');
        values[field] = Uint8List.fromList(input.sublist(i, i + n));
        i += n;
      } else {
        throw const FormatException('Unsupported wire type');
      }
    }
  }
  final Map<int, Object> values = {};
  int number(int field) => values[field] is int ? values[field]! as int : 0;
  Uint8List bytes(int field) =>
      values[field] is Uint8List ? values[field]! as Uint8List : Uint8List(0);
  static List<int> varint(int n) {
    final out = <int>[];
    do {
      final b = n & 127;
      n >>= 7;
      out.add(b | (n > 0 ? 128 : 0));
    } while (n > 0);
    return out;
  }

  static List<int> integer(int f, int n) => [...varint(f << 3), ...varint(n)];
  static List<int> data(int f, List<int> b) => [
    ...varint((f << 3) | 2),
    ...varint(b.length),
    ...b,
  ];
}

class ProvisioningSecurity {
  pc.SICStreamCipher? _stream;
  bool _authenticated = false;
  static bool sameBytes(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    var difference = 0;
    for (var i = 0; i < a.length; i++) {
      difference |= a[i] ^ b[i];
    }
    return difference == 0;
  }

  List<int> _packet(int type, int field, List<int> nested) => [
    ...ProtoFields.integer(2, 1),
    ...ProtoFields.data(11, [
      ...ProtoFields.integer(1, type),
      ...ProtoFields.data(field, nested),
    ]),
  ];
  ProtoFields _response(List<int> bytes, int expectedType, int field) {
    final session = ProtoFields(bytes);
    if (session.number(2) != 1)
      throw const FormatException('Security downgrade rejected');
    final payload = ProtoFields(session.bytes(11));
    if (payload.number(1) != expectedType)
      throw const FormatException('Unexpected handshake');
    final response = ProtoFields(payload.bytes(field));
    if (response.number(1) != 0)
      throw const AppFailure(
        'رمز الربط غير صحيح. أعد الاتصال وأدخل الرمز الظاهر على فيمو.',
      );
    return response;
  }

  Uint8List _crypt(List<int> value) {
    final cipher = _stream;
    if (cipher == null) throw StateError('No cipher');
    final input = Uint8List.fromList(value), output = Uint8List(value.length);
    cipher.processBytes(input, 0, input.length, output, 0);
    return output;
  }

  Future<void> authenticate(
    String pin,
    Future<List<int>> Function(List<int>) exchange, {
    SimpleKeyPair? testKeyPair,
  }) async {
    dispose();
    if (!RegExp(r'^\d{8}$').hasMatch(pin))
      throw const AppFailure('أدخل الأرقام الثمانية الظاهرة على شاشة فيمو.');
    try {
      final algorithm = X25519();
      final keys = testKeyPair ?? await algorithm.newKeyPair();
      final public = await keys.extractPublicKey();
      final first = _response(
        await exchange(_packet(0, 20, ProtoFields.data(1, public.bytes))),
        1,
        21,
      );
      final remote = first.bytes(2), iv = first.bytes(3);
      if (remote.length != 32 || iv.length != 16)
        throw const FormatException('Invalid key sizes');
      final secret = await algorithm.sharedSecretKey(
        keyPair: keys,
        remotePublicKey: SimplePublicKey(remote, type: KeyPairType.x25519),
      );
      final key = await secret.extractBytes();
      if (key.every((v) => v == 0))
        throw const FormatException('Invalid shared key');
      final hash = await Sha256().hash(utf8.encode(pin));
      final mixed = Uint8List.fromList(
        List.generate(32, (i) => key[i] ^ hash.bytes[i]),
      );
      _stream = pc.SICStreamCipher(pc.AESEngine())
        ..init(true, pc.ParametersWithIV(pc.KeyParameter(mixed), iv));
      final second = _response(
        await exchange(_packet(2, 22, ProtoFields.data(2, _crypt(remote)))),
        3,
        23,
      );
      final verification = second.bytes(3);
      if (verification.length != 32 ||
          !sameBytes(_crypt(verification), public.bytes)) {
        throw const AppFailure(
          'رمز الربط غير صحيح أو انقطع الاتصال. أعد المحاولة.',
        );
      }
      _authenticated = true;
    } catch (_) {
      dispose();
      rethrow;
    }
  }

  Uint8List encrypt(List<int> bytes) {
    if (!_authenticated) throw StateError('Unauthenticated session');
    return _crypt(bytes);
  }

  Uint8List decrypt(List<int> bytes) => encrypt(bytes);
  void dispose() {
    _stream = null;
    _authenticated = false;
  }
}
