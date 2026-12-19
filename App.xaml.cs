using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Data;
using Microsoft.UI.Xaml.Input;
using Microsoft.UI.Xaml.Media;
using Microsoft.UI.Xaml.Navigation;

// To learn more about WinUI, the WinUI project structure,
// and more about our project templates, see: http://aka.ms/winui-project-info.

namespace PiDesk;

/// <summary>
/// Provides application-specific behavior to supplement the default Application class.
/// </summary>
public partial class App : Application
{
    /// <summary>
    /// The main application window. Use <c>App.Window</c> from any class that needs
    /// the window reference (for dialogs, pickers, interop, etc.).
    /// </summary>
    public static Window Window { get; private set; } = null!;

    /// <summary>
    /// The UI thread dispatcher. Use <c>App.DispatcherQueue</c> to marshal calls
    /// to the UI thread. Fully qualified to avoid CS0104 ambiguity with
    /// <see cref="Windows.System.DispatcherQueue"/>.
    /// </summary>
    public static Microsoft.UI.Dispatching.DispatcherQueue DispatcherQueue { get; private set; } = null!;

    /// <summary>
    /// The native window handle (HWND). Use for file pickers,
    /// <c>DataTransferManager</c>, and any WinRT interop that requires
    /// <c>InitializeWithWindow</c>.
    /// </summary>
    public static nint WindowHandle =>
        WinRT.Interop.WindowNative.GetWindowHandle(Window);

    /// <summary>
    /// Initializes the singleton application object.
    /// </summary>
    public App()
    {
        InitializeComponent();
    }

    /// <summary>
    /// Invoked when the application is launched.
    /// </summary>
    /// <param name="args">Details about the launch request and process.</param>
    protected override void OnLaunched(Microsoft.UI.Xaml.LaunchActivatedEventArgs args)
    {
#if DEBUG
        const string configurationOption = "--ui-test-config=";
        var configurationArgument = Environment.GetCommandLineArgs()
            .Append(args.Arguments.Trim().Trim('"'))
            .FirstOrDefault(argument => argument.StartsWith(configurationOption, StringComparison.Ordinal));
        if (configurationArgument is not null)
        {
            var path = configurationArgument[configurationOption.Length..].Trim().Trim('"');
            var configuration = Services.PiUiTestConfiguration.Load(path);
            Services.PiUiTestConfiguration.Current = configuration;
            Environment.SetEnvironmentVariable("PIDESK_UI_TEST_RPC_SCRIPT", configuration.FixturePath);
        }
        const string fixtureOption = "--ui-test-rpc=";
        var fixtureArgument = Environment.GetCommandLineArgs()
            .Append(args.Arguments)
            .FirstOrDefault(argument => argument.StartsWith(fixtureOption, StringComparison.Ordinal));
        if (fixtureArgument is not null)
        {
            var fixturePath = fixtureArgument[fixtureOption.Length..].Trim().Trim('"');
            Environment.SetEnvironmentVariable("PIDESK_UI_TEST_RPC_SCRIPT", fixturePath);
        }
#endif
        DispatcherQueue = Microsoft.UI.Dispatching.DispatcherQueue.GetForCurrentThread();
        Window = new MainWindow();
        Window.Activate();
    }
}
