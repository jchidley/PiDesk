#if DEBUG
using System.Text.Json;

namespace PiDesk.Services;

// Only the Debug application installs this configuration. Normal and Release launches
// continue using the user's project, profile, and Pi resource discovery unchanged.
public sealed record PiUiTestConfiguration(
    string RunDirectory,
    string ProjectPath,
    string AgentDirectory,
    string? FixturePath,
    string? Provider,
    string? Model)
{
    public static PiUiTestConfiguration? Current { get; set; }

    public static PiUiTestConfiguration Load(string path)
    {
        var configuration = JsonSerializer.Deserialize<PiUiTestConfiguration>(File.ReadAllText(path))
            ?? throw new InvalidDataException("UI test configuration is empty.");
        if (string.IsNullOrWhiteSpace(configuration.RunDirectory) || !Path.IsPathFullyQualified(configuration.RunDirectory) ||
            string.IsNullOrWhiteSpace(configuration.ProjectPath) || !Path.IsPathFullyQualified(configuration.ProjectPath) ||
            string.IsNullOrWhiteSpace(configuration.AgentDirectory) || !Path.IsPathFullyQualified(configuration.AgentDirectory))
            throw new InvalidDataException("UI test directories must be absolute paths.");
        var root = Path.GetFullPath(configuration.RunDirectory);
        if (!Directory.Exists(root) ||
            !string.Equals(Path.GetFullPath(configuration.ProjectPath), Path.Combine(root, "project"), StringComparison.OrdinalIgnoreCase) ||
            !string.Equals(Path.GetFullPath(configuration.AgentDirectory), Path.Combine(root, "agent"), StringComparison.OrdinalIgnoreCase) ||
            !Directory.Exists(configuration.ProjectPath) || !Directory.Exists(configuration.AgentDirectory))
        {
            throw new InvalidDataException("UI tests require their own existing project and agent directories.");
        }
        if (configuration.FixturePath is { } fixture)
        {
            if (!Path.IsPathFullyQualified(fixture) || !File.Exists(fixture))
                throw new InvalidDataException("UI test fixture must be an existing absolute file.");
            if (configuration.Provider is not null || configuration.Model is not null)
                throw new InvalidDataException("Fixture tests cannot select a real provider.");
        }
        else if (string.IsNullOrWhiteSpace(configuration.Provider) || string.IsNullOrWhiteSpace(configuration.Model))
        {
            throw new InvalidDataException("Provider tests require an explicit provider and model.");
        }
        return configuration with { RunDirectory = root, ProjectPath = Path.GetFullPath(configuration.ProjectPath), AgentDirectory = Path.GetFullPath(configuration.AgentDirectory) };
    }

    internal string[] ProviderArguments =>
    [
        "--no-session", "--no-extensions", "--no-mcp", "--no-skills", "--no-prompt-templates",
        "--session-dir", Path.Combine(RunDirectory, "sessions"),
        "--provider", Provider!, "--model", Model!, "--thinking", "low",
    ];
}
#endif
