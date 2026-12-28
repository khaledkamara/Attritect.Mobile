using Microsoft.AspNetCore.Authentication.Cookies;
using Microsoft.AspNetCore.Builder;
using Microsoft.AspNetCore.Http;
using Microsoft.Extensions.DependencyInjection;

namespace Attritect.Pro.Mobile.AspNetCore;

/// <summary>
/// Signs a phone app in with the web app's own cookie sign-in. For an app the ticket travels in headers instead of a cookie:
/// <c>Authorization: Bearer</c> on requests, and <see cref="SessionHeader"/> on a response that starts, renews or ends it. The rest
/// of the app's sign-in (claims, expiry, checks on every request) stays as it is.
/// </summary>
public static class AppSessions
{
    /// <summary>An app sends it with every request.</summary>
    public const string AppHeader = "X-Attritect-App";

    /// <summary>The session to keep; empty when it ended.</summary>
    public const string SessionHeader = "X-Attritect-Session";

    /// <summary>Where a Capacitor app's pages live, on Android and on iOS. No website can have them.</summary>
    private static readonly string[] Origins = ["https://localhost", "capacitor://localhost"];

    /// <summary>Call it on the sign-in's cookie.</summary>
    public static CookieAuthenticationOptions UseAppSessions(this CookieAuthenticationOptions options)
    {
        ArgumentNullException.ThrowIfNull(options);
        options.CookieManager = new AppCookieManager(options.CookieManager ?? new ChunkingCookieManager());
        return options;
    }

    /// <summary>Needed by <see cref="UseMobileApps"/>.</summary>
    public static IServiceCollection AddMobileApps(this IServiceCollection services) => services.AddCors();

    /// <summary>
    /// Lets the app's pages call this server. Put it before the authentication and anything that refuses requests. Cookies are not
    /// allowed with these calls, so opening them gives no page the session of a browser.
    /// </summary>
    public static IApplicationBuilder UseMobileApps(this IApplicationBuilder app) =>
        app.UseCors(policy => policy.WithOrigins(Origins).AllowAnyHeader().AllowAnyMethod()
            .WithExposedHeaders(SessionHeader, "Content-Disposition").SetPreflightMaxAge(TimeSpan.FromHours(2)));

    /// <summary>
    /// An app's request never reads the browser's cookie: otherwise a script on the website could add the header and be handed the
    /// session that the cookie hides from it.
    /// </summary>
    private sealed class AppCookieManager(ICookieManager browser) : ICookieManager
    {
        private const string Bearer = "Bearer ";

        public string? GetRequestCookie(HttpContext context, string key)
        {
            if (!IsApp(context)) return browser.GetRequestCookie(context, key);
            var value = context.Request.Headers.Authorization.ToString();
            return value.StartsWith(Bearer, StringComparison.OrdinalIgnoreCase) ? value[Bearer.Length..].Trim() : null;
        }

        public void AppendResponseCookie(HttpContext context, string key, string? value, CookieOptions options)
        {
            if (IsApp(context)) context.Response.Headers[SessionHeader] = value ?? "";
            else browser.AppendResponseCookie(context, key, value, options);
        }

        public void DeleteCookie(HttpContext context, string key, CookieOptions options)
        {
            if (IsApp(context)) context.Response.Headers[SessionHeader] = "";
            else browser.DeleteCookie(context, key, options);
        }

        private static bool IsApp(HttpContext context) => context.Request.Headers.ContainsKey(AppHeader);
    }
}
