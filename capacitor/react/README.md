# Attritect.Pro.Mobile for React

The phone parts of an Attritect app, for React. It is the React version of the Angular package in `../angular`, with the same
names where React allows. Wrap the app with Capacitor for Android and iOS.

| Part | What it does |
|---|---|
| `configureMobile`, `mobileFetch` | Sends the API's requests to the server with the session. The session is kept in the Keystore or the Keychain |
| `useMobileBackButton`, `pressBack` | Android's back button: closes an open dialog, leaves from a home page, goes back, then goes to home |
| `useAppSwitch`, `onAppSwitch` | When the person leaves the app or comes back |
| `handOverFile`, `shareLink`, `copyText` | The phone's share sheet and clipboard |
| `DailyNotice` | One notice a day, made by the phone. No server and no push keys |
| `Notices` | Notices at chosen times, each with its own words and page |
| `overDarkPage` | Light or dark clock and icons at the edges of the screen |
| `Shelf`, `Catalogue` | JSON kept on the device by name, with the time it was saved. For a product list that must open offline |
| `forgetLists` | Removes what was kept, when someone signs out |
| `MobileDock` (from `/dock`) | The bar at the bottom, with the main page in a raised circle |

Not included yet: the admin CRUD screens, offline admin lists, and voice. Those are in the Angular package.

## Use it

```ts
configureMobile({ server: 'https://app.example.com', homes: ['/', '/shop'] });
```

In the phone build only, call `useMobileBackButton()` once near the top of the app. Keep the cart, favourites and
checkout on the server side; only read-only lists belong in `Catalogue`.
