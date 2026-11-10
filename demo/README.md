# demo

#### 🛸 demo demoes UIPureWindow

This is complicated! The demo compiles UIPureWindow files directly, so we
can not have MulleUIWindow or anything "on" top of UIPureWindow as a dependency
and need to setup everything manually and not with MulleUIOS!


## Cairo window bridge demo

`src/main-cairo-window-triangle.m` shows the smallest useful bridge between
Cairo and a `UIPureWindow`.

Cairo renders into a private `cairo_image_surface_t`. The image is converted to
RGBA, wrapped in a `CGImage`, and copied into the window framebuffer with
`-[UIGraphicsDrawing blitRect:image:scale:]`. The window itself still uses the
normal NanoVG/OpenGL graphics context; Cairo is only the content producer.

This is intentionally not the final Cairo backend. It is a blueprint for the
seam between a software Cairo canvas and a MulleUI window. Do **not** link
`MulleCGCairo`'s `CGContext(cairo)` category into a binary that also uses the
NanoVG/GL window context: the category overrides `CGContext`'s backend
initializer and the two backends would fight over the same `CGContext`.

The demo needs Cairo development headers (`libcairo2-dev`). The demo project
has a `cairo` system-library entry, so no extra setup is needed after that.

```sh
mulle-sde craft
mulle-sde run cairo-window-triangle
```

For automated verification, write one frame and exit:

```sh
mulle-sde run cairo-window-triangle -- --screenshot
# writes cairo-window-triangle.png in the current directory
```


## Cairo graphics-context demo

`src/main-cairo-graphics-context.m` goes one step further: Cairo becomes the
window's drawing backend. `CGCairoGraphicsContext` is a `CGContext` subclass
whose drawing function table is `CGCairoFunctionTable`, so normal MulleCG calls
such as `CGContextFill` are executed by Cairo. NanoVG is not used for drawing.

The context does not know about GLFW, X11 or Wayland. It produces an RGBA frame
and hands it to the OS window:

```objc
[OSWindow os_presentRGBABytes:rgba size:size];
```

For live GL windows the demo uses a tiny demo-local GL presenter: upload the
Cairo image to one texture, draw a fullscreen quad, and let the normal GLFW
swap present it. This avoids NanoVG and the Wayland `wl_shm` explicit-sync
problem. `GLFWOSWindow`'s software blit remains the fallback when no GL context
is available; in that case the next `-os_swapBuffers` is skipped so an
unrelated GL backbuffer cannot overwrite the Cairo frame.

This demo compiles MulleCGCairo's `CGFunctionTable+cairo.m` through the local
`src/CGFunctionTable+cairo-demo.m` wrapper, but deliberately does not compile
`CGContext(cairo)`. That keeps the Cairo category from fighting the NanoVG
category used by the other demos.

```sh
mulle-sde craft
mulle-sde run cairo-graphics-context
```

Automated verification (presentation is disabled while the screenshot is
rendered; this avoids depending on the compositor's `wl_shm`/explicit-sync
support):

```sh
mulle-sde run cairo-graphics-context -- --screenshot
# writes cairo-graphics-context.png in the current directory
```

The live GL path does not use `wl_shm`, so it avoids the compositor's
`Explicit Sync only supported on dmabuf buffers` complaint. The software
`os_presentRGBABytes:` path still exists as a fallback and for non-GL windows.


## mulle-sde

This is a [mulle-sde](//github.com/mulle-sde) project. mulle-sde combines
package management with cross-platform builds via **cmake**:

| Action  | Command                               | Description                         |
|---------|---------------------------------------|-------------------------------------|
| Build   | `mulle-sde craft [--release/--debug]` | Build into a local `kitchen` folder |
| Install | `mulle-sde install --prefix /usr/local https://github.com/<|GITHUB_USER|>/demo.git` | Like `make install`         |


### Manual Installation


Install the requirements:

| Requirements                                      | Description             |
|---------------------------------------------------|-------------------------|
| [some-requirement](//github.com/some/requirement) | Some requirement        |

Install into `/usr/local`:


``` sh
cmake -B build \
      -DCMAKE_INSTALL_PREFIX=/usr/local \
      -DCMAKE_PREFIX_PATH=/usr/local \
      -DCMAKE_BUILD_TYPE=Release &&
cmake --build build --config Release &&
cmake --install build --config Release
```
