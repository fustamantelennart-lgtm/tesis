import 'dart:typed_data';

import 'decodificador_jpeg.dart';
import 'preprocesamiento.dart';

/// Indica si un JPEG termina antes de su marcador EOI (archivo truncado).
///
/// libjpeg-turbo, y el decodificador que lo reproduce, completan con relleno
/// los datos que faltan; Pillow, usado en Colab, rechaza esos archivos con
/// «image file is truncated». La app los rechaza para no guardar un
/// diagnóstico sobre una fotografía incompleta (CP17).
///
/// Es conservadora: si la estructura no se reconoce devuelve `false` y deja
/// que el decodificador decida. Los segmentos APPn (EXIF con miniatura) se
/// saltan por su longitud y los datos posteriores al primer EOI (MPO, datos
/// añadidos por la cámara) no se examinan.
bool jpegTruncado(Uint8List d) {
  if (d.length < 4 || d[0] != 0xFF || d[1] != 0xD8) return false;
  var p = 2;
  while (p < d.length) {
    if (d[p] != 0xFF) return false; // estructura no reconocida: no se juzga
    while (p < d.length && d[p] == 0xFF) {
      p++; // bytes de relleno entre segmentos
    }
    if (p >= d.length) return true;
    final marcador = d[p++];
    if (marcador == 0xD9) return false; // EOI: imagen principal completa
    if (marcador == 0x01 || (marcador >= 0xD0 && marcador <= 0xD7)) continue;
    if (p + 2 > d.length) return true;
    final longitud = (d[p] << 8) | d[p + 1];
    if (longitud < 2) return false;
    if (p + longitud > d.length) return true; // segmento incompleto
    p += longitud;
    if (marcador == 0xDA) {
      // Datos entrópicos hasta el siguiente marcador real.
      while (true) {
        if (p >= d.length) return true;
        if (d[p] == 0xFF) {
          if (p + 1 >= d.length) return true;
          final siguiente = d[p + 1];
          if (siguiente == 0x00 ||
              (siguiente >= 0xD0 && siguiente <= 0xD7)) {
            p += 2;
            continue;
          }
          if (siguiente == 0xFF) {
            p++;
            continue;
          }
          break;
        }
        p++;
      }
    }
  }
  return true;
}

/// Preparación usada por el diagnóstico de la app: rechaza JPEG truncados y
/// después aplica exactamente [PreparadorImagen.preparar] (mismo tensor que
/// CP04). Es una función de nivel superior para ejecutarse con `compute`.
Uint8List prepararImagenVerificada(Uint8List original) {
  if (DecodificadorJpeg.esJpeg(original) && jpegTruncado(original)) {
    throw const FormatException('JPEG truncado: falta el final de la imagen.');
  }
  return PreparadorImagen.preparar(original);
}
