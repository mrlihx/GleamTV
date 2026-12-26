import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

/// 央视频 BK 线路 cKey 生成器。
/// 算法依据 fqw000/CCTV 的 MIT 许可实现（src/fetch/bk.py），详见 THIRD_PARTY_NOTICES.md。
class YspCKey {
  const YspCKey({
    required this.value,
    required this.guid,
    required this.ts,
    required this.flowId,
  });

  final String value;
  final String guid;
  final int ts;
  final String flowId;
}

const int _ckPlatform = 4330403;
const String _ckAppVer = 'V8.22.1035.3031';
const List<int> _teaKey = [
  0x59,
  0xb2,
  0xf7,
  0xcf,
  0x72,
  0x5e,
  0xf4,
  0x3c,
  0x34,
  0xfd,
  0xd7,
  0xc1,
  0x23,
  0x41,
  0x1e,
  0xd3,
];
const List<int> _guardKey = [
  0x11,
  0x0d,
  0xbe,
  0xc1,
  0x0c,
  0x23,
  0xe7,
  0xd2,
  0xe5,
  0x6a,
  0x1c,
  0xad,
  0x69,
  0x14,
  0xef,
  0x1b,
];
const List<int> _xorKey = [
  132,
  46,
  237,
  8,
  240,
  102,
  230,
  234,
  72,
  180,
  202,
  169,
  145,
  237,
  111,
  243,
];
const List<int> _guardXorKey = [179, 201, 83, 160, 105, 19, 173, 77];

YspCKey generateYspCKey(String channelId, {int? timestamp, Random? random}) {
  final rng = random ?? Random.secure();
  final ts = timestamp ?? DateTime.now().millisecondsSinceEpoch ~/ 1000;
  final guid = _hex(_randomBytes(rng, 16));
  final guard = _ckGuard(ts, guid, rng);
  final uid = _hex(_randomBytes(rng, 4)).toUpperCase();

  final body = _concat([
    _hexBytes('0000004200000004000004d2'),
    _u32(_ckPlatform),
    _u32(0),
    _u32(ts),
    _lp('dcgh'),
    _lp('_zj1A5Gh6QYcxWjIUGos2w=='),
    _lp(_ckAppVer),
    _lp(channelId),
    _lp(guid),
    _u32(1),
    _u32(1),
    _lp(uid),
    _lp('nil'),
    _lp('57eab0c4-2c58-44c6-8ae9-dd2757525dc5'),
    _lp('nil'),
    _lp('v0.1.000'),
    _lp('com.cctv.yangshipin.app.iphone'),
    _lp('$_ckPlatform'),
    _lp('ex_json_bus'),
    _lp('ex_json_vs'),
    _lp(guard),
  ]);

  final packet = Uint8List.fromList(_concat([_u16(body.length), body]));
  final checksum = _cksum(packet);
  packet[18] = (checksum >> 24) & 0xff;
  packet[19] = (checksum >> 16) & 0xff;
  packet[20] = (checksum >> 8) & 0xff;
  packet[21] = checksum & 0xff;

  final encrypted = _concat([
    _teaPacket(packet, _teaKey, rng),
    _u32(_cksum(packet)),
  ]);
  for (var i = 0; i < encrypted.length; i++) {
    encrypted[i] ^= _xorKey[i & 15];
  }
  final encoded = base64
      .encode(encrypted)
      .replaceAll('+', '_')
      .replaceAll('/', '-')
      .replaceAll('=', '');
  final flowId =
      '${_uuidV4(rng).replaceAll('-', '').toUpperCase()}_$_ckPlatform';

  return YspCKey(value: '--01$encoded', guid: guid, ts: ts, flowId: flowId);
}

String _ckGuard(int ts, String guid, Random rng) {
  String tail(String value) =>
      value.length >= 5 ? value.substring(value.length - 5) : '';
  final body = _concat([
    _u32(ts),
    _lp(tail(guid)),
    _lp(tail('null')),
    _lp(tail('null')),
    _lp('-1'),
  ]);
  final plain = _lp(body);
  final encrypted = _concat([
    _teaPacket(plain, _guardKey, rng),
    _u32(_cksum(plain)),
  ]);
  for (var i = 0; i < encrypted.length; i++) {
    encrypted[i] ^= _guardXorKey[i & 7];
  }
  return _hex(encrypted).toUpperCase();
}

int _u32c(int v) => v & 0xffffffff;

Uint8List _teaBlock(List<int> block, List<int> key) {
  final data = ByteData.sublistView(Uint8List.fromList(block));
  final k = ByteData.sublistView(Uint8List.fromList(key));
  var y = data.getUint32(0);
  var z = data.getUint32(4);
  final k0 = k.getUint32(0),
      k1 = k.getUint32(4),
      k2 = k.getUint32(8),
      k3 = k.getUint32(12);
  var sum = 0;
  for (var i = 0; i < 16; i++) {
    sum = _u32c(sum + 2654435769);
    y = _u32c(
      y + (_u32c(_u32c(z << 4) + k0) ^ _u32c(z + sum) ^ _u32c((z >> 5) + k1)),
    );
    z = _u32c(
      z + (_u32c(_u32c(y << 4) + k2) ^ _u32c(y + sum) ^ _u32c((y >> 5) + k3)),
    );
  }
  final out = ByteData(8)
    ..setUint32(0, y)
    ..setUint32(4, z);
  return out.buffer.asUint8List();
}

Uint8List _teaPacket(List<int> data, List<int> key, Random rng) {
  final pad = (8 - (data.length + 10) % 8) % 8;
  final plain = <int>[(rng.nextInt(256) & 0xf8) | pad];
  for (var i = 0; i < pad; i++) {
    plain.add(rng.nextInt(256));
  }
  plain.add(rng.nextInt(256));
  plain.add(rng.nextInt(256));
  plain.addAll(data);
  plain.addAll(List<int>.filled(7, 0));

  final output = <int>[];
  var previousPlain = List<int>.filled(8, 0);
  var previousCipher = List<int>.filled(8, 0);
  for (var off = 0; off < plain.length; off += 8) {
    final mixed = List<int>.generate(
      8,
      (i) => plain[off + i] ^ previousCipher[i],
    );
    final encrypted = _teaBlock(mixed, key);
    final cipher = List<int>.generate(
      8,
      (i) => encrypted[i] ^ previousPlain[i],
    );
    output.addAll(cipher);
    previousPlain = mixed;
    previousCipher = cipher;
  }
  return Uint8List.fromList(output);
}

int _cksum(List<int> buffer) {
  var value = 0;
  for (final b in buffer) {
    value = (131 * value + b) & 0x7fffffff;
  }
  return value;
}

Uint8List _lp(Object value) {
  final bytes = value is String ? utf8.encode(value) : value as List<int>;
  return _concat([_u16(bytes.length), bytes]);
}

Uint8List _u16(int value) =>
    Uint8List.fromList([(value >> 8) & 0xff, value & 0xff]);

Uint8List _u32(int value) => Uint8List.fromList([
  (value >> 24) & 0xff,
  (value >> 16) & 0xff,
  (value >> 8) & 0xff,
  value & 0xff,
]);

Uint8List _concat(List<List<int>> chunks) {
  final builder = BytesBuilder(copy: false);
  for (final chunk in chunks) {
    builder.add(chunk);
  }
  return builder.takeBytes();
}

Uint8List _randomBytes(Random rng, int count) =>
    Uint8List.fromList(List<int>.generate(count, (_) => rng.nextInt(256)));

String _hex(List<int> bytes) =>
    bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

Uint8List _hexBytes(String value) => Uint8List.fromList(
  List<int>.generate(
    value.length ~/ 2,
    (i) => int.parse(value.substring(i * 2, i * 2 + 2), radix: 16),
  ),
);

String _uuidV4(Random rng) {
  final b = _randomBytes(rng, 16);
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  final h = _hex(b);
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
}
