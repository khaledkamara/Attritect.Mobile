namespace Attritect.Pro.Mobile;

/// <summary>
/// The list of this page opens on a phone without a connection, as it was when it last loaded. Read only: nothing is added or
/// changed until the connection is back. The copy stays on the device, so think twice before marking a page of sensitive data.
/// </summary>
[AttributeUsage(AttributeTargets.Class)]
public sealed class OfflineAttribute : Attribute
{
    /// <summary>The most rows to keep, in the page's default order: 1 to 1000.</summary>
    public int MaxRows { get; set; } = 500;
}
