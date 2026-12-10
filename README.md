# MulleUIPureWindow

#### Part of [MulleUI](https://github.com/MulleUI) — UIKit-shaped modular GUI libraries for mulle-objc.

The MulleUIPureWindow is a window with a framebuffer and a drawing context. The drawing context is
abstract, though it is usually a `CGContext` from [MulleGraphics](//github.com/MulleUI/MulleGraphics),
which provides `nanovg` and `OpenGL`.

MulleUIPureWindow provides the "retained" window mode, that is based on an invisible window
being used to construct the framebuffer in a separate thread, which is then displayed in the
visible window on the main thread.

MulleUIPureWindow handles events. It knows about UIResponder and will forward events along
the responder chain.

MulleUIPureWindow is also notable, for what it does not do. It does not have a UIView hierarchy. In fact
it does not know about UIViews at all. It has no layout system and it has no animation system. It
has no support for UITrackingAreas.

There is no actual "drawing" code in MulleUIPureWindow. Use "MulleGraphics" for
drawing.

<img src="mulle-tiny-logo-255x256.png" width="64" height="64">



| Release Version                                       | Release Notes  | AI Documentation
|-------------------------------------------------------|----------------|---------------
| ![Mulle kybernetiK tag](https://img.shields.io/github/tag/MulleUI/MulleUIPureWindow.svg) [![Build Status](https://github.com/MulleUI/MulleUIPureWindow/workflows/CI/badge.svg)](//github.com/MulleUI/MulleUIPureWindow/actions) | [RELEASENOTES](RELEASENOTES.md) | [DeepWiki for MulleUIPureWindow](https://deepwiki.com/MulleUI/MulleUIPureWindow)




## Documentation & Guides

* [API Summary](asset/dox/api/toc)
* [Coder Guide](asset/howto/coder/mulle-ui-pure-window)
* [Debugger Guide](asset/howto/debugger/mulle-ui-pure-window)
* [Verifier Guide](asset/howto/verifier/mulle-ui-pure-window)



## MulleUIPureWindow: The Crystalline Canvas of Your Digital Domain

Welcome, intrepid code explorers, to the magnificent realm of MulleUIPureWindow - the jewel in the crown of the MulleUICore collection! This library stands as a testament to elegant window management, providing developers with the most pristine and unadulterated window abstraction layer one could possibly imagine.

### A Windowed Wonderland

MulleUIPureWindow dances gracefully at the intersection of simplicity and power, offering a "pure" approach to window management that remains blissfully unencumbered by the chaotic whims of platform-specific peculiarities. Like a master glassblower crafting the perfect pane, this library shapes your application's viewport with precision and artistry.

Within its meticulously crafted codebase, you'll discover a treasure trove of window manipulation capabilities - from the humble act of creation to the grand gesture of resizing, all executed with the refined elegance of a digital ballet.

### Pure as Mountain Spring Water
The "Pure" in MulleUIPureWindow isn't mere marketing fluff - it's a philosophical commitment! This library steadfastly adheres to functional purity principles where possible, minimizing side effects and maximizing predictability. Your windows won't mysteriously change state when you're not looking; they'll behave with the mathematical certainty of well-defined functions.

### Features That Flutter the Heart

* Crystalline Abstraction Layer - Separating your application logic from the gritty details of window management
* Pixel-Perfect Positioning - Because a window misplaced is an opportunity missed
* Responsive Resizing Routines - Adapting to user needs faster than a chameleon on a disco floor
* Event Handling Extraordinaire - Capturing user interactions with the enthusiastic precision of a butterfly collector
* Cross-Platform Compatibility - Because your windows should feel at home on any operating system they visit

MulleUIPureWindow isn't just a library; it's an experience - a journey through the looking glass into a world where windows aren't just rectangular spaces on a screen, but portals to possibility. Whether you're crafting a humble utility or an expansive digital ecosystem, this library stands ready to frame your vision with unparalleled clarity and style.

So go forth, brave developer! Let MulleUIPureWindow be the canvas upon which you paint your digital masterpiece!brave developer! Let MulleUIPureWindow be the canvas upon which you paint your digital masterpiece!
### You are here

![Overview](overview.dot.svg)





## Add





### Add MulleUIPureWindow as a cmake subproject

In your code include its header:

``` c
#include <MulleUIPureWindow/MulleUIPureWindow.h>
```

Add MulleUIPureWindow and its dependencies to your `CMakeLists.txt` with
[FetchContent](https://cmake.org/cmake/help/latest/module/FetchContent.html):

``` cmake
include( FetchContent)

include_directories( SYSTEM "${CMAKE_BINARY_DIR}/include")

set( STDTHREADS_TAG "master" CACHE STRING "branch or tag to fetch stdthreads from")

FetchContent_Declare( STDTHREADS
   GIT_REPOSITORY 
   GIT_TAG        "${STDTHREADS_TAG}")
FetchContent_MakeAvailable( STDTHREADS)

set( PTHREAD_TAG "master" CACHE STRING "branch or tag to fetch pthread from")

FetchContent_Declare( PTHREAD
   GIT_REPOSITORY 
   GIT_TAG        "${PTHREAD_TAG}")
FetchContent_MakeAvailable( PTHREAD)

set( MULLE__CORE_TAG "master" CACHE STRING "branch or tag to fetch mulle-core from")

FetchContent_Declare( MULLE__CORE
   GIT_REPOSITORY https://github.com/mulle-core/mulle-core.git
   GIT_TAG        "${MULLE__CORE_TAG}")
FetchContent_MakeAvailable( MULLE__CORE)

set( MULLE__CORE__ALL__LOAD_TAG "master" CACHE STRING "branch or tag to fetch mulle-core-all-load from")

FetchContent_Declare( MULLE__CORE__ALL__LOAD
   GIT_REPOSITORY https://github.com/mulle-core/mulle-core-all-load.git
   GIT_TAG        "${MULLE__CORE__ALL__LOAD_TAG}")
FetchContent_MakeAvailable( MULLE__CORE__ALL__LOAD)

set( MULLE__OBJC__RUNTIME_TAG "master" CACHE STRING "branch or tag to fetch mulle-objc-runtime from")

FetchContent_Declare( MULLE__OBJC__RUNTIME
   GIT_REPOSITORY https://github.com/mulle-objc/mulle-objc-runtime.git
   GIT_TAG        "${MULLE__OBJC__RUNTIME_TAG}")
FetchContent_MakeAvailable( MULLE__OBJC__RUNTIME)

set( MULLE__OBJC__DEBUG_TAG "master" CACHE STRING "branch or tag to fetch mulle-objc-debug from")

FetchContent_Declare( MULLE__OBJC__DEBUG
   GIT_REPOSITORY https://github.com/mulle-objc/mulle-objc-debug.git
   GIT_TAG        "${MULLE__OBJC__DEBUG_TAG}")
FetchContent_MakeAvailable( MULLE__OBJC__DEBUG)

set( MULLE__OBJC__CC_TAG "master" CACHE STRING "branch or tag to fetch mulle-objc-cc from")

FetchContent_Declare( MULLE__OBJC__CC
   GIT_REPOSITORY https://github.com/mulle-cc/mulle-objc-cc.git
   GIT_TAG        "${MULLE__OBJC__CC_TAG}")
FetchContent_MakeAvailable( MULLE__OBJC__CC)

set( MULLEOBJC_TAG "master" CACHE STRING "branch or tag to fetch MulleObjC from")

FetchContent_Declare( MULLEOBJC
   GIT_REPOSITORY https://github.com/mulle-objc/MulleObjC.git
   GIT_TAG        "${MULLEOBJC_TAG}")
FetchContent_MakeAvailable( MULLEOBJC)

set( MULLEOBJCTIMEFOUNDATION_TAG "master" CACHE STRING "branch or tag to fetch MulleObjCTimeFoundation from")

FetchContent_Declare( MULLEOBJCTIMEFOUNDATION
   GIT_REPOSITORY https://github.com/MulleFoundation/MulleObjCTimeFoundation.git
   GIT_TAG        "${MULLEOBJCTIMEFOUNDATION_TAG}")
FetchContent_MakeAvailable( MULLEOBJCTIMEFOUNDATION)

set( ZLIB_TAG "master" CACHE STRING "branch or tag to fetch zlib from")

FetchContent_Declare( ZLIB
   GIT_REPOSITORY https://github.com/madler/zlib.git
   GIT_TAG        "${ZLIB_TAG}")
FetchContent_MakeAvailable( ZLIB)

set( MULLE__GFX_TAG "master" CACHE STRING "branch or tag to fetch mulle-gfx from")

FetchContent_Declare( MULLE__GFX
   GIT_REPOSITORY https://github.com/mulle-gfx/mulle-gfx.git
   GIT_TAG        "${MULLE__GFX_TAG}")
FetchContent_MakeAvailable( MULLE__GFX)

set( MULLEUIBASE_TAG "master" CACHE STRING "branch or tag to fetch MulleUIBase from")

FetchContent_Declare( MULLEUIBASE
   GIT_REPOSITORY https://github.com/MulleUI/MulleUIBase.git
   GIT_TAG        "${MULLEUIBASE_TAG}")
FetchContent_MakeAvailable( MULLEUIBASE)

set( MULLEUIAPPLICATION_TAG "master" CACHE STRING "branch or tag to fetch MulleUIApplication from")

FetchContent_Declare( MULLEUIAPPLICATION
   GIT_REPOSITORY https://github.com/MulleUI/MulleUIApplication.git
   GIT_TAG        "${MULLEUIAPPLICATION_TAG}")
FetchContent_MakeAvailable( MULLEUIAPPLICATION)

set( MULLETHREAD_TAG "master" CACHE STRING "branch or tag to fetch MulleThread from")

FetchContent_Declare( MULLETHREAD
   GIT_REPOSITORY https://github.com/MulleFoundation/MulleThread.git
   GIT_TAG        "${MULLETHREAD_TAG}")
FetchContent_MakeAvailable( MULLETHREAD)

set( MULLEINVOCATIONQUEUE_TAG "master" CACHE STRING "branch or tag to fetch MulleInvocationQueue from")

FetchContent_Declare( MULLEINVOCATIONQUEUE
   GIT_REPOSITORY https://github.com/MulleFoundation/MulleInvocationQueue.git
   GIT_TAG        "${MULLEINVOCATIONQUEUE_TAG}")
FetchContent_MakeAvailable( MULLEINVOCATIONQUEUE)

set( MULLE__OBJC__TOOLS_TAG "master" CACHE STRING "branch or tag to fetch mulle-objc-tools from")

FetchContent_Declare( MULLE__OBJC__TOOLS
   GIT_REPOSITORY https://github.com/mulle-objc/mulle-objc-tools.git
   GIT_TAG        "${MULLE__OBJC__TOOLS_TAG}")
FetchContent_MakeAvailable( MULLE__OBJC__TOOLS)

set( MULLEUIPUREWINDOW_TAG "master" CACHE STRING "branch or tag to fetch MulleUIPureWindow from")

FetchContent_Declare( MULLEUIPUREWINDOW
   GIT_REPOSITORY https://github.com/MulleUI/MulleUIPureWindow.git
   GIT_TAG        "${MULLEUIPUREWINDOW_TAG}")
FetchContent_MakeAvailable( MULLEUIPUREWINDOW)

target_link_libraries( ${PROJECT_NAME} PUBLIC MulleUIPureWindow)
```

Or add to your mulle-sde project with:

``` sh
mulle-sde add github:MulleUI/MulleUIPureWindow
```

## Install

Use [mulle-sde](https://mulle-sde.github.io/) to build and install MulleUIPureWindow and all dependencies:

``` sh
mulle-sde install --prefix /usr/local \
   https://github.com/MulleUI/MulleUIPureWindow/archive/latest.tar.gz
```

### Manual Installation

Install the requirements:

| Requirements                                 | Description
|----------------------------------------------|-----------------------
| [MulleUIApplication](https://github.com/MulleUI/MulleUIApplication)             | Part of [MulleUI](https://github.com/MulleUI) — UIKit-shaped modular GUI libraries for mulle-objc.
| [MulleInvocationQueue](https://github.com/MulleFoundation/MulleInvocationQueue)             | 🚶🚶🚶 MulleInvocationQueue runs methods in a separate thread
| [mulle-objc-tools](https://github.com/mulle-objc/mulle-objc-tools)             | 📒 Lists mulle-objc runtime information contained in executables.

Download the latest [tar](https://github.com/MulleUI/MulleUIPureWindow/archive/refs/tags/latest.tar.gz) or [zip](https://github.com/MulleUI/MulleUIPureWindow/archive/refs/tags/latest.zip) archive and unpack it.

Install **MulleUIPureWindow** into `/usr/local` with [cmake](https://cmake.org):

``` sh
PREFIX_DIR="/usr/local"
cmake -B build                               \
      -DMULLE_SDK_PATH="${PREFIX_DIR}"       \
      -DCMAKE_INSTALL_PREFIX="${PREFIX_DIR}" \
      -DCMAKE_PREFIX_PATH="${PREFIX_DIR}"    \
      -DCMAKE_BUILD_TYPE=Release &&
cmake --build build --config Release &&
cmake --install build --config Release
```


## Author

[Nat!](https://mulle-kybernetik.com/weblog) for Mulle kybernetiK  



