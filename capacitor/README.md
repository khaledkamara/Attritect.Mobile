# Attritect.Pro.Mobile

What every Attritect phone app needs, so an app repository holds only its own screens. The apps are the Angular web apps,
wrapped with [Capacitor](https://capacitorjs.com) for Android and iOS.

| Folder | What |
|---|---|
| `angular/` | `@attritect/pro-mobile-angular` (Angular 22, Capacitor 9) |
| `voice/` | `@attritect/pro-mobile-voice`: speech to words on the phone itself. Apart, because it brings native code |
| `server/` | `Attritect.Pro.Mobile.AspNetCore`: the same API and the same cookie sign-in for a phone app |

## What is in it

| Part | What it does |
|---|---|
| `provideMobile`, `mobileServer` | Sends the API's requests to the server, with the session. The session is kept in the Keystore or the Keychain |
| `AddMobileApps`, `UseMobileApps`, `UseAppSessions` | The server side: the ticket of the cookie sign-in travels in headers for an app. Browsers keep their HttpOnly cookie |
| `BackButton` | Android's back button: closes an open dialog, goes back, then leaves the app |
| `handOverFile`, `shareLink`, `copyText` | The phone's share sheet and clipboard: a web view has no downloads |
| `DailyNotice` | One notice a day, made by the phone: no server and no push keys. It goes quiet after 14 days without opening the app |
| `Notices` | Notices at chosen times, each with its own words and page, and one button: no server and no push keys. `exact()` says whether the phone lets them come at the minute |
| `onAppSwitch` | When the person leaves the app or comes back |
| `Shelf` (from `@attritect/pro-mobile-angular/shelf`) | JSON kept on the device by name, for working offline. It works on the web too, and brings no phone code with it |
| `KeptFiles` (from `@attritect/pro-mobile-angular/kept-files`) | Files from the internet, brought once and then kept in the app's own storage. It works on the web too |
| `mobileCrudRoutes`, `MobilePageView` (from `@attritect/pro-mobile-angular/pages`) | Every `[CrudPage]` as phone screens, from the same schema as the web admin |
| `[MobileCard]`, `[Offline]` (`Attritect.Pro.Mobile`), `AddMobilePages()` | What a row's card shows on a phone, and which lists open without a connection, said on the page class |
| `LiveReading` (from `@attritect/pro-mobile-angular/voice`), `phoneVoice`, `canListen` | Follows someone who says a known text, word by word: see `voice/README.md` |
| `<mobile-dock>` (from `@attritect/pro-mobile-angular/dock`) | The bar at the bottom, with the most important page in a raised circle in the middle |
| `overDarkPage` | Light or dark clock and icons at the edges of the screen, when the app changes its colours |
| `testing/fake-phone.js` | Stands in for the native side, to test an app's phone build in an ordinary browser |

Not here yet: speech recognition on an iPhone, and server push.

## Use it in an app

Server (.NET):

```csharp
services.AddMobileApps();
services.AddAuthentication(CookieAuthenticationDefaults.AuthenticationScheme).AddCookie(o => o.UseAppSessions());

app.UseMobileApps();        // before authentication, and before anything that refuses requests
app.UseAuthentication();
```

Angular, in the phone build only:

```ts
provideHttpClient(withInterceptors([...others, mobileServer])),
provideMobile({ server: 'https://app.example.com', homes: ['/', '/login'] }),
```

The app's `package.json` must list the Capacitor plugins that the package names as peer dependencies: `cap sync` reads that file only.
Android needs `ACCESS_NETWORK_STATE` in the manifest, or the page is never told that the connection is back.

## Screens from `[CrudPage]`

The page class is written once. The engine serves its schema, Attritect.Pro.Ui draws it as a table, and this package draws it for a phone:

| On the class | On the phone |
|---|---|
| `[Grid]` | A card per row: the first text is its name, the first choice or yes/no its state, then up to three lines. Pressing it shows every column |
| `[MobileCard]` | Chooses the card instead: see below |
| `[CallButton]` on a `[Grid]` text | A button on the card, and beside the number, that calls it. Works without a connection to the server |
| `[Offline]` | The list opens without a connection, to read: see below |
| `[Search]` | The first text search is always on the screen; the others, and the sorting, are in a sheet |
| `[Field]`, validation | A form on the whole screen, with the server's message beside each field. Closing asks first when something was typed |
| `[Lookup]` | The phone's own list up to 12 rows, else a sheet with a search that forgives Arabic letter forms |
| `[RowAction]`, `[Parent]`, permissions, soft delete, history, Hijri dates | As on the web |

```ts
{ path: 'admin', loadChildren: () => import('@attritect/pro-mobile-angular/pages').then(m => m.mobileCrudRoutes) }
```

Use it in place of `crudRoutes`. A wide screen still gets the web table, so one address serves both. The options and the colors are those of
`provideCrudUi` and the `--ae-*` variables. It has no phone code in it, so a website can use it too. In a phone app, exported files need the share sheet:

```ts
{ provide: SAVE_FILE, useValue: (file: CrudFile) => handOverFile(file.blob, file.fileName) }
```

### Choose the card: `[MobileCard]`

```csharp
[Grid, MobileCard(CardPart.Title)]              public string? StudentName { get; set; }
[Grid, MobileCard(ShowLabel = false)]           public string? CircleName { get; set; }   // clear without its label
[Grid, MobileCard(Order = 1)]                   public string? Phone { get; set; }
[Grid, MobileCard(CardPart.Badge)]              public bool IsActive { get; set; }
[Grid]                                          public DateOnly JoinedOn { get; set; }    // only after pressing the card
```

The attribute is in `Attritect.Pro.Mobile`, which has no web framework in it, so page models may use it. The server sends it with the schema:

```csharp
services.AddCrudEngine(...).UseEntityFrameworkCore<AppDbContext>().AddHttpApi().AddMobilePages();
```

A page with no `[MobileCard]` keeps the card worked out from its columns. A page with any shows only the marked ones. Marking a property that is no
`[Grid]` column, or two titles or two badges, stops the application from starting and names the class. The web table never changes, and a
`[Restricted]` column is left out for whoever may not see it.

### Without a connection: `[Offline]`

```csharp
[CrudPage("students", ...), Offline(MaxRows = 500)]      // 1 to 1000; 500 when not said
```

The app says who is signed in, and removes the lists when they sign out. Without the first, nothing is kept:

```ts
{ path: 'admin', loadChildren: () => import('@attritect/pro-mobile-angular/pages').then(m =>
    [{ path: '', providers: [m.provideOfflineLists(() => { const session = inject(Session); return () => session.me()?.id; })], children: m.mobileCrudRoutes }]) }

import { forgetLists } from '@attritect/pro-mobile-angular/shelf';     // when signing out
```

- Opening the page online brings its rows to the device behind the screen, in the page's default order: again after ten minutes, and after each change.
- When the server can't be reached, the page shows the kept rows with their time. Search, filters and sorting work on them. Nothing can be added,
  changed, deleted or exported until the connection is back, and then the page loads itself.
- Only the fields that the list shows, searches and links with are kept, never the form's other fields, and never a `[Restricted]` field that this person
  may not see. A copy goes away on signing out, when the server refuses the page, and after 30 days.
- The copy isn't encrypted by this package: whoever can open the phone and the app can read it. Mark a page with that in mind.
- A page whose list needs its parent (`[Parent]`) can't be `[Offline]`: the application doesn't start, and says so. The web table of a wide screen
  keeps nothing.

Not on the phone: importing files, choosing columns, and deleting several rows at once.
The tests need a build of `@attritect/pro-ui-angular`, which is not in this repository: put it at
`angular/packages-local/attritect-pro-ui-angular-0.0.1.tgz` before `npm ci`.

## Build and test

The Angular part needs Node 24, as Capacitor 9 does.

```bash
cd angular && npm ci && npm test && npm run pack
```

```bash
cd server && dotnet run --project tests/Mobile.AspNetCore.Tests && dotnet pack -c Release -o ../artifacts
```

## License

MIT. `voice/` also contains whisper.cpp and ggml, compiled: see `voice/NOTICE.txt`.
