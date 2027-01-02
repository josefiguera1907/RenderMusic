import 'dart:js_interop';

import 'package:web/web.dart' as web;

/// Makes the browser ask for confirmation before the page is reloaded or
/// closed while [active]. A Jam lives in this page: losing it disconnects
/// everybody. Browsers only show the prompt once the user has interacted
/// with the page.
void setJamUnloadGuard(bool active) {
  web.window.onbeforeunload = active
      ? ((web.Event event) {
          event.preventDefault();
          // Chromium still keys the prompt off returnValue.
          (event as web.BeforeUnloadEvent).returnValue = '';
        }).toJS
      : null;
}
