//
//  UIPureWindow+DebugPrivate.h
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
// Enable with the environment variable "UIWindowDebuggingFlags" like so
//
//    UIWindowDebuggingFlags=0xNNNN  ./mx-project.ext
// or
//    mulle-sde -DUIWindowDebuggingFlags=0x40 -DNSZombieEnabled=YES run demo1
//
// `mulle-sde -DKEY=VALUE` defines a one-time *environment variable* for the
// command. It is not a C compiler define. For a compiler define use:
//
//    mulle-sde -DCFLAGS="-DFLAG=value" craft --clean
//
enum
{
   UIWindowDebug                   = 0x00000001, // UIViewDebug,      // 0x00000001
   UIWindowDebugEvent              = 0x00000002, // UIViewDebugEvent, // 0x00000002

   UIWindowDebugLayout             = 0x00000004, // UIViewDebugLayout, // 0x00000004
   UIWindowDebugRender             = 0x008,
   UIWindowDebugThread             = 0x010,

   UIWindowDebugWindowEvent        = 0x020,

   UIWindowDebugDisplayBits        = 0x040,
   UIWindowDebugRefreshBits        = 0x080,

   UIWindowDebugBackend            = 0x100,
   // 0x200
   UIWindowDebugSwap               = 0x0400,
   UIWindowDebugResource           = 0x0800,  // MulleUIResourceMap

   UIWindowDebugVerbose            = 0x00001000, // UIViewDebugVerbose,      // 0x00001000
   UIWindowDebugEventVerbose       = 0x00002000, // UIViewDebugEventVerbose, // 0x00002000
   UIWindowDebugDisplayBitsVerbose = 0x00004000,
   UIWindowDebugRenderVerbose      = 0x00008000,
   UIWindowDebugThreadVerbose      = 0x00010000,

   // 0x020000
   // 0x040000
   // 0x080000
   // 0x100000
   // 0x200000
   // 0x400000
   // 0x800000

   UIWindowDebugMouseMotionEvent   = 0x01000000, // UIViewDebugMouseMotionEvent,   // 0x01000000
   UIWindowDebugMouseTrackingEvent = 0x02000000, // UIViewDebugMouseTrackingEvent, // 0x02000000
   UIWindowDebugTraceDrawCalls     = 0x04000000, // enable nvg trace on all contexts

   UIWindowDebugDumpFrameToFile    = 0x08000000,
   UIWindowDebugRenderDisplayBits  = 0x10000000,
   UIWindowDebugFramebufferIdRect  = 0x20000000,
   UIWindowDebugRenderFrameInfo    = 0x40000000,
   UIWindowAbortOnEventOverflow    = 0x80000000,
};


@interface UIPureWindow( Debug)

// Dump the currently rendered framebuffer if UIWindowDebugDumpFrameToFile is
// enabled. Used by the volatile render paths; retained refresh has its own
// offscreen-framebuffer dump.
- (void) dumpDebugFrameToFileSequence;

// YES if the current rendered frame should be dumped. A selector
// (UIPureWindowDumpFrameAtFrame) wins over the UIWindowDebugDumpFrameToFile
// "dump every frame" flag. In that case the dump is a selected one and must be
// written synchronously (the run may exit right after it).
//
// Read-only over the dump selector, the frame counter and the debug flags, so
// it is safe to call from the refreshing thread even though the window is TAO
// affine to the render thread (see UIPureWindow+ThreadRefresh.m).
- (BOOL) dumpDebugFrameSelected   MULLE_OBJC_THREADSAFE_METHOD;

@end


@interface NSObject ( UIPureWindow)

- (BOOL) __isUIPureWindow   MULLE_OBJC_THREADSAFE_METHOD;

@end



#if ! defined( UI_WINDOW_LOG_DISABLED)

#define UIWindowLog( format, ...)                                           \
do                                                                          \
{                                                                           \
   assert( [self __isUIPureWindow]);                                        \
   if( self->_debuggingFlags & UIWindowDebug)                               \
      mulleui_log_object_method( self, (char *) __PRETTY_FUNCTION__,        \
                                       (char *) format, ## __VA_ARGS__);    \
}                                                                           \
while( 0)

#define UIWindowLogVerbose( format, ...)                                    \
do                                                                          \
{                                                                           \
   assert( [self __isUIPureWindow]);                                        \
   if( self->_debuggingFlags & UIWindowDebugVerbose)                        \
      mulleui_log_object_method( self, (char *) __PRETTY_FUNCTION__,        \
                                       (char *) format, ## __VA_ARGS__);    \
}                                                                           \
while( 0)


#define UIWindowRenderLog( format, ...)                                     \
do                                                                          \
{                                                                           \
   assert( [self __isUIPureWindow]);                                        \
   if( self->_debuggingFlags & UIWindowDebugRender)                         \
      mulleui_log_object_method( self, (char *) __PRETTY_FUNCTION__,        \
                                       (char *) format, ## __VA_ARGS__);    \
}                                                                           \
while( 0)

#define UIWindowRenderLogVerbose( format, ...)                              \
do                                                                          \
{                                                                           \
   assert( [self __isUIPureWindow]);                                        \
   if( self->_debuggingFlags & UIWindowDebugRenderVerbose)                  \
      mulleui_log_object_method( self, (char *) __PRETTY_FUNCTION__,        \
                                       (char *) format, ## __VA_ARGS__);    \
}                                                                           \
while( 0)

#define UIWindowThreadLog( format, ...)                                     \
do                                                                          \
{                                                                           \
   assert( [self __isUIPureWindow]);                                        \
   if( self->_debuggingFlags & UIWindowDebugThread)                         \
      mulleui_log_object_method( self, (char *) __PRETTY_FUNCTION__,        \
                                       (char *) format, ## __VA_ARGS__);    \
}                                                                           \
while( 0)


#define UIWindowLayoutLog( format, ...)                                     \
do                                                                          \
{                                                                           \
   assert( [self __isUIPureWindow]);                                        \
   if( self->_debuggingFlags & UIWindowDebugLayout)                         \
      mulleui_log_object_method( self, (char *) __PRETTY_FUNCTION__,        \
                                       (char *) format, ## __VA_ARGS__);    \
}                                                                           \
while( 0)

#define UIWindowThreadLogVerbose( format, ...)                              \
do                                                                          \
{                                                                           \
   assert( [self __isUIPureWindow]);                                        \
   if( self->_debuggingFlags & UIWindowDebugThreadVerbose)                  \
      mulleui_log_object_method( self, (char *) __PRETTY_FUNCTION__,        \
                                       (char *) format, ## __VA_ARGS__);    \
}                                                                           \
while( 0)


#define UIWindowSwapLog( format, ...)                                       \
do                                                                          \
{                                                                           \
   assert( [self __isUIPureWindow]);                                        \
   if( self->_debuggingFlags & UIWindowDebugSwap)                           \
      mulleui_log_object_method( self, (char *) __PRETTY_FUNCTION__,        \
                                       (char *) format, ## __VA_ARGS__);    \
}                                                                           \
while( 0)


#define UIWindowDisplayBitsLog( format, ...)                                \
do                                                                          \
{                                                                           \
   assert( [self __isUIPureWindow]);                                        \
   if( self->_debuggingFlags & UIWindowDebugDisplayBits)                    \
      mulleui_log_object_method( self, (char *) __PRETTY_FUNCTION__,        \
                                       (char *) format, ## __VA_ARGS__);    \
}                                                                           \
while( 0)


#define UIWindowDisplayBitsLogVerbose( format, ...)                         \
do                                                                          \
{                                                                           \
   assert( [self __isUIPureWindow]);                                        \
   if( self->_debuggingFlags & UIWindowDebugDisplayBitsVerbose)             \
      mulleui_log_object_method( self, (char *) __PRETTY_FUNCTION__,        \
                                       (char *) format, ## __VA_ARGS__);    \
}                                                                           \
while( 0)


#define UIWindowRefreshBitsLog( format, ...)                                \
do                                                                          \
{                                                                           \
   assert( [self __isUIPureWindow]);                                        \
   if( self->_debuggingFlags & UIWindowDebugRefreshBits)                    \
      mulleui_log_object_method( self, (char *) __PRETTY_FUNCTION__,        \
                                       (char *) format, ## __VA_ARGS__);    \
}                                                                           \
while( 0)


#define UIWindowEventLog( event, format, ...)                               \
do                                                                          \
{                                                                           \
   assert( [self __isUIPureWindow]);                                        \
   if( self->_debuggingFlags & UIWindowDebugEvent)                          \
      if( ! event || ([event eventType] & ~(UIEventTypeMotion|UIEventTypeTracking)))     \
         mulleui_log_object_method( self, (char *) __PRETTY_FUNCTION__,     \
                                          (char *) format, ## __VA_ARGS__); \
}                                                                           \
while( 0)


#define UIWindowEventLogVerbose( event, format, ...)                        \
do                                                                          \
{                                                                           \
   assert( [self __isUIPureWindow]);                                        \
   if( self->_debuggingFlags & UIWindowDebugEventVerbose)                   \
      if( ! event || ([event eventType] & ~(UIEventTypeMotion|UIEventTypeTracking)))     \
         mulleui_log_object_method( self, (char *) __PRETTY_FUNCTION__,     \
                                          (char *) format, ## __VA_ARGS__); \
}                                                                           \
while( 0)

#define UIWindowMouseTrackingEventLog( event, format, ...)                  \
do                                                                          \
{                                                                           \
   assert( [self __isUIPureWindow]);                                        \
   if( self->_debuggingFlags & UIWindowDebugMouseTrackingEvent)             \
      if( ! event || [event eventType] == UIEventTypeTracking)              \
         mulleui_log_object_method( self, (char *) __PRETTY_FUNCTION__,     \
                                          (char *) format, ## __VA_ARGS__); \
}                                                                           \
while( 0)


#define UIWindowMouseMotionEventLog( event, format, ...)                    \
do                                                                          \
{                                                                           \
   assert( [self __isUIPureWindow]);                                        \
   if( self->_debuggingFlags & UIWindowDebugMouseMotionEvent)               \
      if( ! event || [event eventType] == UIEventTypeMotion)                \
         mulleui_log_object_method( self, (char *) __PRETTY_FUNCTION__,     \
                                          (char *) format, ## __VA_ARGS__); \
}                                                                           \
while( 0)

#define UIWindowWindowEventLog( format, ...)                                \
do                                                                          \
{                                                                           \
   assert( [self __isUIPureWindow]);                                        \
   if( self->_debuggingFlags & UIWindowDebugWindowEvent)                    \
      mulleui_log_object_method( self, (char *) __PRETTY_FUNCTION__,        \
                                       (char *) format, ## __VA_ARGS__);    \
}                                                                           \
while( 0)


#else

#define UIWindowLog( format, ...)                           do {} while( 0)
#define UIWindowLogVerbose( format, ...)                    do {} while( 0)
#define UIWindowRenderLog( format, ...)                     do {} while( 0)
#define UIWindowRenderLogVerbose( format, ...)              do {} while( 0)
#define UIWindowThreadLog( format, ...)                     do {} while( 0)
#define UIWindowThreadLogVerbose( format, ...)              do {} while( 0)
#define UIWindowSwapLog( format, ...)                       do {} while( 0)
#define UIWindowDisplayBitsLog( format, ...)                do {} while( 0)
#define UIWindowDisplayBitsLogVerbose( format, ...)         do {} while( 0)
#define UIWindowRefreshBitsLog( format, ...)                do {} while( 0)
#define UIWindowEventLog( event, format, ...)               do {} while( 0)
#define UIWindowEventLogVerbose( event, format, ...)        do {} while( 0)
#define UIWindowMouseTrackingEventLog( event, format, ...)  do {} while( 0)
#define UIWindowMouseMotionEventLog( event, format, ...)    do {} while( 0)
#define UIWindowWindowEventLog( format, ...)                do {} while( 0)

#endif


