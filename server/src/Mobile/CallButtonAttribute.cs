namespace Attritect.Pro.Mobile;

/// <summary>
/// A <c>[Grid]</c> column that holds a phone number: on a phone, its row gets a button that calls it, with or without a connection
/// to the server. A card calls the first of these columns that has a number.
/// </summary>
[AttributeUsage(AttributeTargets.Property)]
public sealed class CallButtonAttribute : Attribute;
