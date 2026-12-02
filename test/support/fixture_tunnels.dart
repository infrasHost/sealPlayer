import 'dart:io';
import 'dart:async';
import 'dart:convert';

void serveFixtureTunnels(
  ServerSocket up,
  Map<String, int> tunnels,
  Map<String, int> upstreamHits,
) {
  // Exactly these destinations map to pre-bound loopback sockets. Never
  // forward an arbitrary address received from the client under test.
  up.listen((socket) async {
    final incoming = StreamIterator(socket);
    Socket? peer;
    try {
      final bytes = <int>[];
      while (await incoming.moveNext()) {
        bytes.addAll(incoming.current);
        if (bytes.length > 8192) return;
        if (latin1.decode(bytes).endsWith('\r\n\r\n')) break;
      }
      final first = latin1.decode(bytes).split('\r\n').first.split(' ');
      if (first.length != 3 ||
          first[0] != 'CONNECT' ||
          !tunnels.containsKey(first[1])) {
        return;
      }
      final dest = first[1];
      upstreamHits.update(dest, (x) => x + 1, ifAbsent: () => 1);
      final target = peer = await Socket.connect(
        InternetAddress.loopbackIPv4,
        tunnels[dest]!,
      );
      socket.write('HTTP/1.1 200 Connection Established\r\n\r\n');
      await socket.flush();
      await Future.wait([
        () async {
          while (await incoming.moveNext()) {
            target.add(incoming.current);
            await target.flush();
          }
          await target.close();
        }(),
        target.cast<List<int>>().pipe(socket),
      ]);
    } on Object {
      /* peer cancelled */
    } finally {
      await incoming.cancel();
      peer?.destroy();
      socket.destroy();
    }
  });
}
