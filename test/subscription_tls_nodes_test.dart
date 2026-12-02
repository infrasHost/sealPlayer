import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:sealplayer2/core/net/setup_nodes.dart';

const uuid = '11111111-2222-3333-4444-555555555555';
final pin = List.filled(32, 'ab').join(':');
final normalizedPin = 'ab' * 32;

void main() {
  test('TUIC v5 keeps its security and functional fields', () {
    final node = setupNodes(
      'tuic://$uuid:pw-secret@tuic.example:443?'
      'congestion_control=bbr&udp_relay_mode=quic&alpn=h3&sni=tuic.example&'
      'disable_sni=1&reduce_rtt=1&heartbeat_interval=5000&'
      'request_timeout=9000&max_udp_relay_packet_size=1300&fast_open=1&'
      'max_open_streams=50&cwnd=20&bbr_profile=aggressive&'
      'recv_window_conn=1048576&recv_window=2097152&'
      'disable_mtu_discovery=1&max_datagram_frame_size=1400&'
      'udp_over_stream=1&udp_over_stream_version=2&ip=1.2.3.4&'
      'name_cert_verify=tuic.example&pinSHA256=$pin&insecure=1#TUIC%20five',
    ).single;

    expect(node, {
      'name': 'TUIC five',
      'type': 'tuic',
      'server': 'tuic.example',
      'port': 443,
      'uuid': uuid,
      'password': 'pw-secret',
      'congestion-controller': 'bbr',
      'udp-relay-mode': 'quic',
      'sni': 'tuic.example',
      'alpn': ['h3'],
      'disable-sni': true,
      'reduce-rtt': true,
      'heartbeat-interval': 5000,
      'request-timeout': 9000,
      'max-udp-relay-packet-size': 1300,
      'fast-open': true,
      'max-open-streams': 50,
      'cwnd': 20,
      'bbr-profile': 'aggressive',
      'recv-window-conn': 1048576,
      'recv-window': 2097152,
      'disable-mtu-discovery': true,
      'max-datagram-frame-size': 1400,
      'udp-over-stream': true,
      'udp-over-stream-version': 2,
      'ip': '1.2.3.4',
      'name-cert-verify': 'tuic.example',
      'fingerprint': normalizedPin,
    });
  });

  test('TUIC v4 token links use either the user info or a token parameter', () {
    final userInfo = setupNodes(
      'tuic://tok-en_123@tuic.example:443?udp_relay_mode=native#Four',
    ).single;
    expect(userInfo['token'], 'tok-en_123');
    expect(userInfo.containsKey('uuid'), isFalse);
    expect(userInfo.containsKey('password'), isFalse);
    expect(userInfo['udp-relay-mode'], 'native');

    final query = setupNodes('tuic://tuic.example:443?token=tok#Query').single;
    expect(query['token'], 'tok');

    final pair = setupNodes(
      'tuic://tuic.example:443?uuid=$uuid&password=pw#Pair',
    ).single;
    expect(pair['uuid'], uuid);
    expect(pair['password'], 'pw');
  });

  test('AnyTLS keeps its secret, hpkp pin and functional fields', () {
    final node = setupNodes(
      'anytls://any-secret@any.example:443?sni=any.example&'
      'alpn=h2,http%2F1.1&fp=chrome&hpkp=$pin&udp=1&'
      'client_metadata=meta%20data&idle_session_check_interval=20&'
      'idle_session_timeout=30&min_idle_session=0&disable_reuse=1&'
      'name_cert_verify=any.example&insecure=1&security=tls#Any',
    ).single;

    expect(node, {
      'name': 'Any',
      'type': 'anytls',
      'server': 'any.example',
      'port': 443,
      'username': 'any-secret',
      'password': 'any-secret',
      'sni': 'any.example',
      'alpn': ['h2', 'http/1.1'],
      'client-fingerprint': 'chrome',
      'fingerprint': normalizedPin,
      'udp': true,
      'client-metadata': 'meta data',
      'idle-session-check-interval': 20,
      'idle-session-timeout': 30,
      'min-idle-session': 0,
      'disable-reuse': true,
      'name-cert-verify': 'any.example',
    });
  });

  test('AnyTLS accepts username:secret and the pinSHA256 alias', () {
    final node = setupNodes(
      'anytls://alice:pw-two@any.example:443?pinSHA256=$pin#Pair',
    ).single;

    expect(node['username'], 'alice');
    expect(node['password'], 'pw-two');
    expect(node['udp'], true);
    expect(node['fingerprint'], normalizedPin);

    final encoded = setupNodes(
      'anytls://a%3Ab:pw@any.example:443#Encoded',
    ).single;
    expect(encoded['username'], 'a:b');
    expect(encoded['password'], 'pw');
  });

  test('alias conflicts and bad pins are rejected instead of preferred', () {
    final other = 'cd' * 32;
    for (final line in [
      'anytls://pw@a.example:443?hpkp=$pin&pinSHA256=$other#Pins differ',
      'anytls://pw@a.example:443?hpkp=$pin&fingerprint=$other#Pin aliases differ',
      'anytls://u:one@a.example:443?password=two#Secrets differ',
      'anytls://pw@a.example:443?fp=chrome&client_fingerprint=firefox#Fingerprints differ',
      'anytls://pw@a.example:443?sni=a.example&peer=b.example#Names differ',
      'tuic://$uuid:pw@t.example:443?congestion_control=bbr&congestion-controller=cubic#Controllers differ',
      'tuic://$uuid:pw@t.example:443?udp_relay_mode=native&udp-relay-mode=quic#Relay modes differ',
      'anytls://pw@a.example:443?hpkp=broken#Bad hpkp',
    ]) {
      expect(() => setupNodes(line), throwsFormatException, reason: line);
    }
  });

  test('YAML uses the same fields and rechecks saved nodes', () {
    final nodes = setupNodes('''
proxies:
  - name: y tuic
    type: tuic
    server: t.example
    port: 443
    uuid: $uuid
    password: pw
    congestion-controller: bbr
    udp-relay-mode: native
    reduce-rtt: true
    fingerprint: $pin
  - name: y any
    type: anytls
    server: a.example
    port: '443'
    password: pw
    client-fingerprint: firefox
    udp: false
''');

    expect(nodes.map((node) => node['type']), ['tuic', 'anytls']);
    expect(nodes.first['fingerprint'], normalizedPin);
    expect(nodes.first['udp-relay-mode'], 'native');
    expect(nodes[1]['client-fingerprint'], 'firefox');
    expect(nodes[1]['udp'], false);

    final saved = savedNodes(jsonEncode(nodes));
    expect(saved, nodes);
  });

  test('bad credentials, values and unknown keys skip the whole node', () {
    for (final line in [
      'tuic://not-a-uuid:pw@t.example:443#Bad uuid',
      'tuic://$uuid:@t.example:443#Empty secret',
      'tuic://$uuid:pw@t.example:443?congestion_control=reno#Bad controller',
      'tuic://$uuid:pw@t.example:443?udp_relay_mode=fast#Bad relay mode',
      'tuic://$uuid:pw@t.example:443?disable_sni=maybe#Bad bool',
      'tuic://$uuid:pw@t.example:443?ip=nope!#Bad ip',
      'tuic://$uuid:pw@t.example:443?udp_over_stream_version=3#Bad version',
      'tuic://$uuid:pw@t.example:443?pinSHA256=broken#Bad pin',
      'tuic://$uuid:pw@t.example:443?transport=ws#Unknown parameter',
      'anytls://@a.example:443#No secret',
      'anytls://pw@a.example:443?security=reality#Bad security',
      'anytls://pw@a.example:443?fp=chrome%20extra#Bad fingerprint',
      'anytls://pw@a.example:443?idle_session_timeout=0#Bad timeout',
      'anytls://pw@a.example:443?udp=maybe#Bad udp',
    ]) {
      expect(() => setupNodes(line), throwsFormatException, reason: line);
    }
  });

  test('YAML credential mixes and unknown fields are rejected', () {
    const good =
        '''
proxies:
  - name: good
    type: anytls
    server: good.example
    port: 443
    password: pw
  - name: token and uuid
    type: tuic
    server: t.example
    port: 443
    token: tok
    uuid: $uuid
    password: pw
  - name: unknown
    type: tuic
    server: t.example
    port: 443
    uuid: $uuid
    password: pw
    network: tcp
''';
    expect(setupNodes(good).single['name'], 'good');
  });

  test('absent names fall back to type, server and port', () {
    final nodes = setupNodes(
      [
        'tuic://$uuid:pw@t.example:443',
        'anytls://pw@a.example:8443',
      ].join('\n'),
    );
    expect(nodes.map((node) => node['name']), [
      'tuic t.example:443',
      'anytls a.example:8443',
    ]);
  });
}
