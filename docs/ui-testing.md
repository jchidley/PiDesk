# Desktop test harness

Run from the PiDesk checkout root in PowerShell 7. These scripts target the **local Windows desktop** only; they do not start Sandbox or silently fall back from a guest. Sandbox testing remains a separately selected workflow. Keep PiDesk foreground and the desktop unlocked during input tests.

## Repeatable fixture runs

Close existing PiDesk instances, then run:

```powershell
./Run-UiTests.ps1 -Suite Activity
./Run-UiTests.ps1 -Suite Backend -NoBuild
```

The runner builds/registers x64 Debug unless `-NoBuild` is supplied, creates a unique temporary project and agent directory, launches through `BuildAndRun.ps1`, validates the returned PID, and invokes the selected suite. Its Debug-only `--ui-test-config=<manifest>` startup hook selects the project before Pi starts. Fixture RPC records still pass through the real client, service, reducer, ViewModel, and WinUI presentation. No provider request is made.

Each run receives a new directory under `artifacts/ui-runs/`. `run-summary.json` records launch/setup/cleanup, and `suite/test-results.json` records checks, timings, target identity, project/backend/model, tool version, prompt attempts, screenshots, and child process identities. An existing artifact directory is rejected rather than overwritten. Failure screenshots and UI Automation trees are captured when a verified window exists. These artifacts may contain private conversation text; do not commit them.

The runner closes its app and waits separately for all observed Pi children, including replaced generations, before deleting its owned temporary directories. If launch identity or cleanup is uncertain, it retains temporary data and reports failure rather than killing an unidentified process or deleting a live profile. It never closes unrelated PiDesk instances or modifies the normal agent profile.

## Real-provider runs

Provider tests require fresh approval for **at most two prompt attempts**, explicit provider/model selection, and a command-backed API key source:

```powershell
./Run-UiTests.ps1 -Suite Provider -NoBuild `
    -Provider <provider-id> -Model <model-id> `
    -ApiKeyCommand '<approved command that returns only the API key>' `
    -ApproveProviderPrompts
```

For an approved `ak` service on this machine, the command should use `pwsh.exe -NoProfile -File` with the native `Get-AkSecret.ps1` entrypoint and an explicit service. Do not supply a literal key or an echo command containing one. Do not run the value-returning helper on its own in an agent tool call. Pi executes the configured command internally; the harness never captures or writes its resolved secret. Only the command reference is placed in the temporary `auth.json`, which is removed after verified shutdown. This isolated path intentionally does not copy/link the normal `auth.json` or silently fall back to an OAuth profile. An OAuth-only account needs an explicitly approved credential strategy before this provider runner can be used.

The real installed Windows Pi remains the backend. The child receives the isolated agent directory directly in its environment, an explicit provider/model, `--no-session`, a run-local session directory, and resource-disabling flags for extensions, MCP, skills, and prompt templates. Backend discovery is Windows-only in this isolated mode, and real-provider project/WSL escape attempts are rejected. Normal and Release launches do not use this test configuration.

Before any prompt, the suite checks its manifest, selected project/backend/provider, real Pi child arguments, populated selectors, idle controls, and foreground/input readiness. It waits up to 30 seconds for manual foreground activation, then verifies WinApp focus and guarded send-input without typing text or submitting anything. A missing approval or failed prerequisite produces no prompt attempts. The arithmetic prompt must be accepted and complete correctly before the new-session and abort workflow can proceed. There are no automatic provider retries; an ambiguous submission attempt consumes its prompt budget.

The complete provider run after this harness rewrite has **not** been executed against a real provider. Earlier focused provider evidence is in [migration validation](pi-1.1-validation.md); it is not evidence for the rewritten complete suite.

## Direct suite invocation

For an already launched, verified local instance, the fixture suites still accept `-AppPid`, optional `-ProjectPath`, `-ArtifactDirectory`, `-WorkflowId`, and `-CloseApp`. Prefer the runner so both profile and project are controlled from startup. The real-provider suite additionally requires the isolated `-RunManifest` and `-ApproveProviderPrompts`; it refuses a normal-profile or undeclared backend run.

When `-CloseApp` is omitted from a direct suite call, the report explicitly records that the app was retained. The runner always requests closure and owns temporary-directory cleanup.

## Assertion and failure policy

- `tests/ui-harness.ps1` centralizes checked WinApp calls, explicit empty-search handling, polling, recursive inspections, screenshots, process identity checks, reports, and workflow release.
- A valid search response with exit 1 and exactly zero matches is allowed only for search polling. Other exit codes, error envelopes, missing fields, malformed JSON, and inconsistent counts fail. Bare numeric response text is never used as an element selector.
- `PASS`, `FAIL`, and `SKIPPED` are distinct. A failed prerequisite skips all interactions. Workflow steps depend on their predecessor by default; explicit dependencies are supported. Independent read-only audits may continue after a workflow failure, but not after failed prerequisites.
- Idle readiness uses enabled New Session and disabled Stop controls, which derive from confirmed connection/operation/streaming state. Extension-overwritten `StatusText` is not the lifecycle oracle. Response, session replacement, backend rollback, and shutdown checks also assert their specific outcomes.
- Reports and cleanup run in `finally`. Failure to capture diagnostic evidence does not replace the original failure or suppress the report. Prompt counts are conservative **attempts**, not claims of provider acceptance or exact cost.
- Capture a provider response before creating a new session, and capture meaningful abort/rollback states. Inspect every delivered screenshot. UIA passes do not establish all theme, layout, or accessibility acceptance.

## Regression checks and retained execution evidence

```powershell
./tests/Test-UiHarness.ps1
dotnet test tests/PiDesk.Tests/PiDesk.Tests.csproj
./BuildAndRun.ps1 . --no-launch --arch x64
```

On 2026-10-09:

- 17 helper regression assertions passed, including empty-search discrimination, skipped dependencies, no follow-on prompt, prompt budget, report counts, evidence collision rejection, and workflow restoration. These use substitutes and are not app-runtime evidence.
- 105 protocol/process/configuration tests passed; the x64 analyzer build had 0 warnings and 0 errors. Release protocol compilation also passed with test configuration excluded.
- The rewritten activity suite passed 20 checks. Its screenshot was inspected, and app/child shutdown plus temporary-directory removal passed (`artifacts/ui-runs/harness-activity-01/` and final quoted-manifest launch `harness-activity-02/`).
- An initial backend run failed foreground preflight, skipped all three scenarios, captured failure evidence, and cleaned up correctly. After adding a read-only foreground wait, the backend suite passed all 5 checks (`artifacts/ui-runs/harness-backend-02/`).
- Actual launcher/suite approval rejection produced zero prompt attempts and no app launch for the launcher case. All provider-dependent scenarios were skipped, with reports retained.
- A no-prompt installed-Pi service smoke verified the isolated project/profile, explicit model, resource-disabling child arguments, Windows-only discovery, startup/new session/shutdown, and project/WSL escape rejection. It used a synthetic credential command, not user credentials or a substitute Pi worker. Source snapshots are retained under `artifacts/ui-runs/isolation-check/`.

No new provider calls were made for this harness change. Current screenshots establish the tested dark-theme states only; full Light/High Contrast and responsive-layout acceptance remain separate.
