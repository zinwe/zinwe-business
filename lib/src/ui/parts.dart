import 'package:material_ui/material_ui.dart';
import 'package:zinwe_ui/zinwe_ui.dart';

/// Pieces the Zinwe Business boards share (`_v2/proto/biz/gen/lib.py`):
/// the brand mark, the 56 px top bar, section captions, bordered cards of
/// rows, and the small 42×24 switch.

/// The Business mark (black tile, orange Z, white plus).
class BusinessMark extends StatelessWidget {
  const BusinessMark({this.size = 28, super.key});

  final double size;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(size / 4),
    child: Image.asset(
      'assets/brand/zinwe-business-mark.jpg',
      width: size,
      height: size,
      fit: BoxFit.cover,
      excludeFromSemantics: true,
    ),
  );
}

/// The member app's mark (orange tile, ink Z), drawn: this repo carries
/// only its own artwork.
class MemberMark extends StatelessWidget {
  const MemberMark({this.size = 36, super.key});

  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: ZinweColors.accent,
      borderRadius: BorderRadius.circular(size / 4),
    ),
    child: Text(
      'Z',
      style: TextStyle(
        fontFamily: ZinweType.fontFamily,
        fontSize: size * 0.55,
        fontWeight: FontWeight.w800,
        color: ZinweColors.ink,
        height: 1,
      ),
    ),
  );
}

/// The boards' top bar: 56 tall, a line under it. [leading] is the mark
/// (tabs) or a Back button (pages).
class BizTopBar extends StatelessWidget implements PreferredSizeWidget {
  const BizTopBar({
    required this.title,
    this.leading,
    this.actions = const [],
    super.key,
  });

  final String title;
  final Widget? leading;
  final List<Widget> actions;

  @override
  Size get preferredSize => const Size.fromHeight(57);

  @override
  Widget build(BuildContext context) => Material(
    color: ZinweColors.surface,
    child: SafeArea(
      bottom: false,
      child: Container(
        height: 57,
        padding: const EdgeInsets.only(left: 8, right: 6),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: Color(0xFFEEEEEE))),
        ),
        child: Row(
          children: [
            ?leading,
            const SizedBox(width: 4),
            Expanded(
              child: Semantics(
                header: true,
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: ZinweType.heading.copyWith(letterSpacing: -0.36),
                ),
              ),
            ),
            ...actions,
          ],
        ),
      ),
    ),
  );
}

/// A 44×44 Back button for pages above the tabs.
class BizBackButton extends StatelessWidget {
  const BizBackButton({this.onPressed, super.key});

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
    onPressed: onPressed ?? () => Navigator.of(context).maybePop(),
    tooltip: 'Back',
    style: IconButton.styleFrom(
      fixedSize: const Size.square(ZinweSpacing.touchTarget),
      foregroundColor: ZinweColors.ink,
    ),
    icon: const Icon(Icons.chevron_left, size: 28),
  );
}

/// Grey capitals above a card ("NOTIFICATIONS").
class SectionCaption extends StatelessWidget {
  const SectionCaption(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: ZinweSpacing.x2),
    child: Semantics(
      header: true,
      child: Text(
        text.toUpperCase(),
        style: ZinweType.section.copyWith(letterSpacing: 0.72),
      ),
    ),
  );
}

/// A 16-radius bordered card holding rows split by thin lines.
class RowsCard extends StatelessWidget {
  const RowsCard({required this.children, super.key});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (final (i, row) in children.indexed) {
      if (i > 0) {
        rows.add(const Divider(height: 1, color: Color(0xFFF0F0F0)));
      }
      rows.add(row);
    }
    return DecoratedBox(
      decoration: BoxDecoration(
        color: ZinweColors.surface,
        border: Border.all(color: ZinweColors.line),
        borderRadius: BorderRadius.circular(ZinweRadii.sheet),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
        child: Column(mainAxisSize: MainAxisSize.min, children: rows),
      ),
    );
  }
}

/// The boards' switch: a 42×24 pill, ink when on.
class BizSwitchKnob extends StatelessWidget {
  const BizSwitchKnob({required this.on, this.enabled = true, super.key});

  final bool on;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final track = !enabled
        ? ZinweColors.line
        : on
        ? ZinweColors.ink
        : ZinweColors.lineStrong;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      width: 42,
      height: 24,
      padding: const EdgeInsets.all(2),
      alignment: on ? Alignment.centerRight : Alignment.centerLeft,
      decoration: BoxDecoration(
        color: track,
        borderRadius: BorderRadius.circular(ZinweRadii.pill),
      ),
      child: Container(
        width: 20,
        height: 20,
        decoration: const BoxDecoration(
          color: ZinweColors.surface,
          shape: BoxShape.circle,
        ),
      ),
    );
  }
}

/// A row that is one switch: label, a grey line under it, the knob on
/// the right. The whole row toggles (at least 60 tall).
class SwitchRow extends StatelessWidget {
  const SwitchRow({
    required this.label,
    required this.value,
    required this.onChanged,
    this.subtitle,
    super.key,
  });

  final String label;
  final String? subtitle;
  final bool value;

  /// Null disables the row.
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final change = onChanged;
    return Semantics(
      toggled: value,
      enabled: change != null,
      label: label,
      hint: subtitle,
      excludeSemantics: true,
      child: InkWell(
        onTap: change == null ? null : () => change(!value),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 60),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              children: [
                Expanded(
                  child: _Lines(label: label, subtitle: subtitle),
                ),
                const SizedBox(width: 16),
                BizSwitchKnob(on: value, enabled: change != null),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A row that opens something: label, a value on the right, a chevron (or
/// the "opens outside" arrow).
class LinkRow extends StatelessWidget {
  const LinkRow({
    required this.label,
    required this.onTap,
    this.value,
    this.subtitle,
    this.icon,
    this.external = false,
    this.badge,
    super.key,
  });

  final String label;
  final String? value;
  final String? subtitle;
  final IconData? icon;

  /// Opens outside the app (the web): the arrow-out icon, not a chevron.
  final bool external;
  final String? badge;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final icon = this.icon;
    final value = this.value;
    final badge = this.badge;
    return Semantics(
      button: true,
      label: label,
      value: value,
      hint: subtitle,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: icon == null ? 56 : 64),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              children: [
                if (icon != null) ...[
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: ZinweColors.surface2,
                      borderRadius: BorderRadius.circular(ZinweRadii.button),
                    ),
                    child: Icon(icon, size: 20, color: ZinweColors.ink),
                  ),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: _Lines(label: label, subtitle: subtitle),
                ),
                if (value != null && value.isNotEmpty) ...[
                  const SizedBox(width: 12),
                  Flexible(
                    child: Text(
                      value,
                      textAlign: TextAlign.right,
                      style: ZinweType.small.copyWith(
                        fontSize: 13,
                        color: ZinweColors.ink2,
                      ),
                    ),
                  ),
                ],
                if (badge != null) ...[
                  const SizedBox(width: 8),
                  CountBadge(badge),
                ],
                const SizedBox(width: 6),
                Icon(
                  external ? Icons.open_in_new : Icons.chevron_right,
                  size: external ? 18 : 20,
                  color: ZinweColors.muted,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Lines extends StatelessWidget {
  const _Lines({required this.label, this.subtitle});

  final String label;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final subtitle = this.subtitle;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: ZinweType.body.copyWith(
            fontSize: 15,
            fontWeight: FontWeight.w500,
            color: ZinweColors.ink,
            height: 21 / 15,
          ),
        ),
        if (subtitle != null && subtitle.isNotEmpty)
          Text(subtitle, style: ZinweType.small.copyWith(height: 17 / 12)),
      ],
    );
  }
}

/// The orange count pill ("2" on Requests).
class CountBadge extends StatelessWidget {
  const CountBadge(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minWidth: 22),
    height: 22,
    padding: const EdgeInsets.symmetric(horizontal: 6),
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: ZinweColors.accent,
      borderRadius: BorderRadius.circular(ZinweRadii.pill),
    ),
    child: Text(
      text,
      style: ZinweType.small.copyWith(
        fontWeight: FontWeight.w700,
        color: ZinweColors.ink,
      ),
    ),
  );
}

/// A round avatar with initials, ink on white text (the owner's own).
class InitialsAvatar extends StatelessWidget {
  const InitialsAvatar({required this.name, this.size = 48, super.key});

  final String name;
  final double size;

  @override
  Widget build(BuildContext context) {
    final words = name.trim().split(RegExp(r'\s+'))
      ..removeWhere((w) => w.isEmpty);
    final initials = words.isEmpty
        ? '?'
        : words.length == 1
        ? words.first.characters.first.toUpperCase()
        : '${words.first.characters.first}${words[1].characters.first}'
              .toUpperCase();
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: const BoxDecoration(
          color: ZinweColors.ink,
          shape: BoxShape.circle,
        ),
        child: Text(
          initials,
          style: TextStyle(
            fontFamily: ZinweType.fontFamily,
            fontSize: size <= 44 ? 13 : 18,
            fontWeight: FontWeight.w700,
            color: ZinweColors.surface,
          ),
        ),
      ),
    );
  }
}

/// The page padding and gaps of the boards' scroll area (16, gap 16).
class BizPage extends StatelessWidget {
  const BizPage({required this.children, super.key});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
    // Short pages: built whole, so every row is in the tree.
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, child) in children.indexed) ...[
          if (i > 0) const SizedBox(height: 16),
          child,
        ],
      ],
    ),
  );
}
