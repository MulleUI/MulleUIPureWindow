//
//  UIPureWindow+OneFrame.m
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

#import "UIPureWindow+OneFrame.h"

#import "import-private.h"

#import "UIPureWindow+DebugPrivate.h"
#import "UIPureWindow+FrameInfo.h"
#import "UIPureWindow+Frame.h"
#import "UIPureWindow+Render.h"
#import "UIPureWindow+Thread.h"
#import "UIPureWindow+InvocationQueue.h"
#import "UIPureWindow+NSTimer.h"
#import "UIPureWindow+UIEvent.h"
#import "UIPureWindow+UIResponder.h"
#import "UIPureWindow+UIWindow.h"


//#define MOUSE_MOTION_CALLBACK_DEBUG
//#define MOUSE_BUTTON_CALLBACK_DEBUG
//#define RESIZE_CALLBACK_DEBUG
//#define HANDLE_EVENT_DEBUG
//#define PROCESS_EVENT_DEBUG


@implementation UIPureWindow( OneFrame)


// In terms of the frame, we are hopefully,say, in the middle of the monitor
// frame. The render is done and now we do the events. We want to do also events
// coming in in the second half of the frame, but we do not want to busy wait
// nor do we want to sleep long, because of latency.
//
#ifdef ns
# undef ns
#endif
#ifdef us
# undef us
#endif

#define us( x)    (long) ((x) * 1000)
#define ms( x)    (long) (us(x) * 1000)

// Matches UIApplication's default file descriptor latency: one wake per tick.
// It was 0.5 ms, which woke every worker thread 2000 times a second for no
// reason (see MATCHPLAN-UIAPPLICATION-RUNLOOP.md).
#define THREAD_WAIT_PERIOD  ms( 8.333)


- (NSUInteger) waitForEventsUntil:(mulle_absolutetime_t) then
                     returnsEarly:(BOOL) returnsEarly
{
   NSUInteger             mask;
   mulle_absolutetime_t   now;
   mulle_relativetime_t   diff;
   BOOL                   isMainThread;

   mask          = 0;
   diff          = 0.0;

#ifdef PROCESS_EVENT_DEBUG
   MulleUILog( "is waiting for events until %.4fs", then);
#endif
   //
   // set this now to NO, if a window refresh events is received we
   // preempt, even if returnsEarly is NO
   //
   isMainThread = [NSThread mulleIsMainThread];

   // first loop we just quick poll
   // then we run a wait if we are on the main thread otherwise we nanosleep

   for(;;)
   {
      //
      // if we are in the main thread, we can use wait
      //
      if( isMainThread)
      {
         assert( _application);
         [_application os_waitEventsWithTimeout:diff];
      }

      [self pollInvocationQueues];

      // mask |= [self executeTimerQueue];
      mask |= [self executeEventQueue];
      if( mask && returnsEarly)
      {
#ifdef PROCESS_EVENT_DEBUG
         MulleUILog( "returns early");
#endif
         break;
      }

      now  = mulle_absolutetime_now();

      // remaining time, not elapsed time: a negative value would read as
      // "poll now" in every backend and turn this loop into a busy wait
      diff = then - now;
      if( diff < 0.0)
         diff = 0.0;

      if( ! isMainThread)
      {
         // if we need an immediate redraw, quit
         if( [self needsDisplay])
         {
#ifdef PROCESS_EVENT_DEBUG
            MulleUILog("stop processing events, needs redraw");
#endif
            break;
         }
         // In a worker thread it's nanosleep, to time
         // sleep time must be less then the GRACE_PERIOD
         // Change this to some better code...
         {
            mulle_relativetime_t   sleep_time;

            sleep_time = diff < (mulle_relativetime_t) THREAD_WAIT_PERIOD / 1e9
                       ? diff
                       : (mulle_relativetime_t) THREAD_WAIT_PERIOD / 1e9;
            if( sleep_time > 0.0)
               mulle_relativetime_sleep( sleep_time);
         }
      }
      else
      {
         if( [self needsRefresh])
         {
#ifdef PROCESS_EVENT_DEBUG
            MulleUILog( "stop processing events, needs redraw");
#endif
            break;
         }
      }

      if( diff <= 0.0)
      {
#ifdef PROCESS_EVENT_DEBUG
         MulleUILog( "stop processing events, timeout reached (setNeedsDisplay)");
#endif
         if( ! [_OSWindow frameRateLimiter])
            [self setNeedsDisplay];
         break;
      }
   }
   return( mask);
}


- (NSUInteger) processEvents:(mulle_absolutetime_t) now
                   frameRate:(mulle_relativetime_t) frameRate
{
   mulle_relativetime_t   timeout;

   // Four cases:
   // UIWindowFrameRateUnsynced (0.0), UIWindowFrameRateAsync (INFINITE)
   // UIWindowFrameRateSynced (which is the primary monitor refresh rate)
   // or a framerate like 1/60.0 for 60 Hz
   //
   // UIWindowFrameRateAsynced:  timout == INFINITE, returnsEarly: YES
   // UIWindowFrameRateUnsynced: timout == 0.0  returnsEarly: YES
   // Else timeout: returnsEarly: NO
   if( frameRate == UIWindowFrameRateSynced)
      timeout = [[_application primaryScreen] refreshRate];
   else
      timeout = fabs( frameRate); // deal with softframerate

   return( [self waitForEventsUntil:now + timeout
                       returnsEarly:frameRate == UIWindowFrameRateUnsynced ||
                                    frameRate == UIWindowFrameRateAsync]);
}


- (void) eventHandlingWithFrameRate:(mulle_relativetime_t) frameRate
{
   mulle_absolutetime_t   timestamp;
   mulle_relativetime_t   usedFrameRate;

   assert( [NSThread mulleIsMainThread]);
   assert( _backingStore != UIWindowBackingStoreRetained && "Don't call eventHandlingWithFrameRate on a UIWindowStyleRetained window");

   // no OS input during a fast-forward, determinism dies on a stray keystroke
   if( _presentationSuppressed)
      return;


   /*
    * Event handling.
    */
   @autoreleasepool
   {
      // we can get to 29.98 fps when we feed it the last timestamp
      // but is it desirable ?
      timestamp = _lastDidProcessEventsTimestamp
                     ? _lastDidProcessEventsTimestamp
                     : _mainThreadStatistics.lastEndTimestamp;

      // just push next one through ASAP or ?
      usedFrameRate = frameRate;
      if( _isResizing)
      {
         _isResizing   = NO;
         usedFrameRate = UIWindowFrameRateUnsynced;
      }
#ifdef PROCESS_EVENT_DEBUG
      fprintf( stderr, "processEvents frameRate: %.4f -> %.4f\n", frameRate, usedFrameRate);
#endif
      [self processEvents:timestamp
                frameRate:usedFrameRate];

      _lastDidProcessEventsTimestamp = mulle_absolutetime_now();
   }
}


- (void) renderAndSwapOneFrame
{
   UIWindowDisplayBits     displayBits;
   struct CGFrameInfo      frameInfo;

   assert( _backingStore != UIWindowBackingStoreRetained && "Don't call processOneFrame on a UIWindowStyleRetained window");

   displayBits  = [self needsDisplayBitsClearIfSet];
   displayBits |= UIWindowDisplayNeedsDisplay;
   [self getFrameInfo:&frameInfo];  // retrieve newest geometry
   displayBits  = [self renderWithFrameInfo:&frameInfo
                                displayBits:displayBits];
   [self setNeedsRefresh:NO];

   if( ! _presentationSuppressed)
   {
      if( _backingStore == UIWindowBackingStoreRetainedOnMainThread)
      {
         // Rendering went offscreen on this same thread. Refresh blits it to the
         // window and dumps the offscreen image on the way.
         if( [self refresh])
            [self swapBuffers];
      }
      else
      {
         // Dump the freshly rendered back buffer before swapping it. After the
         // swap its contents are undefined.
         [self dumpDebugFrameToFileSequence];
         [self swapBuffers];
      }

      // deferred from renderWithFrameInfo:, so the dump above still happens
      if( _exitAfterFrame)
      {
         _exitAfterFrame = NO;
         [[self application] requestTerminate];
      }
   }

   [self setNeedsDisplayBits:displayBits];
   [self setMouseMotionEventsEnabled:[self receivesMouseMotionEvents]];
}


- (BOOL) processOneFrame:(CGFloat) frameRate
{
   struct UIOSWindowInfo   windowInfo;

   @autoreleasepool
   {
      [self renderAndSwapOneFrame];

      // now no openGL or CGContext calls should happen
      // as the context has been detached from this thread
      [_OSWindow getOSWindowInfo:&windowInfo];

      // MEMO: used to to do this, but its now out of scope here
      //    [self setupQuadtree];
      [self eventHandlingWithFrameRate:frameRate];
      [self syncOSWindowPropertyChangesIfNeeded];
   }

   return( [self shouldClose] ? NO : YES);
}

- (BOOL) processOneFrame
{
   return( [self processOneFrame:UIWindowFrameRateUnsynced]);
}


//
// Run frames as fast as possible with a simulated clock and no presentation.
// The frame duration comes from the window's own frame rate, which has to be
// captured before unsynced is forced (unsynced has no invertible rate).
//
- (void) advanceUnpacedByFrames:(NSUInteger) frames
{
   struct CGFrameInfo     frameInfo;
   UIWindowDisplayBits    displayBits;
   mulle_relativetime_t   dt;
   mulle_relativetime_t   rate;
   mulle_relativetime_t   restoreRate;
   NSUInteger             i;

   assert( [NSThread mulleIsMainThread]);
   assert( _application);

   if( ! frames)
      return;

   // synced is -INFINITY, unsynced 0.0: keep the raw value for restoring and
   // use 60 Hz as the step when there is no numeric rate
   restoreRate = [self frameRate];
   rate        = restoreRate;
   if( rate <= 0.0)
      rate = 60.0;
   dt = 1.0 / rate;

   _presentationSuppressed = YES;
   [_application setTimeSimulated:YES];
   [self setFrameRate:UIWindowFrameRateUnsynced];
   if( _backingStore == UIWindowBackingStoreRetained)
   {
      // the thread has not started yet, so drive the frame here without swap
      for( i = 0; i < frames; i++)
      {
         [_application advanceTimeBy:dt];
         displayBits  = [self needsDisplayBitsClearIfSet];
         displayBits |= UIWindowDisplayNeedsDisplay;
         [self getFrameInfo:&frameInfo];
         displayBits  = [self renderWithFrameInfo:&frameInfo
                                      displayBits:displayBits];
         [self setNeedsRefresh:NO];
         [self setNeedsDisplayBits:displayBits];
      }
   }
   else
   {
      for( i = 0; i < frames; i++)
      {
         [_application advanceTimeBy:dt];
         [self processOneFrame];
      }
   }
   [self setFrameRate:restoreRate];
   [_application setTimeSimulated:NO];
   _presentationSuppressed = NO;
}

@end
