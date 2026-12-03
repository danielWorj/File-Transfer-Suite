/// Fenêtre de progression des transferts (envois + téléchargements) et
/// pastille affichée quand elle est réduite.
/// (Fichier identique dans l'application mobile et l'application Windows.)
library;

import 'dart:async';

import 'package:flutter/material.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../state/transfer_batch.dart';

class TransferPopupView extends StatefulWidget {
  const TransferPopupView({
    super.key,
    required this.batch,
    required this.onHide,
    required this.onShow,
    required this.onCancel,
    required this.onClose,
    required this.onRetry,
    this.onOpenFolder,
  });

  final TransferBatch? batch;
  final VoidCallback onHide;
  final VoidCallback onShow;
  final VoidCallback onCancel;
  final VoidCallback onClose;
  final VoidCallback onRetry;

  /// Bouton « Ouvrir le dossier » à la fin d'un téléchargement (Windows).
  final VoidCallback? onOpenFolder;

  @override
  State<TransferPopupView> createState() => _TransferPopupViewState();
}

class _TransferPopupViewState extends State<TransferPopupView> {
  Timer? _autoClose;
  TransferBatch? _closing;

  @override
  void dispose() {
    _autoClose?.cancel();
    super.dispose();
  }

  /// Tout s'est bien passé : la fenêtre se ferme seule après un instant.
  void _scheduleClose(TransferBatch b) {
    if (_closing == b) return;
    _closing = b;
    _autoClose?.cancel();
    _autoClose = Timer(const Duration(milliseconds: 2500), () {
      if (mounted && widget.batch == b && b.finished) widget.onClose();
    });
  }

  @override
  Widget build(BuildContext context) {
    final b = widget.batch;
    if (b == null || b.items.isEmpty) return const SizedBox.shrink();
    // (Sauf si « Ouvrir le dossier » est proposé : on laisse le temps de cliquer.)
    final offersFolder = widget.onOpenFolder != null && b.hasDownloads && b.okCount > 0;
    if (b.finished && b.failed.isEmpty && b.cancelledCount == 0 && b.okCount > 0 && !b.hidden && !offersFolder) {
      _scheduleClose(b);
    }
    return Material(
      type: MaterialType.transparency,
      child: b.hidden ? _Pill(batch: b, onTap: widget.onShow) : _dialog(b),
    );
  }

  Widget _dialog(TransferBatch b) {
    return Stack(children: [
      const ModalBarrier(dismissible: false, color: Color(0x660E121B)),
      Center(
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0.94, end: 1),
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          builder: (_, s, child) => Transform.scale(scale: s, child: child),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: _Card(batch: b, view: widget),
            ),
          ),
        ),
      ),
    ]);
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.batch, required this.view});

  final TransferBatch batch;
  final TransferPopupView view;

  @override
  Widget build(BuildContext context) {
    final b = batch;
    final done = b.finished;
    final failed = b.failed;
    final cancelled = done && b.cancelledCount > 0;
    final kind = b.hasUploads && b.hasDownloads
        ? 'Transfert'
        : b.hasUploads
            ? 'Envoi'
            : 'Téléchargement';
    final (IconData icon, Color color, Color soft) = !done
        ? (
            b.hasUploads && b.hasDownloads
                ? Icons.swap_vert
                : b.hasUploads
                    ? Icons.upload_outlined
                    : Icons.download_outlined,
            C.primary,
            C.primarySoft
          )
        : failed.isNotEmpty || cancelled
            ? (Icons.error_outline, C.danger, C.dangerSoft)
            : (Icons.check_circle_outline, C.success, C.successSoft);
    final title = !done
        ? '$kind en cours'
        : cancelled
            ? 'Transfert annulé'
            : failed.isEmpty
                ? 'Terminé'
                : 'Terminé avec des erreurs';
    final count = b.counted.length;
    final subtitle = done ? b.summary : 'Fichier ${b.position} sur $count';
    final current = b.current;
    final pct = (b.progress * 100).floor();
    final speed = b.speed >= 1 ? ' · ${fmtSize(b.speed.round())}/s' : '';
    final left = b.remaining;

    return Container(
      decoration: BoxDecoration(
        color: C.surface,
        borderRadius: BorderRadius.circular(14),
        boxShadow: const [BoxShadow(color: Color(0x33151B2C), blurRadius: 32, offset: Offset(0, 12))],
      ),
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 14),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(color: soft, borderRadius: BorderRadius.circular(10)),
            child: Icon(icon, color: color),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: C.ink)),
              const SizedBox(height: 2),
              Text(subtitle, style: const TextStyle(fontSize: 13, color: C.muted)),
            ]),
          ),
        ]),
        const SizedBox(height: 18),
        if (current != null) ...[
          Row(children: [
            Icon(current.upload ? Icons.north_east : Icons.south_west, size: 15, color: C.muted),
            const SizedBox(width: 6),
            Expanded(
              child: Text(current.name,
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13.5, color: C.ink2)),
            ),
          ]),
          const SizedBox(height: 8),
        ],
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: TweenAnimationBuilder<double>(
            tween: Tween(end: b.progress),
            duration: const Duration(milliseconds: 250),
            builder: (context, v, child) => LinearProgressIndicator(
              value: v,
              minHeight: 10,
              backgroundColor: C.border,
              color: done ? (failed.isEmpty && !cancelled ? C.success : C.danger) : C.primary,
            ),
          ),
        ),
        const SizedBox(height: 8),
        Row(children: [
          Text('$pct %', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: C.ink)),
          const Spacer(),
          Text('${fmtSize(b.done)} / ${fmtSize(b.total)}', style: const TextStyle(fontSize: 12.5, color: C.muted)),
        ]),
        if (!done && (speed.isNotEmpty || left != null)) ...[
          const SizedBox(height: 2),
          Text(
            [if (speed.isNotEmpty) speed.substring(3), if (left != null) _fmtLeft(left)].join(' · '),
            textAlign: TextAlign.right,
            style: const TextStyle(fontSize: 12, color: C.muted),
          ),
        ],
        if (done && b.hasDownloads && b.savedIn != null && b.okCount > 0) ...[
          const SizedBox(height: 12),
          _Note(icon: Icons.folder_outlined, text: 'Enregistré dans ${b.savedIn}'),
        ],
        if (done && failed.isNotEmpty) ...[
          const SizedBox(height: 12),
          for (final f in failed.take(3))
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: _Note(icon: Icons.close, text: f.name, color: C.danger),
            ),
          if (failed.length > 3)
            Text('et ${failed.length - 3} autre${failed.length > 4 ? 's' : ''}…',
                style: const TextStyle(fontSize: 12, color: C.muted)),
        ],
        const SizedBox(height: 14),
        Wrap(alignment: WrapAlignment.end, spacing: 8, runSpacing: 4, children: [
          if (!done) ...[
            TextButton(onPressed: view.onHide, child: const Text('Masquer')),
            OutlinedButton(
              onPressed: view.onCancel,
              style: OutlinedButton.styleFrom(foregroundColor: C.danger),
              child: const Text('Annuler'),
            ),
          ] else ...[
            if (failed.isNotEmpty) TextButton(onPressed: view.onRetry, child: const Text('Réessayer')),
            if (view.onOpenFolder != null && b.hasDownloads && b.okCount > 0)
              TextButton(onPressed: view.onOpenFolder, child: const Text('Ouvrir le dossier')),
            FilledButton(onPressed: view.onClose, child: const Text('Fermer')),
          ],
        ]),
      ]),
    );
  }

  static String _fmtLeft(Duration d) {
    final s = d.inSeconds;
    if (s < 60) return 'Moins d’une minute restante';
    final m = (s / 60).ceil();
    return 'Environ $m min restante${m > 1 ? 's' : ''}';
  }
}

class _Note extends StatelessWidget {
  const _Note({required this.icon, required this.text, this.color = C.ink2});

  final IconData icon;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, size: 16, color: color),
        const SizedBox(width: 8),
        Expanded(child: Text(text, style: TextStyle(fontSize: 13, color: color))),
      ]);
}

/// Fenêtre réduite : pastille avec la progression, touchée pour la rouvrir.
class _Pill extends StatelessWidget {
  const _Pill({required this.batch, required this.onTap});

  final TransferBatch batch;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width > 700;
    final pct = (batch.progress * 100).floor();
    final pill = GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 10, 12, 10),
          decoration: BoxDecoration(
            color: C.surface,
            border: Border.all(color: C.border),
            borderRadius: BorderRadius.circular(12),
            boxShadow: const [BoxShadow(color: Color(0x26151B2C), blurRadius: 18, offset: Offset(0, 6))],
          ),
          child: Row(children: [
            SizedBox(
              width: 26,
              height: 26,
              child: CircularProgressIndicator(value: batch.progress, strokeWidth: 3, backgroundColor: C.border),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                '${batch.hasUploads && !batch.hasDownloads ? 'Envoi' : batch.hasDownloads && !batch.hasUploads ? 'Téléchargement' : 'Transfert'} · $pct %',
                style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: C.ink),
              ),
            ),
            const Text('Afficher', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: C.primary)),
          ]),
        ),
      ),
    );
    // Téléphone : en haut, pour ne pas masquer les boutons du bas.
    // Ordinateur : coin inférieur droit.
    return Align(
      alignment: wide ? Alignment.bottomRight : Alignment.topCenter,
      child: SafeArea(
        child: Padding(
          padding: wide ? const EdgeInsets.all(24) : const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: SizedBox(width: wide ? 340 : double.infinity, child: pill),
        ),
      ),
    );
  }
}
