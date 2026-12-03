import 'package:flutter/material.dart';

import '../core/format.dart';
import '../core/theme.dart';

class FtsCard extends StatelessWidget {
  const FtsCard({super.key, required this.child, this.padding});
  final Widget child;
  final EdgeInsetsGeometry? padding;
  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(
          color: C.surface,
          borderRadius: BorderRadius.circular(kRadius),
          border: Border.all(color: C.border),
        ),
        clipBehavior: Clip.antiAlias,
        padding: padding,
        child: child,
      );
}

class CardHeader extends StatelessWidget {
  const CardHeader(this.title, {super.key, this.trailing = const []});
  final String title;
  final List<Widget> trailing;
  @override
  Widget build(BuildContext context) => Container(
        height: 50,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: C.border))),
        child: Row(children: [
          Text(title, style: T.h),
          const Spacer(),
          ...trailing,
        ]),
      );
}

enum Tone { neutral, ok, error, info }

class Pill extends StatelessWidget {
  const Pill(this.label, {super.key, this.tone = Tone.neutral, this.dot = false, this.icon});
  final String label;
  final Tone tone;
  final bool dot;
  final IconData? icon;
  @override
  Widget build(BuildContext context) {
    final (fg, bg) = switch (tone) {
      Tone.ok => (C.success, C.successSoft),
      Tone.error => (C.danger, C.dangerSoft),
      Tone.info => (C.primary, C.primarySoft),
      Tone.neutral => (C.ink2, C.surface),
    };
    return Container(
      height: 22,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(kRadiusSm),
        border: tone == Tone.neutral ? Border.all(color: C.border) : null,
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (dot) ...[
          Container(width: 6, height: 6, decoration: BoxDecoration(color: fg, shape: BoxShape.circle)),
          const SizedBox(width: 6),
        ],
        if (icon != null) ...[Icon(icon, size: 13, color: fg), const SizedBox(width: 5)],
        Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: fg)),
      ]),
    );
  }
}

class TypeTile extends StatelessWidget {
  const TypeTile({super.key, required this.name, this.mime = '', this.imageUrl, this.size = 36, this.showExt = true});
  final String name;
  final String mime;
  final String? imageUrl;
  final double size;
  final bool showExt;
  @override
  Widget build(BuildContext context) {
    final kind = kindOf(name, mime);
    final ext = extOf(name).toUpperCase();
    final thumb = imageUrl != null && kind == FileKind.image;
    return SizedBox(
      width: size,
      height: size + (showExt ? 4 : 0),
      child: Stack(clipBehavior: Clip.none, children: [
        Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: C.surface2,
            border: Border.all(color: C.border),
            borderRadius: BorderRadius.circular(kRadiusSm),
          ),
          clipBehavior: Clip.antiAlias,
          child: thumb
              ? Image.network(imageUrl!, fit: BoxFit.cover, cacheWidth: 96,
                  errorBuilder: (_, _, _) => Icon(iconOf(kind), size: 18, color: C.ink2))
              : Icon(iconOf(kind), size: 18, color: C.ink2),
        ),
        if (showExt && !thumb && ext.isNotEmpty && ext.length <= 4)
          Positioned(
            bottom: -3,
            left: 0,
            right: 0,
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 1),
                decoration: BoxDecoration(color: C.surface, border: Border.all(color: C.border), borderRadius: BorderRadius.circular(2)),
                child: Text(ext, style: const TextStyle(fontSize: 8.5, fontWeight: FontWeight.w700, color: C.ink2, fontFamily: 'Consolas')),
              ),
            ),
          ),
      ]),
    );
  }
}

class Bar extends StatelessWidget {
  const Bar(this.value, {super.key});
  final double? value;
  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(2),
        child: LinearProgressIndicator(value: value, minHeight: 4),
      );
}

/// Contrôle segmenté de la charte (Tous · Reçus · Envoyés).
class Segmented<V> extends StatelessWidget {
  const Segmented({super.key, required this.items, required this.value, required this.onChanged});
  final List<(V, String)> items;
  final V value;
  final ValueChanged<V> onChanged;
  @override
  Widget build(BuildContext context) => Container(
        height: 32,
        decoration: BoxDecoration(border: Border.all(color: C.borderStrong), borderRadius: BorderRadius.circular(kRadius)),
        clipBehavior: Clip.antiAlias,
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) const VerticalDivider(width: 1, color: C.borderStrong),
            Material(
              color: items[i].$1 == value ? C.surface2 : C.surface,
              child: InkWell(
                onTap: () => onChanged(items[i].$1),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Center(
                    child: Text(items[i].$2,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: items[i].$1 == value ? FontWeight.w600 : FontWeight.w500,
                          color: items[i].$1 == value ? C.ink : C.ink2,
                        )),
                  ),
                ),
              ),
            ),
          ]
        ]),
      );
}

class EmptyBlock extends StatelessWidget {
  const EmptyBlock({super.key, required this.icon, required this.title, required this.text, this.action});
  final IconData icon;
  final String title;
  final String text;
  final Widget? action;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(border: Border.all(color: C.border), borderRadius: BorderRadius.circular(kRadius)),
            child: Icon(icon, color: C.ink2),
          ),
          const SizedBox(height: 14),
          Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          Text(text, textAlign: TextAlign.center, style: const TextStyle(fontSize: 13, color: C.muted)),
          if (action != null) ...[const SizedBox(height: 16), action!],
        ]),
      );
}

/// Toast flottant en bas à droite : carte blanche avec liseré et icône selon
/// le type (succès vert, information bleue, erreur rouge). Un seul à la fois.
void toast(BuildContext context, String msg, {bool error = false, bool success = false}) {
  final (IconData icon, Color color, Color soft) = error
      ? (Icons.error_outline, C.danger, C.dangerSoft)
      : success
          ? (Icons.check_circle_outline, C.success, C.successSoft)
          : (Icons.info_outline, C.primary, C.primarySoft);
  final width = MediaQuery.sizeOf(context).width;
  ScaffoldMessenger.maybeOf(context)
    ?..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      behavior: SnackBarBehavior.floating,
      // Coin inférieur droit sur grand écran.
      margin: width > 700 ? EdgeInsets.only(left: width - 444, right: 24, bottom: 24) : const EdgeInsets.all(16),
      padding: EdgeInsets.zero,
      elevation: 0,
      backgroundColor: Colors.transparent,
      duration: Duration(seconds: error ? 5 : 3),
      dismissDirection: DismissDirection.horizontal,
      content: Container(
        decoration: BoxDecoration(
          color: C.surface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: C.border),
          boxShadow: const [BoxShadow(color: Color(0x26151B2C), blurRadius: 20, offset: Offset(0, 8))],
        ),
        clipBehavior: Clip.antiAlias,
        child: IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Container(width: 4, color: color),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 8, 12),
                child: Row(children: [
                  Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(color: soft, shape: BoxShape.circle),
                    child: Icon(icon, size: 18, color: color),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(msg, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500, color: C.ink, height: 1.35)),
                  ),
                  IconButton(
                    tooltip: 'Fermer',
                    visualDensity: VisualDensity.compact,
                    onPressed: () => ScaffoldMessenger.maybeOf(context)?.hideCurrentSnackBar(),
                    icon: const Icon(Icons.close, size: 16, color: C.muted),
                  ),
                ]),
              ),
            ),
          ]),
        ),
      ),
    ));
}
