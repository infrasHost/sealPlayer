import 'package:flutter_test/flutter_test.dart';
import 'package:sealplayer2/core/net/subscription_groups.dart';

Map<String, Object?> group(
  String name,
  String type,
  List<Object?> proxies, [
  Map<String, Object?> extra = const {},
]) => {'name': name, 'type': type, 'proxies': proxies, ...extra};

void main() {
  test('null and empty input have no groups', () {
    expect(subscriptionGroups(null, {'a'}), isEmpty);
    expect(subscriptionGroups(const [], {'a'}), isEmpty);
  });

  test('nested groups expand to ordered unique leaves and drop metadata', () {
    final out = subscriptionGroups(
      [
        group(
          'main',
          'select',
          ['first', 'auto', 'second'],
          {
            'url': 'https://example.test',
            'interval': 300,
            'tolerance': 50,
            'lazy': true,
          },
        ),
        group('auto', 'url-test', ['first', 'third']),
        group('backup', 'fallback', ['second']),
      ],
      {'first', 'second', 'third'},
    );

    expect(out.keys, ['main', 'auto', 'backup']);
    expect(out['main'], ['first', 'third', 'second']);
    expect(out['auto'], ['first', 'third']);
    expect(out['backup'], ['second']);
  });

  test('direct nets and names are trimmed', () {
    final out = subscriptionGroups(
      [
        group('  main  ', 'select', ['  one  ', 'two']),
      ],
      {'one', 'two'},
    );
    expect(out, {
      'main': ['one', 'two'],
    });
  });

  test('duplicate group names and group/node collisions are rejected', () {
    expect(
      () => subscriptionGroups(
        [
          group('same', 'select', ['a']),
          group('same', 'select', ['a']),
        ],
        {'a'},
      ),
      throwsFormatException,
    );
    expect(
      () => subscriptionGroups(
        [
          group('a', 'select', ['a']),
        ],
        {'a'},
      ),
      throwsFormatException,
    );
  });

  test('unknown and non-text references are rejected', () {
    expect(
      () => subscriptionGroups(
        [
          group('main', 'select', ['missing']),
        ],
        {'a'},
      ),
      throwsFormatException,
    );
    expect(
      () => subscriptionGroups(
        [
          group('main', 'select', [7]),
        ],
        {'a'},
      ),
      throwsFormatException,
    );
    expect(
      () => subscriptionGroups(
        [
          group('main', 'select', ['  ']),
        ],
        {'a'},
      ),
      throwsFormatException,
    );
  });

  test('self and mutual cycles are rejected', () {
    expect(
      () => subscriptionGroups([
        group('a', 'select', ['a']),
      ], {}),
      throwsFormatException,
    );
    expect(
      () => subscriptionGroups([
        group('a', 'select', ['b']),
        group('b', 'fallback', ['a']),
      ], {}),
      throwsFormatException,
    );
    expect(
      () => subscriptionGroups([
        group('a', 'select', ['b']),
        group('b', 'select', ['c']),
        group('c', 'select', ['a']),
      ], {}),
      throwsFormatException,
    );
  });

  test(
    'built-in policies are not missing nodes or selectable subscription exits',
    () {
      expect(
        subscriptionGroups(
          [
            group('policy only', 'select', ['DIRECT', 'REJECT']),
            group('mixed', 'select', [
              'DIRECT',
              'policy only',
              'a',
              'REJECT-DROP',
              'PASS',
            ]),
          ],
          {'a'},
        ),
        {
          'policy only': <String>[],
          'mixed': ['a'],
        },
      );
      expect(
        () => subscriptionGroups(
          [
            group('typo', 'select', ['NOT-A-NODE']),
          ],
          {'a'},
        ),
        throwsFormatException,
      );
    },
  );

  test('unsupported types and fields are rejected', () {
    for (final type in ['load-balance', 'relay', 'SELECT', '']) {
      expect(
        () => subscriptionGroups(
          [
            group('main', type, ['a']),
          ],
          {'a'},
        ),
        throwsFormatException,
        reason: type,
      );
    }
    for (final extra in [
      {
        'use': ['provider'],
      },
      {'filter': 'x'},
      {'include-all': true},
      {'icon': 'https://example.test/i.png'},
      {'expected-status': '204'},
      {'disable-udp': true},
    ]) {
      expect(
        () => subscriptionGroups(
          [
            group('main', 'select', ['a'], extra),
          ],
          {'a'},
        ),
        throwsFormatException,
        reason: extra.keys.first,
      );
    }
  });

  test('bad shapes are rejected', () {
    expect(
      () => subscriptionGroups({'name': 'main'}, {'a'}),
      throwsFormatException,
    );
    expect(() => subscriptionGroups(['main'], {'a'}), throwsFormatException);
    expect(
      () => subscriptionGroups(
        [
          {'name': 'main', 'type': 'select'},
        ],
        {'a'},
      ),
      throwsFormatException,
    );
    expect(
      () => subscriptionGroups(
        [
          {'name': 'main', 'type': 'select', 'proxies': 'a'},
        ],
        {'a'},
      ),
      throwsFormatException,
    );
    expect(
      () => subscriptionGroups(
        [
          {
            'type': 'select',
            'proxies': ['a'],
          },
        ],
        {'a'},
      ),
      throwsFormatException,
    );
  });

  test(
    'group count, depth, references, leaves and name length are bounded',
    () {
      expect(
        () => subscriptionGroups(
          List.generate(201, (i) => group('g$i', 'select', const [])),
          {},
        ),
        throwsFormatException,
      );

      final deep = List.generate(
        34,
        (i) => group('g$i', 'select', [i == 33 ? 'leaf' : 'g${i + 1}']),
      );
      expect(() => subscriptionGroups(deep, {'leaf'}), throwsFormatException);

      expect(
        () => subscriptionGroups(
          List.generate(
            200,
            (i) => group('g$i', 'select', List.filled(51, 'leaf')),
          ),
          {'leaf'},
        ),
        throwsFormatException,
      );

      final nodes = {for (var i = 0; i < 5001; i++) 'n$i'};
      expect(
        () => subscriptionGroups([
          group('main', 'select', nodes.toList()),
        ], nodes),
        throwsFormatException,
      );

      expect(
        () => subscriptionGroups([group('x' * 81, 'select', const [])], {}),
        throwsFormatException,
      );
    },
  );

  test('errors use fixed messages and do not echo the input', () {
    Object? caught;
    try {
      subscriptionGroups(
        [
          group('a secret group', 'select', ['a secret missing node']),
        ],
        {'a secret node'},
      );
    } on FormatException catch (error) {
      caught = error;
    }
    expect(caught, isA<FormatException>());
    expect((caught! as FormatException).message, isNot(contains('secret')));
  });
}
