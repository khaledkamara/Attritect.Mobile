// The smallest server for the example app: dotnet run --urls http://localhost:5199
// Then: flutter run --dart-define=API=http://10.0.2.2:5199 (Android emulator) or http://localhost:5199 (iPhone simulator).
using System.ComponentModel.DataAnnotations;
using System.Security.Claims;
using Attritect.Abstractions;
using Microsoft.Data.Sqlite;
using Microsoft.EntityFrameworkCore;

var builder = WebApplication.CreateBuilder(args);
var database = new SqliteConnection("Data Source=:memory:"); // demo: rows are gone when it stops
database.Open();
builder.Services.AddDbContext<TicketDb>(o => o.UseSqlite(database));
builder.Services
    .AddCrudEngine(o => o.AddPagesFrom(typeof(TicketModel).Assembly))
    .UseEntityFrameworkCore<TicketDb>()
    .AddHttpApi();

var app = builder.Build();
using (var scope = app.Services.CreateScope())
{
    var db = scope.ServiceProvider.GetRequiredService<TicketDb>();
    db.Database.EnsureCreated();
    db.Tickets.AddRange(Enumerable.Range(1, 60).Select(i => new Ticket { Title = $"Ticket {i:00}", Hours = i }));
    db.SaveChanges();
}

// DEMO ONLY: everyone may do everything. A real app signs people in.
app.Use((context, next) =>
{
    context.User = new ClaimsPrincipal(new ClaimsIdentity([new Claim(ClaimTypes.Name, "demo"), new Claim("permission", "crud:*")], "Demo"));
    return next(context);
});
app.MapCrudEngine();
app.Run();

public class Ticket
{
    public int Id { get; set; }
    public string Title { get; set; } = "";
    public decimal Hours { get; set; }
    public bool Closed { get; set; }
    public bool IsDeleted { get; set; }
}

[CrudPage("tickets", Entity = typeof(Ticket), Title = "Tickets", ItemTitle = "Ticket", DefaultSort = "title")]
[RowAction("close", Label = "Close ticket", EnabledBy = "canClose")]
public class TicketModel
{
    public int Id { get; set; }

    [Grid(Sortable = true), Search(Op.Contains), Field, Required, SafeText(60), Unique]
    public string Title { get; set; } = "";

    [Grid(Format = "N1"), Field, Range(0, 1000)]
    public decimal Hours { get; set; }

    [Grid, Search, Field]
    public bool Closed { get; set; }

    [Computed] public bool CanClose => !Closed;
}

public class TicketDb(DbContextOptions<TicketDb> options) : DbContext(options)
{
    public DbSet<Ticket> Tickets => Set<Ticket>();
}
