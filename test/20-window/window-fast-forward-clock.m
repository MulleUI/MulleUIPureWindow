#include <stdlib.h>
#include <math.h>

#import <MulleUIPureWindow/MulleUIPureWindow.h>
#include "../fake-ui-application-glue.inc"


// Regression for BUGREPORT-fast-forward-uses-wall-clock.md:
// during --mulleui-fast-forward the frame callback must see CGFrameInfo.now
// advance by 1/frameRate per skipped frame, not the wall clock.

static NSUInteger            framesSeen;
static mulle_absolutetime_t  firstNow;
static mulle_absolutetime_t  lastNow;
static double                minDelta;
static double                maxDelta;
static mulle_absolutetime_t  previousNow;


static UIWindowDisplayBits   recordFrameCallback( UIPureWindow *window,
                                                  id <UIGraphicsContext> context,
                                                  struct CGFrameInfo *frameInfo,
                                                  UIWindowDisplayBits displayBits)
{
   if( ! framesSeen)
   {
      firstNow    = frameInfo->now;
      previousNow = frameInfo->now;
      minDelta    = 1e9;
      maxDelta    = -1e9;
   }
   else
   {
      double   delta;

      delta = (double) (frameInfo->now - previousNow);
      if( delta < minDelta)
         minDelta = delta;
      if( delta > maxDelta)
         maxDelta = delta;
      previousNow = frameInfo->now;
   }
   lastNow = frameInfo->now;
   framesSeen++;
   return( displayBits);
}


int   main( void)
{
   static char   ffEnv[ 64];
   static char   rateEnv[ 64];
   UIPureWindow   *window;
   FakeApplication *app;
   double          expected;

   // deterministic simulated clock: 60 Hz, 100 skipped frames
   sprintf( ffEnv, "UIPureWindowFastForwardFrames=100");
   putenv( ffEnv);
   sprintf( rateEnv, "UIPureWindowFrameRate=60");
   putenv( rateEnv);

   window = [UIPureWindow windowWithFrame:CGRectMake( 0, 0, 100, 50)
                        titleUTF8String:"fast-forward-clock"
                              styleMask:UIWindowStyleMaskNonRetained];
   if( ! window)
   {
      mulle_fprintf( stderr, "window creation failed\n");
      return( 1);
   }

   [window setFrameCallback:recordFrameCallback];

   // keep one application reference: [FakeApplication sharedInstance] is not a
   // stable singleton across calls in the test harness
   app = [FakeApplication sharedInstance];

   // adding the window drives the fast-forward, which calls the frame callback
   [app addWindow:window];

   if( framesSeen != 100)
   {
      mulle_fprintf( stderr, "expected 100 fast-forward frames, saw %tu\n", framesSeen);
      return( 1);
   }

   expected = 1.0 / 60.0;

   // the total elapsed simulated time must match 100 frames at 60 Hz
   if( fabs( (double) (lastNow - firstNow) - 99.0 * expected) > 0.001)
   {
      mulle_fprintf( stderr, "total simulated time %.6f, expected %.6f\n",
                     (double) (lastNow - firstNow), 99.0 * expected);
      return( 1);
   }

   // every per-frame delta must be 1/60, not a wall-clock delta
   if( fabs( minDelta - expected) > 0.001 ||
       fabs( maxDelta - expected) > 0.001)
   {
      mulle_fprintf( stderr, "frame time deltas %.6f..%.6f, expected %.6f\n",
                     minDelta, maxDelta, expected);
      return( 1);
   }

   // TODO: continuity across the simulated-to-real transition (a _timeOffset
   // in UIApplication) is not implemented yet; the post-skip clock may jump.

   return( 0);
}
