<!-- Keywords: debugger, uipurewindow, uidebuggingflags, uiwindowdebuggingflags, screenshot, screenshot bitmap, png, retained mode, volatile mode, render callbacks, event sync, graphics context, invocation queue -->
# mulle-ui-pure-window

Use this topic when a `UIPureWindow` failure depends on backing-store choice, render-hook order, OS-window sync, or window-owned thread helpers. The local debugger surface is mostly four families: backing store and frame callbacks in `src/UIPureWindow.h`, render/context ownership in `src/UIPureWindow+Render.h` and `src/UIPureWindow+UIGraphicsContext.h`, event/property propagation in `src/UIPureWindow+UIEvent.h`, and timer/queue helpers in `src/UIPureWindow+NSTimer.h` and `src/UIPureWindow+InvocationQueue.h`.

## Understand first

```bash
mulle-sde code search UIPureWindow
mulle-sde code search activateRenderGraphicsContext
mulle-sde code search syncOSWindowPropertyChangesIfNeeded
mulle-sde code search processOneFrame
mulle-sde api apropos MulleInvocationQueue
mulle-sde api cat MulleInvocationQueue
```

## Local references

- `README.md`
- `asset/dox/api/toc/index.md`
- `src/UIPureWindow.h`
- `src/UIPureWindow+Render.h`
- `src/UIPureWindow+Frame.h`
- `src/UIPureWindow+UIEvent.h`
- `src/UIPureWindow+UIGraphicsContext.h`
- `src/UIPureWindow+NSTimer.h`
- `src/UIPureWindow+InvocationQueue.h`
- `src/UIPureWindow+Thread.h`
- `src/UIPureWindow+OneFrame.h`
- `demo/src/main-backend.inc`
- `demo/src/main-backend-singlethread-retained.m`
- `demo/src/main-context-mainretained-keep.m`
- `demo/src/main-context-retained-keep.m`
- `test/20-window/window-rendering-test.m`
- `test/20-window/window-rendering-test.stdout`
- `test/20-window/window-events-test.m`
- `test/50-eventplayer/dummy-replay.m`
- `test/50-eventplayer/eventplayer-dispatch.m`
- `test/60-invocationqueue/queue.m`

## Main local subareas

| Scenario | Start here |
| --- | --- |
| Reproduce a draw/swap bug without retained-thread noise | `UIWindowStyleMaskNonRetained`, `renderAndSwapOneFrame`, `test/20-window/window-rendering-test.m` |
| Keep retained buffering but stay on one thread | `UIWindowStyleRetainedOnMainThread`, `demo/src/main-backend-singlethread-retained.m`, `demo/src/main-context-mainretained-keep.m` |
| Debug retained-thread/context handoff | `activateRenderGraphicsContext`, `deactivateRenderGraphicsContextKeepState:`, `demo/src/main-context-retained-keep.m` |
| Debug property propagation or event masks | `discardEventsMask`, `syncOSWindowPropertyChangesIfNeeded`, `test/20-window/window-events-test.m` |
| Capture screenshot bitmaps / PNGs | `UIWindowDebuggingFlags=0x08000000` (`UIWindowDebugDumpFrameToFile`), `writeScreenshotToPNGUTF8String:`, `src/UIPureWindow+ThreadRefresh.m`, `src/UIPureWindow+OneFrame.m`, `src/UIPureWindow+UIEvent.m` |
| Debug queue/timer wakeups | `addTimer:`, `handleRetainedTimer:`, `invocationQueueForNameUTF8String:`, `pollInvocationQueues`, `test/60-invocationqueue/queue.m` |
| Debug scripted input | `test/50-eventplayer/dummy-replay.m`; keep `test/50-eventplayer/eventplayer-dispatch.m` as obsolete reference only |

## Local workflow delta

- Reduce the backing store first. `UIWindowBackingStoreRetained` is the normal default; `UIWindowBackingStoreRetainedOnMainThread` exists specifically as a debugging mode; `UIWindowBackingStoreVolatile` is the no-extra-thread baseline.
- Separate redraw bugs from present bugs. `setNeedsDisplayBit:` and `renderWithFrameInfo:displayBits:` drive new frame work; `setNeedsRefresh`, `refresh`, and `swapBuffers` only show an already rendered framebuffer.
- Treat `frameCallback` as a mode switch, not an extra hook. Once it is set, the header says UIView and CAAnimation handling are skipped for that frame path.
- Use `processOneFrame` or `renderAndSwapOneFrame` only for non-retained or main-thread-retained probes. `src/UIPureWindow+OneFrame.h` and `src/UIPureWindow+OneFrame.m` explicitly keep them out of the fully retained path.
- Missing `[app addWindow:window]` is a common false lead. Timers require it, and several tests add the window before asserting on render/event behavior.
- For screenshot-focused repros, use enough frames: `mulle-sde -DUIWindowDebuggingFlags=0x08000000 run --mulleui-dump-frames 20..50 demo`. The dump selector wins over the global flag, and the runner stops after the last selected frame. Any dump run defaults to no wall-clock timeout; pass `--timeout <s>` if you want one. Frame dumping works in all three backing-store modes: volatile/non-retained dumps the freshly rendered back buffer before the swap; retained and retained-on-main dump the offscreen image in `refresh`. This writes numbered `refresh-image*.png` files in the working directory; one frame can exit before the PNG is flushed, so inspect several frames. Tracing is off by default; `--mulleui-trace 0` starts tracing at frame 0 and floods the log. If the PNG is all black, the capture failed; that is not an image-decoding problem. `-D` sets a one-time runtime environment variable, not a compiler define.

## Verify and report

- Rendering bugs: report which callbacks fired and in what order; `test/20-window/window-rendering-test.stdout` is the local baseline.
- Event/property bugs: report whether `syncOSWindowPropertyChangesIfNeeded` changed the observed OS-window state.
- Thread/context bugs: report whether the bug reproduces in `Volatile`, `RetainedOnMainThread`, and `Retained`.
- Event-player bugs: say whether they still reproduce in `test/50-eventplayer/dummy-replay.m`; do not use `test/50-eventplayer/eventplayer-dispatch.m` as proof.

## Frame counting and capture

There are several different counters. They are not interchangeable.

| Goal | Wrapper option | Environment variable | Counts | Skips first? | Stops? |
| --- | --- | --- | --- | --- | --- |
| Run N presented frames | `--mulleui-frames N` | `UIPureWindowMaxRenderedFrames=N` | presented frames after any skip, effectively 1-based | no | yes, after N |
| Simulate N wall-time frames before the first presented frame | `--mulleui-fast-forward N` | `UIPureWindowFastForwardFrames=N` | presented frames via the application clock, not simulation ticks | yes, N | no |
| Dump one presented frame | `--mulleui-dump-frame N` | `UIPureWindowDumpFrameAtFrame=N` | presented frame N after any skip, 1-based | no | yes via runner; env-only needs `--mulleui-exit-after-dump` / `UIPureWindowExitAfterDump=YES` |
| Dump presented frames A through B | `--mulleui-dump-frame A-B` | `UIPureWindowDumpFrameAtFrame=A-B` | presented frames A..B after any skip | no | yes via runner; env-only needs `--mulleui-exit-after-dump` / `UIPureWindowExitAfterDump=YES` |
| Dump a sparse list of presented frames | `--mulleui-dump-frames A,B,C` | derived per segment: `FastForwardFrames=N-1`, `DumpFrameAtFrame=1`, `MaxRenderedFrames=1` (ranges keep their length) | absolute presented frames requested; relative presented frames dumped | yes, to each entry | yes, after C via the runner; env-only needs the exit flag |
| Dump absolute frames A through B | `--mulleui-dump-frames A..B` | derived: `FastForwardFrames=A-1`, `DumpFrameAtFrame=1..(B-A+1)`, `MaxRenderedFrames=B-A+1` | absolute presented frames requested; relative presented frames dumped | yes, `A-1` unless explicit | yes, after B |
| Dump absolute frames as a sparse list | `--mulleui-dump-frames A,B,C` | derived per segment: forward to each entry, dump it, then exit | absolute presented frames requested; each segment is its own run | yes, to each entry | yes, after C |

```
 rm -f refresh-image*.png .mulle-refresh-image*-count
 UIPureWindowFastForwardFrames=370 UIPureWindowMaxRenderedFrames=1 $UI
 UIPureWindowFastForwardFrames=370 UIPureWindowDumpFrameAtFrame=1 $UI
 UIPureWindowFastForwardFrames=370 UIPureWindowDumpFrameAtFrame=1-11 $UI
 UIPureWindowDumpFrameAtFrame=20,40,60,160 UIPureWindowExitAfterDump=YES $UI
 mulle-sde run --mulleui-fast-forward 370 --mulleui-dump-frame 1
 mulle-sde run --mulleui-fast-forward 370 --mulleui-dump-frame 1-11
 mulle-sde run --mulleui-dump-frames 370..380
 mulle-sde run --mulleui-dump-frames 20,40,60,160
 mulle-sde run --mulleui-dump-frame 20
```

- `--mulleui-dump-frames a..b` counts absolute frames: it forwards to `a`, dumps `a` through `b` and stops after `b`. `--mulleui-dump-frames a,b,c` forwards between entries by default: it fast-forwards to `a`, dumps it, forwards to `b`, dumps it, and so on, then stops after `c`. Pass `--no-forward` to render continuously from `a` instead. `--mulleui-dump-frame a-b` alone counts presented frames after the skip and stops after the range via the runner.
- `--mulleui-dump-frame` does not skip. It waits until presented frame N is reached; if the run ends first, no PNG is written. It is not a faster way to reach a late frame. It stops after that frame by default via the runner; use `--no-exit-after-dump` to keep running.
- `UIPureWindowDumpFrameAtFrame` accepts a single number (`20`), a range (`20-40` or `20..40`) and a comma-separated list mixing both (`20,40,60,160`, `20..40,100,160`). Numbers are 1-based presented frames after any fast-forward. Invalid or empty tokens are ignored with one log line; the run does not abort.
- `UIPureWindowExitAfterDump=YES` exits after the last selected dump frame has been written and swapped. The runner enables this by default for every dump selector; `--mulleui-exit-after-dump` is redundant unless you previously disabled it. For an env-only singular `UIPureWindowDumpFrameAtFrame=20`, set the exit flag yourself. If the dump fails, the run still exits after the last selected frame and logs the failure; it does not hang. Set `UIPureWindowExitAfterDump=NO` (or `0`, `off`), or pass `--no-exit-after-dump`, to disable.
- When `UIPureWindowDumpFrameAtFrame` is set it wins over `UIWindowDebugDumpFrameToFile` (`0x08000000`). The flag means "dump every frame" only when no selector is present, so combining the flag with a single-frame selector dumps just that frame instead of every frame. The conflict is logged once.
- A selected dump range is written synchronously. A large range slows the main loop, and a replay `terminate` or `--timeout` can end the run before the range finishes. Use a small range; add an explicit `--timeout` only when you also want a wall-clock limit.
- `--mulleui-frames N` ignores the default run timeout unless `--timeout` is given. Do not combine it with `--mulleui-dump-frames`; the frame bound disables forward-between dumps, so use the dump selector as the bound instead. Any runner run with a dump selector also ignores `MULLE_SDE_RUN_TIMEOUT` and enables `--mulleui-exit-after-dump`; pass `--timeout N` or `--no-exit-after-dump` to override.
- `--mulleui-fast-forward` and `--mulleui-dump-frames` skip before
  `UIEventPlayer` starts. They are wall-time mode; do not combine them with the
  game template's tick-stamped `--replay`. The runner rejects that combination.
  Use tick mode (`-- --mulleui-dump-tick(s)`) instead. See
  `FEATURE-REQUEST-capture-contract.md` and
  `BUGREPORT-fast-forward-replay-desync.md` in the MulleUI checkout.
- Use fast-forward when the bug is at a late frame. Skipped frames cost well under a millisecond each.
- Skipped frames do not count toward `UIPureWindowMaxRenderedFrames`, so `--mulleui-frames 1` means exactly the target frame.
- If the skip itself crashes, rerun with `UIPureWindowFastForwardFrames=1` to separate context/swap handling from game code.
- While skipping, drawing goes through a no-draw context: the whole call sequence runs, only rasterization is skipped. If the OS window has no such context class, the real context is used with presentation still off.
- Always remove old captures and the sequence counter before a run: `rm -f refresh-image*.png .mulle-refresh-image*-count`. Dump files are never deleted automatically and the counter persists across runs. If a requested range seems ignored (`--mulleui-dump-frames 820..960` but files `1..866` are present), you are usually looking at old captures, not at frames outside the range.

### What fast-forward actually runs

`--mulleui-fast-forward N` advances the application clock by `1 / frameRate`
for every wall-time frame. Each step fires due timers and queued invocations,
so timer-driven game logic does advance.

The render path differs by backing store:

- Retained (default, background thread): each wall-time frame calls
  `renderWithFrameInfo:displayBits:` but does not call
  `eventHandlingWithFrameRate:`. Game updates must therefore be driven from the
  frame/render path or from timers, not from event handling.
- Retained-on-main-thread and volatile/non-retained: each wall-time frame calls
  `processOneFrame`, which includes `eventHandlingWithFrameRate:`.

Fast-forward never injects input events and never starts or advances
`UIEventPlayer`. It runs inside `applicationDidAddWindow:`, before replay
starts and before any skipped frame is presented. If your game creates entities
only from input handled in event processing, fast-forward can reach frame 120
with an empty world. Move the update into the frame path or use a test mode that
drives the simulation directly.


### Dumping a frame needs a bitmap image class

A PNG dump needs `+bitmapImageClass` on the window class. `MulleUIGame` and
`MulleUIWidget` provide it; a bare `MulleUIPureWindow` app does not, and then the
dump is skipped with `dump requested for frame N, but the window has no
+bitmapImageClass`. A clean run with no PNG usually means exactly this.
