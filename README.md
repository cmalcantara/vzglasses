# VZGlasses

An  native macOS companion app for the **Vuzix Z100** smart glasses for an augmented reality task list and timers for pomodoro.

![VZGlasses screenshot](docs/screenshot.png)

## What it does

VZGlasses runs as a single-window, four-column SwiftUI app. Every column writes into one shared compositor, so anything you put on the glasses (markdown, timers, border, status bar) layouts together without fighting for the canvas.

**Text column** — a tiny markdown library on disk. Pick a `.md` file and the app paginates it for the glasses, with next/previous navigation, optional hot-reload on file changes (`autoRefresh`), and two filter layers:

- a **line-marker filter** (e.g. only lines containing `#vz`) — useful for tagging a subset of a larger note as "glasses-visible"
- a **hide-completed-tasks** toggle that drops `- [x]` / `- [X]` lines (supporting `-`, `*`, `+` bullets with any leading whitespace) while keeping `- [ ]` lines visible, so a running task list shrinks as you tick things off

Both filters compose, and either works on its own.

**Markdown column** — show/hide text on the glasses, font + size + alignment + wrap mode + anchor, plus explicit Show/Hide border buttons. Live overlap warnings if your markdown collides with a timer overlay. The rendered text bitmap is sized with explicit top/bottom padding so descenders (`g`, `p`, `q`, `y`, `j`) can never be clipped — the layout engine matches the rasterizer pixel-for-pixel so stacked lines never collide either.

**Timers column** — multiple named timers, each with their own duration, anchor, font, and popup schedules (one-shot at `T-N` seconds, or recurring every `M:SS`). Per-timer **Start / Pause / Reset** buttons, a preview mode that draws on the glasses without starting the clock, and a tiny budget tracker that warns when you exceed the recommended slot count.

Each timer also has a **Sync markdown** toggle. When on, the timer drives the markdown text's visibility like a second overlay:

- text is hidden during the run (between popups)
- text appears whenever the timer's start-overlay or any popup window is showing
- text stays latched visible once the timer reaches zero, until you reset or stop it

Multiple sync-enabled timers OR together — text is visible if *any* of them is in an overlay window — so short popup intervals across several timers don't fight each other. Timers without the toggle leave the text alone and the user controls it manually.

**Status column** — Bluetooth scan/connect, brightness slider, and an **intelligent battery monitor**:

- live `%` + estimated mAh stored against the Z100's nominal pack
- linear-fit prediction of time remaining and current drain rate (`%/h`), computed from the most recent continuous discharge run
- a Swift Charts graph of mAh-over-time with charging samples highlighted
- per-device history (multiple glasses are tracked separately, with a device picker)
- Reset button and Export-to-JSON button
- a live tail of the in-app log, plus a link to the rotating log file

The whole UI is one window, so opening a `vz://` URL from anywhere on the system always lands in the running instance.

## Alfred workflow

`alfred/VZGlasses.alfredworkflow` is a ready-to-import Alfred 5 workflow. Double-click it to install. Then in Alfred:

```
vz                       → list of timers (drill in for Play / Pause / Reset) + general actions
vz pomodoro              → drill into a specific timer
vz pomodoro pause        → pause it
vz connect               → scan & link to glasses
vz text show / hide / next / prev / reload
vz border show / hide
vz status show / hide
vz bright 15
vz timers stop           → stop all
```

The script filter reads `~/Library/Application Support/VZGlasses/state.json` on every keystroke, so timers added or renamed in the app appear in Alfred immediately. Selecting an item fires a `vz://...` URL, which the app handles via its single-window URL handler.

The same `vz://` scheme is documented in `VZGlasses/Commands/URLCommandParser.swift` if you want to drive the app from any other launcher, hotkey daemon, or shell script (`open "vz://timer/Pomodoro/start"`).

## Build instructions

**Requirements**

- macOS 14 (Sonoma) or later
- Xcode 15+ with the macOS SDK
- A Vuzix Z100 (the app builds and runs without one — Bluetooth simply won't find anything)

**Build & run from Xcode**

```bash
git clone <this-repo> vz && cd vz
open VZGlasses.xcodeproj
```

In Xcode: select the `VZGlasses` scheme, pick **My Mac** as the destination, and ⌘R. The first build will fix the `UltraliteSDK.xcframework` symlinks via a shell script build phase; this is automatic.

You will need to set your own **Signing & Capabilities → Team** in Xcode. The committed project leaves `DEVELOPMENT_TEAM` empty so it doesn't carry anyone's Apple ID.

**Build a Release `.app` from the command line**

```bash
xcodebuild \
  -project VZGlasses.xcodeproj \
  -scheme VZGlasses \
  -configuration Release \
  -destination 'platform=macOS' \
  -derivedDataPath build \
  CODE_SIGN_IDENTITY="-" \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGNING_ALLOWED=NO \
  clean build
cp -R build/Build/Products/Release/VZGlasses.app /Applications/
```

The `CODE_SIGN_IDENTITY="-"` flags produce an ad-hoc signed build that runs locally. For a Developer ID build, drop those three flags and set your team in Xcode first.

**First launch**

Because the included build is signed with your local development cert (or ad-hoc), the first launch will be blocked by Gatekeeper. Either:

```bash
xattr -dr com.apple.quarantine /Applications/VZGlasses.app
```

or right-click the app → **Open** → **Open** in the dialog.

VZGlasses will ask for Bluetooth permission on first run. Granting it is required to discover the Z100.

## Repo layout

```
VZGlasses/                  Swift sources, organized by subsystem
  App/                      App entry, ContentView, top-level view model
  Commands/                 Command enum + router + vz:// URL parser
  Glasses/                  RenderState, BackgroundRenderer, Compositor,
                            CanvasBackend, GlassesController, BatteryMonitor
  Text/                     Markdown library, file watcher, pipeline, settings
  Timers/                   TimerConfig, runtime, library, engine
  UI/                       The four columns
  Logging/                  Tiny logger with on-disk rotation
  Persistence/              AppStore (state.json)
  Resources/                Info.plist + entitlements

VZGlasses.xcodeproj/        Xcode project (no per-user state committed)
UltraliteSDK.xcframework/   Vuzix SDK binary, vendored
alfred/                     Importable Alfred 5 workflow
docs/                       Screenshots
```

## Architecture decisions

A few non-obvious calls that shaped the code:

**Single Compositor, single source of truth.** Every subsystem (markdown, timers, border, status) writes into a shared `RenderState` and calls `markDirty()`. A 15 Hz coalesced flush turns that state into a sequence of `DrawOp`s by way of a pure `BackgroundRenderer`, which the `Compositor` then drives onto the SDK canvas. This is the only place that touches the SDK canvas. Subsystems never race because there is exactly one writer.

**Pure renderer / impure compositor.** `BackgroundRenderer` takes `RenderState` in and returns `(ops, regions, warnings)` out — no I/O, no SDK calls, fully testable. The compositor is the dirty layer: it diffs against the previous frame, owns the canvas, and feeds the backend. Separating these means overlap detection ("timer X overlaps the markdown block") is a free side-effect of layout rather than a second pass.

**We rasterize text ourselves, not through `drawStaticText`.** The Ultralite SDK's `drawStaticText` internally tight-crops its glyph bitmap to the boundingRect, which clips descenders (`g`, `p`, `q`, `y`, `j`) no matter what paragraph-style leading you pass. `LiveCanvasBackend.drawText` bypasses it: it draws the `NSAttributedString` into its own flipped `CGContext` sized as `ascender + |descender| + leading + topPad + bottomPad` (with `bottomPad = max(6, ceil(-descender) + 2)`), then ships the `CGImage` via `canvas.drawBackground(image:x:y:)`. The result is transparent outside the glyph so it composites over other elements. **`BackgroundRenderer` must stay in lock-step:** its `metricHeight = ceil(ascender - descender + leading) + 10` mirrors the bitmap height exactly, so stacked markdown lines don't overlap the rasterized pixels above/below them.

**`CanvasBackend` protocol.** The compositor talks to the glasses through a protocol with two implementations: `LiveCanvasBackend` (wraps the real `UltraliteSDK.Canvas`) and `NoopCanvasBackend` (used when the SDK isn't linked or no device is connected). This is what lets the app build and run on a Mac that has never seen a Z100 — every UI control still works, the renderer still computes ops, the logs still flow.

**`Window` scene, not `WindowGroup`.** SwiftUI's `WindowGroup` happily creates a new window per delivered URL. That breaks the "Alfred fires a `vz://` and the existing app handles it" model — you end up with a tab or a new instance per command. Switching to `Window("VZGlasses", id: "main")` plus `NSWindow.allowsAutomaticWindowTabbing = false` and `NSApp.activate(...)` inside `onOpenURL` pins the app to a single window that the URL handler always finds.

**Combine `objectWillChange` forwarding.** `AppViewModel` owns five nested `ObservableObject`s (glasses, markdown, timers, text settings, battery). SwiftUI views observe `vm`, not the children, so changes to a nested timer's `remaining` wouldn't redraw without a forwarder. Each child's `objectWillChange` is sinked into the parent's `objectWillChange.send()`, dispatched on main. `TimerLibrary` does the same trick one layer down, forwarding each `TimerRuntime`'s changes up to itself, so the per-timer 1 Hz tick reaches SwiftUI through one chain.

**Single 1 Hz heartbeat for all timers.** `TimerEngine` aligns its first tick to the next whole second, then runs one repeating `Timer` that walks every running runtime in lockstep. Every visible timer ticks on the same second, popups fire predictably, and there's only one wakeup per second regardless of how many timers exist.

**One authoritative `syncMarkdown()` pass per tick.** An earlier version embedded `md.visible` writes inside `updateRunning(_:)`, so every runtime's tick wrote the markdown state independently. With multiple sync-enabled timers (or one timer with short, close-packed popups) adjacent ticks would flip visibility back and forth on consecutive frames, producing a strobe instead of a synced show/hide. The fix is an aggregator: after the per-runtime pass, `TimerEngine.tick()` calls `syncMarkdown()` exactly once, which ORs all sync-enabled runtimes' `visibleOnGlasses` flags and latches on any `remaining == 0`. Imperative state transitions (`startTimer`, `pauseTimer`, …) also call `syncMarkdown()` at the end, so the invariant "text visibility = aggregate of sync-enabled timer overlays" holds continuously. Writes are idempotent — only touch `md.visible` when the desired value differs.

**`@Published` sinks must hop to the main runloop before reading back `self`.** This one cost an afternoon. `@Published` emits its new value *in `willSet`* — that is, **before** the stored property has been updated. A synchronous Combine sink that calls back into `self.pushToCompositor()` and reads `self.visible` inside it will see the **stale** value, silently stamping the old state into the compositor on every flip. Symptom: `TimerEngine.syncMarkdown()` sets `md.visible = false`, the publisher fires, the sink reads `self.visible` (still `true`), and pushes `true` back into `RenderState.markdown.visible` — so the text never hides. The fix in `MarkdownLibrary.observe()` is to add `.receive(on: DispatchQueue.main)` to every sink that reads back `self.*` state (`$visible`, `$filterMarker`, `$linesPerPage`, `$pageIndex`, `$hideCompletedTasks`, `$selectedID`). The main-runloop hop defers the callback until after `didSet` completes, so `self.*` returns the fresh value. Any future `@Published` + sink + `self` pattern in this codebase needs the same hop.

**Persisted state vs. runtime state.** `AppStore` only stores user *configuration* — file registry, timer registry, formatting settings, last brightness, etc. — in `state.json`. Runtime state (current page, visible-on-glasses, battery samples) lives elsewhere. Battery history specifically goes to its own `battery.json` so a long discharge log can't bloat the main settings file. The Alfred workflow reads `state.json` for live timer names without needing any IPC.

**Per-device battery history.** `BatteryMonitor` keys everything by glasses name, so swapping between two Z100s tracks them independently. Predictions walk backward from the latest sample until they hit a charging sample or a level increase, then linear-fit that run; this avoids merging a charge-and-discharge cycle into a meaningless slope. Samples are deduped at a 20 s minimum gap and the buffer is capped at 30 days.

**`vz://` URL scheme as the universal action surface.** Every action the app can do is a case in the `Command` enum, routed through `CommandRouter`, which is invoked identically by SwiftUI buttons, menu shortcuts, and external `vz://` URLs. Adding a new feature means: add an enum case, handle it in the router, add a parser case, and (optionally) wire a button. The Alfred workflow gets it for free — it just constructs URLs.
