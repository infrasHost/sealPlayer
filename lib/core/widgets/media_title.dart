// A Logo-first title: the item name stays in the metadata line while the logo
// shows, and a plain text heading takes over when there is no logo or it fails.
import 'package:fluent_ui/fluent_ui.dart';

import '../emby/models/base_item.dart';
import '../theme/tokens.dart';
import 'media.dart';

Text? mediaMetadata({
  required double? rating,
  required TextStyle style,
  List<String> beforeRating = const [],
  List<String> afterRating = const [],
}) {
  const separator = TextSpan(text: '  ·  ');
  final spans = <TextSpan>[];
  void addFields(List<String> fields) {
    for (final field in fields) {
      if (field.isEmpty) continue;
      if (spans.isNotEmpty) spans.add(separator);
      spans.add(TextSpan(text: field));
    }
  }

  addFields(beforeRating);
  if (rating != null) {
    if (spans.isNotEmpty) spans.add(separator);
    spans.add(
      const TextSpan(
        text: '★',
        style: TextStyle(color: SealColors.ratingStar),
      ),
    );
    spans.add(TextSpan(text: ' ${rating.toStringAsFixed(1)}'));
  }
  addFields(afterRating);
  if (spans.isEmpty) return null;
  return Text.rich(TextSpan(children: spans), style: style);
}

/// An item title as its server Logo, or as text when there is none.
///
/// While the logo shows, [meta] starts with the item name so the title is still
/// readable and announced; the text fallback then leaves the name out of [meta]
/// to avoid showing it twice.
class MediaTitle extends StatefulWidget {
  const MediaTitle({
    super.key,
    required this.item,
    this.meta,
    this.style,
    this.metaStyle = const TextStyle(color: SealColors.textSecondary),
    this.tagline,
    this.height = 72,
    this.maxWidth = 360,
    this.fillWidth = false,
    this.useLogo = true,
    this.spacing = SealSpace.sm,
  });

  final BaseItem item;

  final List<String>? meta;
  final TextStyle? style;
  final TextStyle metaStyle;

  final String? tagline;

  /// The tallest the logo may be, and its widest allowed extent.
  final double height;
  final double maxWidth;
  final bool fillWidth;
  final bool useLogo;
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
    final logo = widget.useLogo ? widget.item.logo : null;
    final itemId = widget.item.id;
    final tagline = widget.tagline?.trim() ?? '';
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: widget.spacing,
      children: [
        if (logo == null)
          _text(widget.style)
        else
          Stack(
            children: [
              // Keep the failed image mounted to retry when its route recovers.
              Offstage(
                offstage: _logoFailed,
                child: Semantics(
                  image: true,
                  label: widget.item.name,
                  excludeSemantics: true,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: widget.maxWidth,
                      minHeight: widget.fillWidth ? 0 : widget.height,
                      maxHeight: widget.fillWidth
                          ? widget.maxWidth
                          : widget.height,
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
                        onRetry: () => setState(() => _logoFailed = false),
                      ),
                    ),
                  ),
                ),
              ),
              if (_logoFailed) _text(widget.style),
            ],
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
        if (widget.meta case final fields?)
          ?mediaMetadata(
            beforeRating: [
              if (logo != null && !_logoFailed && !widget.fillWidth)
                widget.item.name,
            ],
            rating: widget.item.communityRating,
            afterRating: fields,
            style: widget.metaStyle,
          ),
      ],
    );
  }
}
