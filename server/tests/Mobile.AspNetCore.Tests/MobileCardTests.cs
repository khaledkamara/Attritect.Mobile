using System.Security.Claims;
using System.Text.Json;
using Attritect.Abstractions;
using Attritect.Core.Metadata;
using Attritect.Pro.Mobile;
using Microsoft.AspNetCore.Builder;
using Microsoft.AspNetCore.TestHost;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;

namespace Attritect.Pro.Mobile.AspNetCore.Tests;

public class Visit
{
    public int Id { get; set; }
    public string Place { get; set; } = "";
    public string Guest { get; set; } = "";
    public int GuestId { get; set; }
    public string Phone { get; set; } = "";
    public bool Paid { get; set; }
    public decimal Cost { get; set; }
}

[CrudPage("visits", Entity = typeof(Visit)), Offline(MaxRows = 200)]
public class VisitModel
{
    public int Id { get; set; }

    [Grid, MobileCard(Order = 2, ShowLabel = false)] public string Place { get; set; } = "";

    [Grid, MobileCard(CardPart.Title)] public string Guest { get; set; } = "";

    [Grid, MobileCard(Order = 1), CallButton] public string Phone { get; set; } = "";

    [Grid, MobileCard(CardPart.Badge)] public bool Paid { get; set; }

    [Grid, MobileCard, Restricted("cost")] public decimal? Cost { get; set; }
}

[CrudPage("plain", Entity = typeof(Visit))]
public class PlainModel
{
    public int Id { get; set; }

    [Grid] public string Place { get; set; } = "";
}

public class VisitDb(DbContextOptions<VisitDb> options) : DbContext(options)
{
    public DbSet<Visit> Visits => Set<Visit>();
}

public sealed class MobileCardTests
{
    private static readonly CancellationToken Ct = TestContext.Current.CancellationToken;

    private static async Task<JsonElement> SchemaAsync(string page, params string[] permissions)
    {
        var builder = WebApplication.CreateBuilder();
        builder.WebHost.UseTestServer();
        builder.Services.AddDbContext<VisitDb>(o => o.UseSqlite("Data Source=:memory:"));
        builder.Services.AddCrudEngine(o => o.AddPagesFrom(typeof(VisitModel).Assembly)).UseEntityFrameworkCore<VisitDb>().AddHttpApi().AddMobilePages();
        await using var app = builder.Build();
        app.Use((http, next) =>
        {
            http.User = new ClaimsPrincipal(new ClaimsIdentity([new Claim(ClaimTypes.Name, "x"), .. permissions.Select(p => new Claim("permission", p))], "x"));
            return next(http);
        });
        app.MapCrudEngine();
        await app.StartAsync(Ct);
        return JsonDocument.Parse(await app.GetTestClient().GetStringAsync($"/api/crud/{page}/schema", Ct)).RootElement;
    }

    [Fact]
    public async Task The_schema_says_what_the_class_says()
    {
        var card = (await SchemaAsync("visits", "crud:*", "crud:visits:cost:view")).GetProperty("card");
        Assert.Equal("guest", card.GetProperty("title").GetString());
        Assert.Equal("paid", card.GetProperty("badge").GetString());
        Assert.Equal([("cost", true), ("phone", true), ("place", false)],
            card.GetProperty("lines").EnumerateArray().Select(l => (l.GetProperty("name").GetString()!, l.GetProperty("showLabel").GetBoolean())));
    }

    [Fact]
    public async Task A_column_that_the_caller_may_not_see_is_not_named()
    {
        var schema = await SchemaAsync("visits", "crud:visits:view");
        Assert.DoesNotContain("cost", schema.GetRawText(), StringComparison.Ordinal);
        Assert.Equal(2, schema.GetProperty("card").GetProperty("lines").GetArrayLength());
    }

    [Fact]
    public async Task A_class_without_the_attributes_has_the_schema_it_always_had()
    {
        var schema = await SchemaAsync("plain", "crud:*");
        Assert.False(schema.TryGetProperty("card", out _));
        Assert.False(schema.TryGetProperty("offline", out _));
        Assert.False(schema.TryGetProperty("calls", out _));
    }

    [Fact]
    public async Task The_schema_says_which_column_to_call() =>
        Assert.Equal("phone", Assert.Single((await SchemaAsync("visits", "crud:*")).GetProperty("calls").EnumerateArray()).GetString());

    [Fact]
    public async Task The_schema_says_that_the_list_is_kept() =>
        Assert.Equal(200, (await SchemaAsync("visits", "crud:*")).GetProperty("offline").GetProperty("maxRows").GetInt32());

    [Fact]
    public void A_mistake_in_a_class_stops_the_start_and_says_where()
    {
        Assert.Contains("NoColumn.Place has [MobileCard] but no [Grid]", Mistake(typeof(NoColumn)), StringComparison.Ordinal);
        Assert.Contains("TwoTitles has more than one [MobileCard(CardPart.Title)]: Guest, Place", Mistake(typeof(TwoTitles)), StringComparison.Ordinal);
        Assert.Contains("NoText.GuestId has [CallButton], but it is not a text column", Mistake(typeof(NoText)), StringComparison.Ordinal);
        Assert.Contains("TooMany has [Offline(MaxRows = 5000)]", Mistake(typeof(TooMany)), StringComparison.Ordinal);
        Assert.Contains("NoList has [Offline], but its list needs a GuestId", Mistake(typeof(NoList)), StringComparison.Ordinal);

        static string Mistake(Type page) =>
            Assert.Throws<InvalidOperationException>(() => new MobilePages(new PageRegistry([new PageMetadataProvider().Build(typeof(VisitModel)), new PageMetadataProvider().Build(page)]))).Message;
    }

    // Private, so the engine doesn't take them for pages of the test app.
    [CrudPage("no-column", Entity = typeof(Visit))]
    private sealed class NoColumn
    {
        public int Id { get; set; }

        [Grid] public string Guest { get; set; } = "";

        [MobileCard] public string Place { get; set; } = "";
    }

    [CrudPage("no-text", Entity = typeof(Visit))]
    private sealed class NoText
    {
        public int Id { get; set; }

        [Grid, CallButton] public int GuestId { get; set; }
    }

    [CrudPage("too-many", Entity = typeof(Visit)), Offline(MaxRows = 5000)]
    private sealed class TooMany
    {
        public int Id { get; set; }

        [Grid] public string Guest { get; set; } = "";
    }

    [CrudPage("no-list", Entity = typeof(Visit)), Offline]
    private sealed class NoList
    {
        public int Id { get; set; }

        [Parent(typeof(VisitModel)), Field] public int GuestId { get; set; }

        [Grid] public string Guest { get; set; } = "";
    }

    [CrudPage("two-titles", Entity = typeof(Visit))]
    private sealed class TwoTitles
    {
        public int Id { get; set; }

        [Grid, MobileCard(CardPart.Title)] public string Guest { get; set; } = "";

        [Grid, MobileCard(CardPart.Title)] public string Place { get; set; } = "";
    }
}
