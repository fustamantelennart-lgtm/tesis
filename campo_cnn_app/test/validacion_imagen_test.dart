import 'dart:io';
import 'dart:typed_data';

import 'package:campo_cnn/preprocesamiento.dart';
import 'package:campo_cnn/validacion_imagen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

List<File> _jpegReferencia() => [
      for (final carpeta in ['test/fixtures_jpeg', 'test/fixtures_exif'])
        ...Directory(carpeta)
            .listSync()
            .whereType<File>()
            .where((f) => f.path.toLowerCase().endsWith('.jpg')),
    ];

void main() {
  test('los JPEG completos de referencia no se consideran truncados', () {
    final archivos = _jpegReferencia();
    expect(archivos.length, greaterThanOrEqualTo(10));
    for (final f in archivos) {
      expect(jpegTruncado(f.readAsBytesSync()), isFalse, reason: f.path);
    }
  });

  test('cortar cualquier JPEG de referencia lo marca como truncado', () {
    for (final f in _jpegReferencia()) {
      final b = f.readAsBytesSync();
      for (final fraccion in [0.3, 0.6, 0.95]) {
        final corte = Uint8List.sublistView(b, 0, (b.length * fraccion).floor());
        expect(jpegTruncado(corte), isTrue, reason: '${f.path} al $fraccion');
      }
    }
  });

  test('datos después del EOI (MPO o cámara) no se rechazan', () {
    final a = File('test/fixtures_jpeg/base_420.jpg').readAsBytesSync();
    final mpo = Uint8List.fromList([...a, ...a, 0x53, 0x45, 0x46, 0x54]);
    expect(jpegTruncado(mpo), isFalse);
  });

  test('JPEG progresivo y con miniatura EXIF completos se aceptan', () {
    final imagen = img.Image(width: 64, height: 48);
    for (final p in imagen) {
      p.setRgb(p.x * 4, p.y * 5, 128);
    }
    final jpeg = img.encodeJpg(imagen, quality: 85);
    expect(jpegTruncado(jpeg), isFalse);
  });

  test('preparación verificada rechaza el truncado y conserva el tensor', () {
    final truncado =
        File('test/fixtures_cp/cp17_jpeg_truncado.jpg').readAsBytesSync();
    expect(() => prepararImagenVerificada(truncado), throwsFormatException);
    final completo = File('test/fixtures_jpeg/base_420.jpg').readAsBytesSync();
    expect(prepararImagenVerificada(completo),
        PreparadorImagen.preparar(completo));
    final png = Uint8List.fromList(
        img.encodePng(img.Image(width: 8, height: 8)..clear(img.ColorRgb8(9, 9, 9))));
    expect(prepararImagenVerificada(png), PreparadorImagen.preparar(png));
  });
}
