//
//  UIPureWindow+UIWindow.m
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

#import "UIPureWindow+UIWindow.h"

#import "import-private.h"

#import "UIPureWindow+DebugPrivate.h"
#import "UIPureWindow+FrameInfo.h"
#import "UIPureWindow+Frame.h"
#import "UIPureWindow+Render.h"
#import "UIPureWindow+Thread.h"
#import "UIPureWindow+UIEvent.h"
#import "UIPureWindow+UIResponder.h"
//#define DISPLAY_DEBUG


//
// This is called by UIApplication. The main thread is responsible for
// refreshing windows. The displayFrameIfNeeded:nextCallSchedule:
// is also implemented by GLFWOSWindow...
//
@implementation UIPureWindow( UIWindow)

mulle_relativetime_t    UIWindowGetAnimationRate( UIPureWindow *self)
{
   mulle_relativetime_t    animationRate;
   mulle_relativetime_t    fastestFrameRate;
   struct UIOSWindowInfo   windowInfo;

   [self->_OSWindow getOSWindowInfo:&windowInfo];
   fastestFrameRate = UIOSWindowInfoGetFastestFrameRate( &windowInfo);

   animationRate = fastestFrameRate;
   if( animationRate == UIWindowFrameRateAsync)
      animationRate = self->_asyncAnimationRate;
   return( animationRate);
}


- (void) syncOSWindowPropertyChangesIfNeeded
{
   NSUInteger            changes;
   NSUInteger            discardEventsMask;
   CGRect                frame;
   char                  *title;
   void                  *cursor;
   struct UIInputState   inputState;

   if( _styleMask & UIWindowStyleInputPolling)
   {
      [_OSWindow os_pollInputState:&inputState];
      UIWindowLog( "polled inputState %s", UIInputStateUTF8String( &inputState));
      [self setPolledInputState:inputState];
   }

   changes = (NSUInteger) _mulle_atomic_pointer_read( &_propertyChanges);
   if( ! changes)
      return;

   // if this fails sporadically, it's no biggy, but zeroing out nilly, willy
   // might lose a change
   _mulle_atomic_pointer_cas( &_propertyChanges, (void *) 0, (void *) changes);

   if( changes & UIWindowPropertyChangeFrame)
   {
      frame = [self frame];
      UIWindowLog( "push frame %.2f %.2f %.2f %.2f",
                              frame.origin.x, frame.origin.y,
                              frame.size.width, frame.size.height);
      [_OSWindow os_setWindowFrame:frame];
   }

   if( changes & UIWindowPropertyChangeTitle)
   {
      title = [self titleUTF8String];  // guaranteed to be non null!
      UIWindowLog( "push title %s", title);
      [_OSWindow os_setTitleUTF8String:title];
   }

   if( changes & UIWindowPropertyChangeCursor)
   {
      cursor = [self cursor];
      UIWindowLog( "change cursor %p", cursor);
      [_OSWindow os_setCursor:cursor];
   }

   if( changes & UIWindowPropertyChangeDiscardEventsMask)
   {
      discardEventsMask = [self discardEventsMask];
      UIWindowLog( "change discardEventsMask 0x%tx", discardEventsMask);
      [_OSWindow setDiscardEventsMask:discardEventsMask];
   }
}


- (mulle_relativetime_t) displayFrameIfNeeded:(mulle_absolutetime_t) now
{
   BOOL                    needsRefresh;
   double                  fastestFrameRate;
   double                  desiredFrameRate;
   mulle_relativetime_t    remainingFrameTime;
   struct CGFrameInfo      frameInfo;
   struct UIOSWindowInfo   windowInfo;
   UIWindowDisplayBits     displayBits;
   BOOL                    flag;

   assert( [NSThread mulleIsMainThread]);

   displayBits        = 0;
   needsRefresh       = [self needsRefreshClearIfSet];

   if( needsRefresh)
   {
      UIWindowRenderLogVerbose( "needsRefresh");
   }

   // this checks "refresh" events only, it can be NO, but still "display"
   // may be set. The user usually never touches the refresh flag

   // We get called, but do we really need to do something already ?
   //
   // ## **UIWindowBackingStoreRetained**
   //
   // The UIWindow backing store polls, the "needsDisplay" is handled by the
   // drawThread. So the frameTime is tied to redraw and not handled here. If
   // an events hits in an async configuration, it will set the needsRedraw
   // flag. When the thread is done drawing it will hit us here with
   // needsRefresh.
   //
   switch( _backingStore)
   {
   case UIWindowBackingStoreRetained :
      if( needsRefresh)
      {
         UIWindowRenderLog( "refresh and swap");
         if( [self refresh])
            [self swapBuffers];
      }

      if( _exitAfterFrame)
      {
         _exitAfterFrame = NO;
         [[self application] requestTerminate];
      }

      // if an empty event has hit us, we pass through here and also tell
      // the windowthread to check stuff
      if( _windowThread)
         [self wakeupWindowThread];

      return( INFINITY);  // call me for events only ?

   case UIWindowBackingStoreRetainedOnMainThread :
      // ## **UIWindowBackingStoreRetainedOnMainThread**
      // We usually want to redraw, except if we just need to refresh, then
      // we can skip the redraw (except if we need to redraw anyway

   case UIWindowBackingStoreVolatile :
      //
      // ## **UIWindowBackingStoreVolatile** 
      //
      // In the volatile arrangement, we have to redraw/refresh, except if
      // frameTime is not reached yet. If we need to refresh we need to do it
      // immediately, if we need to redraw only, we can wait until the frameTime.
      //
      break;
   }
   
   [_OSWindow getOSWindowInfo:&windowInfo];

   //
   // A frame rate limiter means "draw when something asked for a frame". If
   // nothing did, there is nothing to pace and no reason to render: sleep
   // until an event wakes us. Without this the volatile window redraws
   // forever, because a frame time that is zero or already elapsed reads as
   // "render now" and the swap interval makes us ask to be called right back.
   //
   if( _backingStore == UIWindowBackingStoreVolatile &&
       windowInfo.frameRateLimiter &&
       ! needsRefresh &&
       ! [self needsDisplay])
      return( INFINITY);

   fastestFrameRate   = UIOSWindowInfoGetFastestFrameRate( &windowInfo);
   remainingFrameTime = [self remainingFrameTime:now
                                       frameRate:fastestFrameRate
                                   animationRate:windowInfo.refreshRate
                                 frameStatistics:&_mainThreadStatistics
                                frameRateLimiter:windowInfo.frameRateLimiter];

   if( ! needsRefresh && remainingFrameTime != 0.0)
   {
      UIWindowRenderLogVerbose( "wait for remainingFrameTime %.6fs", remainingFrameTime);
      return( remainingFrameTime);
   }

   UIWindowRenderLog( "UIWindowBackingStoreVolatile -> renderFrame and swapBuffers (%.6f)",
                         remainingFrameTime);
   //
   // After swapBuffers we can safely release the CGLayers that were
   // possibly generated during the render. But not earlier, except if
   // one diligently calls flushRender
   //
   // MEMO: could also set UIWindowDisplayNeedsNextFrame, is it useful ?
   //
   displayBits  = [self needsDisplayBitsClearIfSet];
   if( _backingStore == UIWindowBackingStoreVolatile)
      displayBits |= UIWindowDisplayNeedsDisplay;
   [self getFrameInfo:&frameInfo];  // retrieve newest geometry
   displayBits  = [self renderWithFrameInfo:&frameInfo
                                displayBits:displayBits];

   // Volatile has no refresh phase, so dump its freshly rendered back buffer
   // here, before swapping. Retained modes dump from refresh instead.
   if( _backingStore == UIWindowBackingStoreVolatile)
      [self dumpDebugFrameToFileSequence];

   // no refresh in UIWindowBackingStoreVolatile
   // in the UIWindow case this
   if( _backingStore == UIWindowBackingStoreRetainedOnMainThread)
   {
      if( [self refresh])
         [self swapBuffers];
   }
   else
      [self swapBuffers];

   if( _exitAfterFrame)
   {
      _exitAfterFrame = NO;
      [[self application] requestTerminate];
   }

   [self setNeedsDisplayBits:displayBits];

   flag = [self receivesMouseMotionEvents];
   [self setMouseMotionEventsEnabled:flag];

   // now is the old now...
   // fabricated timestamps would corrupt pacing for every later frame
   if( ! _presentationSuppressed)
      UIWindowDisplayFrameStatisticsUpdate( &_mainThreadStatistics, now, mulle_absolutetime_now());

   //
   // the UIApplication will notice the time spent and reduce remainingFrameTime
   // If we hard sync, we don't
   //
   desiredFrameRate = 0.0;
   if( ! _swapInterval)
   {
      if( displayBits & UIWindowDisplayNeedsNextFrame)
         desiredFrameRate = UIWindowGetAnimationRate( self);
      else
         desiredFrameRate = UIOSWindowInfoGetSlowestFrameRate( &windowInfo);
   }

   UIWindowRenderLog( "now wait %.6fs", desiredFrameRate);

   return( desiredFrameRate);
}


- (void) os_requestClose
{
   [_OSWindow os_requestClose];
}


//
// With a single window we can keep the main-thread graphics context active
// (associated + active) across swaps for efficiency.  With multiple windows the
// sole window there; with more than one window we must fully deactivate it
// each swap, otherwise another window's activate/deactivate displaces our
// context between our swaps and only one window ends up visible (see
// WAYLAND-RETAINED-WINDOW-PAIR-AGONY.md). Offscreen render-thread contexts
// are unaffected -- each is exclusive to its own thread and always kept
// active -- so this only concerns the screen context.
//
- (void) applicationDidChangeWindowCount:(NSUInteger) count
{
   assert( [NSThread mulleIsMainThread]);

   UIWindowLog( "%ld", (long) count);

   [self setKeepOSGraphicsContextActive:(count <= 1)
                                        ? (UIGraphicsContextAssociated|UIGraphicsContextActive)
                                        : UIGraphicsContextAssociated];
}

@end
