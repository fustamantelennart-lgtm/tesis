/// Mensajes visibles de errores de selección e imagen (CP17 y CP18).
library;

/// Error al preparar una fotografía que no se puede decodificar (CP17).
class ImagenIlegible implements Exception {
  const ImagenIlegible(this.detalle);
  final String detalle;
  @override
  String toString() => mensajeImagenIlegible;
}

const String mensajeImagenIlegible =
    'No se pudo leer la fotografía: el archivo está dañado o no es una '
    'imagen compatible. No se guardó ningún diagnóstico.';

/// Indica si el código de `PlatformException` de image_picker corresponde a
/// un permiso denegado por el usuario.
bool permisoDenegado(String codigo) =>
    codigo == 'camera_access_denied' || codigo == 'photo_access_denied';

/// Mensaje para un fallo de cámara o galería. Distingue el permiso denegado
/// (restricción del usuario) de la ausencia de cámara en el dispositivo.
String mensajeErrorSelector({required bool camara, required String codigo}) {
  if (codigo == 'camera_access_denied') {
    return 'Se denegó el permiso de cámara. Actívalo en Ajustes de Android '
        'o usa Galería. No se registró ninguna consulta.';
  }
  if (codigo == 'photo_access_denied') {
    return 'Se denegó el acceso a las fotos. Actívalo en Ajustes de Android. '
        'No se registró ninguna consulta.';
  }
  if (camara && codigo == 'no_available_camera') {
    return 'La cámara no está disponible en este dispositivo. '
        'Selecciona Galería para continuar.';
  }
  return 'No se pudo abrir ${camara ? 'la cámara' : 'la galería'}. '
      'Verifica los permisos e inténtalo nuevamente.';
}
