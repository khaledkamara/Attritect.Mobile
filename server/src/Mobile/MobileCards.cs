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

/// <summary>
/// Reads <see cref="MobileCardAttribute"/> from every page, and adds <c>card</c> to a page's schema when it is written as
/// JSON. A mistake in a class stops the application from starting, and says which class.
/// </summary>
public class MobileCards
{
    private readonly Dictionary<string, CardSchema> _cards = new(StringComparer.Ordinal);

    /// <summary>Reads the cards of all pages.</summary>
    /// <exception cref="InvalidOperationException">A marked property is no column, or two are the title or the badge.</exception>
    public MobileCards(PageRegistry registry)
    {
        ArgumentNullException.ThrowIfNull(registry);
        foreach (var page in registry.Pages)
            if (Read(page) is { } card) _cards.Add(page.Id, card);
    }

    /// <summary>The card of a page for the caller that the schema was made for, or null when the class says nothing.</summary>
    public virtual CardSchema? For(PageSchema schema)
    {
        ArgumentNullException.ThrowIfNull(schema);
        if (!_cards.TryGetValue(schema.Page, out var card)) return null;
        // A column that this caller may not see is not in the schema, so its name stays out of the card too.
        var shown = schema.Columns.Select(c => c.Name).ToHashSet(StringComparer.Ordinal);
        return new CardSchema(Shown(card.Title), Shown(card.Badge), [.. card.Lines.Where(l => shown.Contains(l.Name))]);

        string? Shown(string? name) => name is not null && shown.Contains(name) ? name : null;
    }

    /// <summary>Makes these options write the cards. Call it once, before the options are used.</summary>
    public virtual void AddTo(JsonSerializerOptions options)
    {
        ArgumentNullException.ThrowIfNull(options);
        options.TypeInfoResolver = (options.TypeInfoResolver ?? new DefaultJsonTypeInfoResolver()).WithAddedModifier(type =>
        {
            if (type.Type != typeof(PageSchema)) return;
            var card = type.CreateJsonPropertyInfo(typeof(CardSchema), "card");
            card.Get = schema => For((PageSchema)schema);
            card.ShouldSerialize = (_, value) => value is not null;
            type.Properties.Add(card);
        });
    }

    private static CardSchema? Read(PageMetadata page)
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
