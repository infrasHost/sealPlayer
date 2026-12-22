import 'dart:convert';
import 'dart:io';

import '../l10n/app_localizations.dart';

enum AuthorizationResult { accepted, denied, failed }

Future<void> respondToAuthorization(
  HttpResponse response,
  AppLocalizations labels,
  String service,
  AuthorizationResult result,
) {
  response.headers
    ..contentType = ContentType.html
    ..set('Cache-Control', 'no-store')
    ..set('Referrer-Policy', 'no-referrer')
    ..set(
      'Content-Security-Policy',
      "default-src 'none'; style-src 'unsafe-inline'; frame-ancestors 'none'; base-uri 'none'",
    );
  response.write(authorizationPage(labels, service, result));
  return response.close();
}

// Only the consent response has arrived. Token exchange still happens in the app.
String authorizationPage(
  AppLocalizations l,
  String service,
  AuthorizationResult result,
) {
  final (badge, title, detail, color, icon) = switch (result) {
    AuthorizationResult.accepted => (
      l.oauthAccepted,
      l.oauthReceived,
      l.roomLoginComplete,
      '#81d5a2',
      'M6 12l4 4 8-8',
    ),
    AuthorizationResult.denied => (
      l.oauthDenied,
      l.oauthCancelled,
      l.oauthRetry,
      '#e4c288',
      'M7 7l10 10m0-10L7 17',
    ),
    AuthorizationResult.failed => (
      l.oauthFailed,
      l.oauthInvalid,
      l.roomLoginInvalid,
      '#ff9898',
      'M12 6v8m0 4v.1',
    ),
  };
  String escape(String text) => htmlEscape.convert(text);
  return '''<!doctype html>
<html lang="${escape(l.localeName)}"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>${escape(title)} · Seal Player</title>
<style>
*{box-sizing:border-box}body{margin:0;min-height:100vh;display:grid;place-items:center;padding:20px;
color:#f2f4f8;color-scheme:dark;font:15px/1.65 MiSans,"Segoe UI","Microsoft YaHei",sans-serif;
background:radial-gradient(ellipse at 22% 15%,#263342,transparent 54%),radial-gradient(ellipse at 82% 89%,#282838,transparent 54%),#0c1117}
main{--status:$color;width:min(100%,440px);padding:clamp(22px,6vw,38px);background:#191d23b8;
backdrop-filter:blur(22px);border:1px solid #ffffff30;border-radius:22px;text-align:center;
box-shadow:0 26px 85px #0006,inset 0 1px #ffffff0d;overflow-wrap:anywhere}
header{display:flex;align-items:center;justify-content:space-between;gap:12px;font-weight:600}
span{border:1px solid currentColor;border-radius:28px;font-size:12px;color:var(--status);padding:2px 10px}
svg{display:block;margin:36px auto 18px;color:var(--status);background:#ffffff08;border-radius:50%}
h1{font-size:26px;line-height:1.3;margin:4px 0 12px}p{margin:0;color:#b4b8c2}
footer{border-top:1px solid #ffffff20;margin-top:30px;padding-top:18px;color:#b4b8c2;font-size:13px}
</style></head><body><main>
<header>Seal Player<span>${escape(badge)}</span></header>
<svg viewBox="0 0 24 24" width="68" height="68" fill="none" stroke="currentColor" aria-hidden="true">
<circle cx="12" cy="12" r="11.5" stroke-width=".45" opacity=".6"/>
<path d="$icon" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round"/></svg>
<p>${escape(service)}</p><h1>${escape(title)}</h1><p>${escape(detail)}</p>
<footer>${escape(l.oauthClose)}</footer></main></body></html>''';
}
