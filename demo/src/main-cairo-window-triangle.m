//
//  main-cairo-window-triangle.m
//  demo
//
//  Quick bridge demo: draw with Cairo inside a MulleUIPureWindow.
//
//  This is deliberately a small blueprint, not the final Cairo UI backend.
//  It shows the minimal seam between a Cairo CPU canvas and a MulleUI
//  window that is already backed by NanoVG/OpenGL:
//
//      UIPureWindow frame callback
//          |
//          v
//      private cairo_image_surface_t   (CPU, no display, no GPU)
//          |
//          |  Cairo ARGB32/RGB24 pixels are converted to RGBA bytes
//          v
//      struct CGBitmap                 (MulleCG's bitmap description)
//          |
//          |  +[CGImage imageWithBitmap:...]
//          |  -[UIGraphicsDrawing blitRect:image:scale:]
//          v
//      window CGContext / NanoVG / OpenGL
//
//  The interesting part is that the Cairo drawing code does not know about
//  the window at all. It renders into a normal Cairo image surface, exactly
//  like the headless demos in MulleCGCairo. The MulleUI window context is
//  only used as a presenter for the resulting bitmap.
//
//  Why this is not a proper Cairo backend:
//
//  - There is still a NanoVG/OpenGL window context underneath. Cairo is only
//    producing pixels, not owning the window's drawable.
//  - Every frame does a CPU rasterize followed by an upload to a NanoVG
//    texture. That is fine for a demo, but it is not a zero-copy backend.
//  - This binary must not link MulleCGCairo's CGContext(cairo) category,
//    because that category overrides CGContext's backend initializer. Mixing
//    that override with the NanoVG/GL window context in one process is not
//    safe. This demo therefore talks to Cairo through the plain C API and
//    lets MulleCG/NanoVG keep owning the window context.
//
//  The long-term Cairo window backend should teach CGContext(cairo) to use a
//  native Cairo surface (or a Cairo GL surface) and implement the window
//  render lifecycle, framebuffer readback, and image/texture methods. Until
//  then, this file is the shortest useful demonstration.
//
#define _GNU_SOURCE

#import "import-private.h"
#import "MulleUIPureWindow.h"

#import <MulleUIBase/UIGraphicsDrawing.h>
#import <MulleImage/UIBitmapImage.h>

#include <cairo/cairo.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

//
// The PureWindow demo project ships these two includes locally. They install
// the GLFW OS window class and parse the standard --gl3/--osmesa/... options,
// so this demo behaves like the other PureWindow demos.
//
#include "ui-application-glue.inc"
#include "graphics-hints.inc"

#ifndef M_PI
# define M_PI   3.14159265358979323846
#endif

#define WINDOW_WIDTH      640.0
#define WINDOW_HEIGHT     480.0
#define WINDOW_FRAME_HZ   30.0

//
// One full revolution every two seconds at 60 frames/second, or every
// four seconds at 30 frames/second. The exact speed is not important; this
// just makes it obvious that the animation is running.
//
#define FRAMES_PER_TURN   120.0

//
// If set, the demo writes one PNG and exits. This is useful for automated
// verification on a headless box (e.g. under Xvfb):
//
//    ./kitchen/Debug/cairo-window-triangle --screenshot
//
static NSUInteger   s_screenshotFrame;


//
// Convert Cairo's native-endian RGB24 surface to MulleCG's RGBA byte layout.
//
// Cairo's CAIRO_FORMAT_RGB24 represents each pixel as a native 32-bit value
// 0xXXRRGGBB (X is padding). On little-endian machines the bytes in memory
// are B,G,R,X; on big-endian machines they are X,R,G,B. NanoVG's
// MulleCG's RGBA texture upload path wants R,G,B,A.
//
// We allocate a fresh buffer instead of trying to trick Cairo into RGBA
// layout. That keeps the demo portable and makes ownership obvious: the
// caller owns the returned buffer with free().
//
static unsigned char   *
   copy_cairo_rgb24_to_rgba( cairo_surface_t *surface)
{
   unsigned char   *dst;
   unsigned char   *src;
   int             height;
   int             stride;
   int             width;
   int             x;
   int             y;

   cairo_surface_flush( surface);

   src    = cairo_image_surface_get_data( surface);
   stride = cairo_image_surface_get_stride( surface);
   width  = cairo_image_surface_get_width( surface);
   height = cairo_image_surface_get_height( surface);

   if( ! src || width <= 0 || height <= 0)
      return( NULL);

   dst = malloc( (size_t) width * (size_t) height * 4);
   if( ! dst)
      return( NULL);

   for( y = 0; y < height; y++)
   {
      unsigned char   *s;
      unsigned char   *d;

      s = src + (size_t) y * (size_t) stride;
      d = dst + (size_t) y * (size_t) width * 4;

      for( x = 0; x < width; x++)
      {
#if defined( __BYTE_ORDER__) && __BYTE_ORDER__ == __ORDER_BIG_ENDIAN__
         d[ 0] = s[ 1];    // R
         d[ 1] = s[ 2];    // G
         d[ 2] = s[ 3];    // B
#else
         d[ 0] = s[ 2];    // R
         d[ 1] = s[ 1];    // G
         d[ 2] = s[ 0];    // B
#endif
         d[ 3] = 0xFF;     // opaque; the demo background is opaque

         s += 4;
         d += 4;
      }
   }

   return( dst);
}


//
// Draw a Gouraud-shaded triangle with Cairo's mesh pattern.
//
// This mirrors test/40-demo/rotate-triangle.m in MulleCGCairo, but uses the
// raw Cairo API so this binary does not need to link the Cairo CGContext
// category. The surface is already sized in physical pixels, so all
// coordinates here are pixel coordinates.
//
static void
   draw_cairo_triangle( cairo_t *cr,
                        double width,
                        double height,
                        double angle)
{
   cairo_pattern_t   *mesh;
   double            halfBase;
   double            radius;

   //
   // The triangle should stay inside the window for any aspect ratio.
   // 0.35 leaves a comfortable border.
   //
   radius   = ((width < height) ? width : height) * 0.35;
   halfBase = radius * 0.75;

   //
   // Clear the whole Cairo surface. cairo_paint() paints the current source
   // over the entire clip region, which is the whole surface here.
   //
   cairo_set_source_rgb( cr, 0.08, 0.09, 0.12);
   cairo_paint( cr);

   cairo_save( cr);
   {
      cairo_translate( cr, width / 2.0, height / 2.0);
      cairo_rotate( cr, angle);

      //
      // Build the triangle path. The apex points up before rotation.
      //
      cairo_new_path( cr);
      cairo_move_to( cr, 0.0, -radius);
      cairo_line_to( cr, halfBase, radius * 0.5);
      cairo_line_to( cr, -halfBase, radius * 0.5);
      cairo_close_path( cr);

      //
      // Cairo mesh patterns are the CPU equivalent of OpenGL per-vertex
      // interpolation. A single triangular patch with three corner colors
      // gives us the classic Gouraud triangle.
      //
      mesh = cairo_pattern_create_mesh();
      cairo_mesh_pattern_begin_patch( mesh);
      cairo_mesh_pattern_move_to( mesh, 0.0, -radius);
      cairo_mesh_pattern_line_to( mesh, halfBase, radius * 0.5);
      cairo_mesh_pattern_line_to( mesh, -halfBase, radius * 0.5);
      cairo_mesh_pattern_set_corner_color_rgb( mesh, 0, 1.00, 0.20, 0.10);
      cairo_mesh_pattern_set_corner_color_rgb( mesh, 1, 0.10, 1.00, 0.30);
      cairo_mesh_pattern_set_corner_color_rgb( mesh, 2, 0.20, 0.35, 1.00);
      cairo_mesh_pattern_end_patch( mesh);

      cairo_set_source( cr, mesh);
      cairo_pattern_destroy( mesh);
      cairo_fill( cr);
   }
   cairo_restore( cr);
}


//
// The actual UIPureWindow frame callback.
//
// By the time this is called, UIPureWindowDefaultRawFrameCallback has already
// called -beginRender:, cleared the framebuffer, and wrapped us in an
// autorelease pool. We are therefore free to draw into the window context.
//
// Our job is:
//   1. allocate a Cairo image surface matching the framebuffer
//   2. draw the triangle with Cairo
//   3. convert Cairo pixels to RGBA
//   4. blit the RGBA bitmap into the window context
//
// The blit uses the existing UIGraphicsDrawing convenience method, which
// creates a NanoVG texture from the bitmap and copies it into the window
// framebuffer. This is the "rudimentary blit support" this demo is built
// around. We use blitRect:image:scale: instead of fillRect:bitmap:scale:
// because the latter draws a debug rectangle around the bitmap in DEBUG
// builds.
//
static UIWindowDisplayBits
   display( UIPureWindow *window,
            id <UIGraphicsContext> context,
            struct CGFrameInfo *frameInfo,
            UIWindowDisplayBits displayBits)
{
   struct CGBitmap        bitmap;
   struct CGBitmapInfo    bitmapInfo;
   struct CGPixelSize     framebufferSize;
   cairo_surface_t        *surface;
   cairo_t                *cr;
   CGImage                *image;
   CGRect                 contentRect;
   unsigned char          *rgba;
   double                 angle;
   NSUInteger             frame;

   (void) window;
   (void) displayBits;

   //
   // The framebuffer size is in physical pixels. The content rect is in
   // logical window points. On a HiDPI display these differ; the blit below
   // scales the pixel canvas into the logical rectangle.
   //
   framebufferSize = CGFrameInfoGetFramebufferSize( frameInfo);
   contentRect     = CGFrameInfoGetContentRect( frameInfo);

   if( framebufferSize.width < 1 || framebufferSize.height < 1)
      return( UIWindowDisplayDidAnimate);

   //
   // Create a throw-away CPU surface for this frame. A production backend
   // would cache the surface and only recreate it on resize; for a blueprint
   // the simple version is easier to follow and to debug.
   //
   surface = cairo_image_surface_create( CAIRO_FORMAT_RGB24,
                                         (int) framebufferSize.width,
                                         (int) framebufferSize.height);
   if( cairo_surface_status( surface) != CAIRO_STATUS_SUCCESS)
   {
      fprintf( stderr, "cairo-window-triangle: could not create surface: %s\n",
                       cairo_status_to_string( cairo_surface_status( surface)));
      cairo_surface_destroy( surface);
      return( UIWindowDisplayDidAnimate);
   }

   cr = cairo_create( surface);
   if( cairo_status( cr) != CAIRO_STATUS_SUCCESS)
   {
      fprintf( stderr, "cairo-window-triangle: could not create context: %s\n",
                       cairo_status_to_string( cairo_status( cr)));
      cairo_destroy( cr);
      cairo_surface_destroy( surface);
      return( UIWindowDisplayDidAnimate);
   }

   //
   // Drive the animation from the window's frame counter, not from wall
   // clock time. That makes the animation deterministic and easy to inspect
   // frame by frame.
   //
   frame = [context numberOfFrames];
   angle = 2.0 * M_PI * fmod( (double) frame, FRAMES_PER_TURN) / FRAMES_PER_TURN;

   draw_cairo_triangle( cr,
                        (double) framebufferSize.width,
                        (double) framebufferSize.height,
                        angle);

   cairo_destroy( cr);

   //
   // cairo_surface_flush() is called inside the converter before we read
   // the pixels, so the Cairo drawing is fully visible to the CPU.
   //
   rgba = copy_cairo_rgb24_to_rgba( surface);
   cairo_surface_destroy( surface);

   if( ! rgba)
   {
      fprintf( stderr, "cairo-window-triangle: could not convert Cairo pixels\n");
      return( UIWindowDisplayDidAnimate);
   }

   //
   // CGBitmap does not own the bytes when the allocator argument is NULL.
   // We free the buffer ourselves after the blit. The blit uploads the
   // pixels into a NanoVG texture synchronously, so freeing afterwards is
   // safe.
   //
   bitmapInfo = CGBitmapInfoMakeWHRGBABytes( framebufferSize.width,
                                             framebufferSize.height);
   bitmap     = CGBitmapMake( rgba, bitmapInfo, NULL);

   //
   // Wrap the bitmap in a CGImage so that we can use the image-based blit
   // path. The image uploads the pixels into the current NanoVG context.
   //
   image = [CGImage imageWithBitmap:bitmap
                       textureFlags:0
                            context:(CGContext *) context];

   //
   // Scale YES means "fit the image into the destination rectangle". This
   // keeps the demo correct when the window is resized or when the logical
   // and physical sizes differ.
   //
   if( image)
      [(id <UIGraphicsDrawing>) context blitRect:contentRect
                                            image:image
                                            scale:YES];

   free( rgba);

   //
   // UIWindowDisplayDidAnimate asks the window loop for another frame. The
   // UIWindow implementation translates this into UIWindowDisplayNeedsNextFrame.
   //
   return( UIWindowDisplayDidAnimate);
}


//
// Optional one-shot screenshot, run after the frame has been drawn but before
// the buffers are swapped. -framebufferBitmap reads the currently bound
// default framebuffer, so no extra context activation is needed.
//
static UIWindowDisplayBits
   didRender( UIPureWindow *window,
              id <UIGraphicsContext> context,
              struct CGFrameInfo *frameInfo,
              UIWindowDisplayBits displayBits)
{
   struct CGBitmap   bitmap;
   CGPixelRect       rect;
   UIBitmapImage     *image;

   (void) window;

   if( ! s_screenshotFrame)
      return( displayBits);

   if( [context numberOfFrames] < s_screenshotFrame)
      return( displayBits);

   //
   // Read the default framebuffer directly. We already have the frame info
   // from the render callback, so there is no need to ask the context for its
   // mutable current-frame state (which may have been updated by -endRender:).
   //
   rect   = CGPixelRectMakeWithPixelSize( frameInfo->window.framebufferSize);
   bitmap = [context readFramebufferBitmap:rect
                     framebufferBitmapType:CGFramebufferRGBABytes
                                 allocator:NULL];
   if( CGBitmapIsNull( bitmap))
   {
      fprintf( stderr, "cairo-window-triangle: could not read framebuffer\n");
      exit( 1);
   }

   image = [UIBitmapImage imageWithBitmap:bitmap
                             freeWhenDone:YES];
   if( image && [image writeToPNGUTF8String:"cairo-window-triangle.png"])
      fprintf( stderr, "cairo-window-triangle: wrote cairo-window-triangle.png\n");
   else
      fprintf( stderr, "cairo-window-triangle: could not write screenshot\n");

   //
   // The demo is done. Exiting here also avoids relying on a window manager
   // or a human closing the window in automated tests.
   //
   exit( 0);
   return( displayBits);
}


int   main( int argc, char *argv[])
{
   UIOSWindowGraphicsHints   hints;
   UIApplication             *app;
   UIPureWindow              *window;
   NSUInteger                styleMask;
   int                       i;

   //
   // Accept a demo-local option before handing the rest to the standard
   // PureWindow graphics-hints parser. The parser ignores NULL argv entries.
   //
   for( i = 1; i < argc; i++)
   {
      if( argv[ i] && ! strcmp( argv[ i], "--screenshot"))
      {
         s_screenshotFrame = 30;
         argv[ i]          = NULL;
      }
   }

   if( ! UIConfigureGraphicsHints( argc, argv, &hints))
      return( 1);

   //
   // Use a volatile (non-retained) window and no UIView hierarchy. The frame
   // callback then draws directly into the window framebuffer, which is the
   // simplest possible path for this bridge.
   //
   styleMask = UIWindowStyleMaskNonRetained | UIWindowStyleNoView;

   app    = [UIApplication sharedInstance];
   window = [UIPureWindow windowWithFrame:CGRectMake( 0.0, 0.0,
                                                      WINDOW_WIDTH,
                                                      WINDOW_HEIGHT)
                          titleUTF8String:"Cairo Window Triangle"
                                styleMask:styleMask];
   if( ! window)
   {
      fprintf( stderr, "cairo-window-triangle: could not create window\n");
      return( 1);
   }

   [window setBackgroundHexColor:0x141821FF];
   [window setFrameRateHz:WINDOW_FRAME_HZ];
   [window setFrameCallback:display];
   [window setDidRenderFrameCallback:didRender];

   return( [app runWindow:window]);
}
