import 'package:fluent_ui/fluent_ui.dart';

import '../../core/emby/models/base_item.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/media.dart';

/// Each square is one image belonging to the Emby genre or tag itself.
class FacetGrid extends StatelessWidget {
  const FacetGrid({
    super.key,
    required this.items,
    required this.tags,
    required this.onOpen,
    required this.header,
  });
  final List<BaseItem> items;
  final bool tags;
  final ValueChanged<BaseItem> onOpen;
  final Widget header;

  @override
  Widget build(BuildContext context) => CustomScrollView(
    slivers: [
      SliverToBoxAdapter(child: header),
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(pageInset, 0, pageInset, pageInset),
        sliver: SliverLayoutBuilder(
          builder: (context, constraints) {
            const gap = SealSpace.lg;
            final w = constraints.crossAxisExtent;
            final cols = ((w + gap) / 164).floor().clamp(1, 14);
            final size = (w - gap * (cols - 1)) / cols;
            return SliverGrid.builder(
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: cols,
                crossAxisSpacing: gap,
                mainAxisSpacing: 18,
                mainAxisExtent:
                    size + MediaQuery.textScalerOf(context).scale(16) * 2.8 + 8,
              ),
              itemCount: items.length,
              itemBuilder: (context, index) {
                final item = items[index];
                return HoverButton(
                  onPressed: () => onOpen(item),
                  builder: (context, states) => FocusBorder(
                    focused: states.isFocused,
                    style: const FocusThemeData(
                      borderRadius: BorderRadius.all(
                        Radius.circular(SealRadius.md),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        AspectRatio(
                          aspectRatio: 1,
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: EmbyImage(
                              itemId: item.id,
                              tag: item.primaryImageTag,
                              width: 400,
                              icon: tags
                                  ? FluentIcons.tag
                                  : FluentIcons.library,
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          item.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 16, height: 1.3),
                        ),
                      ],
                    ),
                  ),
                );
              },
            );
          },
        ),
      ),
    ],
  );
}
