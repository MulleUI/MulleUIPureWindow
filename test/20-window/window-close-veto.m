#include <MulleUIPureWindow/MulleUIPureWindow.h>
#include "../fake-ui-application-glue.inc"


//
// A delegate that turns down the first `refusalsLeft` close requests and
// counts how often it was asked.
//
@interface VetoDelegate : NSObject < UIWindowDelegate>
{
   NSUInteger   _asks;
   NSUInteger   _refusalsLeft;
}

- (void) setRefusalsLeft:(NSUInteger) value;
- (NSUInteger) asks;

@end


@implementation VetoDelegate

- (void) setRefusalsLeft:(NSUInteger) value
{
   _refusalsLeft = value;
}

- (NSUInteger) asks
{
   return( _asks);
}

- (BOOL) windowShouldClose:(id <UIWindow>) window
{
   _asks++;
   if( _refusalsLeft)
   {
      _refusalsLeft--;
      return( NO);
   }
   return( YES);
}

@end


static char  *closeUTF8String( UIPureWindow *window)
{
   return( [window shouldClose] ? "close" : "stay");
}


int main( int argc, char *argv[])
{
   UIPureWindow   *window;
   FakeOSWindow   *osWindow;
   VetoDelegate   *delegate;
   id             plainDelegate;

   window   = [UIPureWindow windowWithFrame:CGRectMake( 100, 100, 800, 600)];
   osWindow = (FakeOSWindow *) [window OSWindow];

   // nobody to ask
   [osWindow os_requestClose];
   printf( "no delegate:           %s\n", closeUTF8String( window));

   // a delegate without the message is a delegate that accepts
   plainDelegate = [NSObject instance];
   [window setDelegate:plainDelegate];
   [osWindow os_requestClose];
   printf( "delegate without msg:  %s\n", closeUTF8String( window));

   // a delegate that refuses the first request
   delegate = [VetoDelegate instance];
   [delegate setRefusalsLeft:1];
   [window setDelegate:delegate];

   [osWindow os_requestClose];
   printf( "first request:         %s\n", closeUTF8String( window));
   printf( "asked:                 %lu\n", (unsigned long) [delegate asks]);
   printf( "request withdrawn:     %s\n", [osWindow os_windowShouldClose] ? "no" : "yes");

   // the withdrawal is what keeps the delegate from being asked every frame
   printf( "polled again:          %s\n", closeUTF8String( window));
   printf( "asked:                 %lu\n", (unsigned long) [delegate asks]);

   // the user asks again, this time the delegate agrees
   [osWindow os_requestClose];
   printf( "second request:        %s\n", closeUTF8String( window));
   printf( "asked:                 %lu\n", (unsigned long) [delegate asks]);

   // and one that never agrees, every request is asked again
   [delegate setRefusalsLeft:3];
   [osWindow os_requestClose];
   printf( "refusing 1:            %s\n", closeUTF8String( window));
   [osWindow os_requestClose];
   printf( "refusing 2:            %s\n", closeUTF8String( window));
   [osWindow os_requestClose];
   printf( "refusing 3:            %s\n", closeUTF8String( window));
   printf( "asked:                 %lu\n", (unsigned long) [delegate asks]);
   printf( "request withdrawn:     %s\n", [osWindow os_windowShouldClose] ? "no" : "yes");

   // taking the delegate away accepts everything again
   [window setDelegate:nil];
   [osWindow os_requestClose];
   printf( "delegate removed:      %s\n", closeUTF8String( window));

   return( 0);
}
