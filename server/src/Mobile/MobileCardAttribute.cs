namespace Attritect.Pro.Mobile;

/// <summary>Where a column stands on the card of a row.</summary>
public enum CardPart
{
    /// <summary>Under the name, with its label.</summary>
    Line,

    /// <summary>What the row is called. One per page; without it, the first text column.</summary>
    Title,

    /// <summary>One short state beside the name: a choice, or a yes/no that shows its title when it is yes. One per page.</summary>
    Badge,
}

/// <summary>
/// Puts a <c>[Grid]</c> column on the card that a phone shows for each row. A page with none gets a card worked out from
/// its columns; a page with any shows only the marked ones. Pressing the card always shows every column.
/// </summary>
/// <param name="part">Where it stands.</param>
[AttributeUsage(AttributeTargets.Property)]
public sealed class MobileCardAttribute(CardPart part = CardPart.Line) : Attribute
{
    /// <summary>Where it stands.</summary>
    public CardPart Part { get; } = part;

    /// <summary>The order of the lines. Equal ones stay as they are in the class.</summary>
    public int Order { get; set; }

    /// <summary>False for a line that is clear without its label, such as a name.</summary>
    public bool ShowLabel { get; set; } = true;
}
