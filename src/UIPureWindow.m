//
//  UIPureWindow.m
//  MulleUIPureWindow
//
//  Copyright (c) 2025 Nat! - Mulle kybernetiK.
//  All rights reserved.
//
//
//  Redistribution and use in source and binary forms, with or without
//  modification, are permitted provided that the following conditions are met:
//
//  Redistributions of source code must retain the above copyright notice, this
//  list of conditions and the following disclaimer.
//
//  Redistributions in binary form must reproduce the above copyright notice,
//  this list of conditions and the following disclaimer in the documentation
//  and/or other materials provided with the distribution.
//
//  Neither the name of Mulle kybernetiK nor the names of its contributors
//  may be used to endorse or promote products derived from this software
//  without specific prior written permission.
//
//  THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS"
//  AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE
//  IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE
//  ARE DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT HOLDER OR CONTRIBUTORS BE
//  LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR
//  CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF
//  SUBSTITUTE GOODS OR SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS
//  INTERRUPTION) HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN
//  CONTRACT, STRICT LIABILITY, OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE)
//  ARISING IN ANY WAY OUT OF THE USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE
//  POSSIBILITY OF SUCH DAMAGE.
//
#define _GNU_SOURCE

#include <ctype.h>

#import "UIPureWindow.h"

#import "UIPureWindow+DebugPrivate.h"
#import "UIPureWindow+FrameInfo.h"
#import "UIPureWindow+InvocationQueue.h"
#import "UIPureWindow+OneFrame.h"
#import "UIPureWindow+Render.h"
#import "UIPureWindow+Thread.h"
#import "UIPureWindow+NSTimer.h"
#import "UIPureWindow+UIEvent.h"
#import "UIPureWindow+UIGraphicsContext.h"
#import "UIPureWindow+UIWindow.h"

#import "import-private.h"


//#define RENDER_DEBUG
//#define FLAG_DEBUG


@interface UIPureWindow ( SetFrame)

- (void) _setFrame:(CGRect) frame;

@end


@implementation  UIWindowFrameDelegate

- (void) window:(UIPureWindow *) window
 willBeginFrame:(struct CGFrameInfo *) info
graphicsContext:(id <UIGraphicsContext>) context
{
   MULLE_C_UNUSED( window);
   MULLE_C_UNUSED( info);
   MULLE_C_UNUSED( context);
}

- (void) window:(UIPureWindow *) window
    didEndFrame:(struct CGFrameInfo *) info
graphicsContext:(id <UIGraphicsContext>) context
{
   MULLE_C_UNUSED( window);
   MULLE_C_UNUSED( info);
   MULLE_C_UNUSED( context);
}

- (void)  window:(UIPureWindow *) window
   willDrawFrame:(struct CGFrameInfo *) info
 graphicsContext:(id <UIGraphicsContext>) context
{
   MULLE_C_UNUSED( window);
   MULLE_C_UNUSED( info);
   MULLE_C_UNUSED( context);
}

- (void)  window:(UIPureWindow *) window
    didDrawFrame:(struct CGFrameInfo *) info
 graphicsContext:(id <UIGraphicsContext>) context
{
   MULLE_C_UNUSED( window);
   MULLE_C_UNUSED( info);
   MULLE_C_UNUSED( context);
}

@end


#define MulleObjCNSLockProtectedAssignReadAccessor( ivar, lockIvar, rval) \
   ( [lockIvar lock], rval = ivar, [lockIvar unlock], rval)

#define MulleObjCNSLockProtectedAssignWriteAccessor( ivar, lockIvar, value) \
   ( [lockIvar lock], ivar = (value), [lockIvar unlock], ivar)


static void   *MulleObjCAtomicPointerReadClearIfSet( mulle_atomic_pointer_t *pointer)
{
   void   *value;

   do
   {
      value = _mulle_atomic_pointer_read( pointer);
      if( ! value)
         break;
   }
   while( ! _mulle_atomic_pointer_cas( pointer, (void *) 0, (void *) value));

   return( value);
}


static void   MulleObjCAtomicPointerSetBit( mulle_atomic_pointer_t *pointer, uintptr_t bit)
{
   uintptr_t   old;
   uintptr_t   value;

   assert( mulle_c_popcount( bit) == 1);

   do
   {
      old   = (uintptr_t) _mulle_atomic_pointer_read( pointer);
      value = old | bit;
      if( value == old)
         break;
   }
   while( ! _mulle_atomic_pointer_cas( pointer, (void *) value, (void *) old));
}


#if 0
static void   MulleObjCAtomicPointerClearBit( mulle_atomic_pointer_t *pointer, uintptr_t bit)
{
   uintptr_t   old;
   uintptr_t   value;

   do
   {
      old   = (uintptr_t) _mulle_atomic_pointer_read( pointer);
      value = old & ~bit;
      if( value == old)
         break;
   }
   while( ! _mulle_atomic_pointer_cas( pointer, (void *) value, (void *) old));
}
#endif


@implementation NSObject ( UIPureWindow)

- (BOOL) __isUIPureWindow   MULLE_OBJC_THREADSAFE_METHOD
{
   return( NO);
}

@end


@implementation UIPureWindow

MULLE_OBJC_DEPENDS_ON_CLASS( UIApplication);


static struct
{
   NSUInteger   _debuggingFlags;
} ClassStatic;


+ (void) initialize
{
   char   *s;

   // don't rerun for subclass
   if( MulleObjCClassGetID( self) != @selector( UIPureWindow))
      return;

   s = getenv( MULLE_C_STRINGIFY( UIWindow) "DebuggingFlags");
   if( ! s)
      s = getenv( "UIDebuggingFlags");
   if( s)
      ClassStatic._debuggingFlags = strtol( s, NULL, 0);
}


+ (void) deinitialize
{
}


+ (void) setDebuggingFlags:(NSUInteger) flag    MULLE_OBJC_THREADSAFE_METHOD
{
   ClassStatic._debuggingFlags = flag;
}


+ (instancetype) windowWithFrame:(CGRect) frame;
{
   UIPureWindow *obj;

   obj = [self alloc];
   obj = [obj initWithFrame:frame];
   obj = [obj autorelease];
   return(obj);
}


+ (instancetype) windowWithFrame:(CGRect) frame
                 titleUTF8String:(char *) title
{
   return( [self windowWithFrame:frame
                 titleUTF8String:title
                       styleMask:UIWindowStyleMaskDefault]);
}


+ (instancetype) windowWithFrame:(CGRect) frame
                 titleUTF8String:(char *) title
                       styleMask:(NSUInteger) styleMask
{
   UIPureWindow *obj;

   obj = [self alloc];
   obj = [obj initWithFrame:frame
              titleUTF8String:title
                    styleMask:styleMask];
   obj = [obj autorelease];
   return(obj);
}


+ (Class) osWindowClass
{
   MULLE_OBJC_METHOD_REQUIRES_OVERRIDE( " to provide a OS window");
}


+ (Class) osGraphicsContextClass
{
   MULLE_OBJC_METHOD_REQUIRES_OVERRIDE( " to provide a OS graphics context");
}


void   UIWindowDisplayFrameStatisticsUpdate( struct UIWindowFrameStatistics *stats,
                                             mulle_absolutetime_t begin,
                                             mulle_absolutetime_t end)
{
   NSUInteger             i;
   mulle_relativetime_t   diff;

   if( ! stats)
      return;

   diff = end - begin;

   stats->lastEndTimestamp   = end;
   stats->lastBeginTimestamp = begin;

   // time spent for display last time
   stats->elapsedHistory[ stats->elapsedHistoryIndex] = diff;
   stats->elapsedHistoryIndex++;
   stats->elapsedHistoryIndex  &= (UIWINDOW_S_ELAPSED_HISTORY - 1);

   stats->avgElapsedHistory     = 0.0;
   for( i = 0; i < UIWINDOW_S_ELAPSED_HISTORY; i++)
      stats->avgElapsedHistory += stats->elapsedHistory[ i];
   stats->avgElapsedHistory    /= UIWINDOW_S_ELAPSED_HISTORY;
}



//
// Parse UIPureWindowDumpFrameAtFrame into set.
//
// Accepts single numbers ("12"), ranges ("12-30", "12..30") and
// comma-separated lists mixing both ("20,40,60,160", "20..40,100,160").
// Numbers are 1-based presented frames. Invalid or empty tokens are ignored
// and reported once. Returns the number of bad tokens.
//
static unsigned int   parse_dump_frames( struct mulle__rangeset *set,
                                         char *s,
                                         struct mulle_allocator *allocator)
{
   char           *end;
   char           *p;
   char           *token;
   char           *token_end;
   char           *scan;
   uintptr_t      from;
   uintptr_t      to;
   unsigned int   n_bad;

   n_bad = 0;
   token = s;
   while( token && *token)
   {
      // isolate one comma-separated token [p, token_end)
      scan = strchr( token, ',');
      token_end = scan ? scan : &token[ strlen( token)];

      p = token;
      while( p < token_end && isspace( (unsigned char) *p))
         p++;
      while( token_end > p && isspace( (unsigned char) token_end[ -1]))
         token_end--;

      token = scan ? scan + 1 : NULL;

      if( p == token_end)
      {
         n_bad++;
         continue;
      }

      from = (uintptr_t) strtoul( p, &end, 10);
      if( end == p)
      {
         n_bad++;   // no leading number
         continue;
      }

      to = from;
      if( end < token_end && ( *end == '.' || *end == '-'))
      {
         char   *range_start;

         // accept "." ".." "-" before the range end
         range_start = end;
         while( range_start < token_end && *range_start == '.')
            range_start++;
         if( range_start < token_end && *range_start == '-')
            range_start++;
         if( range_start < token_end)
         {
            to  = (uintptr_t) strtoul( range_start, &end, 10);
            if( end == range_start)
            {
               n_bad++;   // separator without a number
               continue;
            }
         }
      }

      while( end < token_end && isspace( (unsigned char) *end))
         end++;

      if( end != token_end)
      {
         n_bad++;      // trailing junk
         continue;
      }
      if( from == 0 || to == 0 || to < from)
      {
         n_bad++;      // invalid range
         continue;
      }
      _mulle__rangeset_insert( set,
                               mulle_range_make_locations( from, to),
                               allocator);
   }
   return( n_bad);
}



- (void) _init
{
   _asyncAnimationRate      = 1.0 / 60.0;
   _oldSwapInterval         = NSIntegerMax;
   _refreshContentMode      = CGContentModeTopLeft;

   _willRenderFrameCallback = UIPureWindowDefaultWillRenderFrameCallback;
   _rawFrameCallback        = UIPureWindowDefaultRawFrameCallback;
   _didRenderFrameCallback  = UIPureWindowDefaultDidRenderFrameCallback;

#ifdef UIWINDOW_DEBUGGING_FLAGS
   _debuggingFlags = UIWINDOW_DEBUGGING_FLAGS;
#else
   _debuggingFlags = ClassStatic._debuggingFlags;
#endif
}


- (instancetype) _initWithFrame:(CGRect) frame
{
   UIWindowDisplayBits   displayBits;
   char                  *s;

   self = [super init];
   if( ! self)
      return( self);

   [self _init];

   // this is done by startThread
   // _windowPropertyLock = [NSLock new];
   _frame              = frame;
   // not framebuffer size, the bounds need to stay in "user" render coordinates
   _bounds.size        = frame.size;

   //
   // Every window needs a defined background to clear to. Leaving it zero
   // makes the clear color transparent black, so every pixel the content does
   // not paint stays transparent. X11 and macOS use an opaque visual/window
   // and drop the alpha channel, so they show those pixels as black anyway.
   // Wayland hands the ARGB buffer to the compositor, which may blend it and
   // let the desktop show through. Clearing to opaque black keeps the RGB
   // that X11 and macOS already display, but makes the alpha channel match it.
   // A window that was explicitly created with a transparent framebuffer
   // keeps the transparent clear on purpose.
   //
   _backgroundHexColor = (CGHexColor) ((_styleMask & UIWindowStyleTransparent)
                                       ? CGHexColorTransparent
                                       : CGHexColorBlack);

   if( _debuggingFlags)
      MulleUILog( "_initWithFrame");

   assert( frame.size.height == _frame.size.height);
   assert( frame.size.width == _frame.size.width);

   // initialize various plane for the future, currently only
   // _contentPlane can be used

   // initially dirty with renderer 1, renderer go!
   _mulle_atomic_pointer_nonatomic_write( &_needsRefresh, (void *) 1);

   // don't use ~0 it traces ugly
   // we could probably use UIWindowDisplayBitsInititalState here
   displayBits = UIWindowDisplayNeedsDisplay;
   _mulle_atomic_pointer_nonatomic_write( &_needsDisplay, (void *) displayBits);


// preset with some useable values
   UIWindowDisplayFrameStatisticsInit( &_windowThreadStatistics);
   UIWindowDisplayFrameStatisticsInit( &_mainThreadStatistics);

   ui_window_pointer_fifo_init( &_eventQueue);
   ui_window_pointer_fifo_init( &_timerQueue);

   _mulle__rangeset_init( &_dumpFrames, 0, &mulle_default_allocator);

   [self _initInvocationQueues];
   [self _initResourceStorage:&_resourceStorage];

   s = getenv( "UIPureWindowMaxRenderedFrames");
   if( s)
      _maxRenderedFrames = atol( s);

   s = getenv( "UIPureWindowFastForwardFrames");
   if( s)
      _fastForwardFrames = atol( s);

   s = getenv( "UIPureWindowDumpFrameAtFrame");
   if( s)
   {
      unsigned int   n_bad;

      // "12", "12-30", "12..30", "20,40,60,160" of presented frames
      n_bad = parse_dump_frames( &_dumpFrames, s, &mulle_default_allocator);
      if( n_bad)
         MulleUILog( "UIPureWindowDumpFrameAtFrame=%s: ignored %u invalid token(s)",
                     s, n_bad);
      if( _mulle__rangeset_get_rangecount( &_dumpFrames) != 0 &&
          (_debuggingFlags & UIWindowDebugDumpFrameToFile))
         MulleUILog( "UIPureWindowDumpFrameAtFrame selects frames; "
                     "UIWindowDebugDumpFrameToFile (dump every frame) is ignored");
   }

   s = getenv( "UIPureWindowExitAfterDump");
   if( s && *s)
      _exitAfterDump = ! ( ! strcmp( s, "NO") || ! strcmp( s, "no") ||
                           ! strcmp( s, "0")  || ! strcmp( s, "off"));

   //
   // Exit after the last selected dump frame, unless a lower
   // UIPureWindowMaxRenderedFrames was requested explicitly.
   //
   if( _exitAfterDump && _mulle__rangeset_get_rangecount( &_dumpFrames) != 0)
   {
      NSUInteger   last;

      last = (NSUInteger) _mulle__rangeset_get_last( &_dumpFrames);
      if( ! _maxRenderedFrames || last < _maxRenderedFrames)
         _maxRenderedFrames = last;
   }

   s = getenv( "UIPureWindowFrameRate");
   if( s)
   {
      if( ! strcmp( s, "unsynced"))
         [self setFrameRate:UIWindowFrameRateUnsynced];
      else if( ! strcmp( s, "async"))
         [self setFrameRate:UIWindowFrameRateAsync];
      else if( ! strcmp( s, "synced"))
         [self setFrameRate:UIWindowFrameRateSynced];
      else
         [self setFrameRate:atof( s)];
   }

   s = getenv( "UIPureWindowStartTraceAtFrame");
   if( s)
   {
      if( ! strcmp( s, "off") || ! strcmp( s, "no") || ! strcmp( s, "none") ||
          atol( s) < 0)
         _startTraceFrames = (NSUInteger) -1L;
      else
      {
         _startTraceFrames   = atol( s);
         _maxRenderedFrames += _startTraceFrames;
      }
   }
   else
      _startTraceFrames = (NSUInteger) -1L;

   return( self);
}


- (instancetype) initWithOSWindow:(id <UIOSWindow>) osWindow
                offscreenOSWindow:(id <UIOSWindow>) osOffscreenWindow
{
//CGFloat    primaryMonitorPPI;
   struct CGFrameInfo   info;

   if( ! osWindow)
   {
      [self release];
      return( nil);
   }

//   primaryMonitorPPI = [osWindow os_primaryMonitorPPI];
//   if( primaryMonitorPPI == 0.0)
//   {
//      // no monitor connected, so lets just bail ? Why though ?
//      [self release];
//      return( nil);
//   }

   _OSWindow = [osWindow retain];
   [_OSWindow setParentWindow:self];

   if( osOffscreenWindow)
   {
      _offscreenOSWindow = [osOffscreenWindow retain];
      [_offscreenOSWindow setParentWindow:self];
   }

   // setup initial values while still single threaded
   [self getFrameInfo:&info];
   // _currentWindowInfo  = info.window;
   _previousWindowInfo = info.window;

   self = [self _initWithFrame:[osWindow os_windowFrame]];

   if( self)
   {
      // don't initialize offscreen window for events
      [_OSWindow os_pollInputState:&_polledInputState];
      [_OSWindow os_initEvents];
      [_OSWindow setWindowEventsReceiver:self];
      [_OSWindow setEventsReceiver:self];
   }

   return( self);
}


//
// When we create a window on Linux, the first one usually stays where
// it's at, and doesn't get a refresh or move notice. But a window manager
// may reposition the subsequent window (or even the first), so we get
// a move and refresh event. The refresh event will hit after the first
// render forcing a second render sort of immediately, as the eventloop is
// positioned behind the renderloop.
//
- (instancetype) initWithFrame:(CGRect) frame
               titleUTF8String:(char *) title
                     styleMask:(NSUInteger) styleMask
{
   id <UIOSWindow>   osWindow;
   id <UIOSWindow>   offscreenWindow;
   UIOSWindowGraphicsHints hints;
   Class             osWindowClass;
   Class             ClassStatic;
   Class             contextClass;

   assert( [NSThread mulleIsMainThread]);

   ClassStatic          = [self class];
   hints         = [ClassStatic osGraphicsHints];
   contextClass  = [ClassStatic osGraphicsContextClass];

   if( styleMask & UIWindowStyleNoDrawing)
      osWindowClass = [UINullOSWindow class];
   else
      osWindowClass = [ClassStatic osWindowClass];

   // TTY windows w/o graphicsContext stay at 0
   if( ! styleMask && contextClass)
      styleMask = UIWindowStyleMaskDefault|UIWindowStyleResizable;

   //
   // Resolve the requested styleMask against what the OS window backend can
   // actually honor for the chosen graphics API (see the contract on
   // -[UIOSWindow effectiveWindowStyleMask:graphicsHints:]). This is where a
   // Metal (GLFW_NO_API) backend drops UIWindowStyleRetained: Metal has no GL
   // context sharing, so the retained (offscreen->screen blit) backing store
   // cannot work, and we must fall back to volatile (direct-to-window). The
   // returned mask is BINDING for everything below — notably the
   // UIWindowStyleRetained test that selects the offscreen/threaded path.
   //
   styleMask = [osWindowClass effectiveWindowStyleMask:styleMask
                                         graphicsHints:hints];

   //
   // In volatile mode the window framebuffer is the render target. There is
   // no offscreen buffer to resolve MSAA from, and a multisampled default
   // framebuffer breaks glReadPixels. Honor the anti-alias intent with edge
   // AA instead, so readback keeps working. An explicit MSAA opt-in for
   // volatile mode needs a separate hint and is deferred.
   //
   if( ! (styleMask & (UIWindowStyleRetained|UIWindowStyleRetainedOnMainThread)))
   {
      if( styleMask & UIWindowStyleAntiAlias)
      {
         styleMask &= ~UIWindowStyleAntiAlias;
         styleMask |= UIWindowStyleForceEdgeAntiAlias;
      }
   }

   // if you want to create a "manual" offscreen window, this is not going
   // to be visible ever. It is kinda wasteful to have this anything else than
   // UIWindowStyleRenderNonRetainedOnly though or ?
   if( styleMask & UIWindowStyleOffscreen)
      styleMask |= UIWindowStyleHidden;

   offscreenWindow = nil;

   // default for now
   _backingStore       = UIWindowBackingStoreVolatile;
   _offscreenStyleMask = styleMask;

   if( _debuggingFlags & UIWindowDebugTraceDrawCalls)
      _offscreenStyleMask |= UIWindowStyleTraceDrawCalls;

   if( styleMask & UIWindowStyleProfileQueue)
      _profileQueue = mulle_structqueue_create_default( sizeof( struct MulleWindowProfileEntry),
                                                        alignof( struct MulleWindowProfileEntry),
                                                        MulleObjCInstanceGetAllocator( self));
   //
   // if we want antialiasing (usually) and the graphics context doesn't
   // support it (GLES 2.0), then force edge anti alias, so that the windows
   // aren't configured for MSAA uselessly
   //
   if( styleMask & UIWindowStyleAntiAlias)
   {
      if( [contextClass supportsAntiAliasing] == NO)
      {
         _offscreenStyleMask &= ~UIWindowStyleAntiAlias;
         _offscreenStyleMask |= UIWindowStyleForceEdgeAntiAlias;
      }
   }

      // buffered with offscreen window is the default,
   if( styleMask & (UIWindowStyleRetained|UIWindowStyleRetainedOnMainThread))
   {
      assert( ! (styleMask & UIWindowStyleNoDrawing));
      //
      // Offscreen window can be minimally sized as we use two different
      // framebuffers. Why ? Because then we have it under control and get a
      // textureID.
      //
      _offscreenStyleMask &= ~(UIWindowStyleResizable);
      _offscreenStyleMask |= UIWindowStyleHidden|UIWindowStyleOffscreen|UIWindowStyleBare;
//      _offscreenStyleMask |= UIWindowStyleSingleBuffer; // save some memory from bogus buffer

// this ties in nicely with MulleGLFW/SDL code
#ifdef DEBUG
      mulle_fprintf( stderr, "OSwindow \"Offscreen\"\n");
#endif
      offscreenWindow = [[[osWindowClass alloc] initWithFrame:CGRectMake( 0, 0, 32, 32)
                                              titleUTF8String:"OffScreen"
                                                    styleMask:_offscreenStyleMask
                                                graphicsHints:hints
                                                sharingWindow:nil] autorelease];
      if( ! offscreenWindow)
      {
         [self release];
         return( nil);
      }

      //
      // MEMO: if we have a retained scenario, does it make sense to run the
      //       foreground window double buffered ?
      //
      _backingStore = (styleMask & UIWindowStyleRetainedOnMainThread)
                        ? UIWindowBackingStoreRetainedOnMainThread
                        : UIWindowBackingStoreRetained;

      // reduce styleMask for main window
      // also remove UIWindowStyleAntiAlias

      // if the offscreenWindow uses MSAA4 the osWindow also needs to support
      // it, otherwise its still jaggy ?  maybe not looks

      if( [offscreenWindow isAntiAliasing] == NO)
         styleMask &= ~(UIWindowStyleAntiAlias|UIWindowStyleForceEdgeAntiAlias|UIWindowStyleClearType|UIWindowStyleStencilStrokes);
      else
         styleMask &= ~(UIWindowStyleAntiAlias|UIWindowStyleForceEdgeAntiAlias|UIWindowStyleStencilStrokes|UIWindowStyleClearType);
   }

   _styleMask = styleMask;
   //
   // keepOSGraphicsContextActive governs only the window/screen context,
   // which lives on the (shared) main thread. Keeping it active across swaps
   // is a worthwhile optimization when this is the only window on the main
   // thread, but is unsafe with multiple windows (another window's
   // activate/deactivate displaces our context between swaps -- see
   // WAYLAND-RETAINED-WINDOW-PAIR-AGONY.md).
   //
   // We default to the single-window optimization here. UIApplication
   // authoritatively (re)sets this via -applicationDidChangeWindowCount:
   // whenever windows are added or removed, so multi-window configurations
   // are handled automatically without the caller having to know about this.
   //
   _keepOSGraphicsContextActive = UIGraphicsContextAssociated|UIGraphicsContextActive;

   //
   // By default, create visible windows initially hidden so they only appear
   // after the first framebuffer swap, avoiding a black flash on startup.
   // UIWindowStyleNoDelayedShow opts out of this behavior.
   //
   {
      NSUInteger   osStyleMask;

      osStyleMask = styleMask;
      if( ! (styleMask & (UIWindowStyleHidden|UIWindowStyleNoDelayedShow)))
      {
         osStyleMask     |= UIWindowStyleHidden;
         _needsFirstShow  = YES;
      }

#ifdef DEBUG
      mulle_fprintf( stderr, "OSwindow \"%s\"\n", title);
#endif
      //
      // GLFW context sharing is an OpenGL/GLES concept. A Metal-backed
      // offscreen window is created GLFW_NO_API and has no GL context to
      // share; passing it as the sharing window makes glfwCreateWindow fail
      // with "The specified window has no context". Only share when the
      // offscreen window actually has a graphics context.
      //
      id   osSharingWindow;

      osSharingWindow = [offscreenWindow haveGraphicsContext] ? offscreenWindow : nil;
      osWindow = [[[osWindowClass alloc] initWithFrame:frame
                                       titleUTF8String:title
                                             styleMask:osStyleMask
                                         graphicsHints:hints
                                         sharingWindow:osSharingWindow] autorelease];
   }

   MulleObjCObjectSetDuplicatedUTF8String( self, &_titleUTF8String, title);

   self = [self initWithOSWindow:osWindow
               offscreenOSWindow:offscreenWindow];

   return( self);
}


- (instancetype) initWithFrame:(CGRect) frame
{
   return( [self initWithFrame:frame
               titleUTF8String:"Demo"
                     styleMask:UIWindowStyleMaskDefault]);
}


- (instancetype) init
{
   return( [self initWithFrame:CGRectZero]);
}


- (void) _finalizeGraphicsContexts
{
   UIWindowLog( "");

   if( _offscreenContext)
   {
      if( ! ([_offscreenContext state] & UIGraphicsContextActive))
      {
         // if still locked somehow (keep flag) fine
         [self activateGraphicsContext:_offscreenContext
                              OSWindow:_offscreenOSWindow];
      }

      // give that buffer back
      [_offscreenContext recycleAcquiredRenderedFramebuffer:_lastOffscreenFramebuffer];
      [_lastOffscreenFramebuffer autorelease];
      _lastOffscreenFramebuffer = nil;

      [_offscreenContext mullePerformFinalize];
      [_offscreenOSWindow os_deactivateGraphicsContext];
      [_offscreenContext autorelease];
      _offscreenContext = nil;
   }

   // this should never happen, how is a _lastOffscreenFramebuffer
   // generated if we dont't have an _offscreenContext
   assert( ! _lastOffscreenFramebuffer);

   if( _context)
   {
      if( ! ([_context state] & UIGraphicsContextActive))
      {
         // don't deadlock if still locked
         [self activateGraphicsContext:_context
                              OSWindow:_OSWindow];
      }
      [_context mullePerformFinalize];
      [_OSWindow os_deactivateGraphicsContext];
   }
   [_context autorelease];
   _context = nil;   
}


-(void) _finalizeOSWindows
{
   UIWindowLog( "");

   // TODO: delete window ?
   //       remove from screen ?
   [_offscreenOSWindow mullePerformFinalize];
   [_offscreenOSWindow autorelease];
   _offscreenOSWindow = nil;

   [_OSWindow setWindowEventsReceiver:nil];
   [_OSWindow setEventsReceiver:nil];
   [_OSWindow os_finalizeEvents];

   [_OSWindow mullePerformFinalize];
   [_OSWindow autorelease];
   _OSWindow = nil;   
}


- (void) finalize
{
   assert( [NSThread mulleIsMainThread]);

   // remove events from window thread and clear display flag
   // this is better than not doing it, but no guarantee that an event isn't
   // processed in the background
   UIWindowLog( "");

   // this must have died before hand...
   assert( ! _windowThread);

   [self discardPendingTimers];
   [self discardPendingEvents];
   [self _doneInvocationQueues];

   // unmount all subviews, the subviews -window method will now return nil
   // which allows them to finalize

   [self _finalizeGraphicsContexts];
   [self _finalizeOSWindows];

   _firstResponder = nil;
   
   [super finalize];
}


- (void) dealloc
{
   MulleObjCObjectSetDuplicatedUTF8String( self, &_titleUTF8String, NULL);

   UIWindowLog( "");

   [_reusableTrackingEvent release];

   // now done locally in _dealloc

   [self _doneResourceStorage:&_resourceStorage];
   [self _doneInvocationQueues];

   ui_window_pointer_fifo_done( &_timerQueue);
   ui_window_pointer_fifo_done( &_eventQueue);

   _mulle__rangeset_done( &_dumpFrames, &mulle_default_allocator);

   UIWindowDestroyProfileQueue( _profileQueue);
   [_windowPropertyLock release];

   // TODO: delete window ?
   [super dealloc];
}


//
// gain and relinquish are tailored to transfer between the UIWindow+Thread
// and the mainThread. Not for anything else (so far)
//
- (void) mulleGainAccessWithUniquingSet:(struct mulle_pointerset *) uniquing
{
   assert( mulle_pointerset_get( uniquing, self) == self);

   // add ivars to NOT transfer
   mulle_pointerset_insert( uniquing, _OSWindow);
   mulle_pointerset_insert( uniquing, _context);

   // more todo
   [super mulleGainAccessWithUniquingSet:uniquing];

   if( mulle_pointerset_insert( uniquing, _initialFirstResponder))
      [_initialFirstResponder mulleGainAccessWithUniquingSet:uniquing];
   if( mulle_pointerset_insert( uniquing, _firstResponder))
      [_firstResponder mulleGainAccessWithUniquingSet:uniquing];
   if( mulle_pointerset_insert( uniquing, _responder))
      [_responder mulleGainAccessWithUniquingSet:uniquing];
}


- (void) mulleRelinquishAccessWithUniquingSet:(struct mulle_pointerset *) uniquing
{
   assert( mulle_pointerset_get( uniquing, self) == self);

   // add ivars to NOT transfer
   mulle_pointerset_insert( uniquing, _OSWindow);
   mulle_pointerset_insert( uniquing, _context);

   if( mulle_pointerset_insert( uniquing, _responder))
      [_responder mulleRelinquishAccessWithUniquingSet:uniquing];
   if( mulle_pointerset_insert( uniquing, _firstResponder))
      [_firstResponder mulleRelinquishAccessWithUniquingSet:uniquing];
   if( mulle_pointerset_insert( uniquing, _initialFirstResponder))
      [_initialFirstResponder mulleRelinquishAccessWithUniquingSet:uniquing];

   [super mulleRelinquishAccessWithUniquingSet:uniquing];
}


- (BOOL) __isUIPureWindow
{
   return( YES);
}


- (struct MulleUIResourceStorage *) _resourceStorage  MULLE_OBJC_THREADSAFE_METHOD
{
   return( &_resourceStorage);
}


#pragma mark - Pasteboard

//
// The clipboard selectors are part of the UIWindow contract, but they are
// forwarded to the OS window. A backend without a system clipboard must
// degrade to "no clipboard" instead of aborting with an unknown method.
//
- (char *) pasteboardCString
{
   id   osWindow;

   osWindow = (id) _OSWindow;
   if( ! [osWindow respondsToSelector:@selector( pasteboardCString)])
      return( NULL);

   return( [osWindow pasteboardCString]);
}


- (void) setPasteboardCString:(char *) s
{
   id   osWindow;

   osWindow = (id) _OSWindow;
   if( [osWindow respondsToSelector:@selector( setPasteboardCString:)])
      [osWindow setPasteboardCString:s];
}


//
// forward methods to _OSWindow (or UIView ?)
//
- (void *) forward:(void *) param
{
   void   *rval;
   int    fail = 0;

   rval = _MulleDynamicObjectForward( self, _cmd, param, &fail);
   if( ! fail)
      return( rval);

   assert( _OSWindow); // if nil, window should not forward...
   return( mulle_objc_object_call_variable_inline( _OSWindow,
                                                   (mulle_objc_methodid_t) _cmd,
                                                   param));
}


- (void) applicationDidAddWindow:(UIApplication *) app
{
   assert( [NSThread mulleIsMainThread]);

   UIWindowLog( "");

   _application = app;
   if( [app osKeyWindow] == nil)
   {
      [app setOSKeyWindow:_OSWindow];
   }

   // here we have the clock and no render thread yet
   if( _fastForwardFrames && ! _didFastForward)
   {
      _didFastForward = YES;
      [self advanceUnpacedByFrames:_fastForwardFrames];
   }

   [self startWindowThreadMainIfNeeded];
}


- (void) applicationDidRemoveWindow:(UIApplication *) app
{
   assert( [NSThread mulleIsMainThread]);

   UIWindowLog( "");

   // ok but how does the app get a new key window ?
   // maybe the app should run a NSNotification now
   if( [app osKeyWindow] == _OSWindow)
   {
      [app setOSKeyWindow:nil];
   }

   // if we have a window thread, we need to bring it down
   [self finalizeWindowThread];
   [self mullePerformFinalize];
   _application = nil;
}


//
// Sent by UIApplication (main thread) whenever the number of windows it
// manages changes. The window/screen context lives on the shared main
// thread, so keeping it active across swaps is only safe when this is the
- (void) requestClose
{
   UIWindowLog( "");

   [_OSWindow os_requestClose];
}


//
// A close request is a sticky flag in the OS window and UIApplication polls
// this method every frame. So the delegate is asked once per request and a
// refusal takes the request back, instead of answering "no" once a frame (a
// delegate that wants to put up a dialog would put it up 60 times a second
// otherwise). The user has to ask again, like on macOS.
//
- (BOOL) shouldClose
{
   id <UIWindowDelegate>   delegate;

   if( ! [_OSWindow os_windowShouldClose])
      return( NO);

   delegate = _delegate;
   if( delegate && [delegate respondsToSelector:@selector( windowShouldClose:)])
   {
      if( ! [delegate windowShouldClose:self])
      {
         UIWindowLog( "delegate refused to close, withdrawing request");
         if( [_OSWindow respondsToSelector:@selector( os_cancelClose)])
            [_OSWindow os_cancelClose];
         return( NO);
      }
   }

   return( YES);
}


- (CGPoint) mouseLocation
{
   return( [self inputState].locationInWindow);
}


- (NSUInteger) buttonStates
{
   return( [self inputState].buttonStates);
}


- (NSUInteger) keyModifiers
{
   return( [self inputState].keyModifiers);
}


- (struct UIKeyStates) keyStates
{
   return( [self inputState].keyStates);
}


- (CGPixelSize) framebufferSize
{
   struct UIOSWindowInfo   info;

   [_OSWindow getOSWindowInfo:&info];
   return( UIOSWindowInfoGetFramebufferSize( &info));
}


- (CGFloat) pixelRatio
{
   struct UIOSWindowInfo   info;

   [_OSWindow getOSWindowInfo:&info];
   return( UIOSWindowInfoGetPixelRatio( &info));
}


//
// This flag is set by the OS (or the window thread) to indicate that
// either the most current offscreen buffer should be now copied to the
// foreground window (thread) or that everything needs to be drawn
// (direct)
//
- (void) setNeedsRefresh
{
   _mulle_atomic_pointer_write( &_needsRefresh, (void *) 1);
   UIWindowRefreshBitsLog( "needsRefresh: 0x%tx", (intptr_t) _mulle_atomic_pointer_read( &_needsRefresh));
}


- (void) setNeedsRefresh:(BOOL) value
{
   _mulle_atomic_pointer_write( &_needsRefresh, (void *) value);
   UIWindowRefreshBitsLog( "needsRefresh: 0x%tx", (intptr_t) _mulle_atomic_pointer_read( &_needsRefresh));
}


- (BOOL) needsRefresh
{
   void   *value;

   value = _mulle_atomic_pointer_read( &_needsRefresh);
   return( (BOOL) (uintptr_t) value);
}


- (BOOL) needsRefreshClearIfSet
{
   BOOL   flag;

   flag = (BOOL) (NSUInteger) MulleObjCAtomicPointerReadClearIfSet( &_needsRefresh);
   if( flag)
   {
      UIWindowRefreshBitsLog( "needsRefresh: 0x%tx", (intptr_t) _mulle_atomic_pointer_read( &_needsRefresh));
   }
   return( flag);
}


- (void) setNeedsDisplay
{
   assert( ! _isRendering || "window is rendering, your change will be discarded unnoticed soon");

   //
   // OR the NeedsDisplay bit in; do NOT overwrite the whole mask. This is
   // reached from -[UIView setNeedsDisplay], and a view may have called
   // -setNeedsLayout (which sets UIWindowDisplayNeedsLayout) right before.
   // Overwriting dropped that layout request, so the window rendered the old
   // geometry/state and the change never became visible. It also matches the
   // historical behaviour (which wrote ~0, i.e. set every bit) and the
   // "legacy compatibility" note in UIPureWindow.h.
   //
   MulleObjCAtomicPointerSetBit( &_needsDisplay, UIWindowDisplayNeedsDisplay);

   UIWindowDisplayBitsLog( "needsDisplay: 0x%tx", (intptr_t) _mulle_atomic_pointer_read( &_needsDisplay));
}


- (void) setNeedsDisplayBits:(UIWindowDisplayBits) value
{
   assert( ! _isRendering || "window is rendering, your change will be discarded unnoticed soon");

   _mulle_atomic_pointer_write( &_needsDisplay, (void *) value);

   UIWindowDisplayBitsLog( "needsDisplay: 0x%tx", (intptr_t) value);
}


- (void) setNeedsDisplayBit:(UIWindowDisplayBits) value
{
   assert( value);
   assert( ! _isRendering || "window is rendering, your change will be discarded unnoticed soon");

   MulleObjCAtomicPointerSetBit( &_needsDisplay, value);

   UIWindowDisplayBitsLog( "needsDisplay: 0x%tx", (intptr_t) _mulle_atomic_pointer_read( &_needsDisplay));
}


- (UIWindowDisplayBits) needsDisplay
{
   void   *value;

   value = _mulle_atomic_pointer_read( &_needsDisplay);
   return( (NSUInteger) value);
}


- (UIWindowDisplayBits) needsDisplayBitsClearIfSet
{
   return( (NSUInteger) MulleObjCAtomicPointerReadClearIfSet( &_needsDisplay));
}


/*
 *
 */
- (BOOL) isWindowThread
{
   if( ! _windowThread)
      return( [NSThread mulleIsMainThread]);
   return( [NSThread currentThread] == _windowThread);
}


- (BOOL) receivesMouseMotionEvents
{
   return( [_firstResponder isMouseMotionEnabled]);
}


//
// lets write a novel here:
// the problem with resizing is that on resize we need to provide content
// with in 1/60s
// Unfortunately, during resize for whatever reason most of the CPU time
// is already taken up by the window manager ? Or the event comes in the
// middle of our frame ?
// If we get isResizing, we should immediately abort, and provide a cheap
// facade for resizing. The best facade would be a resizable screenshot of
// our (previous) window contents.
//
// Problems: glReadPixels maybe too late (window manager already corrupted
//           framebuffer ?)
//           glReadPixels maybe too slow ?
//
// Window should re-layout because of size change. Solution: Window renders
// into a separate framebuffer. Problem: same thread, where we want to draw
// our screenshot.
// Solution: Windows creates a hidden window
// that renders with a separate thread. Problem (getting framebuffer to
// other window)
//
// - (BOOL) isResizing
// {
//    return( _isResizing);
// }

/*
 * petty accessors
 */

- (void) setAlpha:(CGFloat) value
{
   MULLE_C_UNUSED( value);
   assert( 0 && "don't set alpha on window");
}


- (CGFloat) alpha
{
   return( 1.0);
}


/*
 * Only to be used by UIEvents, these don't reflect. This sets our view
 * frame/bounds (from the moved OSWindow frame. It does not set the OSWindow
 * frame.
 */
- (void) _setFrame:(CGRect) frame   MULLE_OBJC_THREADSAFE_METHOD
{
   BOOL     hasChange;

   MulleObjCLockDo( _windowPropertyLock)
   {
      hasChange = ! CGRectEqualToRect( _frame, frame);
      if( hasChange)
      {
         _frame       = frame;
         _bounds.size = frame.size;
      }
   }
}

//
- (void) _setPosition:(CGPoint) position  MULLE_OBJC_THREADSAFE_METHOD
{
   [_windowPropertyLock lock];
   {
      if( ! CGPointEqualToPoint( _frame.origin, position))
         _frame.origin = position;
   }
   [_windowPropertyLock unlock];
}
//
//
// - (void) _setSize:(CGSize) size
// {
//    CGRect   frame;
//
//    [_windowPropertyLock lock];
//    {
//       if( ! CGSizeEqualToSize( _frame.size, size))
//       {
//          _frame.size  = size;
//          _bounds.size = size;
//       }
//    }
//    [_windowPropertyLock unlock];
// }
//
// - (void) _setFramebufferSize:(CGPixelSize) size
// {
//    MulleObjCNSLockProtectedAssignWriteAccessor( _framebufferSize, _windowPropertyLock, size);
// }


/*
 * Reflecting property changed to OSWindow
 */

static void   setPropertyChangesBit( UIPureWindow *self, NSUInteger bit)
{
   NSUInteger   oldChanges;
   NSUInteger   newChanges;

   assert( bit & UIWindowPropertyChangeWriteBitsMask);

   // changes property is read atomically, without locking
   // only write bits are of interest (lower half)
   do
   {
      oldChanges = (NSUInteger) _mulle_atomic_pointer_read( &self->_propertyChanges);
      newChanges = oldChanges | bit;
      if( oldChanges == newChanges)
         break;
   }
   while( ! _mulle_atomic_pointer_cas( &self->_propertyChanges, (void *) newChanges, (void *) oldChanges));
}


- (BOOL) windowPropertySet:(SEL) sel
                parameters:(void *) param
                       bit:(NSUInteger) bit     MULLE_OBJC_THREADSAFE_METHOD
{
   BOOL   changed;

   changed = NO;    
   MulleObjCLockDo( _windowPropertyLock)
   {
      changed = (BOOL) (intptr_t) MulleObjCObjectPerformSelector( self, sel, param);
      if( changed)
         setPropertyChangesBit( self, bit);
   }

   //
   // only lower bits send events
   //
   // Don't send if there is no OS window (anymore). -finalize clears the
   // clearable properties after _finalizeOSWindows has destroyed the OS
   // window. Posting an empty event then leaves an undispatched Wayland sync
   // callback behind, which is a leak.
   //
   if( changed && _OSWindow)
      [UIEvent sendEmptyEvent];
   return( changed);
}


// returns an autoreleased copy of the title string
- (char *) titleUTF8String
{
   char   *s;

   MulleObjCLockDo( _windowPropertyLock)
   {
      s = MulleObjC_asprintf( "%s", _titleUTF8String ? _titleUTF8String : "");
   }
   return( s);
}


//
// this must only be called from within windowPropertySet:parameters:bit:
// so this is "effictively" threadsafe
//
- (BOOL) _setTitleUTF8String_needsLocking:(char *) s   MULLE_OBJC_THREADSAFE_METHOD
{
   assert( ! [_windowPropertyLock tryLock]);

   if( _titleUTF8String == s)
      return( NO);

   if( s && _titleUTF8String && ! strcmp( s, _titleUTF8String))
      return( NO);

   if( s && *s && ! self->_nonlockingName[ 0])
      strncpy( self-> _nonlockingName, s, s_UIPureWindowNonLockingName - 1);

   MulleObjCObjectSetDuplicatedUTF8String( self, &_titleUTF8String, s);
   return( YES);
}


- (void) setTitleUTF8String:(char *) s
{
   [self windowPropertySet:@selector( _setTitleUTF8String_needsLocking:)
               parameters:s
                       bit:UIWindowPropertyChangeTitle];
}


- (CGRect) frame
{
   CGRect   rval;

   MulleObjCNSLockProtectedAssignReadAccessor( _frame, _windowPropertyLock, rval);
   return( rval);
}


//
// this must only be called from within windowPropertySet:parameters:bit:
// so this is "effictively" threadsafe
//
- (BOOL) _setFrame_needsLocking:(CGRect) frame MULLE_OBJC_THREADSAFE_METHOD
{
   assert( ! [_windowPropertyLock tryLock]);

   if( CGRectEqualToRect( _frame, frame))
      return( NO);

   _frame       = frame;
   _bounds.size = frame.size;
   setPropertyChangesBit( self, UIWindowPropertyChangeFrame);
   return( YES);
}


- (void) setFrame:(CGRect) frame
{
   MULLE_C_UNUSED( frame);
   [self windowPropertySet:@selector( _setFrame_needsLocking:)
                parameters:_param
                       bit:UIWindowPropertyChangeFrame];
}


- (UICursor *) cursor
{
   UICursor   *rval;

   MulleObjCNSLockProtectedAssignReadAccessor( _cursor,
                                               _windowPropertyLock,
                                               rval);
   return( rval);
}


//
// this must only be called from within windowPropertySet:parameters:bit:
// so this is "effictively" threadsafe
//
- (BOOL) _setCursor_needsLocking:(UICursor *) cursor MULLE_OBJC_THREADSAFE_METHOD
{
   assert( ! [_windowPropertyLock tryLock]);

   ++_cursorGenerationCount;

   if( _cursor == cursor)
      return( NO);

   _cursor = cursor;
   return( YES);
}


- (void) setCursor:(UICursor *) cursor
{
   [self windowPropertySet:@selector( _setCursor_needsLocking:)
                parameters:cursor
                       bit:UIWindowPropertyChangeCursor];
}


- (struct UIInputState) polledInputState
{
   struct UIInputState  rval;

   assert( _styleMask & UIWindowStyleInputPolling);

   MulleObjCNSLockProtectedAssignReadAccessor( _polledInputState,
                                               _windowPropertyLock,
                                               rval);
   return( rval);
}


//
// this must only be called from within windowPropertySet:parameters:bit:
// so this is "effictively" threadsafe.
// MEMO: currently for this to work, we need to run the window at a certain
//       refresh rate, otherwise we get a "pollEvents infinite" and are
//       stuck in UIApplication. If that styleMask bit is set, we could check
//       another pollRefresh rate and then feed this as the wait time into
//       pollEvents. But all this for xEyes demos ??
//
- (BOOL) _setPolledInputState_needsLocking:(struct UIInputState) state MULLE_OBJC_THREADSAFE_METHOD
{
   assert( ! [_windowPropertyLock tryLock]);

   if( memcmp( &state, &_polledInputState, sizeof( state)))
   {
      _polledInputState = state;
      [self setNeedsDisplay]; // this is needed so views actually redraw
   }

   // we are a reader variable, so we play fast and loose
   // we don't do an event, and we are not a change bit either
   return( NO);
}


- (void) setPolledInputState:(struct UIInputState) state
{
   MULLE_C_UNUSED( state);
   assert( _styleMask & UIWindowStyleInputPolling);

   [self windowPropertySet:@selector( _setPolledInputState_needsLocking:)
                parameters:_param
                       bit:UIWindowPropertyPollInputState];
}


- (NSUInteger) discardEventsMask
{
   NSUInteger   rval;

   MulleObjCNSLockProtectedAssignReadAccessor( _discardEventsMask,
                                               _windowPropertyLock,
                                               rval);
   return( rval);
}


- (BOOL) _setDiscardEventsMask_needsLocking:(NSUInteger) discardEventsMask
{
   if( _discardEventsMask == discardEventsMask)
      return( NO);
   _discardEventsMask = discardEventsMask;
   return( YES);
}


- (void) setDiscardEventsMask:(NSUInteger) discardEventsMask
{
   [self windowPropertySet:@selector( _setDiscardEventsMask_needsLocking:)
                parameters:(void *) discardEventsMask
                       bit:UIWindowPropertyChangeDiscardEventsMask];
}


- (CGHexColor) backgroundHexColor
{
   NSUInteger   rval;

   MulleObjCNSLockProtectedAssignReadAccessor( _backgroundHexColor,
                                               _windowPropertyLock,
                                               rval);
   return( rval);
}


- (void) setBackgroundHexColor:(CGHexColor) color
{
   MulleObjCNSLockProtectedAssignWriteAccessor( _backgroundHexColor,
                                                _windowPropertyLock,
                                                color);
}


- (CGContentMode) refreshContentMode
{
   CGContentMode   rval;

   MulleObjCNSLockProtectedAssignReadAccessor( _refreshContentMode, 
                                               _windowPropertyLock, 
                                               rval);
   return( rval);
}


- (void) setRefreshContentMode:(CGContentMode) contentMode
{
   MulleObjCNSLockProtectedAssignWriteAccessor( _refreshContentMode, 
                                                _windowPropertyLock, 
                                                contentMode);
}


/*
 *
 */

- (CGRect) bounds
{
   CGRect   rect;

   rect        = [self frame];
   rect.origin = CGPointZero;
   return( rect);
}



- (void) dumpWithIndent:(NSUInteger) indent
                   FILE:(FILE *) fp
{
   NSUInteger   i;

   for( i = 0; i < indent; i++)
      fputc( ' ', fp);

   fprintf( fp, "%s: f=[%s] b=[%s]\n",
               [self UTF8String],
               CGRectUTF8String( [self frame]),
               CGRectUTF8String( [self bounds]));
}


- (void) dump
{
   [self dumpWithIndent:0
                   FILE:mulleui_log_fp];
   fflush( mulleui_log_fp);
}



void   UIWindowDestroyProfileQueue( struct mulle_structqueue *queue)
{
   struct MulleWindowProfileEntry  *entry;

   mulle_structqueue_for( queue, entry)
   {
      if( entry->flags.mode & MulleWindowProfileEntryFreeFunction)
         mulle_free( entry->function);
      if( entry->flags.mode & MulleWindowProfileEntryFreeStacktrace)
         mulle_free( entry->stacktrace);
   }
   mulle_structqueue_destroy( queue);
}


- (struct mulle_structqueue *) extractProfileQueue
{
   struct mulle_structqueue  *queue;

   queue = _profileQueue;
   if( queue)
   {
      _profileQueue = mulle_structqueue_create_default( sizeof( struct MulleWindowProfileEntry),
                                                        alignof( struct MulleWindowProfileEntry),
                                                        MulleObjCInstanceGetAllocator( self));
   }
   return( queue);
}


- (void) dumpProfileQueueToFile:(FILE *) fp
{
   struct MulleWindowProfileEntry   *entry;
   char                             *sep;
   char                             *first;

   if( ! _profileQueue)
   {
      mulle_fprintf( stderr, "Enable profiling with UIWindowStyleProfileQueue\n");
      return;
   }

   mulle_fprintf( fp, "(");
   first = "\n   ";
   sep   = first;

   MulleObjCLockDo( _windowPropertyLock)
   {
      mulle_structqueue_for( _profileQueue, entry)
      {
         mulle_fprintf( fp, "%s{ %.9f, %d, \"%#s\" }", sep,
                                                       entry->timestamp,
                                                       entry->flags.action,
                                                       entry->function);
         sep = ",\n   ";
      }
      mulle_structqueue_reset( _profileQueue);
   }
   if( sep != first)
      mulle_fprintf( fp, "\n");
   mulle_fprintf( fp, ")\n");
}


- (void) dumpProfileQueue
{
   [self dumpProfileQueueToFile:mulleui_log_fp];
   fflush( mulleui_log_fp);
}


- (char *) nonLockingUTF8String
{
   char   *s;

   mulle_buffer_do_autoreleased_string( buffer, NULL, s)
   {
      s = MulleObjCClassGetNameUTF8String( NSClassFromObject( self));
      mulle_buffer_sprintf( buffer, "<%s %p", s, self);
      if( _nonlockingName[ 0])
         mulle_buffer_sprintf( buffer, " \"%s\"", self->_nonlockingName);
      mulle_buffer_add_string( buffer, ">");
   }
   return( s);
}
@end
