import 'package:fluent_ui/fluent_ui.dart';

import '../../core/servers/servers.dart';
import 'login_page.dart';

export 'server_address.dart' show parseServerAddress;

Future<void> editServer(
  BuildContext context,
  Server server, {
  bool addRoute = false,
}) => showDialog<void>(
  context: context,
  barrierDismissible: false,
  builder: (_) =>
      ServerLoginForm(dialog: true, editing: server, addRoute: addRoute),
);
