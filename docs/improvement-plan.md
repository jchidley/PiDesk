# Improvement plan

This is the canonical ordered plan for turning PiDesk from a functional RPC chat client into a credible graphical alternative to Pi's TUI. It defines implementation order and milestone acceptance; the point-in-time quality assessment remains in [the design review](design-review.md), and the evidence behind the parity scope is recorded in [the Pi TUI capability gap review](tui-gap-review.md).

Work must proceed in milestone order. Visual polish must not outrun protocol correctness, recoverability, and observability.

## Current status

**Current milestone:** Milestone 2 — Sessions and branching (the local session-RPC patch supplies the missing source contract; browser/navigation work still requires a built, installed, verified patched backend, not merely stock Pi 1.1.0)

Milestones 0 and 1 were completed with retained Pi 0.85-era UI evidence. The current adapter has migrated to Pi 1.1.0 and WinApp 0.7.1; protocol/process tests, the analyzer build, and both desktop fixture suites pass on this baseline. Real Debian4 startup, built patched-subprocess execution, and focused provider prompting also pass; a clean full real-Pi keyboard-suite retry remains limited by desktop foreground access and extension status text. See [migration validation](pi-1.1-validation.md). The shared transport is bounded and generation-safe; `PiSessionService` owns typed protocol and lifecycle handling, atomic snapshots, candidate project replacement, prompt acceptance, queue recovery, serialized state-changing commands, and generation-safe latest-selection-wins selectors. Conversation rendering reduces only typed RPC activity into distinct user, assistant, thinking, tool, diff, retry, compaction, and error presentation models. It correlates interleaved argument streams, restores thinking, tool arguments/results, and diffs from typed `get_messages`, exposes expandable selectable detail surfaces with bounded automation summaries, and defers collapsed detail creation so a 10,000-line output remains one responsive control. Markdown headings, lists, emphasis, inline code, and fenced code are rendered under a documented side-effect-free link/image/HTML policy. The deterministic protocol suite has 105 tests, including Debug-only isolated UI configuration guards alongside managed/npm installation resolution, native Node version checks, exact Pi version rejection, prompt disposition, and abort outcome. PiDesk now also supports atomic selection between the default native Windows Pi installation and discovered WSL distributions, with side-effect-free runtime/version preflight, distribution-aware path translation, direct shell-free RPC launch, and confirmed-state selector rollback. A retained 17-scenario fake-RPC UI run covers keyboard expansion, streaming and final tool states, edit diffs, failed tools, selection/copy, bounded automation names, 10,000-line output and Stop responsiveness, safe Markdown, and clean shutdown; the earlier retained 16-scenario real-Pi smoke continues to cover startup, selectors, prompt/settle, abort, new session, project replacement, and parent/child shutdown.

| Slice | Status | Evidence |
|---|---|---|
| 0.1 Protocol test harness | Complete | Shared `PiDesk.Protocol` library, bounded strict JSONL, retained diagnostics, observer isolation, fake child, and boundary/normalization mutation tests. |
| 0.2 Reader and process lifecycle | Complete | Cancellation, timeout, EOF, crash, oversized stderr/stdout, stale-generation, repeated replacement, PID-exit tests, and generation/retention mutation evidence. |
| 0.3 Typed session service | Complete | Typed command/response/event coverage, pre-launch audited Pi 1.1.0 validation, explicit lifecycle tests, and no raw protocol traversal in UI code. |
| 0.4 Atomic startup and session replacement | Complete | Typed message restoration, atomic snapshot application, cancelled-session preservation, candidate load failure recovery, and candidate-before-current-stop process tests. |
| 0.5 Prompt, queue, and abort correctness | Complete | Pending/accepted/failed prompt state, failed-prompt composer recovery, typed queue updates, delivery-order abort restoration, and ambiguous clear-timeout recovery tests. |
| 0.6 Selector and command concurrency | Complete | Serialized mutation gate, selection/session versions, atomic selector results, delayed-response and replacement tests, explicit UI command policy, and real-Pi rapid-selection/abort smoke evidence. |

A milestone is complete only when its listed automated evidence passes and the relevant architecture or development documentation has been updated.

## Product boundary

PiDesk will remain a native Windows front end over Pi's supported RPC mode. It will not fork Pi, duplicate its agent loop, manage provider credentials independently, or reproduce the terminal UI pixel-for-pixel. Parity means supporting the same useful work and supervision outcomes through native Windows interaction where the supported Pi boundary permits it; terminal mechanics are not a compatibility target.

PiDesk owns graphical presentation and the atomic translation of confirmed backend state into visible UI state. Pi continues to own models, credentials, the agent loop, tools, extensions, queues, and persistent sessions.

## Correctness rules

These rules apply to every milestone:

- Do not commit a visible state replacement until Pi confirms it.
- Preserve the previous visible state when an operation is cancelled or fails.
- Represent optimistic operations, such as prompt submission, as pending or failed until Pi confirms them.
- Tag process and session activity with a generation so late responses and events cannot update a replacement session.
- Keep commands responsive without allowing concurrent operations to publish stale state.
- Treat malformed protocol input, subprocess stderr, extension requests, and restored session data as untrusted input.
- Never discard queued or composed user text merely because an operation failed or was aborted.
- Start behavioural changes at the typed `PiDesk.Protocol` boundary and add deterministic service or protocol evidence; do not reproduce the behaviour in the ViewModel.
- Keep presentational changes native to WinUI, prefer declarative XAML, and expose interactive state through accessible names and stable automation identifiers.

## Change verification

Before implementation, classify the change as behavioural, presentational, or both, and identify the affected typed operations and visible workflows. Behavioural work must preserve Pi as the authority and update protocol or service tests before UI verification. Pure presentation work need not manufacture protocol tests, but must continue to consume typed state rather than introduce a parallel behaviour path.

Before completion, run the deterministic protocol suite and analyzer build when their layers are affected. Exercise each changed visible workflow through the running application, inspect UI Automation state and logs, and use screenshots where layout matters. Report the commands, scenarios, themes, and input modes actually verified, together with any relevant path that was not tested. Real-provider prompts remain an explicit, bounded smoke test rather than part of the default deterministic suite.

## Milestone 0 — Protocol correctness and lifecycle

**Objective:** keep visible conversation, queue, selector, process, and backend session state synchronized during startup, ordinary operations, failure, and recovery.

Implement the following slices in order. Each slice must leave all earlier tests passing.

### 0.1 Protocol test harness

- Add a unit-test project that does not require WinUI startup or a real model request.
- Separate LF-delimited JSON parsing and response correlation from the concrete child process in a production library that the app and tests both reference; do not compile linked copies of production source into the test assembly.
- Add a deterministic fake RPC child or equivalent stream fixture for process integration tests.
- Impose a documented maximum JSONL record size and fail the affected generation cleanly when it is exceeded.
- Record timestamp, command type, correlation ID, and process generation in a bounded diagnostic sink without recording credentials, prompts, or model output; add session generation when the typed session service introduces it.
- Isolate diagnostic and error observers so a subscriber exception cannot leak a pending request, terminate the stdout reader, or alter process lifecycle.

**Slice evidence**

- Concurrent out-of-order responses reach the matching requests.
- An unknown event is retained in the bounded diagnostic sink without terminating the reader.
- An oversized unterminated or terminated record cannot cause unbounded memory growth.
- A throwing diagnostic or error observer cannot prevent request cleanup or stop subsequent records.
- Tests run locally without Pi authentication or provider cost.

### 0.2 Reader and process lifecycle

- Preserve malformed-record diagnostics and continue with the next valid stdout record.
- Distinguish intentional stop, project replacement, clean unexpected EOF, and process failure.
- Complete every pending request exactly once on response, timeout, cancellation, EOF, or process exit.
- Read and retain a bounded amount of stderr without first allocating an unbounded line, instead of presenting each line as a separate application error.
- Report an unexpected exit once, with exit code, relevant stderr context, and a reconnect action.
- Prevent output readers from a stopped generation from reporting events, diagnostics, or errors into a newer process.
- Track fake-child PIDs so tests can prove graceful exit or forced tree termination rather than inferring cleanup from client state.

**Slice evidence**

- A malformed record followed by a valid response does not lose the response.
- Intentional stop and repeated project replacement produce no error banner, and every recorded fake-child PID exits.
- Unexpected EOF and non-zero exit each produce one fault containing recovery guidance.
- Timeout, caller cancellation, and process exit complete all affected requests exactly once without hanging the test.
- Delayed output from a stopped generation is ignored after replacement.
- Oversized stderr remains bounded while preserving the newest useful context.

### 0.3 Typed session service

- Introduce typed commands, responses, and events for the protocol surface PiDesk currently uses.
- Keep JSON serialization, response validation, and Pi error handling inside the session service.
- Remove raw protocol parsing from `MainPageViewModel`; extension UI may use typed request payloads rather than exposing arbitrary records.
- Detect the installed Pi package version before launch from the resolved runtime metadata, then validate it against the explicitly supported protocol baseline before loading a session; do not assume RPC exposes a version command.
- Introduce explicit starting, connected, busy, stopping, disconnected, and faulted states in the service rather than deriving lifecycle from `Process.HasExited`.
- Log unknown additive fields and events without failing; fail closed with upgrade guidance when a required field or supported command is unavailable.

**Slice evidence**

- Unit tests cover every currently emitted command and every currently handled event.
- Unsupported Pi versions fail before a prompt can be sent and identify the supported version range.
- The ViewModel contains no `JsonElement` protocol traversal.

### 0.4 Atomic startup and session replacement

- Load session state and `get_messages` before publishing a started or replaced session to the UI.
- Honour `cancelled` from `new_session` and later replacement commands before clearing visible state.
- Replace the destructive `StartAsync` flow with prepare/commit replacement: start and validate the candidate process before stopping the currently usable process.
- Preserve the existing process, conversation, session summary, and composer when candidate startup or loading fails.
- Apply project, new-session, and future switch/clone/fork results as one visible state transition.
- Ignore responses and events belonging to an older process or session generation.

**Slice evidence**

- Starting in a persistent session renders its active message path rather than an empty conversation.
- An extension-cancelled new session leaves conversation, summary, usage, and composer untouched.
- A failed project change leaves the prior usable session visible and connected.
- A late event from the replaced process cannot alter the current conversation or error state.

### 0.5 Prompt, queue, and abort correctness

- Distinguish pending, accepted, and failed user messages instead of treating local insertion as backend acceptance.
- Preserve composed text when prompt submission fails.
- Capture text returned by `clear_queue` and restore it to the composer when aborting.
- Keep full steer/follow-up queue presentation in Milestone 3, but prevent queue data loss here.

**Slice evidence**

- A rejected prompt is visibly failed or restored and is never presented as successfully accepted.
- Abort restores all unsent cleared queue text in delivery order.
- Timeout or disconnect during send/abort does not silently discard user text.

### 0.6 Selector and command concurrency

- Serialize model and thinking changes with latest-selection-wins semantics.
- Refresh thinking levels only for the model whose selection remains current.
- Define which operations are disabled, cancelled, or queued during startup, replacement, and shutdown.
- Observe and report every asynchronous command failure; do not use untracked fire-and-forget mutations.

**Slice evidence**

- Deliberately reordered model responses finish on the last selected model and its valid thinking level.
- A stale selector completion cannot overwrite a replacement session's state.
- Repeated send, abort, new-session, and project-change attempts follow the documented operation policy without deadlock.

### Milestone 0 acceptance

Completed against Pi 0.84.4: all six slices pass in the 37-test deterministic suite, the x64 analyzer build is warning-free, and the 16-scenario real-Pi UI smoke confirms startup, prompt, abort, new session, project replacement, and clean shutdown. Retained evidence names no prompt content or credentials.

## Milestone 1 — Faithful agent activity rendering

**Objective:** expose enough of Pi's work that a user can supervise a coding task without returning to the terminal.

- Introduce distinct view models for user text, assistant text, thinking, tool calls, tool results, diffs, retry notices, compaction notices, and errors.
- Render streaming tool updates, validated arguments, final output, and error details.
- Add expandable thinking and tool-result surfaces.
- Render Markdown and code blocks with selection and copy support.
- Define Markdown handling for external links, local file links, images, raw HTML, and unsupported content before enabling it.
- Render edit patches/diffs as first-class content rather than plain text.
- Give each conversation item a UI Automation name containing its role or tool, state, and a bounded content summary.
- Collapse or incrementally render large tool output while retaining access to the complete textual result.

**Acceptance criteria**

- A deterministic read/edit/build fixture shows every tool transition, arguments, streaming update, final result, and edit patch in order.
- Failed tools expose the tool name, failed state, and copyable diagnostic output.
- Keyboard and screen-reader users can identify role, tool, state, and content and can expand, collapse, select, and copy without pointer input.
- A fixture containing at least 10,000 output lines remains operable during streaming, does not block Stop, and does not create one visible control per collapsed line.
- External or unsupported Markdown content follows the documented content policy rather than executing or opening silently.

### Milestone 1 acceptance

Completed originally with 45 passing deterministic protocol tests (the current cumulative suite has 72), a warning-free x64 analyzer build, and the retained 17-scenario deterministic UI Automation evidence in `docs/evidence/milestone1-ui-test-results.json`. The UI fixture launches a Debug-only fake Pi RPC child and reaches the presentation exclusively through `PiSessionService`, typed events, typed `get_messages`, and `PiActivityReducer`. No model request, Pi session-file access, or ViewModel-synthesized backend outcome is used.

## Milestone 2 — Sessions and branching

**Objective:** provide the session operations that make Pi's interactive mode useful for sustained work.

### Entry investigation

Before implementation, verify switch, fork, clone, naming, export, and tree-navigation semantics against the supported Pi source and tests. Resolve session listing through a supported upstream RPC command. The investigation below rejected a client-side session-file index; do not reopen that fallback or inspect Pi-owned session storage to bypass the blocker.

Investigation completed against the installed Pi 0.84.4 documentation, declarations, compiled source, source maps, and the corresponding upstream session/RPC tests:

- `switch_session` accepts a session-file path, can be cancelled by `session_before_switch`, and rebinds RPC only after successful runtime replacement. `fork` accepts an active-branch user entry, creates a new session before that prompt, and returns the prompt text. `clone` forks at the current leaf and fails for an empty or not-yet-persisted session. Both can be cancelled by `session_before_fork`.
- `get_entries` returns the append-only history, `get_tree` returns all branches plus resolved labels, and both report the active `leafId`. Pi's tested `navigateTree` operation preserves abandoned entries, optionally appends a branch summary, and returns editor text when selecting a user message, but **Pi 0.84.4 exposes no RPC command for it**.
- `set_session_name` trims and rejects an empty name; the confirmed name must be read from `get_state`. `export_html` returns the written path but uses an overwriting write, so PiDesk must check the selected destination and obtain explicit overwrite confirmation before sending the command.
- `SessionManager.list(cwd)` is the supported current-project discovery API and is tested with isolated temporary storage, but **Pi 0.84.4 exposes no session-listing RPC command**. Its RPC surface contains `switch_session` but requires a path the client cannot discover through RPC.

**Decision:** do not build a PiDesk session-file parser or inspect `~/.pi/agent/sessions`. That would couple PiDesk to Pi-owned persistence, duplicate `SessionManager` policy, and violate the process boundary. Before session-browser UI work, secure upstream RPC support for (1) current-project session listing with the existing `SessionInfo` fields and (2) `navigate_tree` with `targetId`, summary options, and the tested `editorText`/cancellation result. The fallback is to keep browser/navigation acceptance blocked on stock Pi 1.1.0 rather than silently weaken the boundary. Naming, export, fork, clone, and read-only tree protocol adapters may be developed and tested independently, but they do not satisfy the milestone without those two commands.

#### Local patch status — 2026-10-09

The rebased `feat/session-rpc-operations` branch was inspected at `07547dc02e4dd2598ad8f7749de57d0856566e71` over `f1b2e77f5`. Its declarations, handlers, official client, command documentation, and isolated test source supply the two commands below without adding a PiDesk session-file parser. `list_sessions` is current-project-only and serializes dates to ISO strings; `navigate_tree` preserves cancellation, editor text, options, and optional abort outcome. The adoption session inspected the patch tests; the later [migration validation](pi-1.1-validation.md) executed all six targeted tests and verified the built patched subprocess.

The checkout was renamed from `~/git/pi` to `~/git/pi-mono`; its branch and commit are unchanged. The patched bundle now builds and passes real subprocess listing/navigation checks. Rename-stale workspace junctions were repaired without tracked source or lockfile changes. The installed stock Pi 1.1.0 package still does not contain these commands. Do not infer patched capabilities from its version string: deployment as PiDesk's selected backend remains separate, followed by typed PiDesk adapters and native browsing/navigation. No session UI or managed Pi installation replacement was added.

#### Minimum upstream RPC delta

The appropriate upstream change is two additive commands over existing domain APIs. It does not require a new session index, a projected tree model, new label/delete/rename operations, or changes to session persistence.

- `list_sessions` takes no path or scope from the client. The RPC host calls `SessionManager.list(session.sessionManager.getCwd(), session.sessionManager.getSessionDir())`, preserving Pi's current-project and configured-storage policy. It returns `{ sessions }` with every existing `SessionInfo` field: `path`, `id`, `cwd`, optional `name`, optional `parentSessionPath`, `created`, `modified`, `messageCount`, `firstMessage`, and `allMessagesText`. The wire type defines `created` and `modified` as ISO 8601 strings rather than leaking in-process `Date` types. It must not expose `listAll`, accept an arbitrary directory, or make the client inspect storage.
- `navigate_tree` accepts `targetId` plus the existing optional `summarize`, `customInstructions`, `replaceInstructions`, and `label` values. The handler picks those fields explicitly and calls `session.navigateTree`; it does not manipulate `SessionManager` directly. Its response returns `cancelled` and optional `editorText`, with optional `aborted` retained when branch summarization is aborted. A cancelled result remains a successful RPC outcome and leaves the active leaf unchanged. Errors such as an unknown target remain ordinary failed RPC responses. After a non-cancelled result, clients use the existing `get_messages`, `get_entries`, and `get_tree` commands to obtain the authoritative replacement snapshot.

The official TypeScript RPC client should add matching `listSessions()` and `navigateTree()` methods, and `rpc.md` should document the command and response shapes. This is the smallest coherent patch to `rpc-types.ts`, `rpc-mode.ts`, `rpc-client.ts`, documentation, and focused tests. The existing raw `get_tree` response already contains all branches, resolved labels, and `leafId`; replacing it with a second projected tree contract would add risk without removing either blocker.

Upstream history supports keeping this patch narrow. The unmerged browsing PR [#1762](https://github.com/earendil-works/pi/pull/1762) combined listing/navigation with a projected tree schema, label mutation, branch-summary abort, shared formatting, and session-location changes; it was closed while a broader RPC refactor was planned. Issue [#8645](https://github.com/earendil-works/pi/issues/8645) independently confirms that `navigate_tree` remains absent after read-only `get_tree` shipped. Neither tagged v0.84.4 nor tagged v0.85.0 contains `list_sessions` or `navigate_tree`; the 0.85.0 RPC declarations, implementation, client, and documentation were rechecked during release adoption.

Required upstream evidence is deterministic and storage-isolated:

- create persisted sessions for two project directories under one temporary session directory, invoke `list_sessions` from one project, and prove only that project's sessions are returned in `SessionManager.list` order with complete fields and ISO timestamps;
- build a branched temporary session without provider access, navigate to a user entry with `summarize: false`, and prove the response returns its editor text, the active leaf changes as `AgentSession.navigateTree` specifies, and abandoned entries remain present;
- install a temporary test extension that cancels `session_before_tree`, then prove `navigate_tree` returns `{ cancelled: true }` and neither entries nor `leafId` change;
- send an unknown `targetId` and prove a failed response is correlated to the request without mutating the session;
- retain the existing `AgentSession` tests as the authority for summarization, custom instructions, labels, and abort behavior rather than duplicating model-backed behavior in RPC tests.

Tests must set up and remove their own temporary project and session directories. They must not use the default agent directory, enumerate the user's sessions, require credentials, or make a provider request.

### Implementation

Implement the milestone in bounded slices. Existing stock RPC operations can proceed independently; browser/navigation slices require the verified patched backend described above:

#### 2.1 Typed session operations

- Add typed models and service operations for `get_fork_messages`, `get_entries`, `get_tree`, `set_session_name`, `export_html`, `switch_session`, `fork`, and `clone`.
- Parse only the fields needed by visible workflows while retaining stable entry IDs, parent IDs, labels, label timestamps, and the authoritative `leafId`.
- Load and publish the complete authoritative snapshot after every non-cancelled operation that changes the active session.

#### 2.2 Current-session actions

- Add current-session naming with confirmed-name refresh from `get_state`.
- Add HTML export with a native save picker, explicit overwrite confirmation, and confirmation of Pi's returned destination.
- Add fork selection from `get_fork_messages` and clone at the current leaf.
- Provide a known-path `switch_session` operation for deterministic integration and future browser use; do not expose an unsafe arbitrary session-file parser.
- Reuse Milestone 0's atomic replacement and cancellation behavior for every operation.

#### 2.3 Session browser and branch navigation

- Land or adopt upstream `list_sessions` and `navigate_tree` with the entry-investigation contract above.
- Build a searchable current-project session browser using only `list_sessions`; support useful metadata, sort, and named-session filtering without reading Pi storage.
- Build a native branch tree from `get_tree`, preserving abandoned branches and labels, then navigate through `navigate_tree` with no-summary, default-summary, and custom-focus choices.
- Treat arbitrary label editing, session deletion, import, and sharing as separate future upstream decisions; do not expand the minimum RPC patch to include them.
- Display loading, cancellation, conflict, and failure states without replacing the active conversation prematurely.

**Acceptance criteria**

- Typed tests cover every consumed command shape, cancellation result, required field, and stale-generation outcome.
- Naming and export report the confirmed session and destination and do not overwrite an existing file without explicit confirmation.
- Fork and clone create exactly the backend session Pi reports, preserve returned editor text where applicable, and update the UI atomically.
- A saved session can be discovered through Pi, opened, and have its active path rendered correctly.
- Tree navigation preserves abandoned branches and labels and applies returned editor text only after a non-cancelled authoritative replacement.
- Integration tests use temporary session storage and leave the user's real sessions untouched.

## Milestone 3 — Input, queues, commands, images, and extension UI

**Objective:** reach practical interaction parity with Pi's editor, queue model, direct shell workflow, and documented RPC extension UI.

- Display steering and follow-up queues from `queue_update`, including order and delivery mode.
- Let the user explicitly choose steer versus follow-up while Pi is running.
- Restore queued text to the composer without data loss. Use `clear_queue` for whole-queue restoration; record one-message dequeue as an upstream gap rather than guessing Pi's queue policy.
- Add image attachment support for prompt, steer, and follow-up with picker, clipboard paste, drag/drop, MIME type, size, decode, read-failure, preview, and selected-model capability validation.
- Add bounded prompt history and native project-file/path insertion without pretending that TUI `@` expansion is an RPC command.
- Discover skills, prompts, and extension commands with `get_commands` and provide slash-command completion. Built-in TUI-only commands must map to real PiDesk actions or be omitted.
- Add direct shell execution through typed `bash`, `bash_execution_update`, and `abort_bash` operations with explicit inclusion-in-next-prompt semantics.
- Complete fire-and-forget extension requests for keyed statuses, widgets, title, and editor text. Retain `statusKey`, `widgetKey`, lines, and placement in the typed boundary.
- Isolate extension request lifetimes by process/session generation.
- Handle malformed, simultaneous, duplicate, late, cancelled, and timed-out extension requests without blocking the stdout reader.

**Acceptance criteria**

- Queue contents, order, category, and delivery mode always match the latest backend update.
- Abort and explicit queue retrieval restore all affected text and attachments without changing delivery order.
- Prompt, steer, and follow-up send the intended text and images exactly once.
- Command completion reflects the selected project's discovered commands and invalidates on project replacement.
- Direct shell output streams into one bounded visible operation, can be aborted, and is represented correctly in the next authoritative snapshot.
- A deterministic extension fixture exercises select, confirm, input, editor, notify, multiple keyed statuses, widgets in both placements, title, and editor-text requests.
- Dialog timeout, project replacement, and a late extension response cannot deadlock event processing or update the wrong session.

## Milestone 4 — Operational supervision and desktop productivity

**Objective:** expose the controls and information needed to manage a long-running Pi task without returning to the terminal.

- Expand typed `get_state` and `get_session_stats` models to include session file and ID, message and pending counts, steering/follow-up modes, auto-compaction state, token/cache breakdowns, tool counts, context tokens, context window, and cost.
- Add a session-information surface that distinguishes lifetime totals from current-context usage.
- Add manual compaction with optional focus instructions, auto-compaction control, auto-retry control, and abort-retry while preserving Pi as the authority.
- Add copy-last-assistant and accelerator-driven model/thinking cycling.
- Add transcript search, previous/next user-prompt navigation, jump to latest, and global expand/collapse commands for thinking and tool output.
- Add explicit reconnect and copy-diagnostics actions for disconnected or faulted sessions.
- Add a candidate-launch trust choice between Pi's saved/default policy, one-run approval, and one-run rejection. Map only explicit approval or rejection to Pi's supported `--approve` or `--no-approve` option; do not inspect or modify Pi's trust store.
- Show the command/resource visibility that `get_commands` can prove; do not claim a complete loaded-resource inventory when RPC cannot provide one.

**Acceptance criteria**

- Detailed statistics match the authoritative RPC values before and after prompting, tool usage, and compaction.
- Manual compaction, retry policy, and abort-retry remain responsive and expose success, cancellation, retry, and failure states.
- Transcript search and navigation work during streaming without disrupting follow-latest behavior or selection.
- Keyboard users can cycle model/thinking, copy the latest response, search the transcript, expand/collapse details, and reconnect.
- A project trust choice affects only the candidate launch, is explicit in UI Automation state, and a cancelled or failed candidate preserves the previous session.
- Diagnostics are bounded, copyable, and contain no prompt, model output, or credential material by default.

## Milestone 5 — Responsive and accessible Windows design

**Objective:** make the application robust across window sizes, themes, and input modes.

- Add small, medium, and large layout states; move secondary controls into overflow at narrow widths.
- Add Light, Dark, and High Contrast visual tests.
- Give loading, empty, error, disconnected, permission/trust, and reconnecting states distinct recovery paths.
- Add keyboard accelerators and visible focus verification.
- Review touch target sizes and screen-reader announcements for streaming updates.
- Decide whether sessions use a collapsible rail, master-detail list, or `TabView` based on tested workflows.

**Acceptance criteria**

- No content or recovery action is clipped at the documented minimum supported window size.
- Automated accessibility audit finds no unnamed interactive controls or conversation items and reports no critical violations.
- Core startup, prompt, stop, recovery, and session flows pass in Light, Dark, and a Contrast theme.
- All core flows are operable by keyboard alone with visible focus.

## Milestone 6 — Distribution and compatibility

**Objective:** make installation, upgrades, and Pi compatibility predictable.

- Document supported Windows versions and processor architectures.
- Stop relying on an incidental global npm directory layout; resolve a documented Pi RPC entry point.
- Define whether Node and Pi are prerequisites or packaged dependencies.
- Extend the early protocol check into a tested supported Pi version range and compatibility policy.
- Add release packaging, signing, upgrade, rollback, and uninstallation documentation, including session/settings preservation.
- Add automated builds only after repository Actions are deliberately enabled and reviewed.

**Acceptance criteria**

- A clean supported machine can install and run PiDesk without a development checkout.
- Unsupported or missing Pi installations fail before a session starts, with specific installation or upgrade guidance.
- Upgrade and uninstall tests preserve Pi-owned sessions and handle PiDesk-owned settings as documented.
- Release artifacts are reproducible, signed, and produced for every documented architecture.

## Cross-cutting test strategy

Every milestone extends rather than replaces prior evidence.

### Unit tests

- protocol serialization and parsing
- response correlation and timeouts
- state reducers and generation guards
- command concurrency and cancellation
- rendering model transformation
- session trees, queue state, images, commands, extension widgets, detailed statistics, and operational controls as their milestones introduce them

### Process integration tests

- clean startup and shutdown
- malformed JSONL, stderr, EOF, and crashes
- process and session replacement, including candidate-start failure and stale-generation output
- fake-child PID cleanup and caller cancellation
- maximum stdout-record and stderr-buffer boundaries
- prompt, steering, follow-up, images, abort, delivery modes, and queue restoration
- direct shell streaming, cancellation, and next-prompt context
- tool success, tool failure, retry, manual/automatic compaction, and detailed statistics
- extension dialog and fire-and-forget request lifecycle
- session cancellation, switch, fork, clone, listing, and tree navigation
- project trust launch choices without reading Pi's trust store

### UI Automation tests

- narrow, default, and wide windows
- Light, Dark, and High Contrast
- keyboard-only and accessibility paths
- queues, attachments, extension widgets, transcript search/navigation, and operational controls
- disconnected, trust, and recovery states
- one bounded real-model smoke test where deterministic fixtures cannot prove integration

Tests must use deterministic protocol fixtures by default. Real provider requests are reserved for the smallest end-to-end smoke test because they incur cost and can vary independently of PiDesk.

## Diagnostics and recovery

PiDesk will use explicit lifecycle states: starting, connected, busy, stopping, disconnected, and faulted. Unexpected failures must retain enough bounded diagnostic context to distinguish protocol errors, Pi rejection, timeout, and process exit. Recovery must be explicit: retry the operation, reconnect the same project/session, choose another project, or copy diagnostics as appropriate.

Diagnostics must include timestamps, command types, correlation IDs, process/session generations, exit codes, and bounded stderr context. They must not persist credentials and should avoid prompt or model-output content unless the user deliberately copies it.

## Upstream opportunities

These do not block the current milestone unless promoted by an entry investigation:

- Land the scoped `list_sessions` and `navigate_tree` commands rather than coupling clients to session-directory internals.
- Investigate one-message queue dequeue, independent tree-label mutation, session deletion/rename, import/share, loaded-resource reporting, and safe runtime settings APIs only when a concrete PiDesk workflow requires them.
- Propose a curated AI/coding-agent conversation sample for `winapp find-ui`.
- Extend `microsoft/win-dev-skills` session reporting to support Pi JSONL sessions.
- Add WinUI review guidance for DispatcherQueue initialization, same-channel RPC deadlocks, async selector races, and subprocess shutdown.
