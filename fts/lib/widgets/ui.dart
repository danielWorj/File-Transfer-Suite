import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/format.dart';
import '../core/theme.dart';
import '../state/app_state.dart';

/// Carte blanche, bordure fine.
class FtsCard extends StatelessWidget {
  const FtsCard({super.key, required this.child, this.padding, this.onTap});
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: C.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(kRadius),
        side: const BorderSide(color: C.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(padding: padding ?? EdgeInsets.zero, child: child),
      ),
    );
  }
}

/// Liste de lignes séparées par un trait, dans une carte.
class FtsListCard extends StatelessWidget {
  const FtsListCard({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final items = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      if (i > 0) items.add(const Divider());
      items.add(children[i]);
    }
    return FtsCard(child: Column(children: items));
  }
}

enum BadgeTone { neutral, ok, error, info }

class FtsBadge extends StatelessWidget {
  const FtsBadge(this.label, {super.key, this.tone = BadgeTone.neutral, this.dot = false});
  final String label;
  final BadgeTone tone;
  final bool dot;

  @override
  Widget build(BuildContext context) {
    final (fg, bg) = switch (tone) {
      BadgeTone.ok => (C.success, C.successSoft),
      BadgeTone.error => (C.danger, C.dangerSoft),
      BadgeTone.info => (C.primary, C.primarySoft),
      BadgeTone.neutral => (C.ink2, C.surface2),
    };
    return Container(
      height: 24,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(kRadiusSm),
        border: tone == BadgeTone.neutral ? Border.all(color: C.border) : null,
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (dot) ...[
          Container(width: 6, height: 6, decoration: BoxDecoration(color: fg, shape: BoxShape.circle)),
          const SizedBox(width: 6),
        ],
        Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: fg)),
      ]),
    );
  }
}

/// Vignette de type de fichier : miniature pour les images, sinon icône +
/// étiquette d'extension (jamais de couleur par type).
class TypeTile extends StatelessWidget {
  const TypeTile({super.key, required this.name, this.mime = '', this.imageUrl, this.size = 40, this.folder = false});
  final String name;
  final String mime;
  final String? imageUrl;
  final double size;
  final bool folder;

  @override
  Widget build(BuildContext context) {
    final kind = kindOf(name, mime);
    final ext = extOf(name).toUpperCase();
    final showThumb = imageUrl != null && kind == FileKind.image;
    return SizedBox(
      width: size,
      height: size + 4,
      child: Stack(clipBehavior: Clip.none, children: [
        Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: folder ? C.primarySoft : C.surface2,
            borderRadius: BorderRadius.circular(kRadiusSm),
            border: folder ? null : Border.all(color: C.border),
          ),
          clipBehavior: Clip.antiAlias,
          child: showThumb
              ? Image.network(
                  imageUrl!,
                  fit: BoxFit.cover,
                  cacheWidth: 120,
                  errorBuilder: (_, __, ___) => Icon(iconOf(kind), size: 20, color: C.ink2),
                )
              : Icon(folder ? Icons.folder_outlined : iconOf(kind), size: 20, color: folder ? C.primary : C.ink2),
        ),
        if (!folder && !showThumb && ext.isNotEmpty && ext.length <= 4)
          Positioned(
            bottom: -2,
            left: 0,
            right: 0,
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 1),
                decoration: BoxDecoration(
                  color: C.surface,
                  border: Border.all(color: C.border),
                  borderRadius: BorderRadius.circular(2),
                ),
                child: Text(ext, style: const TextStyle(fontSize: 8.5, fontWeight: FontWeight.w700, color: C.ink2, fontFamily: 'monospace')),
              ),
            ),
          ),
      ]),
    );
  }
}

/// Ligne de fichier générique.
class FileRow extends StatelessWidget {
  const FileRow({
    super.key,
    required this.leading,
    required this.title,
    this.subtitle,
    this.subtitleWidget,
    this.trailing,
    this.onTap,
    this.onLongPress,
    this.selected = false,
  });

  final Widget leading;
  final String title;
  final String? subtitle;
  final Widget? subtitleWidget;
  final Widget? trailing;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? C.primarySoft : Colors.transparent,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 64),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
            child: Row(children: [
              leading,
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  Text(title, style: T.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                  if (subtitleWidget != null) subtitleWidget! else if (subtitle != null) Text(subtitle!, style: T.sub, maxLines: 1, overflow: TextOverflow.ellipsis),
                ]),
              ),
              if (trailing != null) ...[const SizedBox(width: 4), trailing!],
            ]),
          ),
        ),
      ),
    );
  }
}

/// Case à cocher carrée de la charte.
class FtsCheck extends StatelessWidget {
  const FtsCheck({super.key, required this.value});
  final bool value;
  @override
  Widget build(BuildContext context) => Container(
        width: 18,
        height: 18,
        decoration: BoxDecoration(
          color: value ? C.primary : C.surface,
          borderRadius: BorderRadius.circular(3),
          border: Border.all(color: value ? C.primary : C.borderStrong, width: 1.5),
        ),
        child: value ? const Icon(Icons.check, size: 13, color: Colors.white) : null,
      );
}

/// Barre de progression fine.
class Bar extends StatelessWidget {
  const Bar(this.value, {super.key});
  final double? value;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 6),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(2),
          child: LinearProgressIndicator(value: value, minHeight: 4),
        ),
      );
}

class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key, this.trailing});
  final String text;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 4, bottom: 2),
        child: Row(children: [
          Expanded(child: Text(text.toUpperCase(), style: T.label)),
          if (trailing != null) trailing!,
        ]),
      );
}

class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.title, required this.text, this.action});
  final IconData icon;
  final String title;
  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) => FtsCard(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
        child: Column(children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              border: Border.all(color: C.border),
              borderRadius: BorderRadius.circular(kRadius),
            ),
            child: Icon(icon, color: C.ink2),
          ),
          const SizedBox(height: 14),
          Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          Text(text, textAlign: TextAlign.center, style: const TextStyle(fontSize: 13, color: C.muted)),
          if (action != null) ...[const SizedBox(height: 16), action!],
        ]),
      );
}

/// Barre d'action fixée en bas d'écran.
class ActionBar extends StatelessWidget {
  const ActionBar({super.key, required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Container(
        decoration: const BoxDecoration(
          color: C.surface,
          border: Border(top: BorderSide(color: C.border)),
        ),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Row(children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            children[i],
          ]
        ]),
      );
}

/// Bouton principal pleine largeur avec icône.
class PrimaryButton extends StatelessWidget {
  const PrimaryButton({super.key, required this.label, this.icon, this.onPressed, this.busy = false});
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final bool busy;
  @override
  Widget build(BuildContext context) => FilledButton(
        onPressed: busy ? null : onPressed,
        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (busy)
            const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
          else if (icon != null)
            Icon(icon, size: 20),
          const SizedBox(width: 8),
          Flexible(child: Text(label, overflow: TextOverflow.ellipsis)),
        ]),
      );
}

/// Ligne d'un fichier de la session (reçu ou envoyé).
class SessionFileRow extends StatelessWidget {
  const SessionFileRow({super.key, required this.file, this.trailing, this.onTap, this.subtitle});
  final TransferFile file;
  final Widget? trailing;
  final VoidCallback? onTap;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return FileRow(
      leading: TypeTile(name: file.name, mime: file.mimeType, imageUrl: app.api.fileUrl(file.id)),
      title: file.name,
      subtitle: subtitle ?? '${fmtSize(file.size)} · ${fmtAgo(file.uploadedAt)}',
      trailing: trailing,
      onTap: onTap,
    );
  }
}

/// Toast flottant : carte blanche avec liseré et icône selon le type
/// (succès vert, information bleue, erreur rouge). Un seul à la fois ;
/// se ferme seul ou d'un glissement.
void showToast(BuildContext context, String msg, {bool error = false, bool success = false}) {
  final m = ScaffoldMessenger.maybeOf(context);
  if (m == null) return;
  m
    ..hideCurrentSnackBar()
    ..showSnackBar(buildToast(msg, error: error, success: success));
}

SnackBar buildToast(String msg, {bool error = false, bool success = false, double? width}) {
  final (IconData icon, Color color, Color soft) = error
      ? (Icons.error_outline, C.danger, C.dangerSoft)
      : success
          ? (Icons.check_circle_outline, C.success, C.successSoft)
          : (Icons.info_outline, C.primary, C.primarySoft);
  return SnackBar(
    behavior: SnackBarBehavior.floating,
    width: width,
    margin: width == null ? const EdgeInsets.fromLTRB(16, 0, 16, 16) : null,
    padding: EdgeInsets.zero,
    elevation: 0,
    backgroundColor: Colors.transparent,
    duration: Duration(seconds: error ? 5 : 3),
    dismissDirection: DismissDirection.horizontal,
    content: Container(
      decoration: BoxDecoration(
        color: C.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: C.border),
        boxShadow: const [BoxShadow(color: Color(0x26151B2C), blurRadius: 20, offset: Offset(0, 8))],
      ),
      clipBehavior: Clip.antiAlias,
      child: IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(width: 4, color: color),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 14, 12),
              child: Row(children: [
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(color: soft, shape: BoxShape.circle),
                  child: Icon(icon, size: 18, color: color),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(msg, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: C.ink, height: 1.35)),
                ),
              ]),
            ),
          ),
        ]),
      ),
    ),
  );
}
