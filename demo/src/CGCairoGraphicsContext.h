//
//  CGCairoGraphicsContext.h
//  demo
//
//  Demo-local Cairo window context. This is intentionally not in MulleCGCairo
//  yet: it is the blueprint for the context class that should eventually live
//  there once the window presentation seam is stable.
//
#import <MulleCG/MulleCG.h>

typedef struct _cairo            cairo_t;
typedef struct _cairo_surface    cairo_surface_t;


@interface CGCairoGraphicsContext : CGContext
{
   cairo_surface_t   *_imageSurface;
   cairo_t           *_imageContext;
   CGPixelSize       _imageSize;
   void              *_glPresenter;
}

// The raw Cairo context used by the frame callback. It is only valid between
// -beginRender: and -endRender:, but the demo keeps it around for screenshots.
- (cairo_t *) cairoContext;

// Write the current Cairo image surface as PNG. Used by --screenshot.
- (BOOL) writePNGUTF8String:(char *) path;

@end
