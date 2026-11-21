#include <stdlib.h>

#import <MulleUIPureWindow/MulleUIPureWindow.h>
#include "../fake-ui-application-glue.inc"


// UIPureWindowDumpFrameAtFrame parsing, UIPureWindowExitAfterDump and the
// selector-over-flag precedence, observed through -maxRenderedFrames (which
// the exit-after-dump feature sets to the last selected frame).

static UIPureWindow   *makeWindow( char *dumpFrames, char *exitAfterDump)
{
   // putenv keeps the passed buffer, so use persistent storage
   static char   dumpFrameEnv[ 256];
   static char   exitDumpEnv[ 256];

   if( dumpFrames)
   {
      sprintf( dumpFrameEnv, "UIPureWindowDumpFrameAtFrame=%s", dumpFrames);
      putenv( dumpFrameEnv);
   }
   else
      putenv( "UIPureWindowDumpFrameAtFrame=");

   if( exitAfterDump)
   {
      sprintf( exitDumpEnv, "UIPureWindowExitAfterDump=%s", exitAfterDump);
      putenv( exitDumpEnv);
   }
   else
      putenv( "UIPureWindowExitAfterDump=");

   return( [UIPureWindow windowWithFrame:CGRectMake( 0, 0, 100, 50)
                        titleUTF8String:"dump-frames"
                              styleMask:UIWindowStyleMaskNonRetained]);
}


static int   expectMaxFrames( char *dumpFrames, char *exitAfterDump,
                              NSUInteger expected)
{
   UIPureWindow   *window;

   window = makeWindow( dumpFrames, exitAfterDump);
   if( ! window)
   {
      fprintf( stderr, "failed to create window\n");
      return( 1);
   }
   if( [window maxRenderedFrames] != expected)
   {
      fprintf( stderr, "dumpFrames %s exit %s: expected maxRenderedFrames %tu, got %tu\n",
                       dumpFrames ? dumpFrames : "(null)",
                       exitAfterDump ? exitAfterDump : "(null)",
                       expected, [window maxRenderedFrames]);
      return( 1);
   }
   return( 0);
}


int   main( void)
{
   // single frame (acceptance criterion 1)
   if( expectMaxFrames( "20", "YES", 20))
      return( 1);

   // range (acceptance criterion 2)
   if( expectMaxFrames( "20..40", "YES", 40))
      return( 1);

   // sparse list (acceptance criterion 3)
   if( expectMaxFrames( "20,40,60", "YES", 60))
      return( 1);

   // mixed list and range
   if( expectMaxFrames( "20..40,100,160", "YES", 160))
      return( 1);

   // invalid tokens ignored, still exits after the last valid frame
   // (acceptance criterion 5)
   if( expectMaxFrames( "abc,20,,40,xyz", "YES", 40))
      return( 1);

   // surrounding whitespace is tolerated
   if( expectMaxFrames( " 20 , 40 ", "YES", 40))
      return( 1);

   // without the exit flag the selection does not set maxRenderedFrames
   // (acceptance criterion 6: unset exit behavior unchanged)
   if( expectMaxFrames( "20,40,60", NULL, 0))
      return( 1);

   // unset selector unchanged
   if( expectMaxFrames( NULL, "YES", 0))
      return( 1);

   return( 0);
}
