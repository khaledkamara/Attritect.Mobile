using Attritect.Core;
using Attritect.Pro.Mobile;
using Microsoft.AspNetCore.Mvc;

namespace Microsoft.Extensions.DependencyInjection;

/// <summary>The phone side of the engine's pages.</summary>
public static class MobilePagesExtensions
{
    /// <summary>Sends what <c>[MobileCard]</c>, <c>[CallButton]</c> and <c>[Offline]</c> say with each page's schema: <c>AddCrudEngine(...).AddMobilePages()</c>.</summary>
    public static CrudEngineBuilder AddMobilePages(this CrudEngineBuilder builder)
    {
        ArgumentNullException.ThrowIfNull(builder);
        var pages = new MobilePages(builder.Registry);
        builder.Services.AddSingleton(pages);
        builder.Services.Configure<JsonOptions>(o => pages.AddTo(o.JsonSerializerOptions));
        return builder;
    }
}
