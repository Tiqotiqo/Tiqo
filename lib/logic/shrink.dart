import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

import 'tiqo_context.dart';

const _side = 1568;
const _light = 900 * 1024;

/// Los servicios reducen por su cuenta lo que pase de aquí: se manda ya a su medida.
Uint8List? shrinkImage(Uint8List bytes) {
  final x = img.decodeImage(bytes);
  if (x == null) return null;
  final flat = img.bakeOrientation(x);
  final big = flat.width > flat.height ? flat.width : flat.height;
  final small = big <= _side ? flat : img.copyResize(flat, width: flat.width >= flat.height ? _side : null, height: flat.height > flat.width ? _side : null, interpolation: img.Interpolation.average);
  if (!small.hasAlpha) return img.encodeJpg(small, quality: 84);
  final onWhite = img.Image(width: small.width, height: small.height)..clear(img.ColorRgb8(255, 255, 255));
  return img.encodeJpg(img.compositeImage(onWhite, small), quality: 84);
}

/// La misma imagen en un formato que entienden todos y sin pasarse de peso. Nulo si no se puede leer.
Future<TiqoFile?> lighter(TiqoFile f) async {
  final b = f.bytes;
  if (!f.isImage || b == null) return f;
  final easy = const {'image/png', 'image/jpeg'}.contains(f.mime);
  if (easy && b.length <= _light) {
    try {
      final info = img.findDecoderForData(b)?.startDecode(b);
      if (info != null && info.width <= _side && info.height <= _side) return f;
    } catch (_) {
      return null;
    }
  }
  try {
    final out = await compute(shrinkImage, b);
    return out == null ? null : TiqoFile(name: f.name, mime: 'image/jpeg', bytes: out);
  } catch (_) {
    return null;
  }
}
