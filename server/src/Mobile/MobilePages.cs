using System.Reflection;
using System.Text.Json;
using System.Text.Json.Serialization.Metadata;
using Attritect.Abstractions;
using Attritect.Core.Metadata;

namespace Attritect.Pro.Mobile;

/// <summary>The card of a page's rows, as the schema carries it. Names are the columns' own.</summary>
/// <param name="Title">The column that names the row, or null to choose one.</param>
/// <param name="Badge">The column of its state, or null for none.</param>
/// <param name="Lines">The columns under the name.</param>
public sealed record CardSchema(string? Title, string? Badge, IReadOnlyList<CardLineSchema> Lines);

/// <summary>One line of a card.</summary>
/// <param name="Name">The column.</param>
/// <param name="ShowLabel">Whether its label stands before it.</param>
public sealed record CardLineSchema(string Name, bool ShowLabel);

/// <summary>That a phone keeps the list, as the schema carries it.</summary>
/// <param name="MaxRows">The most rows to keep.</param>
public sealed record OfflineSchema(int MaxRows);

/// <summary>
/// Reads <see cref="MobileCardAttribute"/>, <see cref="CallButtonAttribute"/> and <see cref="OfflineAttribute"/> from every page, and
/// adds <c>card</c>, <c>calls</c> and <c>offline</c> to a page's schema when it is written as JSON. A mistake in a class stops the application from starting, and says which class.
/// </summary>
public class MobilePages
{
    private readonly Dictionary<string, CardSchema> _cards = new(StringComparer.Ordinal);
    private readonly Dictionary<string, OfflineSchema> _offline = new(StringComparer.Ordinal);
    private readonly Dictionary<string, IReadOnlyList<string>> _calls = new(StringComparer.Ordinal);

    /// <summary>Reads the attributes of all pages.</summary>
    /// <exception cref="InvalidOperationException">A marked property is no column, two are the title or the badge, or a page can't be kept.</exception>
    public MobilePages(PageRegistry registry)
    {
        ArgumentNullException.ThrowIfNull(registry);
        foreach (var page in registry.Pages)
        {
            if (ReadCard(page) is { } card) _cards.Add(page.Id, card);
            if (ReadCalls(page) is { Count: > 0 } calls) _calls.Add(page.Id, calls);
            if (ReadOffline(page) is { } offline) _offline.Add(page.Id, offline);
        }
    }

    /// <summary>The card of a page for the caller that the schema was made for, or null when the class says nothing.</summary>
    public virtual CardSchema? CardFor(PageSchema schema)
    {
        ArgumentNullException.ThrowIfNull(schema);
        if (!_cards.TryGetValue(schema.Page, out var card)) return null;
        // A column that this caller may not see is not in the schema, so its name stays out of the card too.
        var shown = schema.Columns.Select(c => c.Name).ToHashSet(StringComparer.Ordinal);
        return new CardSchema(Shown(card.Title), Shown(card.Badge), [.. card.Lines.Where(l => shown.Contains(l.Name))]);

        string? Shown(string? name) => name is not null && shown.Contains(name) ? name : null;
    }

    /// <summary>The columns to call that the caller may see, or null when there are none.</summary>
    public virtual IReadOnlyList<string>? CallsFor(PageSchema schema)
    {
        ArgumentNullException.ThrowIfNull(schema);
        if (!_calls.TryGetValue(schema.Page, out var calls)) return null;
        var shown = calls.Where(name => schema.Columns.Any(c => c.Name == name)).ToList();
        return shown.Count > 0 ? shown : null;
    }

    /// <summary>Whether a phone keeps the page's list, or null when the class says nothing.</summary>
    public virtual OfflineSchema? OfflineFor(PageSchema schema)
    {
        ArgumentNullException.ThrowIfNull(schema);
        return _offline.GetValueOrDefault(schema.Page);
    }

    /// <summary>Makes these options write what the attributes say. Call it once, before the options are used.</summary>
    public virtual void AddTo(JsonSerializerOptions options)
    {
        ArgumentNullException.ThrowIfNull(options);
        options.TypeInfoResolver = (options.TypeInfoResolver ?? new DefaultJsonTypeInfoResolver()).WithAddedModifier(type =>
        {
            if (type.Type != typeof(PageSchema)) return;
            Add(type, "card", CardFor);
            Add(type, "calls", CallsFor);
            Add(type, "offline", OfflineFor);
        });

        static void Add<T>(JsonTypeInfo type, string name, Func<PageSchema, T?> read) where T : class
        {
            var property = type.CreateJsonPropertyInfo(typeof(T), name);
            property.Get = schema => read((PageSchema)schema);
            property.ShouldSerialize = (_, value) => value is not null;
            type.Properties.Add(property);
        }
    }

    private static List<string> ReadCalls(PageMetadata page)
    {
        var marked = page.Properties.Where(p => p.Property.IsDefined(typeof(CallButtonAttribute))).ToList();
        if (marked.Find(p => p.Grid is null || p.ClrType != typeof(string)) is { } wrong)
            throw new InvalidOperationException($"{page.ModelType.Name}.{wrong.Name} has [CallButton], but it is not a text column. Put it on a string with [Grid].");
        return [.. marked.Select(p => p.JsonName)];
    }

    private static OfflineSchema? ReadOffline(PageMetadata page)
    {
        if (page.ModelType.GetCustomAttribute<OfflineAttribute>() is not { } offline) return null;
        if (offline.MaxRows is < 1 or > 1000)
            throw new InvalidOperationException($"{page.ModelType.Name} has [Offline(MaxRows = {offline.MaxRows})]. Give a number from 1 to 1000.");
        if (page.ParentProperty is { Parent.RequiredForList: true } parent)
            throw new InvalidOperationException($"{page.ModelType.Name} has [Offline], but its list needs a {parent.Name}, so there is no one list to keep. Remove [Offline], or set RequiredForList = false on [Parent].");
        return new OfflineSchema(offline.MaxRows);
    }

    private static CardSchema? ReadCard(PageMetadata page)
    {
        var marked = page.Properties.Select(p => (Property: p, Card: p.Property.GetCustomAttribute<MobileCardAttribute>()!)).Where(x => x.Card is not null).ToList();
        if (marked.Count == 0) return null;
        if (marked.Find(x => x.Property.Grid is null) is { Card: not null } loose)
            throw new InvalidOperationException($"{page.ModelType.Name}.{loose.Property.Name} has [MobileCard] but no [Grid]. A card shows columns of the list: add [Grid], or remove [MobileCard].");
        return new CardSchema(One(CardPart.Title), One(CardPart.Badge),
            [.. marked.Where(x => x.Card.Part == CardPart.Line).OrderBy(x => x.Card.Order).Select(x => new CardLineSchema(x.Property.JsonName, x.Card.ShowLabel))]);

        string? One(CardPart part)
        {
            var found = marked.Where(x => x.Card.Part == part).Select(x => x.Property).ToList();
            return found.Count > 1
                ? throw new InvalidOperationException($"{page.ModelType.Name} has more than one [MobileCard(CardPart.{part})]: {string.Join(", ", found.Select(p => p.Name))}. Keep one.")
                : found.FirstOrDefault()?.JsonName;
        }
    }
}
