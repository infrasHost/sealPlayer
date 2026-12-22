import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/app_localizations.dart';
import '../../core/storage/app_storage.dart';
import '../../core/theme/tokens.dart';
import '../../player/danmaku/dandanplay.dart';
import '../../player/danmaku/danmaku_overlay.dart';
import '../../player/ui/side_panels.dart';
import 'settings_widgets.dart';

class DanmakuSettings extends ConsumerStatefulWidget {
  const DanmakuSettings({super.key});

  @override
  ConsumerState<DanmakuSettings> createState() => _DanmakuSettingsState();
}

class _DanmakuSettingsState extends ConsumerState<DanmakuSettings> {
  final _address = TextEditingController();
  bool? _duplicate;
  bool? _cleared;

  @override
  void dispose() {
    _address.dispose();
    super.dispose();
  }

  Future<void> _forget() async {
    try {
      await clearDanmakuMatches(ref.read(stateBoxProvider));
      if (mounted) setState(() => _cleared = true);
    } on Object {
      if (mounted) setState(() => _cleared = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return SettingsColumn(
      children: [
        SettingsSection(
          title: l.danmakuAppearance,
          children: [
            Check(label: l.danmakuShow, pref: prefDanmakuOn),
            Check(label: l.danmakuHeat, pref: prefDanmakuHeat),
            ...danmakuAppearance(l),
            Check(label: l.danmakuSyncSpeed, pref: prefDanmakuSyncSpeed),
          ],
        ),
        SettingsSection(
          title: l.danmakuLayout,
          children: [
            for (final (label, pref) in [
              (l.danmakuMaxScroll, prefDanmakuScrollLines),
              (l.danmakuMaxTop, prefDanmakuTopLines),
              (l.danmakuMaxBottom, prefDanmakuBottomLines),
            ])
              PrefSlider(
                label: label,
                pref: pref,
                min: 1,
                max: 60,
                divisions: 59,
              ),
            PrefSlider(
              label: l.danmakuSpacing,
              pref: prefDanmakuSpacing,
              min: 0,
              max: 30,
              divisions: 30,
              format: (v) => '${v.round()} px',
            ),
          ],
        ),
        SettingsSection(
          title: l.danmakuBlock,
          children: danmakuBlocking(l, ref),
        ),
        SettingsSection(
          title: l.danmakuMatchSettings,
          children: [
            Check(
              label: l.danmakuExact,
              hint: l.danmakuExactHint,
              pref: prefDanmakuExact,
            ),
            Check(label: l.danmakuRemember, pref: prefDanmakuRemember),
            Button(onPressed: _forget, child: Text(l.danmakuForget)),
            if (_cleared case final success?)
              Hint(success ? l.danmakuForgot : l.danmakuForgetFailed),
            PrefChoice(l.danmakuConvert, prefDanmakuConvert, {
              0: l.danmakuUnchanged,
              1: l.danmakuSimplified,
              2: l.danmakuTraditional,
            }),
          ],
        ),
        SettingsSection(
          title: l.danmakuCredentials,
          children: [
            SecretBox(
              label: l.settingsDandanAppId,
              secret: secretDandanplayAppId,
              hidden: false,
            ),
            SecretBox(
              label: l.settingsDandanAppSecret,
              secret: secretDandanplayAppSecret,
            ),
            Hint(l.settingsSecretsHint),
          ],
        ),
        _sources(l),
      ],
    );
  }

  SettingsSection _sources(AppLocalizations l) {
    final sources = danmakuSources(ref.watch(prefDanmakuSources.provider));
    void save() => ref.read(prefDanmakuSources.provider.notifier).set([
      for (final source in sources)
        {'url': source.url, 'enabled': source.enabled},
    ]);
    void move(int from, int to) {
      final source = sources.removeAt(from);
      sources.insert(to, source);
      save();
    }

    void add(String address) {
      final url = danmakuUrl(address);
      if (url == null || sources.any((s) => s.url == url)) {
        setState(() => _duplicate = url != null);
        return;
      }
      sources.add((url: url, enabled: true));
      save();
      _address.clear();
      setState(() => _duplicate = null);
    }

    Widget action(String label, IconData icon, VoidCallback? tap) => Tooltip(
      message: label,
      child: IconButton(onPressed: tap, icon: Icon(icon, size: 14)),
    );
    return SettingsSection(
      title: l.danmakuSources,
      children: [
        Hint(l.danmakuSourcesHint),
        for (final (index, source) in sources.indexed)
          SettingsRow(
            key: ValueKey(source.url),
            label: source.url == defaultDanmakuUrl
                ? l.danmakuDefaultSource
                : source.url,
            hint: source.url == defaultDanmakuUrl ? source.url : null,
            controlWidth: 210,
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: SealSpace.xs,
              children: [
                SettingsSwitch(
                  semanticLabel: source.url,
                  checked: source.enabled,
                  onChanged: (value) {
                    sources[index] = (url: source.url, enabled: value);
                    save();
                  },
                ),
                action(
                  l.danmakuMoveUp,
                  FluentIcons.up,
                  index == 0 ? null : () => move(index, index - 1),
                ),
                action(
                  l.danmakuMoveDown,
                  FluentIcons.down,
                  index == sources.length - 1
                      ? null
                      : () => move(index, index + 1),
                ),
                action(l.delete, FluentIcons.delete, () {
                  sources.removeAt(index);
                  save();
                }),
              ],
            ),
          ),
        if (!sources.any((s) => s.enabled)) Hint(l.danmakuNoSources),
        if (!sources.any((s) => s.url == defaultDanmakuUrl))
          Button(
            onPressed: () => add(defaultDanmakuUrl),
            child: Text(l.danmakuRestoreSource),
          ),
        InfoLabel(
          label: l.danmakuSourceAddress,
          child: Row(
            spacing: SealSpace.sm,
            children: [
              Expanded(
                child: TextBox(
                  controller: _address,
                  placeholder: 'https://',
                  onSubmitted: add,
                  onChanged: (_) {
                    if (_duplicate != null) setState(() => _duplicate = null);
                  },
                ),
              ),
              Button(onPressed: () => add(_address.text), child: Text(l.add)),
            ],
          ),
        ),
        if (_duplicate case final duplicate?)
          InfoBar(
            title: Text(
              duplicate ? l.danmakuSourceDuplicate : l.danmakuSourceInvalid,
            ),
            severity: InfoBarSeverity.warning,
          ),
      ],
    );
  }
}
