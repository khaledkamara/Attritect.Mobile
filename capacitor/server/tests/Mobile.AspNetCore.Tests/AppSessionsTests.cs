using System.Net;
using System.Security.Claims;
using Microsoft.AspNetCore.Authentication;
using Microsoft.AspNetCore.Authentication.Cookies;
using Microsoft.AspNetCore.Builder;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.TestHost;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Time.Testing;

namespace Attritect.Pro.Mobile.AspNetCore.Tests;

public sealed class AppSessionsTests : IAsyncLifetime
{
    private static readonly CancellationToken Ct = TestContext.Current.CancellationToken;
    private readonly FakeTimeProvider _time = new(DateTimeOffset.UtcNow);
    private WebApplication _app = null!;
    private HttpClient _client = null!;

    public async ValueTask InitializeAsync()
    {
        var builder = WebApplication.CreateBuilder();
        builder.WebHost.UseTestServer();
        builder.Services.AddMobileApps();
        builder.Services.AddAuthorization();
        builder.Services.AddSingleton<TimeProvider>(_time);
        builder.Services.AddAuthentication(CookieAuthenticationDefaults.AuthenticationScheme).AddCookie(o =>
        {
            o.UseAppSessions();
            o.ExpireTimeSpan = TimeSpan.FromDays(30);
            o.Events.OnRedirectToLogin = c => { c.Response.StatusCode = 401; return Task.CompletedTask; };
        });
        _app = builder.Build();
        _app.UseMobileApps();
        _app.UseAuthentication();
        _app.UseAuthorization();
        _app.MapPost("/in", (HttpContext http) => http.SignInAsync(new ClaimsPrincipal(new ClaimsIdentity([new Claim(ClaimTypes.Name, "Sara")], "x")),
            new AuthenticationProperties { IsPersistent = true }));
        _app.MapPost("/out", (HttpContext http) => http.SignOutAsync());
        _app.MapGet("/me", (HttpContext http) => http.User.Identity!.Name).RequireAuthorization();
        await _app.StartAsync(Ct);
        _client = _app.GetTestServer().CreateClient();
    }

    public async ValueTask DisposeAsync()
    {
        _client.Dispose();
        await _app.DisposeAsync();
    }

    [Fact]
    public async Task An_app_gets_a_session_to_keep_and_no_cookie()
    {
        var signedIn = await SendAsync(HttpMethod.Post, "/in", isApp: true);
        Assert.False(signedIn.Headers.Contains("Set-Cookie"));
        var me = await SendAsync(HttpMethod.Get, "/me", isApp: true, session: Session(signedIn));
        Assert.Equal("Sara", await me.Content.ReadAsStringAsync(Ct));
        Assert.Null(Session(me));
    }

    [Fact]
    public async Task A_browser_keeps_its_cookie_and_sees_no_session()
    {
        var signedIn = await SendAsync(HttpMethod.Post, "/in", isApp: false);
        Assert.Null(Session(signedIn));
        var cookie = Cookie(signedIn);
        Assert.Contains("httponly", signedIn.Headers.GetValues("Set-Cookie").Single(), StringComparison.OrdinalIgnoreCase);
        Assert.Equal(HttpStatusCode.OK, (await SendAsync(HttpMethod.Get, "/me", isApp: false, cookie: cookie)).StatusCode);
    }

    [Fact]
    public async Task The_app_header_does_not_open_a_browsers_cookie()
    {
        var cookie = Cookie(await SendAsync(HttpMethod.Post, "/in", isApp: false));
        var asked = await SendAsync(HttpMethod.Get, "/me", isApp: true, cookie: cookie);
        Assert.Equal(HttpStatusCode.Unauthorized, asked.StatusCode);
        Assert.Null(Session(asked));
    }

    [Fact]
    public async Task A_session_counts_only_when_an_app_asks()
    {
        var session = Session(await SendAsync(HttpMethod.Post, "/in", isApp: true));
        Assert.Equal(HttpStatusCode.Unauthorized, (await SendAsync(HttpMethod.Get, "/me", isApp: false, session: session)).StatusCode);
        Assert.Equal(HttpStatusCode.Unauthorized, (await SendAsync(HttpMethod.Get, "/me", isApp: true, session: "made-up")).StatusCode);
    }

    [Fact]
    public async Task An_old_session_is_renewed_and_a_very_old_one_ends()
    {
        var session = Session(await SendAsync(HttpMethod.Post, "/in", isApp: true));
        _time.Advance(TimeSpan.FromDays(20));
        var renewed = Session(await SendAsync(HttpMethod.Get, "/me", isApp: true, session: session));
        Assert.False(string.IsNullOrEmpty(renewed));
        _time.Advance(TimeSpan.FromDays(20));
        Assert.Equal(HttpStatusCode.Unauthorized, (await SendAsync(HttpMethod.Get, "/me", isApp: true, session: session)).StatusCode);
        Assert.Equal(HttpStatusCode.OK, (await SendAsync(HttpMethod.Get, "/me", isApp: true, session: renewed)).StatusCode);
    }

    [Fact]
    public async Task Signing_out_tells_the_app_to_forget() => Assert.Equal("", Session(await SendAsync(HttpMethod.Post, "/out", isApp: true)));

    [Theory]
    [InlineData("https://localhost", true)]
    [InlineData("capacitor://localhost", true)]
    [InlineData("http://localhost", false)]
    [InlineData("https://example.com", false)]
    public async Task Only_the_apps_pages_may_call_and_never_with_cookies(string origin, bool isAllowed)
    {
        var request = new HttpRequestMessage(HttpMethod.Options, "/me");
        request.Headers.Add("Origin", origin);
        request.Headers.Add("Access-Control-Request-Method", "GET");
        request.Headers.Add("Access-Control-Request-Headers", "authorization," + AppSessions.AppHeader);
        var answer = await _client.SendAsync(request, Ct);
        Assert.Equal(isAllowed, answer.Headers.Contains("Access-Control-Allow-Origin"));
        Assert.False(answer.Headers.Contains("Access-Control-Allow-Credentials"));
    }

    private Task<HttpResponseMessage> SendAsync(HttpMethod method, string path, bool isApp, string? session = null, string? cookie = null)
    {
        var request = new HttpRequestMessage(method, path);
        if (isApp) request.Headers.Add(AppSessions.AppHeader, "1");
        if (session is not null) request.Headers.Add("Authorization", "Bearer " + session);
        if (cookie is not null) request.Headers.Add("Cookie", cookie);
        return _client.SendAsync(request, Ct);
    }

    private static string? Session(HttpResponseMessage answer) => answer.Headers.TryGetValues(AppSessions.SessionHeader, out var all) ? all.Single() : null;

    private static string Cookie(HttpResponseMessage answer) => answer.Headers.GetValues("Set-Cookie").Single().Split(';')[0];
}
