<!-- Keywords: patterns, framecallback, retained mode, graphics context, oneframe, event sync, invocation queue, framedelgate, screenshot, bitmap -->
# Patterns

## Draw straight into the window framebuffer

`demo/src/main-backend.inc` is the local baseline for "no views, just draw":

```objc
static UIWindowDisplayBits   display( UIPureWindow *window,
                                      id <UIGraphicsContext> context,
                                      struct CGFrameInfo *info,
                                      UIWindowDisplayBits bits)
{
   drawStuff( (CGContext *) context, CGFrameInfoGetContentRect( info));
   return( 1);
}

window = [UIPureWindow windowWithFrame:CGRectMake( 0.0, 0.0, 400.0, 400.0)
                       titleUTF8String:"Demo"
                             styleMask:UIWindowStyleMaskDefault | UIWindowStyleNoView];
[window setFrameCallback:display];
```

- Return non-zero while you still want animation or repeated frames.
- Comparison: this is closer to a GLFW draw callback than to UIKit/AppKit view rendering.

## Prebuild GPU-backed assets with a live render context

`demo/src/main-context-retained-keep.m` uses a real render context before the app loop starts:

```objc
[window activateRenderGraphicsContext];
context = (CGContext *) [window renderGraphicsContext];

image = [CGFramebuffer framebufferWithBitmapSize:CGPixelSizeMakeWithSize( size)
                                 backgroundColor:CGColorMakeWhite()
                                    drawFunction:drawGradientCircle
                                        userInfo:&circleOne
                                  nameUTF8String:"circle"
                                         context:context];

[window deactivateRenderGraphicsContextKeepState:0];
```

- Do this when your framebuffer resources depend on the concrete graphics backend.
- Deactivate before the retained render thread starts using that context.

## Layer custom hooks around the default frame pipeline

`test/20-window/window-rendering-test.m` shows the supported hook order:

```objc
[window setFrameCallback:customFrameCallback];
[window setWillRenderFrameCallback:customWillRenderCallback];
[window setDidRenderFrameCallback:customDidRenderCallback];
[window setDidSwapBuffersCallback:swapBuffersCallback];

[window renderAndSwapOneFrame];
```

- Use `willRenderFrameCallback` / `didRenderFrameCallback` when you want to keep the stock render path but bracket it.
- Use `frameCallback` when you want to replace view-based drawing for the frame.

## Drive a simple loop with OneFrame

For the conventional single-window loop from `src/UIPureWindow+OneFrame.h`:

```objc
while( [window processOneFrame])
   ;
```

- Prefer this for volatile or demo-style code.
- Use `renderAndSwapOneFrame` when you need one render tick without the full event step.

## Use UIApplication's explicit single-window lifecycle

The demo glue (`demo/src/main-backend.inc`, `demo/src/main-context-retained-keep.m`) initializes the application before creating the window and then runs that window explicitly:

```objc
window = [UIPureWindow windowWithFrame:...];
[window setFrameCallback:display];
[window setFrameRateHz:60.0];
return( [app runWindow:window]);
```

- This adds the window to the shared `UIApplication`, starts the event loop, and blocks until the window closes.
- It is the simplest entry point for a single-window retained-mode application.

## Refuse a close from the window delegate

A close is requested by the OS (close button, window menu, Alt+F4) or by
`-[UIPureWindow requestClose]`, and `UIApplication` polls `-shouldClose` every
frame. A delegate can turn that request down:

```objc
@interface Document : NSObject < UIWindowDelegate>
@end

- (BOOL) windowShouldClose:(id <UIWindow>) window
{
   return( [self isSaved]);
}

[window setDelegate:document];
```

- Returning `NO` takes the request back from the OS window (`-os_cancelClose`)
  and the window stays open and usable. The user has to ask again, so a
  delegate that puts up a "save first?" dialog does not put it up once a frame.
- The delegate is not retained and is messaged on the main thread.
- A window without a delegate, or with one that does not implement the message,
  closes when asked.
- Backends that cannot revoke a close request leave the flag standing; the
  message is then asked again on the next poll.
- raylib does not get this: there the window is an `RCoreOSWindow` (MulleRCore),
  which is its own `UIWindow`, implements `-shouldClose` itself, has no
  `UIWindowDelegate` and cannot clear raylib's close flag (raylib offers no API
  for it). Such a window ignores the delegate and always closes when the OS asks.
- `test/20-window/window-close-veto.m` pins the behaviour.

## Propagate OS-facing property changes before asserting on the OS window

`test/20-window/window-events-test.m` demonstrates the local sync point:

```objc
[window setDiscardEventsMask:testMask];
[window syncOSWindowPropertyChangesIfNeeded];

if( [osWindow discardEventsMask] == testMask)
   printf( "OK\n");
```

- Setting the thread-safe property alone is not the same as forcing the OS window to reflect it right now.
- Use this pattern in focused tests and low-level property plumbing.

## Keep background work owned by the window

`test/60-invocationqueue/queue.m` uses named queues stored on the window:

```objc
queue = [window invocationQueueForNameUTF8String:"whatevs"];
if( ! queue)
{
   queue = [MulleInvocationQueue invocationQueue];
   [window setInvocationQueue:queue
            forNameUTF8String:"whatevs"];
}
[queue addInvocation:invocation];
```

- Reuse the window's queue registry instead of hanging ad-hoc worker state elsewhere.
- Pair this with the timer APIs in `src/UIPureWindow+NSTimer.h` when work must wake the window thread.

## Observe frame lifecycle via delegate

The `UIWindowFrameDelegate` mixin in `src/UIPureWindow.h` provides four notification methods that bracket the frame pipeline:

```objc
@interface MyDelegate : NSObject <UIWindowFrameDelegate>
@end

@implementation MyDelegate

- (void) window:(id) window
 willBeginFrame:(struct CGFrameInfo *) info
graphicsContext:(id <UIGraphicsContext>) context
{
   // graphics context active, framebuffer not yet bound
}

- (void) window:(id) window
    didEndFrame:(struct CGFrameInfo *) info
graphicsContext:(id <UIGraphicsContext>) context
{
   // frame complete, before swap
}

- (void)  window:(id) window
   willDrawFrame:(struct CGFrameInfo *) info
 graphicsContext:(id <UIGraphicsContext>) context
{
   // about to draw
}

- (void)  window:(id) window
    didDrawFrame:(struct CGFrameInfo *) info
 graphicsContext:(id <UIGraphicsContext>) context
{
   // drawing done, still before swap
}

@end

[window setFrameDelegate:delegate];
```

- These fire on the render thread (in retained mode) alongside `willRenderFrameCallback`/`didRenderFrameCallback`.
- Use the delegate when you need frame observation without replacing the default frame callback.

## Capture the current framebuffer

`src/UIPureWindow+Frame.h` exposes three screenshot entry points:

```objc
struct CGBitmap  bitmap = [window screenshotBitmap];
id <UIPureWindowBitmapImage> image = [window screenshotBitmapImage];
BOOL ok = [window writeScreenshotToPNGUTF8String:"frame.png"];
```

- `screenshotBitmapImage` returns an object conforming to `UIPureWindowBitmapImage` which has `imageWithBitmap:freeWhenDone:` and `writeToPNGUTF8String:`.  
- Call from the main thread after the render thread has finished a frame.

## Fast-forward to a frame

Waiting is the problem, not drawing: 370 frames at 60 Hz is six seconds per
attempt. Let the window simulate that time instead of waiting for it.

```
UIPureWindowFastForwardFrames=370 UIPureWindowMaxRenderedFrames=1 $UI
```

- `UIPureWindowFastForwardFrames=N` runs N frames before the first presented one,
  inside `-applicationDidAddWindow:`, before a render thread exists.
- The clock step is `1 / frameRate`, captured before unsynced is forced. Keep the
  raw rate for restoring: `UIWindowFrameRateSynced` is -INFINITY, so restoring
  60.0 makes the window wait 60 seconds per frame.
- Skipped frames present nothing: no clear, swap, dump, statistics or frame
  counter, and no OS input polling. They are ordinary frames otherwise.
- `UIPureWindowDumpFrameAtFrame=N` or `=A-B` dumps presented frames (1-based)
  without needing `UIWindowDebuggingFlags`. It also accepts a comma-separated
  list mixing numbers and ranges, e.g. `=20,40,60,160`; invalid tokens are
  ignored with one log line.
- When `UIPureWindowDumpFrameAtFrame` is set it selects frames even if
  `UIWindowDebugDumpFrameToFile` (`0x08000000`) is also set. The flag means
  "dump every frame" only when no selector is present.
- `UIPureWindowExitAfterDump=YES` exits after the last selected dump frame has
  been written and swapped, so a plain `UIPureWindowDumpFrameAtFrame=20` env-only
  run stops on its own. Without it, an env-only selector run keeps going. The
  runner enables the exit flag by default whenever a dump selector is present;
  use `--no-exit-after-dump` to disable that default.
- `--mulleui-dump-frames 720..730` takes absolute frames instead: it skips to
  frame 720, dumps 720..730 and stops after them. A sparse list such as
  `--mulleui-dump-frames 20,40,60` forwards between entries by default: it
  fast-forwards to 20, dumps it, forwards to 40, dumps it, forwards to 60,
  dumps it, then stops. Pass `--no-forward` to render continuously from 20
  through 60 instead.
- `--mulleui-dump-frame` does not skip. It waits for the requested presented
  frame, and writes nothing if the run ends first. The runner stops after that
  frame by default; pass `--no-exit-after-dump` if you want to keep running.
- A selected dump range is written synchronously. Large ranges slow the loop and
  can be cut short by a replay `terminate` or `--timeout`; keep the range small.
- Fast-forward and `--mulleui-dump-frames` run before `UIEventPlayer` starts.
  Do not combine them with `--replay` until replay advances on simulated time;
  today the capture shows the wrong game state.
- `UIPureWindowFrameRate=unsynced|async|synced|<hz>` sets the starting rate.
- `[[UIApplication existingInstance] isTimeSimulated]` is YES during a skip.
  Audio stays silent and nothing may sleep on the wall clock.
- Dumping a frame needs `+bitmapImageClass` on the window class (`MulleUIGame`,
  `MulleUIWidget`). Without it the dump is skipped and a log line says so.
