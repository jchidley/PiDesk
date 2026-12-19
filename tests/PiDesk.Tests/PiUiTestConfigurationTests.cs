#if DEBUG
using System.Text.Json;
using PiDesk.Services;

namespace PiDesk.Tests;

public sealed class PiUiTestConfigurationTests : IDisposable
{
    private readonly string _root = Path.Combine(Path.GetTempPath(), $"pidesk-ui-config-{Guid.NewGuid():N}");

    public PiUiTestConfigurationTests()
    {
        Directory.CreateDirectory(Path.Combine(_root, "project"));
        Directory.CreateDirectory(Path.Combine(_root, "agent"));
    }

    [Fact]
    public void ProviderConfigurationRequiresItsOwnProjectAndProfile()
    {
        var configuration = new PiUiTestConfiguration(_root, Path.Combine(_root, "project"), Path.Combine(_root, "agent"), null, "openai", "test-model");
        var loaded = Load(configuration);
        Assert.Contains("--no-extensions", loaded.ProviderArguments);
        Assert.Contains("--no-session", loaded.ProviderArguments);
        Assert.Contains("--no-mcp", loaded.ProviderArguments);
        Assert.Contains("--no-skills", loaded.ProviderArguments);
        Assert.Contains("--no-prompt-templates", loaded.ProviderArguments);
        Assert.Contains(Path.Combine(_root, "sessions"), loaded.ProviderArguments);
        Assert.Contains("test-model", loaded.ProviderArguments);
        Assert.Throws<InvalidDataException>(() => Load(configuration with { ProjectPath = _root }));
        Assert.Throws<InvalidDataException>(() => Load(configuration with { AgentDirectory = _root }));
    }

    [Theory]
    [InlineData(null, "model")]
    [InlineData("provider", null)]
    [InlineData("", "model")]
    public void ProviderConfigurationRejectsImplicitModelSelection(string? provider, string? model)
    {
        Assert.Throws<InvalidDataException>(() => Load(new(_root, Path.Combine(_root, "project"), Path.Combine(_root, "agent"), null, provider, model)));
    }

    [Fact]
    public void FixtureConfigurationCannotSelectAProvider()
    {
        var fixture = Path.Combine(_root, "fixture.js");
        File.WriteAllText(fixture, "// synthetic fixture");
        var configuration = new PiUiTestConfiguration(_root, Path.Combine(_root, "project"), Path.Combine(_root, "agent"), fixture, null, null);
        Assert.Equal(fixture, Load(configuration).FixturePath);
        Assert.Throws<InvalidDataException>(() => Load(configuration with { Provider = "openai", Model = "model" }));
        Assert.Throws<InvalidDataException>(() => Load(configuration with { FixturePath = Path.Combine(_root, "missing.js") }));
    }

    private PiUiTestConfiguration Load(PiUiTestConfiguration configuration)
    {
        var path = Path.Combine(_root, "run.json");
        File.WriteAllText(path, JsonSerializer.Serialize(configuration));
        return PiUiTestConfiguration.Load(path);
    }

    public void Dispose() => Directory.Delete(_root, recursive: true);
}
#endif
