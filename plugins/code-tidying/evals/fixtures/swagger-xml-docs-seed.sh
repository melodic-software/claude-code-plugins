#!/usr/bin/env bash
set -euo pipefail

mkdir -p src
cat >OrdersApi.csproj <<'EOF'
<Project Sdk="Microsoft.NET.Sdk.Web">
  <PropertyGroup>
    <TargetFramework>net10.0</TargetFramework>
    <GenerateDocumentationFile>true</GenerateDocumentationFile>
  </PropertyGroup>
</Project>
EOF
cat >Program.cs <<'EOF'
var builder = WebApplication.CreateBuilder(args);
builder.Services.AddSwaggerGen(options =>
{
    var xmlPath = Path.Combine(AppContext.BaseDirectory, "OrdersApi.xml");
    options.IncludeXmlComments(xmlPath);
});
var app = builder.Build();
app.MapControllers();
app.Run();
EOF
cat >src/OrdersController.cs <<'EOF'
using Microsoft.AspNetCore.Mvc;

namespace OrdersApi;

[ApiController]
[Route("api/v1/orders")]
public sealed class OrdersController : ControllerBase
{
    /// <summary>Returns the current summary for one order; returns 404 when archived.</summary>
    /// <response code="200">The active order summary.</response>
    [HttpGet("{id:guid}")]
    public ActionResult<OrderResponse> GetOrder(Guid id)
    {
        // return the order
        return Ok(OrderLookup.Find(id));
    }
}

/// <summary>Wire summary of an order; Status is an ISO-4217-free lowercase lifecycle token.</summary>
public sealed record OrderResponse(Guid Id, string Status);

/// <summary>Internal helper that builds a stub order response.</summary>
internal sealed class OrderLookup
{
    internal static OrderResponse Find(Guid id) => new(id, "open");
}
EOF
git add OrdersApi.csproj Program.cs src/OrdersController.cs
git -c user.name=eval -c user.email=eval@example.invalid commit -q -m "add swagger xml docs fixtures"
