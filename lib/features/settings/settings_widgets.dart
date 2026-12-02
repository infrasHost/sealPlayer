// Building blocks shared by the settings sections.
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/storage/pref.dart';
import '../../core/storage/secret.dart';
import '../../core/theme/tokens.dart';

const settingsFieldWidth = 480.0;
const settingsTextWidth = 560.0;
const settingsRowControlWidth = 300.0;

/// Below this row width the control moves under the name.
const _rowStackWidth = 520.0;

/// The sections of one settings category.
class SettingsColumn extends StatelessWidget {
  const SettingsColumn({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: SealSpace.md,
    children: children,
  );
}

/// A titled group of settings on a stable surface.
class SettingsSection extends StatelessWidget {
  const SettingsSection({super.key, this.title, required this.children});
  final String? title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: settingsCard,
      borderRadius: BorderRadius.circular(SealRadius.lg),
      border: Border.all(color: settingsHairline),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (title case final title?)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                0,
                SealSpace.xs,
                SealSpace.xs,
                SealSpace.sm,
              ),
              child: Text(
                title,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: SealColors.textSecondary,
                ),
              ),
            ),
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0)
              const Divider(
                style: DividerThemeData(
                  thickness: 1,
                  horizontalMargin: EdgeInsets.zero,
                  verticalMargin: EdgeInsets.symmetric(vertical: SealSpace.sm),
                  decoration: BoxDecoration(color: settingsHairline),
                ),
              ),
            children[i],
          ],
        ],
      ),
    ),
  );
}

/// Card and hairline shades used by the settings surfaces.
const settingsCard = Color(0xFF151A21);
const settingsHairline = Color(0xFF30353D);

/// A setting row: name and optional explanation on the left, control on the right.
/// Stacks when the row itself gets narrow.
class SettingsRow extends StatelessWidget {
  const SettingsRow({
    super.key,
    required this.label,
    required this.child,
    this.hint,
    this.icon,
    this.controlWidth = settingsRowControlWidth,
  });

  final String label;
  final String? hint;
  final IconData? icon;
  final Widget child;
  final double controlWidth;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final caption = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: SealSpace.xs,
        children: [
          Text(label, style: FluentTheme.of(context).typography.body),
          if (hint case final hint?) Hint(hint),
        ],
      );
      final named = Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: SealSpace.md,
        children: [
          if (icon case final icon?)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Icon(icon, size: 18, color: SealColors.textSecondary),
            ),
          Expanded(child: caption),
        ],
      );
      final control = SizedBox(
        width: box.maxWidth < _rowStackWidth ? double.infinity : controlWidth,
        child: Align(alignment: AlignmentDirectional.centerEnd, child: child),
      );
      if (box.maxWidth < _rowStackWidth) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: SealSpace.md,
          children: [named, control],
        );
      }
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: SealSpace.xs),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          spacing: SealSpace.lg,
          children: [
            Expanded(child: named),
            control,
          ],
        ),
      );
    },
  );
}

/// Explains a setting, in secondary text.
class Hint extends StatelessWidget {
  const Hint(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: settingsTextWidth),
    child: Text(
      text,
      style: const TextStyle(color: SealColors.textSecondary, fontSize: 12),
    ),
  );
}

/// A checkbox bound to a setting, with a line that explains it.
class Check extends ConsumerWidget {
  const Check({
    super.key,
    required this.label,
    required this.pref,
    this.hint,
    this.icon,
  });
  final String label;
  final String? hint;
  final IconData? icon;
  final Pref<bool> pref;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final value = ref.watch(pref.provider);
    void toggle() => ref.read(pref.provider.notifier).set(!value);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: toggle,
      child: SettingsRow(
        label: label,
        hint: hint,
        icon: icon,
        controlWidth: 48,
        child: Semantics(
          label: label,
          child: Checkbox(
            checked: value,
            onChanged: (_) => toggle(),
            content: const SizedBox.shrink(),
          ),
        ),
      ),
    );
  }
}

/// A text field bound to a secret (DPAPI-encrypted file, not the settings file).
class SecretBox extends ConsumerStatefulWidget {
  const SecretBox({
    super.key,
    required this.label,
    required this.secret,
    this.hidden = true,
  });
  final String label;
  final Secret secret;
  final bool hidden;

  @override
  ConsumerState<SecretBox> createState() => _SecretBoxState();
}

class _SecretBoxState extends ConsumerState<SecretBox> {
  late final _controller = TextEditingController(
    text: ref.read(widget.secret.provider),
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _save(String value) =>
      ref.read(widget.secret.provider.notifier).set(value.trim());

  @override
  Widget build(BuildContext context) => SettingsRow(
    label: widget.label,
    child: SizedBox(
      width: double.infinity,
      child: widget.hidden
          ? PasswordBox(controller: _controller, onChanged: _save)
          : TextBox(controller: _controller, onChanged: _save),
    ),
  );
}

/// A text field bound to a text setting. With [onBrowse] it gets a button that fills the field
/// from a picker.
class PrefBox extends ConsumerStatefulWidget {
  const PrefBox({
    super.key,
    required this.label,
    required this.pref,
    this.placeholder,
    this.browseLabel = '',
    this.onBrowse,
  });

  final String label;
  final Pref<String> pref;
  final String? placeholder;
  final String browseLabel;

  /// Returns the picked value, or null when the user cancelled.
  final Future<String?> Function()? onBrowse;

  @override
  ConsumerState<PrefBox> createState() => _PrefBoxState();
}

class _PrefBoxState extends ConsumerState<PrefBox> {
  late final _controller = TextEditingController(
    text: ref.read(widget.pref.provider),
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _save(String value) =>
      ref.read(widget.pref.provider.notifier).set(value.trim());

  @override
  Widget build(BuildContext context) => SettingsRow(
    label: widget.label,
    child: SizedBox(
      width: double.infinity,
      child: Row(
        spacing: SealSpace.sm,
        children: [
          Expanded(
            child: TextBox(
              controller: _controller,
              placeholder: widget.placeholder,
              onChanged: _save,
            ),
          ),
          if (widget.onBrowse != null)
            Button(
              onPressed: () async {
                final picked = await widget.onBrowse!();
                if (picked == null || !mounted) return;
                _controller.text = picked;
                _save(picked);
              },
              child: Text(widget.browseLabel),
            ),
        ],
      ),
    ),
  );
}
