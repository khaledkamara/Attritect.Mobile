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

## Build and test

The Angular part needs Node 24, as Capacitor 9 does.

```bash
cd angular && npm ci && npm test && npm run pack
```

```bash
cd server && dotnet run --project tests/Mobile.AspNetCore.Tests && dotnet pack src/Mobile.AspNetCore -c Release -o ../artifacts
```
