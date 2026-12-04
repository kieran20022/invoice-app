/// Opens a web link outside the app. Only the web build can do this here (in
/// a new tab); elsewhere [openExternalUrl] returns false and the caller goes
/// through a platform channel instead (see `WhatsappService.openChat`).
library;

export 'external_link_stub.dart'
    if (dart.library.js_interop) 'external_link_web.dart';
