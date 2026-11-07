/// 内嵌 MiSans 可变字体的家族名与字体回退链——全应用唯一单点。
///
/// 三个字体文件由 `tool/prepare_fonts.py` 从官方 zip 原样抽出并随包分发，
/// 家族名必须与字体内部 name 表、`tool/prepare_fonts.py` 以及 Qt 侧加载时
/// 使用的名称精确一致（注意繁体字体为小写 `Misans TC VF`）；任何一处拼写
/// 不一致都会让 Flutter 静默回退到系统字体且不会报错。
///
/// [fallbacks] 里的系统字体用于媒体库中的繁体中文 / 日文 / 韩文 / emoji
/// 标题：这些是服务器返回的用户内容、不是 l10n 文案，超出内嵌字体的覆盖
/// 范围，交给系统字体渲染即可。
///
/// 若字体授权被撤销、需要停止分发，只需改这一处把 [primary] 与
/// [fallbacks] 换回系统字体族，主题与各页面无需改动。
library;

abstract final class SealFont {
  static const String primary = 'MiSans VF';
  static const String tc = 'Misans TC VF';
  static const String latin = 'MiSans Latin VF';

  static const List<String> fallbacks = <String>[
    'Misans TC VF',
    'MiSans Latin VF',
    'Microsoft YaHei UI',
    'Microsoft JhengHei UI',
    'Yu Gothic UI',
    'Meiryo UI',
    'Malgun Gothic',
    'Segoe UI Emoji',
    'Segoe UI',
    'sans-serif',
  ];
}
