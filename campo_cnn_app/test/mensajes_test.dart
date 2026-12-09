import 'dart:io';

import 'package:campo_cnn/mensajes.dart';
import 'package:campo_cnn/validacion_imagen.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('CP18: permiso de cámara denegado', () {
    test('informa la restricción y no dice que falta la cámara', () {
      final m = mensajeErrorSelector(
          camara: true, codigo: 'camera_access_denied');
      expect(m, contains('Se denegó el permiso de cámara'));
      expect(m, contains('No se registró ninguna consulta'));
      expect(m, isNot(contains('no está disponible')));
      expect(permisoDenegado('camera_access_denied'), isTrue);
    });

    test('cámara ausente y galería denegada tienen mensajes propios', () {
      expect(
          mensajeErrorSelector(camara: true, codigo: 'no_available_camera'),
          contains('no está disponible en este dispositivo'));
      expect(mensajeErrorSelector(camara: false, codigo: 'photo_access_denied'),
          contains('Se denegó el acceso a las fotos'));
      expect(permisoDenegado('no_available_camera'), isFalse);
      expect(mensajeErrorSelector(camara: false, codigo: 'otro'),
          contains('No se pudo abrir la galería'));
    });
  });

  group('CP17: archivos que se copian al teléfono no son decodificables', () {
    for (final nombre in [
      'cp17_jpeg_truncado.jpg',
      'cp17_jpeg_corrupto.jpg',
      'cp17_no_es_imagen.jpg',
    ]) {
      test('$nombre no produce tensor', () {
        final bytes = File('test/fixtures_cp/$nombre').readAsBytesSync();
        expect(() => prepararImagenVerificada(bytes), throwsA(anything));
      });
    }

    test('el mensaje es legible y aclara que no se guardó diagnóstico', () {
      const e = ImagenIlegible('FormatException: JPEG no admitido');
      expect('$e', mensajeImagenIlegible);
      expect(mensajeImagenIlegible, contains('No se guardó ningún diagnóstico'));
    });
  });
}
