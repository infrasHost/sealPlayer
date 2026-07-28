import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:sealplayer/app/app_preferences.dart';
import 'package:sealplayer/app/app_state.dart';
import 'package:sealplayer/emby/models/base_item.dart';
import 'package:sealplayer/ui/theme.dart';
import 'package:sealplayer/ui/widgets/poster_card.dart';

import 'support/fake_emby.dart';

Widget _posterApp({
  required AppState state,
  required BaseItem item,
}) {
  final client = stubClient(StubHttpAdapter((_) => emptyItems()));
  return ChangeNotifierProvider<AppState>.value(
    value: state,
    child: MaterialApp(
      theme: buildSealTheme(),
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: 180,
            child: PosterCard(
              item: item,
              client: client,
              onTap: () {},
            ),
          ),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('poster rating stays hidden when the preference is disabled',
      (tester) async {
    final item = BaseItem(
      id: 'movie',
      name: 'Movie',
      type: 'Movie',
      communityRating: 8.36,
    );

    await tester.pumpWidget(
      _posterApp(state: AppState.test(), item: item),
    );

    expect(find.byKey(const ValueKey('poster-rating-movie')), findsNothing);
    expect(find.text('8.4'), findsNothing);
  });

  testWidgets('poster rating shows one decimal when the preference is enabled',
      (tester) async {
    final item = BaseItem(
      id: 'movie',
      name: 'Movie',
      type: 'Movie',
      communityRating: 8.36,
    );
    final state = AppState.test(
      preferences: const AppPreferences(
        showPosterRatings: true,
        dataCacheEnabled: false,
      ),
    );

    await tester.pumpWidget(_posterApp(state: state, item: item));

    expect(
      find.byKey(const ValueKey('poster-rating-movie')),
      findsOneWidget,
    );
    expect(find.text('8.4'), findsOneWidget);
  });

  testWidgets('an existing poster refreshes when the preference changes',
      (tester) async {
    final item = BaseItem(
      id: 'movie',
      name: 'Movie',
      type: 'Movie',
      communityRating: 8.36,
    );
    final state = AppState.test();

    await tester.pumpWidget(_posterApp(state: state, item: item));
    expect(find.byKey(const ValueKey('poster-rating-movie')), findsNothing);

    await state.updatePreferences(
      state.preferences.copyWith(showPosterRatings: true),
    );
    await tester.pump();

    expect(
      find.byKey(const ValueKey('poster-rating-movie')),
      findsOneWidget,
    );
  });

  testWidgets('poster rating stays hidden when the item has no rating',
      (tester) async {
    final state = AppState.test(
      preferences: const AppPreferences(
        showPosterRatings: true,
        dataCacheEnabled: false,
      ),
    );

    await tester.pumpWidget(
      _posterApp(
        state: state,
        item: BaseItem(id: 'movie', name: 'Movie', type: 'Movie'),
      ),
    );

    expect(find.byKey(const ValueKey('poster-rating-movie')), findsNothing);
  });
}
