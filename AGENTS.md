# AGENTS.md

## Commands

| Task | Command |
|---|---|
| Analyzer build | `./BuildAndRun.ps1 . --no-launch --arch x64` |
| Protocol tests | `dotnet test tests/PiDesk.Tests/PiDesk.Tests.csproj` |
| Run attached | `./BuildAndRun.ps1` |
| UI harness regressions | `./tests/Test-UiHarness.ps1` |
| Isolated fixture UI | `./Run-UiTests.ps1 -Suite Activity` and `./Run-UiTests.ps1 -Suite Backend -NoBuild` |
| Real-Pi UI smoke | `./Run-UiTests.ps1 -Suite Provider -NoBuild -Provider <id> -Model <id> -ApiKeyCommand '<cmd>' -ApproveProviderPrompts` |

`BuildAndRun.ps1` stays attached while PiDesk runs (elapsed time includes app runtime). Close existing PiDesk instances before `Run-UiTests.ps1`; fixture suites operate the local desktop and clipboard. `-Suite Provider` / `ui-tests.ps1` sends up to two real model prompts (may incur cost) and requires explicit approval plus a command-backed `-ApiKeyCommand`; see `docs/ui-testing.md`.

## Sources of truth

- `docs/architecture.md` defines the current process boundary.
- `docs/improvement-plan.md` is the canonical ordered plan.
- Pi RPC behaviour is owned by the tagged upstream sources linked from `docs/architecture.md`; the current runtime baseline is Pi 1.1.0. The local session-RPC patch is separate from the stock release; see `docs/pi-1.1-adoption.md`.
- Update the relevant document when a change alters architecture, supported behaviour, or milestone acceptance criteria.

## Boundaries

- Keep Pi's agent loop, credentials, tools, extensions, and session persistence in Pi; PiDesk is a graphical RPC client.
- Keep protocol handling in `PiDesk.Protocol`; WinUI code consumes typed state and operations rather than raw RPC JSON.
- Load the relevant `winui-*` skill before WinUI design, implementation, review, testing, or packaging work.
- Do not commit session JSONL files or model output.
- Do not run packaged executables directly; use `BuildAndRun.ps1` or project-mode `winapp run`.
- GitHub Actions are intentionally disabled until a workflow is explicitly reviewed and enabled.

## Gotchas

- RPC uses strict LF-delimited JSONL over redirected stdin/stdout.
- Pi sessions and resources are bound to the selected project working directory.
- Honour `cancelled` results from session replacement commands before changing visible state.
- Do not wait for a new RPC response inside the stdout event-reader callback; that deadlocks response processing.
