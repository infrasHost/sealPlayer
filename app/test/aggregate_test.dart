import 'package:flutter_test/flutter_test.dart';
import 'package:sealplayer/app/app_state.dart';
import 'package:sealplayer/app/server_profile.dart';
import 'package:sealplayer/emby/models/base_item.dart';

void main() {
  test('aggregate sorting preserves same-name items from different servers',
      () {
    final items = [
      ScopedMediaItem(
        serverId: 'server-a',
        item: BaseItem(
          id: 'a-1',
          name: 'Same movie',
          dateCreated: DateTime.utc(2026, 1, 1),
        ),
      ),
      ScopedMediaItem(
        serverId: 'server-b',
        item: BaseItem(
          id: 'b-1',
          name: 'Same movie',
          dateCreated: DateTime.utc(2026, 2, 1),
        ),
      ),
    ];

    final sorted = sortAggregateItems(items);
    expect(sorted, hasLength(2));
    expect(sorted.map((item) => item.serverId), ['server-b', 'server-a']);
    expect(sorted.map((item) => item.item.name).toSet(), {'Same movie'});
  });
}
