//
//  UIPureWindow+Frame.m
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

#import "UIPureWindow+Frame.h"
#import "UIPureWindow+UIGraphicsContext.h"

#import "import-private.h"

#import "UIPureWindow+DebugPrivate.h"
#import "UIPureWindow+FrameInfo.h"


//#define FAKE_MOUSE_MOTION_CALLBACK_DEBUG
//#define SWAP_DEBUG
//#define RENDERINFO_DEBUG

@interface UIPureWindow( Private)

- (void) _setPosition:(CGPoint) position MULLE_OBJC_THREADSAFE_METHOD;
//- (void) _setSize:(CGSize) size;
- (void) _setFrame:(CGRect) rect MULLE_OBJC_THREADSAFE_METHOD;
//- (void) _setFramebufferSize:(CGPixelSize) size;

@end


@implementation UIPureWindow ( Frame)

//
// does a screenshot of the retained framebuffer or, if there is none,
// of the current default window framebuffer
//
- (struct CGBitmap) screenshotBitmap
{
   id <UIFramebuffer>       framebuffer;
   id <UIGraphicsContext>   context;
   struct CGBitmap          bitmap;
   struct CGFrameInfo       frameInfo;
   CGPixelRect              rect;

   context = [self activateWindowGraphicsContext];
   @autoreleasepool
   {
      // In retained mode the rendered frame lives in the offscreen
      // framebuffer, which is blitted to the window and swapped. The
      // default framebuffer of the window context contains no useful
      // data after the swap, so read the offscreen framebuffer instead.
      framebuffer = _lastOffscreenFramebuffer;
      if( framebuffer)
      {
         bitmap = [context RGBABytesBitmapOfFramebuffer:framebuffer
                                              allocator:NULL];
      }
      else
      {
         [self getFrameInfo:&frameInfo];

         rect   = CGPixelRectMake( 0,
                                   0,
                                   frameInfo.window.framebufferSize.width,
                                   frameInfo.window.framebufferSize.height);
         bitmap = [context readFramebufferBitmap:rect
                           framebufferBitmapType:CGFramebufferRGBABytes
                                       allocator:NULL];
      }
   }
   [self deactivateGraphicsContext:context];

   return( bitmap);
}


//
// does a screenshot of the primary context (front buffer)
// TODO: could grab hidden framebuffer, maybe even more easy ?
//
- (id <UIPureWindowBitmapImage>) screenshotBitmapImage
{
   struct CGBitmap   bitmap;
   Class             Self;
   Class             cls;

   cls  = Nil;
   Self = [self class];
   if( [Self respondsToSelector:@selector( bitmapImageClass)])
      cls = [Self bitmapImageClass];
   if( ! cls)
   {
      UIWindowLog( "No +bitmapImageClass returned, no sreenshot");
      return( nil);
   }

   bitmap = [self screenshotBitmap];
   return( [cls imageWithBitmap:bitmap
                   freeWhenDone:YES]);
}


- (BOOL) writeScreenshotToPNGUTF8String:(char *) filename
{
   id <UIPureWindowBitmapImage>  image;

   image = [self screenshotBitmapImage];

   // TODO: maybe don't overwrite old file
   //       but use numbering scheme...
   return( [image writeToPNGUTF8String:filename]);
}


//
// With a render thread, -screenshotBitmap must not run here: it activates the
// window graphics context, which -refresh owns on the main thread. So only
// record the request and let -refresh (main thread) write the PNG.
//
- (void) requestScreenshot
{
   _mulle_atomic_pointer_write( &_needsScreenshot, (void *) 1);

   // Ask the main thread to refresh and swap the already rendered framebuffer
   // so it can write the PNG there. Do not force a new render: a screenshot
   // captures the current frame, and an extra render races the framebuffer
   // recycle path.
   [self setNeedsRefresh];
   [UIEvent sendEmptyEvent];
}


- (BOOL) consumeScreenshotRequest
{
   void   *value;

   for(;;)
   {
      value = _mulle_atomic_pointer_read( &_needsScreenshot);
      if( ! value)
         return( NO);
      if( _mulle_atomic_pointer_cas( &_needsScreenshot, (void *) 0, value))
         return( YES);
   }
}


/***
 *** SWAP
 ***
 ***/


- (void) changeSwapIntervalIfNeeded    MULLE_OBJC_THREADSAFE_METHOD
{
   NSUInteger   swapInterval;
   BOOL         changeSwapInterval;

   changeSwapInterval = NO;

   [_windowPropertyLock lock];
   {
      swapInterval        = _swapInterval;
      changeSwapInterval  = swapInterval != _oldSwapInterval;
      if( changeSwapInterval)
         _oldSwapInterval = swapInterval;
   }
   [_windowPropertyLock unlock];

   if( ! changeSwapInterval)
      return;

   // need to know that we can activate the context here, otherwise
   // we'd lock and that's bad. Changing the swapInterval on the fly
   // is probably a feature noone will ever use
   [_OSWindow os_setSwapInterval:swapInterval];  // need 0 for smooth pointer/control sync
}

//
// Can only swap buffers if we have rendered at least once
// An early incoming windows refresh request needs to be discarded
// This need not be executed on the main thread (but it always will)
//
- (void) swapBuffers
{
   id <UIGraphicsContext>   context;

   // NO LONGER WELL SUPPORTED AS WAYLAND / EGL CAN'T DO IT
   // single buffer framebuffers don't swap.
   // Flush should have been done already
   if( _styleMask & UIWindowStyleSingleBuffer)  
   {
      UIWindowSwapLog( "no swap because single style");
      return;
   }

   MulleWindowProfileBegin();

   UIWindowSwapLog( "swap");

   // GLFW (see https://github.com/glfw/glfw/issues/2109) silently skips
   // glfwSwapBuffers while the window is not yet visible. So we must show
   // the window first, otherwise this first swap is a no-op and the
   // rendered content never reaches the front buffer.
   if( _needsFirstShow)
   {
      UIWindowSwapLog( "show window before first swap");
      _needsFirstShow = NO;
      [_OSWindow os_show];
   }

   context = [self activateWindowGraphicsContext];
   {
      [_OSWindow os_swapBuffers];
      // changing the swap interval afterwards involved locking, intuitively
      // prefer this after the swap
      [self changeSwapIntervalIfNeeded];
   }
   [self deactivateGraphicsContext:context];

   MulleWindowProfileEnd();

   //
   // from here on CGImages should be safe to be reaped by autorelease pool
   // or ?
   //
   if( _didSwapBuffersCallback)
   {
      UIWindowSwapLog( "Executing didSwapBuffersCallback");
      (*_didSwapBuffersCallback)( self, NO);
   }

   // now call sync, so this is the first of the "not"
   MulleWindowProfileSync();
}


- (void) swapBuffersImmediately
{
   id <UIGraphicsContext>   context;

   UIWindowSwapLog( "swap immediately");

   MulleWindowProfileBegin();

   // See swapBuffers: GLFW skips glfwSwapBuffers while invisible, so show
   // the window first on the very first swap.
   if( _needsFirstShow)
   {
      UIWindowSwapLog( "show window before first immediate swap");
      _needsFirstShow = NO;
      [_OSWindow os_show];
   }

   context = [self activateWindowGraphicsContext];
   {
      [_OSWindow os_setSwapInterval:0]; 
      [_OSWindow os_swapBuffers];
      [_OSWindow os_setSwapInterval:_swapInterval];  // need 0 for smooth pointer/control sync
   }
   [self deactivateGraphicsContext:context];

   MulleWindowProfileEnd();

   if( _didSwapBuffersCallback)
   {
      UIWindowSwapLog( "Executing didSwapBuffersCallback");
      (*_didSwapBuffersCallback)( self, YES);
   }
   // now call sync, so this is the first of the "not"
   MulleWindowProfileSync();
}

@end

// use this for screenshots or something ?

#if 0
- (struct CGBitmap)
   lastRenderedFramebufferBitmapType:(CGFramebufferBitmapType) type
                            inFlight:(BOOL) inFlight
                           allocator:(struct mulle_allocator *) allocator
{
   id <UIGraphicsContext>     context;
   struct CGBitmap   fb;

   context = [self activateRenderGraphicsContext];
   {
     // need to blit from offscreen window to onscreen here
     // get image of offscreen framebuffer
     // can do this only, if we have rendered something last frame
     fb = [context lastRenderedFramebufferBitmapType:type
                                            inFlight:(BOOL) inFlight
                                           allocator:allocator];
   }
   [self deactivateGraphicsContext:context];

   return( fb);
}


- (struct CGBitmap) lastRenderedFramebuffer
{
   return( [self lastRenderedFramebufferBitmapType:CGFramebufferRGBABytes
                                          inFlight:NO
                                         allocator:NULL]);
}


- (struct CGBitmap)
   lastRenderedOffscreenFramebufferBitmapType:(CGFramebufferBitmapType) type
                                    allocator:(struct mulle_allocator *) allocator
{
   id <UIGraphicsContext>     context;
   struct CGBitmap   fb;

   context = [self activateRenderGraphicsContext];
   {
     // need to blit from offscreen window to onscreen here
     // get image of offscreen framebuffer
     // can do this only, if we have rendered something last frame
     fb = [context lastRenderedOffscreenFramebufferBitmapType:type
                                                    allocator:allocator];
   }
   [self deactivateGraphicsContext:context];

   return( fb);
}


- (struct CGBitmap) lastRenderedOffscreenFramebuffer
{
   return( [self lastRenderedOffscreenFramebufferBitmapType:CGFramebufferRGBABytes
                                                  allocator:NULL]);
}

#endif

#if 0

- (void) copyBackingStore
{
   struct CGBitmap   fb;
   struct CGFrameInfo           info;
   id <UIGraphicsContext>     context;

   fb = [self lastRenderedOffscreenFramebuffer];
   // if there has nothing been rendered yet, we decline the swap
   if( fb.bytes == 0)
      return;

   // mulle_rgba_dump( fb.bytes, fb.info.size.width, fb.info.size.height);

   //
   // draw the image we got from the framebuffer into the window
   //
   context = [self activateWindowGraphicsContext];
   {
      [self syncFrameAndFramebufferSizeWithOSWindow];
      [self getFrameInfo:&info];

      [context beginRender:&info];
      // [context clearFramebuffer]; // probably not needed
      [context drawBitmap:&fb];
      [context endRender];
   }
   [self deactivateGraphicsContext:context];

   CGFramebufferBitmapDone( &fb);
}
#endif


@implementation UIPureWindow( Debug)

- (BOOL) dumpDebugFrameSelected   MULLE_OBJC_THREADSAFE_METHOD
{
   BOOL   selected;

   if( _presentationSuppressed)
      return( NO);

   //
   // A selector (UIPureWindowDumpFrameAtFrame) wins over the global
   // UIWindowDebugDumpFrameToFile flag: the flag only means "dump every
   // frame" when no selector is present. Otherwise a single requested frame
   // combined with the flag would dump every frame.
   //
   selected = _mulle__rangeset_get_rangecount( &_dumpFrames) != 0;
   if( selected)
      return( _mulle__rangeset_contains( &_dumpFrames,
                                         mulle_range_make_locations( _renderedFrames,
                                                                     _renderedFrames)));
   return( (_debuggingFlags & UIWindowDebugDumpFrameToFile) != 0);
}


- (void) dumpDebugFrameToFileSequence
{
   id <UIPureWindowBitmapImage>   image;
   BOOL                           selected;

   // one predicate for all four dump sites
   selected = [self dumpDebugFrameSelected];
   if( ! selected)
      return;

   // a bare UIPureWindow has no bitmap image class, so skip the framebuffer
   // readback entirely - it can not produce a file and can stall
   if( ! [[self class] respondsToSelector:@selector( bitmapImageClass)] ||
       ! [[self class] bitmapImageClass])
   {
      MulleUILog( "dump requested for frame %tu, but the window has no +bitmapImageClass",
                  _renderedFrames);
      return;
   }

   image = [self screenshotBitmapImage];
   if( ! image)
   {
      MulleUILog( "dump requested for frame %tu, but the screenshot failed",
                  _renderedFrames);
      return;
   }
   {
      // a frame-selected dump must be on disk before the exit that follows it
      if( _mulle__rangeset_get_rangecount( &_dumpFrames) != 0)
         MulleUIWriteImageToPNGFileSequence( image, "refresh-image");
      else
         MulleUIWriteImageToPNGFileSequenceAsync( image, "refresh-image");
   }
}

@end
