using System.Text.Json;
using PiDesk.Services;

namespace PiDesk.Tests;

public sealed class PiRuntimeResolverTests : IDisposable
{
    private readonly string _root = Path.Combine(Path.GetTempPath(), $"pidesk-runtime-{Guid.NewGuid():N}");
    private readonly string _node = Environment.GetEnvironmentVariable("PATH")!.Split(Path.PathSeparator)
        .Select(path => Path.Combine(path.Trim('"'), "node.exe")).First(File.Exists);

    [Theory]
    [InlineData(false, false)]
    [InlineData(true, true)]
    [InlineData(true, false)]
    public void WindowsResolvesDeclaredBinFromSelectedNpmOrManagedInstallation(bool managed, bool launcherMarker)
    {
        var (bin, package) = CreateInstallation(managed, launcherMarker);
        var runtime = PiRuntimeResolver.ResolveWindows(bin + Path.PathSeparator + Path.GetDirectoryName(_node));
        Assert.Equal(Path.Combine(package, "dist", "entry.js"), runtime.CliPath);
        Assert.Equal("1.1.0", runtime.Version);
        Assert.Equal(_node, runtime.NodePath);
        Assert.DoesNotContain("pi-launcher", runtime.CreateStartInfo(_root).ArgumentList[0]);
    }

    [Theory]
    [InlineData(false, false)]
    [InlineData(true, true)]
    [InlineData(true, false)]
    public async Task WslMetadataScriptResolvesPackageWithoutExecutingTheLauncher(bool managed, bool launcherMarker)
    {
        var (bin, package) = CreateInstallation(managed, launcherMarker);
        var launcher = managed ? Path.Combine(bin, "pi") : Path.Combine(package, "dist", "entry.js");
        if (managed) File.WriteAllText(launcher, "throw new Error('Launcher must not run');");
        var result = await new ProcessCommandRunner().RunAsync(_node,
            ["-e", PiBackendProvider.ReadPackageMetadata, launcher], CancellationToken.None);
        Assert.Equal(0, result.ExitCode);
        using var metadata = JsonDocument.Parse(result.StandardOutput);
        Assert.Equal(Path.Combine(package, "dist", "entry.js"), metadata.RootElement.GetProperty("cli").GetString());
        Assert.Equal("1.1.0", metadata.RootElement.GetProperty("version").GetString());
        PiRuntimeResolver.ValidateNodeVersion(metadata.RootElement.GetProperty("nodeVersion").GetString()!);
    }

    [Theory]
    [InlineData("../other")]
    [InlineData("..")]
    [InlineData("")]
    public void InvalidManagedVersionDoesNotFallBackToAnotherInstallation(string release)
    {
        var (bin, _) = CreateInstallation(true);
        File.WriteAllText(Path.Combine(_root, "install", "current-version"), release);
        Assert.Throws<InvalidDataException>(() => PiRuntimeResolver.ResolveWindows(bin));
    }

    [Fact]
    public void DeclaredBinCannotEscapeThePackage()
    {
        var (bin, package) = CreateInstallation(false);
        File.WriteAllText(Path.Combine(package, "package.json"),
            """{"name":"@earendil-works/pi-coding-agent","version":"1.1.0","bin":{"pi":"../escape.js"}}""");
        File.WriteAllText(Path.Combine(package, "..", "escape.js"), "");
        Assert.Throws<InvalidDataException>(() => PiRuntimeResolver.ResolveWindows(bin));
    }

    [Theory]
    [InlineData("v22.18.0", false)]
    [InlineData("v22.19.0", true)]
    [InlineData("24.19.0", true)]
    [InlineData("garbage", false)]
    public void NodeRuntimeMinimumIsValidated(string version, bool supported)
    {
        if (supported) PiRuntimeResolver.ValidateNodeVersion(version);
        else Assert.Throws<NotSupportedException>(() => PiRuntimeResolver.ValidateNodeVersion(version));
    }

    private (string Bin, string Package) CreateInstallation(bool managed, bool launcherMarker = true)
    {
        var bin = Path.Combine(_root, "bin");
        Directory.CreateDirectory(bin);
        File.WriteAllText(Path.Combine(bin, "pi.cmd"), "");
        var package = Path.Combine(managed ? Path.Combine(_root, "install", "releases", "1.1.0") : bin,
            "node_modules", "@earendil-works", "pi-coding-agent");
        Directory.CreateDirectory(Path.Combine(package, "dist"));
        File.WriteAllText(Path.Combine(package, "dist", "entry.js"), "");
        File.WriteAllText(Path.Combine(package, "package.json"),
            """{"name":"@earendil-works/pi-coding-agent","version":"1.1.0","bin":{"pi":"dist/entry.js"}}""");
        if (managed)
        {
            if (launcherMarker) File.WriteAllText(Path.Combine(bin, "pi-launcher.js"), "throw new Error('Launcher must not run');");
            File.WriteAllText(Path.Combine(_root, "install", "current-version"), "1.1.0\n");
        }
        return (bin, package);
    }

    public void Dispose()
    {
        if (Directory.Exists(_root)) Directory.Delete(_root, recursive: true);
    }
}
