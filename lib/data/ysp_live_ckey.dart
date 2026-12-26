import 'dart:convert';
import 'dart:typed_data';

/// 央视频 liveinfo 所需的自研 cKey 纯 Dart 实现。
///
/// 由第三方 Android 直播应用随包原生库算法逆向还原后用纯 Dart 独立实现，
/// 不依赖任何原生库，Android / iOS / 桌面端共用同一份实现。
///
/// 流程：LCG 生成初始状态 -> 16 轮 TEA 变体 -> 62 轮 8 字节分组加密 ->
/// 32 位滚动校验 -> 16 字节 XOR 掩码 -> 自定义 64 字符表编码 -> 拼接 `--01`。
class YspLiveCKey {
  YspLiveCKey({int? initialState}) : _state = initialState ?? 0;

  static const int _mask = 0xffffffff;
  static const int _lcgA = 0x19660d;
  static const int _lcgC = 0x3c6ef35f;
  static const int _teaDelta = 0x9e3779b9;
  static const int _k0 = 0x05037514;
  static const int _k1 = 0xa136fbb2;
  static const int _k2 = 0xa10b4944;
  static const int _k3 = 0x99d549db;

  static const String _alphabet =
      'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-';
  static final Uint8List _alphaBytes = Uint8List.fromList(_alphabet.codeUnits);

  static const String _templateB =
      'AekAAABCAAAAA21pbmcAQhM/T0b/DwAAAAAABGZjZ28AAAAPVjguMjYuMTAzNC4wMTcxAAoyMDI0MDc4NjAxACBkNTJmNDM5OTRh'
      'NTI3NTg5OTY0MWQ2NWU1YjBkNmU1YQAAAAcAAAAAAAAAAAAAAAAAIGNvbS5jY3R2LnlhbmdzaGlwaW4uYXBwLmFuZHJvaWRwACBj'
      'b20uY2N0di55YW5nc2hpcGluLmFwcC5hbmRyb2lkcAAIQzA3NjRCNUEACDEzNDEzNjhGAAhDMDc2NEI1QQAIMTM0MTM2OEYAPmNv'
      'bS50ZW5jZW50LnZpZGVvbGl0ZS5hbmRyb2lkLmFwcGxpY2F0aW9uLlZpZGVvTGl0ZUFwcGxpY2F0aW9uACBjb20uY2N0di55YW5n'
      'c2hpcGluLmFwcC5hbmRyb2lkcAAHMTAxMTAxMAACMTEACDAwOURGMEE3AAxja2V5LjQuMi4yLjUAIGNvbS5jY3R2LnlhbmdzaGlw'
      'aW4uYXBwLmFuZHJvaWRwAAc0MzMwMzAzAAAAWEI3OUIyMUYyMDgwMDNBRDQzMDg0NkNDMUFFN0UzQjlENkU0MjI3NUM1MzIxQTNB'
      'Q0M1OTNFQkNDNUYyRjZDQUNBNDlEQjk4QUUxOTQ1QzNCQUU0Qjc1OTAA';

  static const String _templateX =
      'ACBkNTJmNDM5OTRhNTI3NTg5OTY0MWQ2NWU1YjBkNmU1YQAAAAAAAAAAAAAAAAAAAARmY2dvAAAAD1Y4LjI2LjEwMzQuMDE3MQAK'
      'MjAyNDA3ODYwMQAAAAAAAAAAAAAA';

  static const String _xorMask = 'hC7tCPBm5upItMqpke1v8w==';

  static final Uint8List _bTemplate = base64.decode(_templateB);
  static final Uint8List _xTemplate = base64.decode(_templateX);
  static final Uint8List _xor = base64.decode(_xorMask);
  // 与原生库一致，固定使用 shifts1=(-8,-16)、shifts0=(-24,-32)。

  /// 全局 LCG 状态，与原生库 .bss 中的状态一样在实例生命周期内延续。
  int _state;

  /// 生成与 `fntick` 同秒的 cKey。
  String generate(int tsSec, String cnlid, String guid) {
    // 1. 初始 LCG（6 次迭代），首个种子为 0x9e3779b9 ^ 栈内初值。
    final seed = _state == 0 ? 0xe1c8a0f9 : _state;
    var x = seed;
    final lcg = List<int>.filled(8, 0);
    for (var j = 0; j < 6; j++) {
      x = (x * _lcgA + _lcgC) & _mask;
      lcg[j] = (x >> 24) & 0xff;
    }
    _state = x;
    lcg[0] = (lcg[0] & 0xf8) | 0x03;
    lcg[6] = 0x01;
    lcg[7] = 0xe9;

    // 2. 初始 TEA（大端读取 lcg 的 8 字节）。
    final v0Init = (lcg[0] << 24) | (lcg[1] << 16) | (lcg[2] << 8) | lcg[3];
    final v1Init = (lcg[4] << 24) | (lcg[5] << 16) | (lcg[6] << 8) | lcg[7];
    var v0 = v0Init;
    var v1 = v1Init;
    var sum = _teaDelta;
    for (var r = 0; r < 16; r++) {
      v0 =
          (v0 +
              ((((v1 << 4) + _k0) & _mask) ^
                  ((v1 + sum) & _mask) ^
                  (((v1 >> 5) + _k1) & _mask))) &
          _mask;
      v1 =
          (v1 +
              ((((v0 << 4) + _k2) & _mask) ^
                  ((v0 + sum) & _mask) ^
                  (((v0 >> 5) + _k3) & _mask))) &
          _mask;
      sum = (sum + _teaDelta) & _mask;
    }
    final c = List<int>.filled(0x1f8, 0);
    c[0] = (v0 >> 24) & 0xff;
    c[1] = (v0 >> 16) & 0xff;
    c[2] = (v0 >> 8) & 0xff;
    c[3] = v0 & 0xff;
    c[4] = (v1 >> 24) & 0xff;
    c[5] = (v1 >> 16) & 0xff;
    c[6] = (v1 >> 8) & 0xff;
    c[7] = v1 & 0xff;

    // 3. 构造明文缓冲区 B 与动态块 X。
    final B = List<int>.from(_bTemplate);
    final X = List<int>.from(_xTemplate);
    final ts = tsSec & _mask;
    B[0x16] = (ts >> 24) & 0xff;
    B[0x17] = (ts >> 16) & 0xff;
    B[0x18] = (ts >> 8) & 0xff;
    B[0x19] = ts & 0xff;
    if (cnlid.length == 10) {
      final bytes = utf8.encode(cnlid);
      if (bytes.length == 10) {
        for (var j = 0; j < 10; j++) {
          X[0x4b + j] = bytes[j];
        }
      }
    }
    if (guid.length == 32) {
      final bytes = utf8.encode(guid);
      if (bytes.length == 32) {
        for (var j = 0; j < 32; j++) {
          X[0x02 + j] = bytes[j];
        }
      }
    }
    for (var j = 0; j < 0x10; j++) {
      B[0x2a + j] = X[0x40 + j];
    }
    for (var j = 0; j < 8; j++) {
      B[0x37 + j] = X[0x4d + j];
    }
    for (var j = 0; j < 0x22; j++) {
      B[0x3f + j] = X[j];
    }

    // 4. 62 轮分组加密；state 拆成 lo/hi 两个 32 位字避免 64 位溢出。
    var stateLo = lcg[0] | (lcg[1] << 8) | (lcg[2] << 16) | (lcg[3] << 24);
    var stateHi = lcg[4] | (lcg[5] << 8) | (lcg[6] << 16) | (lcg[7] << 24);
    for (var i = 1; i <= 62; i++) {
      final k = 8 * i;
      var w16 = _bget(B, k - 5);
      var w17 = _bget(B, k - 4);
      var w1 = _bget(B, k - 3);
      final w15 = _bget(B, k - 2);
      int w14, w3;
      if (i < 0x3e) {
        final w4 = _cget(c, k - 3);
        final w2 = _bget(B, k - 1);
        w3 = _bget(B, k);
        w14 = w4 ^ w2;
      } else {
        w14 = _cget(c, k - 3);
        w3 = 0;
      }
      var w4 = _bget(B, k + 1);
      final w0 = _cget(c, k - 4) ^ w15;
      final w5s = _cget(c, k - 8) ^ _bget(B, k - 6);
      w16 = _cget(c, k - 7) ^ w16;
      w17 = _cget(c, k - 6) ^ w17;
      w3 = _cget(c, k - 2) ^ w3;
      w1 = _cget(c, k - 5) ^ w1;
      w4 = _cget(c, k - 1) ^ w4;

      var a = ((w0 << 24) | (w14 << 16) | (w3 << 8) | w4) & _mask;
      var b = ((w5s << 24) | (w16 << 16) | (w17 << 8) | w1) & _mask;
      var s = _teaDelta;
      for (var r = 0; r < 16; r++) {
        b =
            (b +
                ((((a << 4) + _k0) & _mask) ^
                    ((a + s) & _mask) ^
                    (((a >> 5) + _k1) & _mask))) &
            _mask;
        a =
            (a +
                ((((b << 4) + _k2) & _mask) ^
                    ((b + s) & _mask) ^
                    (((b >> 5) + _k3) & _mask))) &
            _mask;
        s = (s + _teaDelta) & _mask;
      }

      c[k] = (stateLo ^ (b >> 24)) & 0xff;
      c[k + 1] = (b >> 16) & 0xff;
      c[k + 2] = (b >> 8) & 0xff;
      c[k + 3] = b & 0xff;
      c[k + 4] = (a >> 24) & 0xff;
      c[k + 5] = (a >> 16) & 0xff;
      c[k + 6] = (a >> 8) & 0xff;
      c[k + 7] = a & 0xff;

      c[k + 7] ^= (stateHi >> 24) & 0xff;
      c[k + 5] ^= (stateHi >> 8) & 0xff;
      c[k + 6] ^= (stateHi >> 16) & 0xff;
      // SIMD 移位等效：state >> 8 / 16 / 24 / 32 的低 8 位。
      c[k + 1] ^= (stateLo >> 8) & 0xff;
      c[k + 2] ^= (stateLo >> 16) & 0xff;
      c[k + 3] ^= (stateLo >> 24) & 0xff;
      c[k + 4] ^= stateHi & 0xff;

      final newLo =
          (w5s & 0xff) |
          ((w16 & 0xff) << 8) |
          ((w17 & 0xff) << 16) |
          ((w1 & 0xff) << 24);
      final newHi =
          (w0 & 0xff) |
          ((w14 & 0xff) << 8) |
          ((w3 & 0xff) << 16) |
          ((w4 & 0xff) << 24);
      stateLo = newLo;
      stateHi = newHi;
    }

    // 5. 对 B[0:0x1eb] 计算 32 位滚动校验，追加 4 字节到密文尾部。
    var check = 0;
    for (var i = 0; i < 0x1eb; i++) {
      check = (check * 0x83 + B[i]) & _mask;
    }
    final padded = List<int>.filled(0x1fc, 0);
    for (var i = 0; i < 0x1f8; i++) {
      padded[i] = c[i];
    }
    padded[0x1f8] = (check >> 24) & 0x7f;
    padded[0x1f9] = (check >> 16) & 0xff;
    padded[0x1fa] = (check >> 8) & 0xff;
    padded[0x1fb] = check & 0xff;

    // 6. 16 字节循环 XOR 掩码。
    for (var i = 0; i < 0x1fc; i++) {
      padded[i] ^= _xor[i & 0xf];
    }

    // 7. 64 字符表编码前 507 字节（169 组 * 3 -> 676 字符）。
    final out = Uint8List(0x2a8);
    for (var i = 0, o = 0; i < 0x1fb; i += 3, o += 4) {
      final b0 = padded[i];
      final b1 = padded[i + 1];
      final b2 = padded[i + 2];
      out[o] = _alphaBytes[b0 >> 2];
      out[o + 1] = _alphaBytes[((b0 & 3) << 4) | (b1 >> 4)];
      out[o + 2] = _alphaBytes[((b1 & 0xf) << 2) | (b2 >> 6)];
      out[o + 3] = _alphaBytes[b2 & 0x3f];
    }
    // 末尾用异或后的校验低字节再补 2 个字符。
    final tail = padded[0x1fb];
    out[676] = _alphaBytes[tail >> 2];
    out[677] = _alphaBytes[(tail & 3) << 4];
    out[678] = 0;

    var length = 678;
    while (length > 0 && out[length - 1] == 0x3d) {
      length--;
    }
    return '--01${utf8.decode(sublist(out, 0, length))}';
  }

  static int _bget(List<int> B, int idx) =>
      idx >= 0 && idx <= 0x1ea ? B[idx] : 0;

  static int _cget(List<int> c, int idx) =>
      idx >= 0 && idx < c.length ? c[idx] : 0;

  static Uint8List sublist(Uint8List src, int start, int end) =>
      Uint8List.sublistView(src, start, end);
}
