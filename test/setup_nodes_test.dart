import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:sealplayer2/core/net/setup_nodes.dart';

const uuid = '11111111-2222-3333-4444-555555555555';
const common = {'name', 'type', 'server', 'port'};

String vmess(Map<String, Object?> extra) => base64Encode(
  utf8.encode(
    jsonEncode({
      'v': '2',
      'add': 'vm.example',
      'port': '443',
      'id': uuid,
      ...extra,
    }),
  ),
);

String ssUri(
  String method,
  String pass,
  String server,
  int port,
  String name, {
  String query = '',
}) {
  final auth = base64Url
      .encode(utf8.encode('$method:$pass'))
      .replaceAll('=', '');
  return 'ss://$auth@$server:$port${query.isEmpty ? '' : '?$query'}#$name';
}

void main() {
  test('URI lines keep only safe fields for the supported types', () {
    final nodes = setupNodes(
      [
        ssUri('aes-256-gcm', 'secret', 'ss.example', 8388, 'SS%20one'),
        'trojan://tpw@tro.example:443?sni=tro.example&allowInsecure=1&type=ws&path=%2Fws&host=tro.example#Trojan',
        'vless://$uuid@vl.example:443?security=reality&sni=vl.example&pbk=abc_DEF&sid=0123&type=ws&path=%2Fws&host=vl.example&flow=xtls-rprx-vision&fp=chrome#VLESS',
        'vmess://${vmess({'ps': 'VMess', 'scy': 'aes-128-gcm', 'net': 'ws', 'tls': 'tls', 'sni': 'vm.example', 'host': 'vm.example', 'path': '/ws', 'fp': 'chrome'})}#VMess',
        'https://hu:hp@http.example:8443?sni=http.example&allowInsecure=1#HTTP',
        'socks5://su:sp@socks.example:1080#SOCKS',
      ].join('\n'),
    );

    expect(nodes.map((n) => n['type']), [
      'ss',
      'trojan',
      'vless',
      'vmess',
      'http',
      'socks5',
    ]);
    expect(nodes.first, {
      'name': 'SS one',
      'type': 'ss',
      'server': 'ss.example',
      'port': 8388,
      'cipher': 'aes-256-gcm',
      'password': 'secret',
    });
    expect(nodes[1]['sni'], 'tro.example');
    expect(nodes[1].containsKey('skip-cert-verify'), isFalse);
    expect(nodes[1]['ws-opts'], {
      'path': '/ws',
      'headers': {'Host': 'tro.example'},
    });
    expect(nodes[2]['reality-opts'], {
      'public-key': 'abc_DEF',
      'short-id': '0123',
    });
    expect(nodes[2]['flow'], 'xtls-rprx-vision');
    expect(nodes[3]['alterId'], 0);
    expect(nodes[3]['cipher'], 'aes-128-gcm');
    expect(nodes[4]['tls'], true);
    expect(nodes[4]['username'], 'hu');
    expect(nodes[4].containsKey('skip-cert-verify'), isFalse);
    expect(nodes[5], containsPair('password', 'sp'));

    const allowed = {
      ...common,
      'cipher',
      'password',
      'sni',
      'servername',
      'skip-cert-verify',
      'alpn',
      'tls',
      'uuid',
      'alterId',
      'flow',
      'client-fingerprint',
      'reality-opts',
      'network',
      'ws-opts',
      'grpc-opts',
      'username',
    };
    for (final node in nodes) {
      expect(node.keys.toSet(), everyElement(isIn(allowed)));
    }
    expect(nodes.any((n) => n.containsKey('plugin')), isFalse);
    expect(nodes.any((n) => n.containsKey('skip-cert-verify')), isFalse);
  });

  test('mixed Base64 VLESS and Hysteria2 survives the saved-node round trip', () {
    final pin = List.filled(32, 'ab').join(':');
    final lines = [
      'vless://$uuid@vl.example:443?type=ws&security=tls&pcs=&quicSecurity=none#WS',
      'vless://$uuid@vl.example:443?type=tcp&security=tls&pcs=$pin#TLS',
      'hysteria2://test%40auth@hy.example:8443/?insecure=false&sni=hy.example&pinSHA256=$pin&mport=8000-8010,8443#HY',
      'hy2://test@hy.example:443,5500-5520/?obfs=salamander&obfs-password=test-obfs#Hop',
    ];
    final result = importNodes(base64.encode(utf8.encode(lines.join('\n'))));
    expect(result.skipped, 0);
    expect(result.nodes.map((n) => n['type']), [
      'vless',
      'vless',
      'hysteria2',
      'hysteria2',
    ]);
    expect(result.nodes[1]['fingerprint'], 'ab' * 32);
    expect(result.nodes[2]['fingerprint'], 'ab' * 32);
    expect(result.nodes[2]['ports'], '8000-8010,8443');
    expect(result.nodes[2]['password'], Uri.decodeComponent('test%40auth'));
    expect(result.nodes[3]['ports'], '443,5500-5520');
    expect(result.nodes[3]['obfs-password'], 'test-obfs');
    expect(savedNodes(jsonEncode(result.nodes)), result.nodes);
  });

  test(
    'bad pins, ranges, transports and file-backed options are not discarded silently',
    () {
      for (final link in [
        'vless://$uuid@vl.example:443?security=tls&pcs=broken',
        'vless://$uuid@vl.example:443?security=none&pcs=${'11' * 32}',
        'vless://$uuid@vl.example:443?type=quic&quicSecurity=none',
        'hy2://auth@hy.example:443/?pinSHA256=invalid',
        'hy2://auth@hy.example:443/?mport=123-70000',
        'hy2://auth@hy.example:443/?mport=20-10',
        'hy2://auth@hy.example:443/?obfs=salamander',
        'hy2://auth@hy.example:443/?obfs-password=p',
        'hy2://auth@hy.example:443/?sni=good.example&SNI=wrong.example',
        'hy2://auth@hy.example:443/?private-key=file',
      ]) {
        expect(() => setupNodes(link), throwsFormatException);
      }
    },
  );

  test('common transports, SIP002 plugins, SSR and Hysteria v1 round trip', () {
    String b64(String v) => base64Url.encode(utf8.encode(v));
    final lines = [
      ssUri(
        'aes-256-gcm',
        'fixture',
        'ss.example',
        8388,
        'Obfs',
        query:
            'plugin=${Uri.encodeQueryComponent('obfs-local;obfs=tls;obfs-host=front.example')}',
      ),
      ssUri(
        'aes-128-gcm',
        'fixture',
        'ss.example',
        8388,
        'Plugin',
        query:
            'plugin=${Uri.encodeQueryComponent('v2ray-plugin;mode=websocket;tls;path=/stream;mux=0')}',
      ),
      'ssr://${b64('ssr.example:80:origin:aes-128-cfb:plain:${b64('sample')}/?remarks=${b64('SSR')}')}',
      'hysteria://hy.example:443?upmbps=20&downmbps=100&auth=sample&peer=hy.example',
      'vless://$uuid@v.example:443?security=tls&type=httpupgrade&ed=100&host=front.example&path=%2Fws',
      'vless://$uuid@v.example:443?security=tls&type=ws&ed=2048&eh=Early-Data',
      'vless://$uuid@v.example:443?security=tls&type=http&host=h.example&path=%2Fh2',
      'vless://$uuid@v.example:443?security=tls&type=xhttp&mode=stream-up&path=%2Fx',
    ];
    final result = importNodes(lines.join('\n'));
    expect(result.skipped, 0);
    expect(result.nodes.length, lines.length);
    final n = result.nodes;
    expect(n[0]['plugin-opts'], {'mode': 'tls', 'host': 'front.example'});
    expect(n[1]['plugin-opts'], {
      'mode': 'websocket',
      'tls': true,
      'path': '/stream',
      'mux': false,
    });
    expect(n[2]['protocol'], 'origin');
    expect(n[3]['auth-str'], 'sample');
    expect(n[4]['ws-opts'], {
      'path': '/ws',
      'headers': {'Host': 'front.example'},
      'v2ray-http-upgrade': true,
      'v2ray-http-upgrade-fast-open': true,
    });
    expect(n[5]['ws-opts'], {
      'max-early-data': 2048,
      'early-data-header-name': 'Early-Data',
    });
    expect(n[6]['h2-opts'], {
      'path': '/h2',
      'host': ['h.example'],
    });
    expect(n[7]['xhttp-opts'], {'path': '/x', 'mode': 'stream-up'});
    expect(savedNodes(jsonEncode(n)), n);
  });

  test('YAML takes proxies only and drops unknown node fields', () {
    final nodes = setupNodes('''
proxies:
  - name: y ss
    type: ss
    server: yss.example
    port: '8388'
    cipher: chacha20-ietf-poly1305
    password: pw
    udp: true
  - name: y plugin
    type: ss
    server: yplugin.example
    port: 8388
    cipher: aes-128-gcm
    password: pw
    plugin: external-binary
    plugin-opts: {mode: tls}
  - name: y http
    type: http
    server: yhttp.example
    port: 8080
    username: u
    password: p
    tls: true
    sni: yhttp.example
    skip-cert-verify: true
    headers: {X-Test: yes}
    ip-version: ipv4
  - name: ignored
    type: hysteria2
    server: hy.example
    port: 443
proxy-groups: [{name: auto, type: select, proxies: [y ss, y plugin, ignored, DIRECT]}]
rules: [MATCH,auto]
dns: {enable: true}
''');

    expect(nodes, hasLength(2));
    expect(nodes.map((n) => n['name']), ['y ss', 'y http']);
    expect(nodes.first.keys.toSet(), {...common, 'cipher', 'password'});
    expect(nodes[1]['tls'], true);
    expect(nodes[1].containsKey('headers'), isFalse);
    expect(nodes[1].containsKey('ip-version'), isFalse);
    expect(nodes.any((n) => n['name'] == 'y plugin'), isFalse);
  });

  test('unsupported plugin, transport and Reality are not degraded', () {
    final good = ssUri('aes-128-gcm', 'pw', 'h.example', 1, 'good');
    final body = [
      ssUri(
        'aes-128-gcm',
        'pw',
        'p.example',
        1,
        'plugin',
        query: 'plugin=obfs-local',
      ),
      'trojan://tpw@t.example:443?security=none#Plain trojan',
      'vless://$uuid@v.example:443?security=reality#No key',
      'vless://$uuid@v.example:443?security=reality&pbk=abc&sid=bad!id#Bad id',
      'vless://$uuid@v.example:443?type=kcp#KCP',
      'vless://$uuid@v.example:443?type=tcp&headerType=http#Header',
      'vless://$uuid@v.example:443?security=fake#Fake',
      good,
    ].join('\n');

    expect(setupNodes(body).single['name'], 'good');
  });

  test('saved Reality nodes keep TLS and their reality options', () {
    final node = setupNodes(
      'vless://$uuid@r.example:443?security=reality&pbk=abc_DEF&sid=01&sni=r.example#R',
    ).single;
    final again = savedNodes(jsonEncode([node])).single;

    expect(again['tls'], true);
    expect(again['servername'], 'r.example');
    expect(again['reality-opts'], {'public-key': 'abc_DEF', 'short-id': '01'});
    expect(again.containsKey('skip-cert-verify'), isFalse);

    expect(
      () => savedNodes(
        jsonEncode([
          {...node, 'name': 'unsupported', 'network': 'unknown-transport'},
        ]),
      ),
      throwsFormatException,
    );
  });

  test('a Base64 URI list and a saved JSON list use the same checks', () {
    final listed = setupNodes(
      base64Encode(
        utf8.encode(
          '${ssUri('aes-128-gcm', 'pw', 'legacy.example', 8389, 'One')}\n'
          'socks5://u:p@s.example:1080#Two',
        ),
      ),
    );
    expect(listed, hasLength(2));
    expect(listed.first['name'], 'One');

    final saved = savedNodes(jsonEncode(listed));
    expect(saved, hasLength(2));
    expect(saved.first['password'], 'pw');

    expect(() => savedNodes('{'), throwsFormatException);
    expect(() => savedNodes('{}'), throwsFormatException);
    expect(
      () => savedNodes('[{"type":"ss","server":"h.example","port":1}]'),
      throwsFormatException,
    );
  });

  test('legacy ss links, duplicate names, and line limits', () {
    final legacy = base64Encode(
      utf8.encode('aes-128-gcm:pw@legacy.example:8389'),
    );
    expect(setupNodes('ss://$legacy#Legacy').single, {
      'name': 'Legacy',
      'type': 'ss',
      'server': 'legacy.example',
      'port': 8389,
      'cipher': 'aes-128-gcm',
      'password': 'pw',
    });

    final same = setupNodes(
      [
        ssUri('aes-128-gcm', 'pw', 'h.example', 1, 'same'),
        ssUri('aes-128-gcm', 'pw', 'h.example', 1, 'same'),
      ].join('\n'),
    );
    expect(same.map((n) => n['name']), ['same', 'same 2']);

    final many = List.generate(
      305,
      (i) => ssUri('aes-128-gcm', 'pw', 'h.example', 1, 'node$i'),
    ).join('\n');
    expect(setupNodes(many), hasLength(300));
    expect(
      () => setupNodes(' ' * (2 * 1024 * 1024 + 1)),
      throwsFormatException,
    );
  });

  test('invalid nodes are skipped, and the error does not echo the body', () {
    final body = [
      'unknown://x.example:1#A',
      ssUri('aes-128-gcm', 'pw', 'h.example', 0, 'B'),
      ssUri('aes-128-gcm', 'pw', 'h.example', 70000, 'C'),
      ssUri('aes-128-gcm', 'pw', 'bad_host.example', 1, 'D'),
      'trojan://supersecret@bad_host.example:99999#F',
    ].join('\n');
    expect(() => setupNodes(body), throwsFormatException);

    try {
      setupNodes(body);
      fail('expected a FormatException');
    } on FormatException catch (error) {
      expect(error.message, isNot(contains('supersecret')));
      expect(error.message, isNot(contains('h.example')));
    }

    final ok = setupNodes(
      [
        ssUri('not-a-cipher', 'pw', 'h.example', 1, 'bad'),
        ssUri('aes-128-gcm', 'pw', 'h.example', 1, 'good'),
      ].join('\n'),
    );
    expect(ok.single['name'], 'good');
  });
}
