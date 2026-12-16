## 0.2.0











* README now documents adding MulleUIPureWindow as a CMake subproject via FetchContent, alongside the existing mulle-sde add path
* API reference documents thread-safe screenshot requests: requestScreenshot from any thread plus consumeScreenshotRequest on the main thread during refresh
* API reference documents frameClockTime, the single source for CGFrameInfo.now that also honors the simulated clock during fast-forward
* API reference documents advanceUnpacedByFrames: for unsynced fast-forward rendering
* API reference documents UIWindowStyleColorEmoji and the backgroundHexColor framebuffer-clear semantics, which default to transparent for UIWindowStyleTransparent windows


feature: add thread-safe screenshot requests and default window background

* new `-requestScreenshot` / `-consumeScreenshotRequest` API lets any thread
  request a screenshot; the capture is deferred to `-refresh` on the main
  thread, where the window graphics context is valid
* the F7 key now records a screenshot request instead of activating the window
  context from the render thread
* windows clear to opaque black by default (transparent only for
  `UIWindowStyleTransparent`), so Wayland no longer lets the desktop show
  through unpainted pixels
* clipboard accessors forward to the OS window and degrade to "no clipboard"
  when the backend has no system clipboard, instead of aborting on an unknown
  method
* fixed mouse motion events being disabled with an incorrect event mask
* last-frame termination now goes through `-requestTerminate` instead of a hard
  `exit(0)`


feature: add frame fast-forward and selectable frame dumping

* new `UIPureWindowFastForwardFrames` / `--mulleui-fast-forward` simulates N frames before the first presented one, advancing the application clock by one frame duration each with presentation suppressed
* new `-advanceUnpacedByFrames:` runs skipped frames unsynced on the main thread, before a render thread exists
* `UIPureWindowDumpFrameAtFrame` now accepts a single frame, a range (`a-b`, `a..b`) or a comma-separated list and takes precedence over the dump-every-frame flag; selected dumps are written synchronously
* new `UIPureWindowExitAfterDump` exits after the last selected dump frame instead of relying on a wall-clock timeout
* `CGFrameInfo.now` is now sourced from `-frameClockTime`, so frame callbacks, timers and invocations share the same application clock during a simulated fast-forward
* new `UIWindowStyleColorEmoji` style flag maps to `UIGraphicsUseColorEmoji`
* fix: volatile windows with a frame rate limiter no longer redraw forever when nothing needs display; they idle until an event wakes them
* fix: the worker wait loop used elapsed instead of remaining time, which turned it into a busy poll


feature: add window close veto, default button and key equivalents

* a window delegate can now refuse a close request; the refusal withdraws the request from the OS window instead of answering "no" once per frame
* add `defaultButton` to the window: Return and keypad Enter activate it window-wide, Escape resigns the first responder
* key equivalents are offered to the view hierarchy before the key reaches the first responder
* window key handling (Tab traversal, Escape, Enter) now ignores key-up events
* debug frame dumping works in volatile, retained and retained-on-main modes; screenshots read the retained offscreen framebuffer when present
* volatile anti-alias requests are honoured with edge AA so framebuffer readback keeps working
* tracing can be disabled with `off`/`no`/`none` for the trace-at-frame setting
* add Cairo bridge and Cairo graphics-context demos, including a Cairo-backed `CGContext`


### 0.1.1






* setNeedsDisplay now documented to OR the UIWindowDisplayNeedsDisplay bit into the display mask, preserving other pending bits such as UIWindowDisplayNeedsLayout
* note that -refresh returns BOOL and swapBuffers should only be called when it returns YES
* correct the `MULLE_UI_PURE_WINDOW_VERSION` example to use `unsigned long` and the proper minor bit shift

## 0.1.0




feature: support no-backend (Metal) OS windows and harden window teardown

* OS window backends can now honor or reject requested window styles via a new `effectiveWindowStyleMask` hook; a Metal `(GLFW_NO_API)` backend drops `UIWindowStyleRetained`, falling back to volatile backing store
* only share a GL context with the offscreen window when it actually has one, fixing `glfwCreateWindow` failing with "The specified window has no context"
* OS windows can supply their own graphics context class; no-backend windows get `CGNullContext` instead of a known-empty GPU context
* ``_doneInvocationQueues`` is now idempotent, guarding against double teardown; window shutdown uses it instead of `terminateAllInvocationQueues`
* retired the outdated ``ui_window_pointer_fifo_read_barrier`` alias in favor of ``_mulle__pointerfifo128_read``


### 0.0.1

Various small improvements
