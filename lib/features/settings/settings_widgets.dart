// Building blocks shared by the settings sections.
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/storage/pref.dart';
import '../../core/storage/secret.dart';
import '../../core/theme/tokens.dart';

const settingsFieldWidth = 480.0;
const settingsTextWidth = 560.0;

/// The sections of one settings category.
class SettingsColumn extends StatelessWidget {
  const SettingsColumn({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: SealSpace.xxl,
        children: children,
      );
}

/// A titled group of settings.
class SettingsSection extends StatelessWidget {
  const SettingsSection({super.key, required this.title, required this.children});
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: SealSpace.md,
        children: [Text(title, style: FluentTheme.of(context).typography.subtitle), ...children],
      );
}

/// Explains a setting, in secondary text.
class Hint extends StatelessWidget {
  const Hint(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: settingsTextWidth),
        child: Text(text, style: const TextStyle(color: SealColors.textSecondary, fontSize: 12)),
      );
}

/// A checkbox bound to a setting, with a line that explains it.
class Check extends ConsumerWidget {
  const Check({super.key, required this.label, required this.hint, required this.pref});
  final String label;
  final String hint;
  final Pref<bool> pref;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: SealSpace.xs,
        children: [
          Checkbox(
            checked: ref.watch(pref.provider),
            onChanged: (value) => ref.read(pref.provider.notifier).set(value ?? false),
            content: Text(label),
          ),
          Padding(padding: const EdgeInsets.only(left: 28), child: Hint(hint)),
        ],
      );
}

/// A text field bound to a secret (DPAPI-encrypted file, not the settings file).
class SecretBox extends ConsumerStatefulWidget {
  const SecretBox({super.key, required this.label, required this.secret, this.hidden = true});
  final String label;
  final Secret secret;
  final bool hidden;

  @override
  ConsumerState<SecretBox> createState() => _SecretBoxState();
}

class _SecretBoxState extends ConsumerState<SecretBox> {
  late final _controller = TextEditingController(text: ref.read(widget.secret.provider));

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _save(String value) => ref.read(widget.secret.provider.notifier).set(value.trim());

  @override
  Widget build(BuildContext context) => InfoLabel(
        label: widget.label,
        child: SizedBox(
          width: settingsFieldWidth,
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
  late final _controller = TextEditingController(text: ref.read(widget.pref.provider));

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _save(String value) => ref.read(widget.pref.provider.notifier).set(value.trim());

  @override
  Widget build(BuildContext context) => InfoLabel(
        label: widget.label,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: SealSpace.sm,
          children: [
            // Narrower than its usual width when the window is.
            Flexible(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: settingsFieldWidth),
                child: TextBox(controller: _controller, placeholder: widget.placeholder, onChanged: _save),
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
      );
}
