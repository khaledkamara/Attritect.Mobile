# Attritect.Pro.Mobile.AspNetCore

Lets a phone app use the same API and the same cookie sign-in as the web app. The app keeps its session in the phone's secure
storage; the browser keeps its HttpOnly cookie. The app side is `@attritect/pro-mobile-angular`.

```csharp
services.AddMobileApps();
services.AddAuthentication(CookieAuthenticationDefaults.AuthenticationScheme).AddCookie(o => o.UseAppSessions());

app.UseMobileApps();        // before authentication
app.UseAuthentication();
```
