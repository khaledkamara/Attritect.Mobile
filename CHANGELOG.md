# Changelog

## 0.3.0 (`@attritect/pro-mobile-angular`), 0.2.0 (.NET)

- `[MobileCard]` on a `[CrudPage]` class chooses what a row's card shows on a phone. It is in the new package `Attritect.Pro.Mobile`; `AddMobilePages()` sends it with the schema.

## 0.2.0 (`@attritect/pro-mobile-angular`)

- `@attritect/pro-mobile-angular/pages`: the screens of a `[CrudPage]` for phones (cards, search, filters, form, lookups), and `mobileCrudRoutes`.
- The back button asks a dialog to close, as Escape does, so a form can keep what was typed.

## 0.1.0

- `@attritect/pro-mobile-angular`: server and session, back button, share sheet and clipboard, daily notice, app switching, `Shelf`, and a fake phone for tests.
- `Attritect.Pro.Mobile.AspNetCore`: app sessions on the cookie sign-in, and CORS for Capacitor's pages.
