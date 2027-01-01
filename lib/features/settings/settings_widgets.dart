// Building blocks shared by the settings sections.
import 'dart:io';

import 'package:path/path.dart' as path;
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/app_localizations.dart';
import '../../core/storage/pref.dart';
import '../../core/storage/secret.dart';
import '../../core/widgets/glass_menu.dart';
import '../../core/widgets/windows_ime.dart';
import '../../core/theme/tokens.dart';

const settingsFieldWidth = 480.0;
const settingsTextWidth = 560.0;
const settingsRowControlWidth = 300.0;
const settingsComboWidth = 210.0;
const settingsControlHeight = 40.0;

/// Below this row width non-switch controls move under the name.
const _rowStackWidth = 520.0;

/// The height a setting row keeps before its own content.
const _rowMinHeight = 44.0;

const _switchOff = Color(0xFF333A43);
const _switchOffBorder = Color(0xFF59616C);
const _switchKnobOff = Color(0xFFC9CED6);
const _switchKnobOn = Color(0xFF1A1F26);

/// The sections of one settings category.
class SettingsColumn extends StatelessWidget {
  const SettingsColumn({
    super.key,
    required this.children,
    this.spacing = SealSpace.xxl,
  });
  final List<Widget> children;
  final double spacing;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: spacing,
    children: children,
  );
}

/// A titled group of settings on a stable surface. The title keeps its own line;
/// rows share one indent and are split by hairlines. A [Hint] follows the row
/// above it, and [SettingsSub] content is indented under it.
class SettingsSection extends StatelessWidget {
  const SettingsSection({super.key, this.title, required this.children});
  final String? title;
  final List<Widget> children;

  static const _subIndent = 28.0;

  @override
  Widget build(BuildContext context) {
    final body = <Widget>[];
    var leadingHint = false;
    for (var i = 0; i < children.length; i++) {
      final child = children[i];
      final attached = child is Hint || child is SettingsSub;
      if (i > 0 && !attached && !leadingHint) {
        body.add(
          const Divider(
            style: DividerThemeData(
              thickness: 1,
              horizontalMargin: EdgeInsets.zero,
              decoration: BoxDecoration(color: settingsHairline),
            ),
          ),
        );
      }
      body.add(_attached(child, first: i == 0));
      leadingHint = child is Hint && (i == 0 || leadingHint);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (title case final title?)
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(
              20,
              0,
              20,
              SealSpace.sm,
            ),
            child: Text(
              title,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: SealColors.textPrimary,
              ),
            ),
          ),
        DecoratedBox(
          decoration: BoxDecoration(
            color: settingsCard,
            borderRadius: BorderRadius.circular(SealRadius.lg),
            border: Border.all(color: settingsHairline),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: body,
          ),
        ),
      ],
    );
  }

  Widget _attached(Widget child, {required bool first}) => switch (child) {
    SettingsSub() => _inset(child, start: 20 + _subIndent),
    Hint() => Padding(
      padding: EdgeInsetsDirectional.fromSTEB(
        20,
        first ? SealSpace.sm : 0,
        20,
        SealSpace.sm,
      ),
      child: child,
    ),
    _ => _inset(child, start: 20),
  };

  Widget _inset(Widget child, {required double start}) => Padding(
    padding: EdgeInsetsDirectional.fromSTEB(
      start,
      SealSpace.sm,
      20,
      SealSpace.sm,
    ),
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: _rowMinHeight),
      child: Align(alignment: AlignmentDirectional.centerStart, child: child),
    ),
  );
}

/// Content that belongs to the row above it; the section indents it and leaves
/// the hairline to the next top-level row.
class SettingsSub extends StatelessWidget {
  const SettingsSub(this.child, {super.key});
  final Widget child;

  @override
  Widget build(BuildContext context) => child;
}

/// Card and hairline shades used by the settings surfaces.
const settingsCard = Color(0xFF151A21);
const settingsHairline = Color(0xFF30353D);

/// A setting row: name and optional explanation on the left, control on the right.
/// Stacks when the row itself gets narrow; [keepInline] keeps a switch in the
/// right column at every width.
class SettingsRow extends StatelessWidget {
  const SettingsRow({
    super.key,
    required this.label,
    required this.child,
    this.hint,
    this.icon,
    this.controlWidth = settingsRowControlWidth,
    this.keepInline = false,
  });

  final String label;
  final String? hint;
  final IconData? icon;
  final Widget child;
  final double controlWidth;
  final bool keepInline;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: 60),
    child: LayoutBuilder(
      builder: (context, box) {
        final caption = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: SealSpace.xs,
          children: [
            Text(
              label,
              style: const TextStyle(
                fontSize: 16,
                height: 1.35,
                fontWeight: FontWeight.w500,
              ),
            ),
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
        if (controlWidth == 0) return named;
        final width = controlWidth == settingsComboWidth
            ? MediaQuery.textScalerOf(context).scale(controlWidth)
            : controlWidth;
        final stacked =
            !keepInline &&
            (box.maxWidth < _rowStackWidth || box.maxWidth < width + 200);
        final control = SizedBox(
          width: stacked ? double.infinity : width,
          child: Align(
            alignment: stacked
                ? AlignmentDirectional.centerStart
                : AlignmentDirectional.centerEnd,
            child: child,
          ),
        );
        if (stacked) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: SealSpace.md,
            children: [named, control],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          spacing: keepInline ? SealSpace.md : SealSpace.lg,
          children: [
            Expanded(child: named),
            control,
          ],
        );
      },
    ),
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
      style: const TextStyle(color: SealColors.textSecondary, fontSize: 14),
    ),
  );
}

/// An immediate on/off switch for the right column. An off switch is dark, an
/// on switch is white.
class SettingsSwitch extends StatelessWidget {
  const SettingsSwitch({
    super.key,
    required this.checked,
    required this.onChanged,
    this.semanticLabel,
  });

  final bool checked;
  final ValueChanged<bool>? onChanged;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) => ToggleSwitch(
    checked: checked,
    onChanged: onChanged,
    semanticLabel: semanticLabel,
    style: ToggleSwitchThemeData(
      checkedDecoration: _decoration(Colors.white, Colors.white),
      uncheckedDecoration: _decoration(_switchOff, _switchOffBorder),
      checkedKnobDecoration: _decoration(_switchKnobOn, _switchKnobOn),
      uncheckedKnobDecoration: _decoration(_switchKnobOff, _switchKnobOff),
    ),
  );

  static WidgetStateProperty<Decoration?> _decoration(
    Color fill,
    Color border,
  ) => WidgetStateProperty.resolveWith((states) {
    final disabled = states.isDisabled;
    return BoxDecoration(
      color: fill.withValues(alpha: disabled ? 0.55 : 1),
      borderRadius: BorderRadius.circular(100),
      border: Border.all(color: border.withValues(alpha: disabled ? 0.55 : 1)),
    );
  });
}

/// Standard width follows text size. Dialog fields may fill the available width.
class SettingsCombo<T> extends StatelessWidget {
  const SettingsCombo({
    super.key,
    required this.value,
    required this.items,
    required this.onChanged,
    this.expand = false,
  });

  final T? value;
  final bool expand;
  final List<ComboBoxItem<T>> items;
  final ValueChanged<T?>? onChanged;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: BoxConstraints(
      minHeight: settingsControlHeight,
      maxWidth: expand
          ? double.infinity
          : MediaQuery.textScalerOf(context).scale(settingsComboWidth),
    ),
    child: GlassCombo<T>(
      value: value,
      isExpanded: true,
      items: items,
      onChanged: onChanged,
    ),
  );
}

class PrefChoice<T extends Object> extends ConsumerWidget {
  const PrefChoice(this.label, this.pref, this.choices, {super.key, this.hint});
  final String label;
  final Pref<T> pref;
  final Map<T, String> choices;
  final String? hint;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final value = ref.watch(pref.provider);
    return SettingsRow(
      label: label,
      hint: hint,
      controlWidth: settingsComboWidth,
      child: SettingsCombo<T>(
        value: choices.containsKey(value) ? value : pref.fallback,
        items: [
          for (final entry in choices.entries)
            ComboBoxItem(value: entry.key, child: Text(entry.value)),
        ],
        onChanged: (next) {
          if (next != null) ref.read(pref.provider.notifier).set(next);
        },
      ),
    );
  }
}

/// A checkbox bound to a setting, with a line that explains it.
class Check extends ConsumerWidget {
  const Check({
    super.key,
    required this.label,
    required this.pref,
    this.hint,
    this.icon,
    this.enabled = true,
  });
  final String label;
  final String? hint;
  final IconData? icon;
  final bool enabled;
  final Pref<bool> pref;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final value = ref.watch(pref.provider);
    void toggle() => ref.read(pref.provider.notifier).set(!value);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: enabled ? toggle : null,
      child: SettingsRow(
        label: label,
        hint: hint,
        icon: icon,
        controlWidth: 56,
        keepInline: true,
        child: SettingsSwitch(
          checked: enabled && value,
          semanticLabel: label,
          onChanged: enabled ? (_) => toggle() : null,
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

  bool _saving = false, _failed = false, _saved = false;

  Future<void> _save() async {
    final value = _controller.text.trim();
    if (_saving || value == ref.read(widget.secret.provider)) return;
    setState(() {
      _saving = true;
      _failed = false;
    });
    try {
      await ref.read(widget.secret.provider.notifier).set(value);
      if (mounted && _controller.text.trim() == value) {
        _controller.text = value;
        _saved = true;
      }
    } on Object {
      _failed = true;
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _changed(String _) => setState(() => _failed = false);

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final stored = ref.watch(widget.secret.provider);
    final dirty = _controller.text.trim() != stored;
    final saved = !dirty && !_saving && (_saved || stored.isNotEmpty);
    return SettingsRow(
      label: widget.label,
      controlWidth: settingsFieldWidth,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: SealSpace.xs,
        children: [
          Row(
            spacing: SealSpace.sm,
            children: [
              Expanded(
                child: widget.hidden
                    ? PasswordImeScope(
                        child: PasswordBox(
                          controller: _controller,
                          onChanged: _changed,
                          onSubmitted: (_) => _save(),
                        ),
                      )
                    : TextBox(
                        controller: _controller,
                        onChanged: _changed,
                        onSubmitted: (_) => _save(),
                      ),
              ),
              FilledButton(
                onPressed: dirty && !_saving ? _save : null,
                child: Text(l.netSave),
              ),
            ],
          ),
          if (_failed)
            InfoBar.error(title: Text(l.settingsSaveError))
          else if (saved)
            Row(
              spacing: SealSpace.xs,
              children: [
                const Icon(
                  FluentIcons.completed,
                  size: 14,
                  color: SealColors.success,
                ),
                Flexible(
                  child: Text(
                    l.settingsSaved,
                    style: const TextStyle(color: SealColors.success),
                  ),
                ),
              ],
            )
          else if (dirty)
            Hint(l.settingsUnsaved),
        ],
      ),
    );
  }
}

final openFolderProvider = Provider<Future<void> Function(String)>(
  (ref) => (String directory) async {
    await Process.start('explorer.exe', [
      directory,
    ], mode: ProcessStartMode.detached);
  },
);

class OpenFolderButton extends ConsumerStatefulWidget {
  const OpenFolderButton(this.directory, {super.key, this.builder});
  final String directory;

  /// Compact actions report errors in an overlay instead of resizing their row.
  final Widget Function(VoidCallback? open)? builder;
  @override
  ConsumerState<OpenFolderButton> createState() => _OpenFolderButtonState();
}

class _OpenFolderButtonState extends ConsumerState<OpenFolderButton> {
  bool _opening = false, _failed = false;

  Future<void> _open() async {
    final open = ref.read(openFolderProvider);
    setState(() {
      _opening = true;
      _failed = false;
    });
    try {
      final target = widget.directory;
      if (path.isRelative(target) || path.isRootRelative(target)) {
        throw const FileSystemException();
      }
      final folder = await Directory(
        path.normalize(target),
      ).create(recursive: true);
      // Explorer runs outside the MSIX app's redirected AppData view.
      await open(await folder.resolveSymbolicLinks());
    } on Object {
      if (mounted && widget.builder != null) {
        final message = AppLocalizations.of(context).settingsFolderError;
        displayInfoBar(
          context,
          builder: (_, _) => InfoBar.error(title: Text(message)),
        );
      } else {
        _failed = true;
      }
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    if (widget.builder case final builder?) {
      return builder(_opening ? null : _open);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Button(
          onPressed: _opening ? null : _open,
          child: Text(l.settingsOpenFolder),
        ),
        if (_failed)
          SizedBox(
            width: settingsRowControlWidth,
            child: InfoBar.error(title: Text(l.settingsFolderError)),
          ),
      ],
    );
  }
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
    this.openSubfolder,
  });

  final String label;
  final Pref<String> pref;
  final String? placeholder;
  final String browseLabel;
  final String? openSubfolder;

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

  Widget _openFolder() {
    final directory = ref.watch(widget.pref.provider);
    final target = path.join(
      directory.isEmpty ? widget.placeholder ?? '' : directory,
      widget.openSubfolder,
    );
    return OpenFolderButton(target, key: ValueKey(target));
  }

  @override
  Widget build(BuildContext context) => SettingsRow(
    label: widget.label,
    controlWidth: widget.onBrowse == null
        ? settingsRowControlWidth
        : settingsFieldWidth,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: SealSpace.sm,
      children: [
        TextBox(
          controller: _controller,
          placeholder: widget.placeholder,
          onChanged: _save,
        ),
        if (widget.onBrowse != null)
          Wrap(
            spacing: SealSpace.sm,
            runSpacing: SealSpace.sm,
            children: [
              Button(
                onPressed: () async {
                  final picked = await widget.onBrowse!();
                  if (picked == null || !mounted) return;
                  _controller.text = picked;
                  _save(picked);
                },
                child: Text(widget.browseLabel),
              ),
              _openFolder(),
            ],
          ),
      ],
    ),
  );
}
