import 'dart:convert';
import 'dart:typed_data';

enum PaperWidth { mm58, mm80 }

enum EscPosAlign { left, center, right }

/// Pure-Dart ESC/POS byte builder for thermal receipts.
class EscPosBuilder {
  final List<int> _buf = [];
  final int _cols;

  EscPosBuilder(PaperWidth width) : _cols = width == PaperWidth.mm58 ? 32 : 48;

  EscPosBuilder init() {
    _buf.addAll([0x1B, 0x40]);
    return this;
  }

  EscPosBuilder text(
    String text, {
    EscPosAlign align = EscPosAlign.left,
    bool bold = false,
    bool underline = false,
    bool doubleHeight = false,
    bool doubleWidth = false,
  }) {
    _setAlign(align);
    _buf.addAll([0x1B, 0x45, bold ? 1 : 0]);
    _buf.addAll([0x1B, 0x2D, underline ? 1 : 0]);
    final size = (doubleHeight ? 0x01 : 0x00) | (doubleWidth ? 0x10 : 0x00);
    _buf.addAll([0x1D, 0x21, size]);
    _buf.addAll(_encodeText(text));
    _buf.add(0x0A);
    _buf.addAll([0x1B, 0x45, 0, 0x1B, 0x2D, 0, 0x1D, 0x21, 0]);
    return this;
  }

  EscPosBuilder row(String left, String right) {
    final available = _cols - left.length - right.length;
    final separator = available > 0 ? ' ' * available : ' ';
    _buf.addAll(_encodeText('$left$separator$right'));
    _buf.add(0x0A);
    return this;
  }

  EscPosBuilder hr() {
    _buf.addAll(_encodeText('-' * _cols));
    _buf.add(0x0A);
    return this;
  }

  EscPosBuilder feed([int lines = 1]) {
    _buf.addAll([0x1B, 0x64, lines.clamp(0, 255).toInt()]);
    return this;
  }

  EscPosBuilder cut() {
    _buf.addAll([0x1D, 0x56, 0x42, 0x00]);
    return this;
  }

  EscPosBuilder qrCode(String data, {int moduleSize = 5}) {
    final bytes = utf8.encode(data);
    final len = bytes.length + 3;
    final safeModuleSize = moduleSize.clamp(1, 16).toInt();

    _setAlign(EscPosAlign.center);
    _buf.addAll([0x1D, 0x28, 0x6B, 4, 0, 0x31, 0x41, 0x32, 0x00]);
    _buf.addAll([0x1D, 0x28, 0x6B, 3, 0, 0x31, 0x43, safeModuleSize]);
    _buf.addAll([0x1D, 0x28, 0x6B, 3, 0, 0x31, 0x45, 0x30]);
    _buf.addAll([0x1D, 0x28, 0x6B, len & 0xFF, (len >> 8) & 0xFF, 0x31, 0x50, 0x30]);
    _buf.addAll(bytes);
    _buf.addAll([0x1D, 0x28, 0x6B, 3, 0, 0x31, 0x51, 0x30]);
    _setAlign(EscPosAlign.left);
    return this;
  }

  Uint8List build() => Uint8List.fromList(_buf);

  void _setAlign(EscPosAlign align) {
    final value = switch (align) {
      EscPosAlign.left => 0,
      EscPosAlign.center => 1,
      EscPosAlign.right => 2,
    };
    _buf.addAll([0x1B, 0x61, value]);
  }

  List<int> _encodeText(String text) {
    try {
      return latin1.encode(text);
    } on FormatException {
      return utf8.encode(text);
    }
  }
}
