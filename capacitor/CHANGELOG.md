# Changelog

## 0.8.0 (`@attritect/pro-mobile-angular`)

- `Notices`: notices at chosen times with their own words, a page to open and a button, made by the phone itself.
- `KeptFiles` (from `@attritect/pro-mobile-angular/kept-files`): files from the internet kept in the app's storage, to open again without a connection.

## 0.7.0 (`@attritect/pro-mobile-angular`)

- `@attritect/pro-mobile-angular/dock`: `<mobile-dock>`, a bar at the bottom with the most important page in a raised circle.
- `overDarkPage` keeps the clock and the icons of the phone readable when the app changes its colours.

## 0.6.0 (`@attritect/pro-mobile-angular`), 0.1.0 (`@attritect/pro-mobile-voice`)

- Speech to words on an Android phone, without a server, and `LiveReading` to follow a known text word by word.

## 0.5.0 (`@attritect/pro-mobile-angular`), 0.4.0 (.NET)

- `[CallButton]` on a phone number's column puts a button on each row that calls it.

## 0.4.0 (`@attritect/pro-mobile-angular`), 0.3.0 (.NET)

- `[Offline]` on a `[CrudPage]` class keeps its list on the phone, to read without a connection. `provideOfflineLists` says whose it is, `forgetLists` removes it.
- `MobileCards` is now `MobilePages`, and its `For` is `CardFor`, as it reads both attributes.
- Fixed: typing slowly in a page's search opened the page anew after the first letters, and lost the rest.

## 0.3.0 (`@attritect/pro-mobile-angular`), 0.2.0 (.NET)

- `[MobileCard]` on a `[CrudPage]` class chooses what a row's card shows on a phone. It is in the new package `Attritect.Pro.Mobile`; `AddMobilePages()` sends it with the schema.

## 0.2.0 (`@attritect/pro-mobile-angular`)

- `@attritect/pro-mobile-angular/pages`: the screens of a `[CrudPage]` for phones (cards, search, filters, form, lookups), and `mobileCrudRoutes`.
- The back button asks a dialog to close, as Escape does, so a form can keep what was typed.

## 0.1.0

- `@attritect/pro-mobile-angular`: server and session, back button, share sheet and clipboard, daily notice, app switching, `Shelf`, and a fake phone for tests.
- `Attritect.Pro.Mobile.AspNetCore`: app sessions on the cookie sign-in, and CORS for Capacitor's pages.
