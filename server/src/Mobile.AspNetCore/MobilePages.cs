using Attritect.Core;
using Attritect.Pro.Mobile;
using Microsoft.AspNetCore.Mvc;

namespace Microsoft.Extensions.DependencyInjection;

/// <summary>The phone side of the engine's pages.</summary>
public static class MobilePagesExtensions
{
    /// <summary>Sends what <c>[MobileCard]</c> says with each page's schema: <c>AddCrudEngine(...).AddMobilePages()</c>.</summary>
    public static CrudEngineBuilder AddMobilePages(this CrudEngineBuilder builder)
    {
        ArgumentNullException.ThrowIfNull(builder);
        var cards = new MobileCards(builder.Registry);
        builder.Services.AddSingleton(cards);
        builder.Services.Configure<JsonOptions>(o => cards.AddTo(o.JsonSerializerOptions));
        return builder;
    }
}
