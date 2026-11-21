//
//  main-cairo-graphics-context.m
//  demo
//
//  Cairo as the window's graphics context, without NanoVG.
//
//  The other Cairo demo (main-cairo-window-triangle.m) keeps the normal
//  NanoVG/OpenGL window context and blits a Cairo bitmap into it. This demo
//  goes one step further: CGCairoGraphicsContext is a real CGContext subclass
//  whose drawing function table is CGCairoFunctionTable. MulleCG drawing calls
//  go directly to Cairo; no NanoVG command is issued.
//
//  How the window is tied in:
//
//      UIPureWindow
//          |
//          |  creates CGCairoGraphicsContext like any other window context
//          v
//      CGCairoGraphicsContext
//          |
//          |  owns a cairo_image_surface_t sized to the framebuffer
//          |  runs the Cairo function table between beginRender/endRender
//          v
//      GL presenter (demo-local)
//          |
//          |  upload Cairo image -> one texture -> fullscreen quad
//          |  -> glfwSwapBuffers
//          v
//      native window
//
//  If no GL context is available, the context falls back to
//  [OSWindow os_presentRGBABytes:size:] (the X11/Wayland software blit).
//  The Cairo drawing path is platform-neutral; the GL presenter is a
//  deliberate demo shortcut in CGCairoGraphicsContext.m. A production
//  version should move it behind the abstraction in
//  MulleCGCairo/ANALYSIS-CAIRO-WINDOW-BACKEND.md.
//
//  Caveat: this still uses a GLFW window with a GL context, because UIPureWindow
//  and CGContext expect one. The GL context is used only for presentation;
//  Cairo still rasterizes into its own image surface.
//
#define _GNU_SOURCE

#import "import-private.h"
#import "MulleUIPureWindow.h"

#import "CGCairoGraphicsContext.h"

#include "ui-application-glue.inc"

#include <math.h>
#include <stdio.h>
#include <string.h>

#ifndef M_PI
# define M_PI   3.14159265358979323846
#endif

#define WINDOW_WIDTH      640.0
#define WINDOW_HEIGHT     480.0
#define FRAMES_PER_TURN   120.0

static NSUInteger   s_screenshotFrame;


static UIWindowDisplayBits
   display( UIPureWindow *window,
            id <UIGraphicsContext> context,
            struct CGFrameInfo *frameInfo,
            UIWindowDisplayBits displayBits)
{
   CGContext      *cgContext;
   CGPixelSize    framebufferSize;
   CGRect         canvas;
   CGPoint        center;
   CGColor        background;
   CGColor        triangleColor;
   double         angle;
   double         halfBase;
   double         radius;
   NSUInteger     frame;

   (void) window;
   (void) displayBits;

   framebufferSize = CGFrameInfoGetFramebufferSize( frameInfo);
   if( framebufferSize.width < 1 || framebufferSize.height < 1)
      return( UIWindowDisplayDidAnimate);

   cgContext = (CGContext *) context;
   canvas    = CGRectMake( 0.0, 0.0,
                           (CGFloat) framebufferSize.width,
                           (CGFloat) framebufferSize.height);

   //
   // Paint an opaque background every frame. This also makes the Cairo image
   // surface independent of the window's initial clear policy.
   //
   background = CGColorMakeWithHexColor( 0x10121AFF);
   CGContextBeginPath( cgContext);
   CGContextRect( cgContext, canvas);
   CGContextFillColor( cgContext, background);
   CGContextFill( cgContext);

   center = CGPointMake( canvas.size.width / 2.0,
                         canvas.size.height / 2.0);
   radius = ((canvas.size.width < canvas.size.height)
             ? canvas.size.width : canvas.size.height) * 0.35;
   halfBase = radius * 0.75;

   frame = [context numberOfFrames];
   angle = 2.0 * M_PI * fmod( (double) frame, FRAMES_PER_TURN) / FRAMES_PER_TURN;

   triangleColor = CGColorMakeWithHexColor( 0xFF4060FF);

   CGContextSave( cgContext);
   {
      CGContextTranslate( cgContext, center);
      CGContextRotate( cgContext, angle);

      CGContextBeginPath( cgContext);
      CGContextMoveTo( cgContext, CGPointMake( 0.0, -radius));
      CGContextLineTo( cgContext, CGPointMake( halfBase, radius * 0.5));
      CGContextLineTo( cgContext, CGPointMake( -halfBase, radius * 0.5));
      CGContextClosePath( cgContext);

      CGContextFillColor( cgContext, triangleColor);
      CGContextFill( cgContext);
   }
   CGContextRestore( cgContext);

   return( UIWindowDisplayDidAnimate);
}


static UIWindowDisplayBits
   didRender( UIPureWindow *window,
              id <UIGraphicsContext> context,
              struct CGFrameInfo *frameInfo,
              UIWindowDisplayBits displayBits)
{
   CGCairoGraphicsContext   *cairoContext;

   (void) window;
   (void) frameInfo;

   if( ! s_screenshotFrame)
      return( displayBits);

   if( [context numberOfFrames] < s_screenshotFrame)
      return( displayBits);

   cairoContext = (CGCairoGraphicsContext *) context;
   if( [cairoContext writePNGUTF8String:"cairo-graphics-context.png"])
      fprintf( stderr, "cairo-graphics-context: wrote cairo-graphics-context.png\n");
   else
      fprintf( stderr, "cairo-graphics-context: could not write screenshot\n");

   exit( 0);
   return( displayBits);
}


int   main( int argc, char *argv[])
{
   UIApplication   *app;
   UIPureWindow    *window;
   NSUInteger      styleMask;
   int             i;

   for( i = 1; i < argc; i++)
   {
      if( argv[ i] && ! strcmp( argv[ i], "--screenshot"))
      {
         s_screenshotFrame = 30;
         setenv( "MULLE_CAIRO_NO_PRESENT", "1", 1);
         argv[ i]          = NULL;
      }
   }

   //
   // The window has a GL context (so CGContext's normal initialization path
   // runs), but the Cairo context draws into its own image surface. The
   // demo-local GL presenter uploads that image and draws one textured quad;
   // the normal GLFW swap then presents it. The software blit remains the
   // fallback when no GL context is available.
   //
   [UIPureWindow setOSGraphicsHints:GLFWGraphicsHintsDefault];
   [UIPureWindow setOSGraphicsContextClass:[CGCairoGraphicsContext class]];

   styleMask = UIWindowStyleMaskNonRetained | UIWindowStyleNoView;

   app    = [UIApplication sharedInstance];
   window = [UIPureWindow windowWithFrame:CGRectMake( 0.0, 0.0,
                                                      WINDOW_WIDTH,
                                                      WINDOW_HEIGHT)
                          titleUTF8String:"Cairo Graphics Context"
                                styleMask:styleMask];
   if( ! window)
   {
      fprintf( stderr, "cairo-graphics-context: could not create window\n");
      return( 1);
   }

   [window setFrameCallback:display];
   [window setDidRenderFrameCallback:didRender];
   [window setFrameRateHz:30.0];

   return( [app runWindow:window]);
}
