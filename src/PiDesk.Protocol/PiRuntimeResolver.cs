using System.Diagnostics;
using System.Text.Json;

namespace PiDesk.Services;

internal sealed record PiRuntimeInfo(
    string NodePath,
    string CliPath,
    string Version,
    PiBackend? Backend = null,
    IReadOnlyList<string>? AdditionalArguments = null)
{
    public ProcessStartInfo CreateStartInfo(string workingDirectory)
    {
        if (Backend is { Kind: PiBackendKind.Wsl, Distribution: { } distribution })
        {
            return PiBackendProvider.CreateWslRpcStartInfo(distribution, workingDirectory, NodePath, CliPath);
        }

        var startInfo = PiBackendProvider.RedirectedStartInfo(NodePath);
        startInfo.WorkingDirectory = workingDirectory;
        startInfo.ArgumentList.Add(CliPath);
        startInfo.ArgumentList.Add("--mode");
        startInfo.ArgumentList.Add("rpc");
        foreach (var argument in AdditionalArguments ?? [])
        {
            startInfo.ArgumentList.Add(argument);
        }
#if DEBUG
        if (PiUiTestConfiguration.Current is { } configuration)
        {
            startInfo.Environment["PI_CODING_AGENT_DIR"] = configuration.AgentDirectory;
        }
#endif
        return startInfo;
    }
}

internal static class PiRuntimeResolver
{
    public static PiRuntimeInfo Resolve() => ResolveWindows();

    public static PiRuntimeInfo ResolveWindows(string? path = null)
    {
        path ??= Environment.GetEnvironmentVariable("PATH") ?? string.Empty;
        foreach (var directoryValue in path.Split(Path.PathSeparator, StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries))
        {
            try
            {
                var directory = directoryValue.Trim('"');
                if (!File.Exists(Path.Combine(directory, "pi.cmd")))
                {
                    continue;
                }

                var packageDirectory = Path.Combine(directory, "node_modules", "@earendil-works", "pi-coding-agent");
                var installRoot = Path.GetFullPath(Path.Combine(directory, "..", "install"));
                if (File.Exists(Path.Combine(installRoot, "current-version")) || File.Exists(Path.Combine(directory, "pi-launcher.js")))
                {
                    var release = File.ReadAllText(Path.Combine(installRoot, "current-version")).Trim();
                    if (release is "." or ".." || !System.Text.RegularExpressions.Regex.IsMatch(release, "^[0-9A-Za-z._+-]+$"))
                    {
                        throw new InvalidDataException("The managed Pi current-version file is invalid. Repair the selected Pi installation.");
                    }
                    packageDirectory = Path.Combine(installRoot, "releases", release, "node_modules", "@earendil-works", "pi-coding-agent");
                }

                var (cliPath, version) = ReadPackage(packageDirectory);
                var nodePath = path.Split(Path.PathSeparator, StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries)
                    .Select(entry => Path.Combine(entry.Trim('"'), "node.exe"))
                    .FirstOrDefault(File.Exists) ?? throw new FileNotFoundException("Native Windows Node.js was not found on PATH. Install Node.js 22.19.0 or later.");
                return new PiRuntimeInfo(nodePath, cliPath, version, PiBackend.Windows);
            }
            catch (ArgumentException)
            {
                // Ignore malformed PATH entries.
            }
        }

        throw new FileNotFoundException("Pi was not found on PATH. Install Pi and restart PiDesk.");
    }

    private static (string CliPath, string Version) ReadPackage(string packageDirectory)
    {
        var packagePath = Path.Combine(packageDirectory, "package.json");
        using var package = JsonDocument.Parse(File.ReadAllText(packagePath));
        var metadata = package.RootElement;
        if (metadata.GetProperty("name").GetString() != "@earendil-works/pi-coding-agent")
        {
            throw new InvalidDataException($"Unexpected Pi package: {packagePath}");
        }
        var version = metadata.GetProperty("version").GetString();
        var bin = metadata.GetProperty("bin");
        var entry = (bin.ValueKind == JsonValueKind.String ? bin : bin.GetProperty("pi")).GetString();
        if (string.IsNullOrWhiteSpace(version) || string.IsNullOrWhiteSpace(entry))
        {
            throw new InvalidDataException($"Pi package metadata is incomplete: {packagePath}");
        }
        var cliPath = Path.GetFullPath(Path.Combine(packageDirectory, entry));
        var relative = Path.GetRelativePath(packageDirectory, cliPath);
        if (Path.IsPathRooted(relative) || relative == ".." || relative.StartsWith(".." + Path.DirectorySeparatorChar, StringComparison.Ordinal) || !File.Exists(cliPath))
        {
            throw new InvalidDataException($"Pi's declared executable is missing or outside its package: {packagePath}");
        }
        return (cliPath, version);
    }

    internal static void ValidateNodeVersion(string version)
    {
        if (!Version.TryParse(version.Trim().TrimStart('v'), out var parsed) || parsed < new Version(22, 19, 0))
        {
            throw new NotSupportedException($"PiDesk requires native Node.js 22.19.0 or later; found '{version.Trim()}'. Upgrade Node.js in the selected backend.");
        }
    }
}
