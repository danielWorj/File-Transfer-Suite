/// Lot de transferts affiché dans la fenêtre de progression : tous les envois
/// et téléchargements lancés ensemble, avec une progression globale.
/// (Fichier identique dans l'application mobile et l'application Windows.)
library;

enum ItemStatus { waiting, running, done, failed, cancelled }

class BatchItem {
  BatchItem(this.key, this.name, this.size, {required this.upload});

  /// « u:… » pour un envoi, « d:`id` » pour un téléchargement.
  final String key;
  final String name;
  int size;
  final bool upload;
  double progress = 0;
  ItemStatus status = ItemStatus.waiting;
  String error = '';

  bool get active => status == ItemStatus.waiting || status == ItemStatus.running;

  /// Octets transférés (estimés à partir de la progression).
  int get doneBytes => switch (status) {
        ItemStatus.done => size,
        ItemStatus.cancelled => 0,
        _ => (size * progress.clamp(0.0, 1.0)).round(),
      };
}

class TransferBatch {
  final List<BatchItem> items = [];
  final DateTime started = DateTime.now();

  /// Fenêtre réduite par l'utilisateur (le transfert continue).
  bool hidden = false;

  /// Dossier d'enregistrement des téléchargements (affiché à la fin).
  String? savedIn;

  // Vitesse lissée (octets/s), recalculée à chaque progression.
  double speed = 0;
  int _lastBytes = 0;
  DateTime _lastAt = DateTime.now();

  BatchItem? find(String key) {
    for (final i in items) {
      if (i.key == key) return i;
    }
    return null;
  }

  List<BatchItem> get counted => items.where((i) => i.status != ItemStatus.cancelled).toList();
  bool get running => items.any((i) => i.active);
  bool get finished => items.isNotEmpty && !running;
  int get total => counted.fold(0, (a, i) => a + i.size);
  int get done => counted.fold(0, (a, i) => a + i.doneBytes);
  int get okCount => items.where((i) => i.status == ItemStatus.done).length;
  int get cancelledCount => items.where((i) => i.status == ItemStatus.cancelled).length;
  List<BatchItem> get failed => items.where((i) => i.status == ItemStatus.failed).toList();
  bool get hasUploads => counted.any((i) => i.upload);
  bool get hasDownloads => counted.any((i) => !i.upload);

  /// Numéro (1…n) du fichier en cours, pour « Fichier 3 sur 7 ».
  int get position {
    final list = counted;
    final idx = list.indexWhere((i) => i.status == ItemStatus.running);
    if (idx >= 0) return idx + 1;
    return list.where((i) => !i.active).length;
  }

  BatchItem? get current {
    for (final i in items) {
      if (i.status == ItemStatus.running) return i;
    }
    return null;
  }

  double get progress {
    final list = counted;
    if (list.isEmpty) return 0;
    final t = total;
    if (t > 0) return (done / t).clamp(0.0, 1.0);
    return list.fold<double>(0, (a, i) => a + (i.status == ItemStatus.done ? 1 : i.progress)) / list.length;
  }

  /// Temps restant estimé, null si inconnu.
  Duration? get remaining {
    if (speed < 1 || !running) return null;
    final left = total - done;
    if (left <= 0) return null;
    return Duration(seconds: (left / speed).ceil());
  }

  /// Résumé de fin, ex. « 3 fichiers envoyés · 2 enregistrés ».
  String get summary {
    final up = items.where((i) => i.upload && i.status == ItemStatus.done).length;
    final down = items.where((i) => !i.upload && i.status == ItemStatus.done).length;
    final parts = <String>[
      if (up > 0) '$up fichier${up > 1 ? 's' : ''} envoyé${up > 1 ? 's' : ''}',
      if (down > 0) '$down fichier${down > 1 ? 's' : ''} enregistré${down > 1 ? 's' : ''}',
    ];
    final ko = failed.length;
    if (ko > 0) parts.add('$ko échec${ko > 1 ? 's' : ''}');
    final cancelled = cancelledCount;
    if (cancelled > 0) parts.add('$cancelled annulé${cancelled > 1 ? 's' : ''}');
    return parts.isEmpty ? 'Aucun fichier transféré' : parts.join(' · ');
  }

  /// À appeler à chaque progression : met à jour la vitesse.
  void tick() {
    final now = DateTime.now();
    final ms = now.difference(_lastAt).inMilliseconds;
    if (ms < 400) return;
    final bytes = done;
    final instant = (bytes - _lastBytes) * 1000 / ms;
    if (instant >= 0) speed = speed == 0 ? instant : speed * 0.7 + instant * 0.3;
    _lastBytes = bytes;
    _lastAt = now;
  }
}
