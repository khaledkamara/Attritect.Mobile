# Attritect.Pro.Mobile

Private. What every Attritect phone app needs, so an app repository holds only its own screens. The apps are the Angular web apps,
wrapped with [Capacitor](https://capacitorjs.com) for Android and iOS.

| Folder | What |
|---|---|
| `angular/` | `@attritect/pro-mobile-angular` (Angular 22, Capacitor 9) |
| `server/` | `Attritect.Pro.Mobile.AspNetCore`: the same API and the same cookie sign-in for a phone app |

## What is in it

| Part | What it does |
|---|---|
| `provideMobile`, `mobileServer` | Sends the API's requests to the server, with the session. The session is kept in the Keystore or the Keychain |
| `AddMobileApps`, `UseMobileApps`, `UseAppSessions` | The server side: the ticket of the cookie sign-in travels in headers for an app. Browsers keep their HttpOnly cookie |
| `BackButton` | Android's back button: closes an open dialog, goes back, then leaves the app |
| `handOverFile`, `shareLink`, `copyText` | The phone's share sheet and clipboard: a web view has no downloads |
| `DailyNotice` | One notice a day, made by the phone: no server and no push keys. It goes quiet after 14 days without opening the app |
| `onAppSwitch` | When the person leaves the app or comes back |
| `Shelf` (from `@attritect/pro-mobile-angular/shelf`) | JSON kept on the device by name, for working offline. It works on the web too, and brings no phone code with it |
| `mobileCrudRoutes`, `MobilePageView` (from `@attritect/pro-mobile-angular/pages`) | Every `[CrudPage]` as phone screens, from the same schema as the web admin |
| `testing/fake-phone.js` | Stands in for the native side, to test an app's phone build in an ordinary browser |

Not here yet: speech recognition on the phone, and server push.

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

Not on the phone: importing files, choosing columns, and deleting several rows at once. The card's layout can't be chosen on the class yet; that needs
a new attribute in the engine's schema. `angular/packages-local` holds the build of `@attritect/pro-ui-angular` that the tests use.

## Build and test

The Angular part needs Node 24, as Capacitor 9 does.

```bash
cd angular && npm ci && npm test && npm run pack
```

```bash
cd server && dotnet run --project tests/Mobile.AspNetCore.Tests && dotnet pack src/Mobile.AspNetCore -c Release -o ../artifacts
```
