// A Logo-first title: the item name stays in the metadata line while the logo
// shows, and a plain text heading takes over when there is no logo or it fails.
import 'package:fluent_ui/fluent_ui.dart';

import '../emby/models/base_item.dart';
import '../theme/tokens.dart';
import 'media.dart';

const _metaSeparator = '  ·  ';

/// An item title as its server Logo, or as text when there is none.
///
/// While the logo shows, [meta] starts with the item name so the title is still
/// readable and announced; the text fallback then leaves the name out of [meta]
/// to avoid showing it twice.
class MediaTitle extends StatefulWidget {
  const MediaTitle({
    super.key,
    required this.item,
    required this.meta,
    this.style,
    this.metaStyle = const TextStyle(color: SealColors.textSecondary),
    this.tagline,
    this.height = 72,
    this.maxWidth = 360,
    this.fillWidth = false,
    this.spacing = SealSpace.sm,
  });

  final BaseItem item;

  /// Metadata after the title, e.g. year, runtime, rating.
  final List<String> meta;
  final TextStyle? style;
  final TextStyle metaStyle;

  final String? tagline;

  /// The tallest the logo may be, and its widest allowed extent.
  final double height;
  final double maxWidth;
  final bool fillWidth;
  final double spacing;

  @override
  State<MediaTitle> createState() => _MediaTitleState();
}

class _MediaTitleState extends State<MediaTitle> {
  var _logoFailed = false;

  @override
  void didUpdateWidget(covariant MediaTitle oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.item.id != widget.item.id ||
        oldWidget.item.logo != widget.item.logo) {
      // A new item (or a new logo) gets its own chance; the old failure is stale.
      _logoFailed = false;
    }
  }

  /// The error widget is built during a build, so flip after that frame.
  /// A late callback from the previous item must not affect the current one.
  void _logoFailedLater(String itemId, ({String itemId, String tag}) logo) {
    if (_logoFailed) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || widget.item.id != itemId || widget.item.logo != logo) {
        return;
      }
      setState(() => _logoFailed = true);
    });
  }

  Widget _text(TextStyle? style) => Text(
    widget.item.name,
    maxLines: 2,
    overflow: TextOverflow.ellipsis,
    style: style,
  );

  @override
  Widget build(BuildContext context) {
    final logo = _logoFailed ? null : widget.item.logo;
    final itemId = widget.item.id;
    final meta = [
      if (logo != null && !widget.fillWidth) widget.item.name,
      ...widget.meta,
    ].where((part) => part.isNotEmpty);
    final tagline = widget.tagline?.trim() ?? '';
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: widget.spacing,
      children: [
        if (logo == null)
          _text(widget.style)
        else
          Semantics(
            image: true,
            label: widget.item.name,
            excludeSemantics: true,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: widget.maxWidth,
                minHeight: widget.fillWidth ? 0 : widget.height,
                maxHeight: widget.fillWidth ? widget.maxWidth : widget.height,
              ),
              child: SizedBox(
                width: widget.maxWidth,
                child: EmbyImage(
                  itemId: logo.itemId,
                  tag: logo.tag,
                  type: 'Logo',
                  width: (widget.maxWidth * 2).round(),
                  fit: BoxFit.contain,
                  alignment: Alignment.centerLeft,
                  placeholder: SizedBox(height: widget.height),
                  fallback: const SizedBox.shrink(),
                  onError: () => _logoFailedLater(itemId, logo),
                ),
              ),
            ),
          ),
        if (widget.fillWidth)
          ExcludeSemantics(
            child: _text(const TextStyle(fontWeight: FontWeight.w600)),
          ),
        if (tagline.isNotEmpty)
          Text(
            tagline,
            style: const TextStyle(
              color: SealColors.textSecondary,
              fontStyle: FontStyle.italic,
            ),
          ),
        if (meta.isNotEmpty)
          Text(meta.join(_metaSeparator), style: widget.metaStyle),
      ],
    );
  }
}
