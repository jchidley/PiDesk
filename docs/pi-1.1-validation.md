# Pi 1.1.0 migration validation — 2026-10-09

Follow-up to [the adoption audit](pi-1.1-adoption.md). PiDesk changes remain uncommitted. No commit, push, session-browser UI, or replacement of the managed Pi installation was performed.

## Testable build

The x64 Debug development package is built and registered. From PowerShell 7 at the PiDesk root, launch the existing build with:

```powershell
./BuildAndRun.ps1 . --no-build --arch x64
```

Choose a project using the folder button. Windows uses the managed Pi 1.1.0 installation; Debian4 is available in the Backend selector. Close the app before rebuilding. Do not launch the packaged executable directly.

## Independently executed checks

| Check | Result and boundary |
|---|---|
| `dotnet test tests/PiDesk.Tests/PiDesk.Tests.csproj` | 100 passed, no provider calls. |
| `./BuildAndRun.ps1 . --no-launch --arch x64` | 0 warnings, 0 errors; development package registered. |
| `milestone1-ui-tests.ps1 -AppPid <PID> -CloseApp` | 17 passed; actual WinUI fixture rendering, keyboard expansion, clipboard copy, large output, Stop, shutdown. |
| `backend-ui-tests.ps1 -AppPid <PID> -CloseApp` | 4 passed; accessible selector, keyboard replacement, failed-backend rollback, shutdown. |
| Debian4 production-service smoke | Discovery, managed runtime preflight, native Node 24.21.0, WSL UNC project translation, authoritative startup snapshot, new session, orderly stop passed. Used an isolated Linux project/profile, disabled resources and session persistence, and sent no prompts. |
| Debian4 desktop observation | Confirmed Backend value Debian4, Ready status, populated model selector, and a PiDesk-owned `wsl.exe` child running native Linux Node/Pi. Automated dropdown invocation/click attempts were not a clean pass: invoke-pattern and foreground refusals occurred. The final connected state was independently observed, not inferred from those attempted interactions. |
| Patched session-RPC tests | Six targeted tests passed in `pi-mono/packages/coding-agent/test/rpc-session-operations.test.ts`. |
| Patched build | `npm run build:offline` completed, including the declared `dist/bundle/cli.js`. |
| Built patched subprocess | Actual JSONL process passed current-project listing, ISO dates, branched navigation/editor text, retained tree, unknown-target rejection, and EOF shutdown. Used synthetic temporary sessions, disabled resources, no provider requests. |
| Focused real-provider desktop smoke | Five checks passed: ready, arithmetic submission, correct completed response, confirmed new session, second run abort/settle. Screenshots inspected. Used existing OpenAI credentials through a temporary agent-profile hardlink, not printed or copied. The focused run used the app's default home project; it did not exercise project replacement. |

Windows Sandbox is not installed, so desktop checks ran locally. Fixture screenshots and the provider response/abort screenshots were visually inspected in the current dark theme. This is not a Light/High Contrast/responsive-layout acceptance claim. Long activity summaries and model names remain constrained by their existing presentation; expanded large-output content was checked through UI Automation, not entirely visible in the final screenshot.

## Failures and corrections

- Renaming `~/git/pi` to `~/git/pi-mono` left fourteen workspace junctions pointing at the old checkout. An offline npm refresh failed because registry metadata for pnpm was uncached. Only the stale junctions with verified matching replacement directories were repaired. No tracked patch source or lockfile changed.
- The initial patched-process harness incorrectly sent a nonexistent `shutdown` command. It was corrected to close stdin; the corrected runtime check passed.
- The first full provider UI run passed 16 of 17 checks. Its bare numeric response selector was interpreted as a control ID, while the completed response inspection passed. The script now polls typed accessible conversation items instead, records the response screenshot before clearing it, and checks disappearance using the same query.
- A full-suite retry passed 11 checks and failed five. A normal-profile Codex-usage extension replaced the expected Ready status, and WinApp refused keyboard/focus actions when the app was not foreground. It is not recorded as a clean full-suite pass. `ui-tests.ps1` now checks foreground access before any provider calls. The corrected whole script has not completed a fresh clean run; the focused provider checks separately establish provider response and abort behavior.
- WinApp rejects `--with-alias` together with either `--json` or `--detach`. The isolated-profile launch used an attached alias run in a separate PowerShell 7 process instead. A five-second PID probe was too early; the subsequently discovered app PID/window was verified before testing.
- The focused provider harness initially treated an empty search as fatal. Only the explicit empty-match result is now allowed during polling. It resumed the already-submitted arithmetic prompt without sending another.

Across the three provider attempts, six prompts were submitted: three arithmetic prompts and three abortable prompts. No exact aggregate provider cost is claimed. The temporary credential hardlink was removed after closing its app; the normal authentication file remains in place.

## Retained local evidence and limits

Generated UI results/screenshots are under `artifacts/milestone1-ui-tests/`, `artifacts/backend-ui-tests/`, and `artifacts/ui-tests/`; these are local artifacts, not committed model output. Follow-up smoke source snapshots and the machine-readable summary are under `artifacts/pi-1.1-adoption/validation/`. The original historical evidence remains unchanged.

The patch checkout is now `C:\Users\jackc\git\pi-mono`, branch `feat/session-rpc-operations`, commit `07547dc02e4dd2598ad8f7749de57d0856566e71`. It is built and subprocess-verified, but is **not installed as PiDesk's managed backend**. Stock Pi still lacks `list_sessions` and `navigate_tree`; a 1.1.0 version string alone does not establish those capabilities. Milestone 2 adapters and session-browser UI remain separate work.

Remaining broader acceptance: a clean full real-Pi keyboard suite with foreground access and no status-overwriting extension, additional WSL distributions/provider calls, and full theme/layout coverage. These do not invalidate the passing fixture suites, real Debian4 startup, focused provider workflow, or built patched-subprocess checks.
