# Develop PiDesk

This guide describes the supported local development loop.

## Prerequisites

- Windows with Developer Mode enabled
- .NET SDK 10
- WinApp CLI 0.7 or later (reviewed with 0.7.1)
- For the default backend, Pi 1.1.0 installed and authenticated on Windows, with `pi.cmd` on `PATH` and native Node.js 22.19.0 or later
- Optionally, WSL and Pi installed in one or more distributions for their default users

## Build and run

From PowerShell 7 in the repository root:

```powershell
./BuildAndRun.ps1
```

The command remains attached while the application is open. Elapsed time printed by the shell therefore includes application runtime, not only compilation.

Build with the project-referenced WinUI analyzer without launching:

```powershell
./BuildAndRun.ps1 . --no-launch --arch x64
```

The app references `Microsoft.Windows.SDK.BuildTools.WinUIAnalyzer` 0.7.1 with `PrivateAssets="all"`; normal `dotnet build` also runs it. The old bundled analyzer payload and temporary MSBuild injection have been removed. WinApp's `--no-launch` still registers the development package, so close PiDesk before rebuilding to avoid a sharing violation.

## Protocol and process tests

Run the deterministic unit and fake-child process suite without launching WinUI or making a provider request:

```powershell
dotnet test tests/PiDesk.Tests/PiDesk.Tests.csproj
```

The fake RPC child requires `node.exe` on `PATH`, matching PiDesk's Pi runtime prerequisite. The 105-test suite covers Windows and WSL launch construction, injected WSL discovery and preflight, bounded command timeout/cancellation/output handling with child cleanup, path mapping and rejection, backend version/install failures, atomic cross-backend replacement, stale-backend isolation, and strict and bounded JSONL framing, response correlation, malformed records, caller cancellation, expected replacement shutdown, stale-reader isolation, child PID cleanup, unexpected EOF, bounded stderr context, observer failures, typed protocol parsing and commands, installed-version rejection, lifecycle transitions, message restoration, cancelled session replacement, candidate startup ordering, candidate load failure recovery, prompt rejection, delivery-order queue restoration, ambiguous clear-queue timeout recovery, request timeout, delayed model and thinking selection, cross-selector refresh preservation, selector invalidation during replacement, repeated serialized mutations, an ordered Pi 0.84.4 activity fixture covering thinking, tool arguments and updates, results, errors, retries, compaction, and diffs, plus RPC-derived rendering reduction for interleaved calls, typed restoration, replacement reset, and 10,000-line output. It also retains killed-mutation evidence from the preceding slices for the exact record-size boundary, CRLF normalization, stale-generation guard, newest-stderr retention, version gate, and required state fields. The mutation ledger records one additional survivor whose intended large-single-chunk branch was not reachable through the process fixture because the reader delivered smaller chunks.

## Backend selection

PiDesk starts with the Windows backend. The Backend combo also lists the names returned by `wsl.exe --list --quiet`; selecting one deliberately replaces the current RPC process only after that distribution passes preflight and supplies a complete authoritative snapshot. The distribution's default user is used. Preflight resolves native Linux Node/Pi from its non-interactive PATH or FNM default alias without sourcing shell profiles; Windows executables inherited through WSL interop are rejected.

For a WSL backend, choose either an ordinary absolute Windows drive path or a canonical `\\wsl.localhost\<selected-distribution>\...` path. Drive paths are translated by `wslpath` inside the selected distribution so custom automount configuration is respected. A path from another distribution, an unavailable mount, a relative or malformed path, or an unrelated network share is rejected rather than guessed. Install Pi 1.1.0 separately in every backend you intend to select. The gate accepts only that audited release; another version needs a fresh compatibility audit. Both Windows and WSL preflight resolve managed installation release pointers or npm package metadata, validate the package's declared executable, and check native Node.js 22.19.0 or later. A broken selected installation fails instead of silently choosing another one. A failed backend change identifies the attempted backend in its error while preserving the previously connected backend and conversation. Backend discovery and preflight fail after 30 seconds, bound captured output, and terminate the command process tree on timeout or cancellation.

## UI tests

Conversation activity is sourced only from typed Pi RPC events and `get_messages` snapshots. The deterministic suite verifies event ordering, interleaved tool correlation, restored thinking and tool state, diff retention, and a 10,000-line tool update before UI testing. Markdown rendering is deliberately non-navigating; see [the conversation content policy](content-policy.md).

Use the isolated local-desktop runner for repeatable fixture tests:

```powershell
./Run-UiTests.ps1 -Suite Activity
./Run-UiTests.ps1 -Suite Backend -NoBuild
```

Close existing PiDesk instances first. The runner creates a temporary project and agent profile before startup, verifies PID/backend/project/input readiness, runs the actual RPC/UI fixture pipeline, and closes the app and all observed Pi children before deleting temporary data. It writes unique per-run reports and screenshots under `artifacts/ui-runs/`. A failed prerequisite skips interactions; failed workflow steps skip dependent steps instead of sending further prompts. Idle assertions use state-derived controls rather than extension-controlled status text.

The fixture suites can still attach to an explicitly selected local PID. Real-provider runs require `-ApproveProviderPrompts`, an explicit provider/model, and a command-backed API key source; there is no automatic fallback to the normal OAuth profile. The prompt budget is two attempts, including ambiguous submission failures. See [desktop testing](ui-testing.md) for commands, credential boundaries, direct-suite parameters, actual validation results, and remaining provider-runtime limitations.

Run the helper regressions without desktop interaction or provider calls:

```powershell
./tests/Test-UiHarness.ps1
```

Historical 17-scenario fixture and earlier real-Pi evidence remain unchanged; the rewritten harness passed 20 activity checks and 5 backend checks. The installed-Pi isolation smoke made no prompts. The rewritten full real-provider suite still needs a freshly approved run.

## Diagnostic output

Attached runs enable WinApp CLI debug output. Native first-chance framework messages may appear in the full log; a managed CLR exception is identified by code `0xE0434352`. Normal PiDesk shutdown is designed to close Pi's stdin and await clean stream EOF rather than cancelling redirected reads.
