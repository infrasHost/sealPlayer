import 'package:flutter_test/flutter_test.dart';
import 'package:sealplayer2/core/l10n/app_localizations_en.dart';
import 'package:sealplayer2/core/l10n/app_localizations_zh.dart';
import 'package:sealplayer2/core/net/oauth_callback.dart';

void main() {
  for (final labels in [AppLocalizationsEn(), AppLocalizationsZh()]) {
    for (final result in AuthorizationResult.values) {
      test(
        '${labels.localeName} offline callback $result escapes service names',
        () {
          final page = authorizationPage(labels, '<script>"&</script>', result);
          expect(
            page,
            contains(switch (result) {
              AuthorizationResult.accepted => labels.oauthReceived,
              AuthorizationResult.denied => labels.oauthCancelled,
              AuthorizationResult.failed => labels.oauthInvalid,
            }),
          );
          expect(page, contains(labels.oauthClose));
          expect(page, contains('&lt;script&gt;&quot;&amp;'));
          expect(page, contains('<svg'));
          expect(
            page,
            isNot(contains(RegExp(r'<script|https?:|url[(]|@import'))),
          );
        },
      );
    }
  }
}
