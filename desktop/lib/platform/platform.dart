/// Fonctions dépendantes de la plateforme.
/// - Windows : lance le serveur, enregistre dans Téléchargements\SenIci, ouvre
///   les fichiers avec l'application par défaut.
/// - Navigateur (mode test) : se connecte au serveur déjà lancé, télécharge
///   via le navigateur.
library;

export 'platform_io.dart' if (dart.library.js_interop) 'platform_web.dart';
