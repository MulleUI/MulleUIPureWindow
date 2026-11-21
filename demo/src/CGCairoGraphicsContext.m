//
//  CGCairoGraphicsContext.m
//  demo
//
//  A Cairo-backed CGContext for a UIPureWindow.
//
//  The important difference to main-cairo-window-triangle.m is that Cairo is
//  no longer a bitmap producer that is blitted through NanoVG. This class
//  owns the window's drawable as a Cairo image surface and feeds the Cairo
//  function table directly. MulleCG's normal drawing API therefore reaches
//  Cairo, not NanoVG.
//
//  The demo first tries a tiny GL presenter: upload the Cairo image to one
//  texture and draw a fullscreen quad, then let the normal GLFW swap present
//  it. If no GL context is available, it falls back to the OS window's
//  software -os_presentRGBABytes:size: path (X11/Wayland blit).
//
//  The Cairo drawing path is platform-neutral. The GL presenter in this file
//  is a deliberate demo shortcut (Linux/GLFW) so the path can be exercised
//  before the presenter abstraction is moved into MulleGLFW/MulleUIOS.
//
#import "CGCairoGraphicsContext.h"

#import "import-private.h"

#import <MulleCG/CGContext+Drawing.h>
#import <MulleCG/CGContext+Render.h>
#import <MulleCG/CGContext+CGFramebuffer.h>
#import <MulleCG/CGContext+DebugPrivate.h>

// Provided by CGFunctionTable+cairo-demo.m. Declared here instead of
// including MulleCGCairo's header, which would resolve the demo's import.h.
extern CGFunctionTable         CGCairoFunctionTable;
extern CGFontFunctionTable     CGCairoFontFunctionTable;
extern CGBackendFunctionTable  CGCairoBackendFunctionTable;

#include <cairo/cairo.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#if defined( __linux__)
# define GLFW_INCLUDE_NONE
# include <GLFW/glfw3.h>
# include <GL/glcorearb.h>
#endif


// Optional presentation method implemented by GLFWOSWindow. Declared here so
// this file has no hard dependency on MulleGLFW.
@interface NSObject( CGCairoPresentation)
- (BOOL) os_presentRGBABytes:(void *) bytes
                        size:(CGPixelSize) size;
@end


#if defined( __linux__)
//
// Minimal GL presenter for CPU Cairo frames.
//
// This is deliberately demo-local: a production version belongs in
// MulleGLFW/MulleUIOS behind the presenter abstraction described in
// MulleCGCairo/ANALYSIS-CAIRO-WINDOW-BACKEND.md. It draws one textured quad
// and lets the normal GLFW swapchain present. It does not use NanoVG.
//
struct CGCairoGLPresenter
{
   PFNGLGENTEXTURESPROC             glGenTextures;
   PFNGLDELETETEXTURESPROC          glDeleteTextures;
   PFNGLBINDTEXTUREPROC             glBindTexture;
   PFNGLTEXPARAMETERIPROC           glTexParameteri;
   PFNGLTEXIMAGE2DPROC              glTexImage2D;
   PFNGLTEXSUBIMAGE2DPROC           glTexSubImage2D;
   PFNGLPIXELSTOREIPROC             glPixelStorei;

   PFNGLGENVERTEXARRAYSPROC         glGenVertexArrays;
   PFNGLDELETEVERTEXARRAYSPROC      glDeleteVertexArrays;
   PFNGLBINDVERTEXARRAYPROC         glBindVertexArray;
   PFNGLGENBUFFERSPROC              glGenBuffers;
   PFNGLDELETEBUFFERSPROC           glDeleteBuffers;
   PFNGLBINDBUFFERPROC              glBindBuffer;
   PFNGLBUFFERDATAPROC              glBufferData;
   PFNGLVERTEXATTRIBPOINTERPROC     glVertexAttribPointer;
   PFNGLENABLEVERTEXATTRIBARRAYPROC glEnableVertexAttribArray;

   PFNGLCREATESHADERPROC            glCreateShader;
   PFNGLSHADERSOURCEPROC            glShaderSource;
   PFNGLCOMPILESHADERPROC           glCompileShader;
   PFNGLGETSHADERIVPROC             glGetShaderiv;
   PFNGLGETSHADERINFOLOGPROC        glGetShaderInfoLog;
   PFNGLDELETESHADERPROC            glDeleteShader;
   PFNGLCREATEPROGRAMPROC           glCreateProgram;
   PFNGLATTACHSHADERPROC            glAttachShader;
   PFNGLLINKPROGRAMPROC             glLinkProgram;
   PFNGLGETPROGRAMIVPROC            glGetProgramiv;
   PFNGLGETPROGRAMINFOLOGPROC       glGetProgramInfoLog;
   PFNGLDELETEPROGRAMPROC           glDeleteProgram;
   PFNGLUSEPROGRAMPROC              glUseProgram;
   PFNGLGETUNIFORMLOCATIONPROC      glGetUniformLocation;
   PFNGLUNIFORM1IPROC               glUniform1i;

   PFNGLVIEWPORTPROC                glViewport;
   PFNGLDISABLEPROC                 glDisable;
   PFNGLCLEARCOLORPROC              glClearColor;
   PFNGLCLEARPROC                   glClear;
   PFNGLACTIVETEXTUREPROC           glActiveTexture;
   PFNGLDRAWARRAYSPROC              glDrawArrays;
   PFNGLREADPIXELSPROC              glReadPixels;
   PFNGLGETERRORPROC                glGetError;

   GLuint                           texture;
   GLuint                           program;
   GLuint                           vao;
   GLuint                           vbo;
   int                              width;
   int                              height;
   int                              ready;
};


static void   _CGGLDestroy( struct CGCairoGLPresenter *p)
{
   if( ! p)
      return;

   if( p->glDeleteTextures && p->texture)
      p->glDeleteTextures( 1, &p->texture);
   if( p->glDeleteBuffers && p->vbo)
      p->glDeleteBuffers( 1, &p->vbo);
   if( p->glDeleteVertexArrays && p->vao)
      p->glDeleteVertexArrays( 1, &p->vao);
   if( p->glDeleteProgram && p->program)
      p->glDeleteProgram( p->program);

   free( p);
}


static GLuint   _CGGLCompileShader( struct CGCairoGLPresenter *p,
                                    GLenum type,
                                    char *source)
{
   GLint    status;
   GLuint   shader;

   shader = p->glCreateShader( type);
   if( ! shader)
      return( 0);

   p->glShaderSource( shader, 1, (const GLchar * const *) &source, NULL);
   p->glCompileShader( shader);
   p->glGetShaderiv( shader, GL_COMPILE_STATUS, &status);
   if( status == GL_TRUE)
      return( shader);

   {
      char   log[ 1024];

      log[ 0] = 0;
      p->glGetShaderInfoLog( shader, sizeof( log), NULL, log);
      fprintf( stderr, "CGCairoGraphicsContext: GL shader compile failed: %s\n", log);
   }
   p->glDeleteShader( shader);
   return( 0);
}


static struct CGCairoGLPresenter   *_CGGLCreate( void)
{
   char   *fragmentSource;
   char   *vertexSource;
   GLuint  fragment;
   GLuint  vertex;
   GLint   status;
   float   vertices[] =
   {
      // x,   y,   u,  v
      -1.0f, -1.0f, 0.0f, 1.0f,
       1.0f, -1.0f, 1.0f, 1.0f,
      -1.0f,  1.0f, 0.0f, 0.0f,
       1.0f,  1.0f, 1.0f, 0.0f
   };
   struct CGCairoGLPresenter   *p;

   if( ! glfwGetCurrentContext())
      return( NULL);

   p = calloc( 1, sizeof( struct CGCairoGLPresenter));
   if( ! p)
      return( NULL);

#define LOAD_GL( name)    p->gl##name = (void *) glfwGetProcAddress( "gl" #name);    if( ! p->gl##name) goto fail

   LOAD_GL( GenTextures);
   LOAD_GL( DeleteTextures);
   LOAD_GL( BindTexture);
   LOAD_GL( TexParameteri);
   LOAD_GL( TexImage2D);
   LOAD_GL( TexSubImage2D);
   LOAD_GL( PixelStorei);
   LOAD_GL( GenVertexArrays);
   LOAD_GL( DeleteVertexArrays);
   LOAD_GL( BindVertexArray);
   LOAD_GL( GenBuffers);
   LOAD_GL( DeleteBuffers);
   LOAD_GL( BindBuffer);
   LOAD_GL( BufferData);
   LOAD_GL( VertexAttribPointer);
   LOAD_GL( EnableVertexAttribArray);
   LOAD_GL( CreateShader);
   LOAD_GL( ShaderSource);
   LOAD_GL( CompileShader);
   LOAD_GL( GetShaderiv);
   LOAD_GL( GetShaderInfoLog);
   LOAD_GL( DeleteShader);
   LOAD_GL( CreateProgram);
   LOAD_GL( AttachShader);
   LOAD_GL( LinkProgram);
   LOAD_GL( GetProgramiv);
   LOAD_GL( GetProgramInfoLog);
   LOAD_GL( DeleteProgram);
   LOAD_GL( UseProgram);
   LOAD_GL( GetUniformLocation);
   LOAD_GL( Uniform1i);
   LOAD_GL( Viewport);
   LOAD_GL( Disable);
   LOAD_GL( ClearColor);
   LOAD_GL( Clear);
   LOAD_GL( ActiveTexture);
   LOAD_GL( DrawArrays);
   LOAD_GL( ReadPixels);
   LOAD_GL( GetError);
#undef LOAD_GL

   vertexSource =
      "#version 330 core\n"
      "layout(location=0) in vec2 position;\n"
      "layout(location=1) in vec2 texcoord;\n"
      "out vec2 v_texcoord;\n"
      "void main()\n"
      "{\n"
      "   gl_Position = vec4( position, 0.0, 1.0);\n"
      "   v_texcoord = texcoord;\n"
      "}\n";

   fragmentSource =
      "#version 330 core\n"
      "in vec2 v_texcoord;\n"
      "uniform sampler2D image;\n"
      "out vec4 color;\n"
      "void main()\n"
      "{\n"
      "   color = texture( image, v_texcoord);\n"
      "}\n";

   vertex = _CGGLCompileShader( p, GL_VERTEX_SHADER, vertexSource);
   if( ! vertex)
      goto fail;
   fragment = _CGGLCompileShader( p, GL_FRAGMENT_SHADER, fragmentSource);
   if( ! fragment)
   {
      p->glDeleteShader( vertex);
      goto fail;
   }

   p->program = p->glCreateProgram();
   p->glAttachShader( p->program, vertex);
   p->glAttachShader( p->program, fragment);
   p->glLinkProgram( p->program);
   p->glGetProgramiv( p->program, GL_LINK_STATUS, &status);
   p->glDeleteShader( vertex);
   p->glDeleteShader( fragment);
   if( status != GL_TRUE)
   {
      char   log[ 1024];

      log[ 0] = 0;
      p->glGetProgramInfoLog( p->program, sizeof( log), NULL, log);
      fprintf( stderr, "CGCairoGraphicsContext: GL program link failed: %s\n", log);
      goto fail;
   }

   p->glGenVertexArrays( 1, &p->vao);
   p->glBindVertexArray( p->vao);
   p->glGenBuffers( 1, &p->vbo);
   p->glBindBuffer( GL_ARRAY_BUFFER, p->vbo);
   p->glBufferData( GL_ARRAY_BUFFER, sizeof( vertices), vertices, GL_STATIC_DRAW);

   p->glEnableVertexAttribArray( 0);
   p->glVertexAttribPointer( 0, 2, GL_FLOAT, GL_FALSE,
                             4 * sizeof( float), (void *) 0);
   p->glEnableVertexAttribArray( 1);
   p->glVertexAttribPointer( 1, 2, GL_FLOAT, GL_FALSE,
                             4 * sizeof( float), (void *) (2 * sizeof( float)));
   p->glBindVertexArray( 0);

   p->glGenTextures( 1, &p->texture);
   p->glBindTexture( GL_TEXTURE_2D, p->texture);
   p->glTexParameteri( GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_LINEAR);
   p->glTexParameteri( GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_LINEAR);
   p->glTexParameteri( GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, GL_CLAMP_TO_EDGE);
   p->glTexParameteri( GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_EDGE);

   p->glUseProgram( p->program);
   p->glUniform1i( p->glGetUniformLocation( p->program, "image"), 0);
   p->glUseProgram( 0);

   p->ready = 1;
   if( getenv( "MULLE_CAIRO_GL_DEBUG"))
      fprintf( stderr, "CGCairoGraphicsContext: GL presenter ready\n");
   return( p);

fail:
   _CGGLDestroy( p);
   return( NULL);
}
#endif // __linux__


@implementation CGCairoGraphicsContext

//
// Convert a Cairo ARGB32 image surface to RGBA bytes for the OS window.
// Cairo stores premultiplied native-endian ARGB32. On little-endian machines
// the byte order is B,G,R,A. The software presenter expects R,G,B,A and then
// converts that to the native XRGB8888 layout itself.
//
static unsigned char   *
   copy_cairo_argb32_to_rgba( cairo_surface_t *surface)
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
         //
         // The demo window is opaque. Forcing alpha to 0xFF avoids handing
         // premultiplied Cairo pixels to a presenter that treats the high
         // byte as X in XRGB8888.
         //
         d[ 3] = 0xFF;

         s += 4;
         d += 4;
      }
   }

   return( dst);
}


- (void) _destroyCairo
{
   if( _glPresenter)
   {
#if defined( __linux__)
      _CGGLDestroy( (struct CGCairoGLPresenter *) _glPresenter);
#endif
      _glPresenter = NULL;
   }

   if( _imageContext)
   {
      cairo_destroy( _imageContext);
      _imageContext = NULL;
   }
   if( _imageSurface)
   {
      cairo_surface_destroy( _imageSurface);
      _imageSurface = NULL;
   }
   _imageSize = CGPixelSizeMake( 0, 0);
}


//
// Create or resize the root Cairo image surface. A real backend would keep
// per-size framebuffers and invalidate texture resources more carefully. For
// this blueprint, recreating the root surface on resize is deliberate: it
// makes the ownership and the render lifecycle easy to follow.
//
- (BOOL) _ensureCairoSurface:(CGPixelSize) size
{
   if( size.width < 1 || size.height < 1)
      return( NO);

   if( _imageContext && CGPixelSizeEqualToPixelSize( size, _imageSize))
      return( YES);

   [self _destroyCairo];

   _imageSurface = cairo_image_surface_create( CAIRO_FORMAT_ARGB32,
                                               (int) size.width,
                                               (int) size.height);
   if( cairo_surface_status( _imageSurface) != CAIRO_STATUS_SUCCESS)
   {
      fprintf( stderr, "CGCairoGraphicsContext: surface error: %s\n",
                       cairo_status_to_string( cairo_surface_status( _imageSurface)));
      [self _destroyCairo];
      return( NO);
   }

   _imageContext = cairo_create( _imageSurface);
   if( cairo_status( _imageContext) != CAIRO_STATUS_SUCCESS)
   {
      fprintf( stderr, "CGCairoGraphicsContext: context error: %s\n",
                       cairo_status_to_string( cairo_status( _imageContext)));
      [self _destroyCairo];
      return( NO);
   }

   _imageSize   = size;
   _fontContext = _imageContext;

   // This is the point where the generic CGContext drawing calls are routed
   // to Cairo. CGCairoFunctionTable is compiled into the demo from
   // MulleCGCairo/src/CGFunctionTable+cairo.m.
   _cgBackend.context          = _imageContext;
   _cgBackend.functions        = CGCairoFunctionTable;
   _cgBackend.backendFunctions = CGCairoBackendFunctionTable;
   return( YES);
}


- (void) _initCairoWithGraphicsOptions:(UIGraphicsOptions) options
                        nameUTF8String:(char *) nameUTF8String
{
   (void) options;
   (void) nameUTF8String;

   // CGContext's initializer only needs a non-NULL backend context. The real
   // window-sized surface is created lazily in -resumeRender:.
   [self _ensureCairoSurface:CGPixelSizeMake( 1, 1)];
}


// This is the method CGContext calls from its designated initializer. It is
// called before -initWithOSGraphicsContext: has installed _OSWindow, so keep
// this cheap and defer all window work until render time.
- (void) _initNanoVGWithGraphicsOptions:(UIGraphicsOptions) options
                        nameUTF8String:(char *) nameUTF8String
{
   [self _initCairoWithGraphicsOptions:options
                        nameUTF8String:nameUTF8String];
}


//
// CGLayoutContext calls this after the drawing backend has been created.
// Without this override, the NanoVG font table would be paired with our Cairo
// context by the linked MulleCGNanovg category, and CGContextSave would call
// nvgSave() on a cairo_t.
//
- (void) _initFontBackend
{
   _fontFunctions = CGCairoFontFunctionTable;
}


- (void) _doneGraphicsBackend
{
   [self _destroyCairo];
}


+ (BOOL) supportsAntiAliasing
{
   return( NO);
}


- (cairo_t *) cairoContext
{
   return( _imageContext);
}


//
// The frame lifecycle. beginRender: has already stored the CGFrameInfo in
// _currentFrameInfo. We size the Cairo surface to the physical framebuffer and
// then start the Cairo frame through the function table, exactly like the
// NanoVG backend would.
//
- (void) resumeRender
{
   CGPixelSize   size;

   assert( _isRendering);
   assert( CGContextIsActiveInCurrentThread( self));

   size = _currentFrameInfo.window.framebufferSize;
   if( ! [self _ensureCairoSurface:size])
      return;

   cairo_set_operator( _imageContext, CAIRO_OPERATOR_SOURCE);
   cairo_set_source_rgb( _imageContext, 0.0, 0.0, 0.0);
   cairo_paint( _imageContext);
   cairo_set_operator( _imageContext, CAIRO_OPERATOR_OVER);

   if( _cgBackend.functions.beginFrame)
      _cgBackend.functions.beginFrame( _cgBackend.context,
                                       CGSizeMake( (CGFloat) size.width,
                                                   (CGFloat) size.height),
                                       1.0);
}


- (BOOL) _presentWithGL:(unsigned char *) rgba
                   size:(CGPixelSize) size
{
#if defined( __linux__)
   struct CGCairoGLPresenter   *p;

   p = (struct CGCairoGLPresenter *) _glPresenter;
   if( ! p)
   {
      p = _CGGLCreate();
      if( ! p)
         return( NO);
      _glPresenter = p;
   }
   if( ! p->ready)
      return( NO);

   p->glPixelStorei( GL_UNPACK_ALIGNMENT, 1);
   p->glBindTexture( GL_TEXTURE_2D, p->texture);
   if( p->width != (int) size.width || p->height != (int) size.height)
   {
      p->glTexImage2D( GL_TEXTURE_2D, 0, GL_RGBA8,
                       (int) size.width, (int) size.height, 0,
                       GL_RGBA, GL_UNSIGNED_BYTE, rgba);
      p->width  = (int) size.width;
      p->height = (int) size.height;
   }
   else
      p->glTexSubImage2D( GL_TEXTURE_2D, 0, 0, 0,
                          (int) size.width, (int) size.height,
                          GL_RGBA, GL_UNSIGNED_BYTE, rgba);

   p->glViewport( 0, 0, (int) size.width, (int) size.height);
   p->glDisable( GL_DEPTH_TEST);
   p->glDisable( GL_BLEND);
   p->glClearColor( 0.0f, 0.0f, 0.0f, 1.0f);
   p->glClear( GL_COLOR_BUFFER_BIT);

   p->glUseProgram( p->program);
   p->glActiveTexture( GL_TEXTURE0);
   p->glBindTexture( GL_TEXTURE_2D, p->texture);
   p->glBindVertexArray( p->vao);
   p->glDrawArrays( GL_TRIANGLE_STRIP, 0, 4);
   p->glBindVertexArray( 0);
   p->glUseProgram( 0);

   if( getenv( "MULLE_CAIRO_GL_DEBUG"))
   {
      GLenum   error;

      error = p->glGetError();
      fprintf( stderr, "CGCairoGraphicsContext: GL draw %dx%d error=0x%x\n",
                       (int) size.width, (int) size.height, (unsigned int) error);
   }
   if( getenv( "MULLE_CAIRO_GL_READBACK"))
   {
      unsigned char   pixel[ 4] = { 0, 0, 0, 0 };

      p->glReadPixels( (int) size.width / 2, (int) size.height / 2,
                       1, 1, GL_RGBA, GL_UNSIGNED_BYTE, pixel);
      fprintf( stderr, "CGCairoGraphicsContext: GL readback center=%02x%02x%02x%02x\n",
                       pixel[ 0], pixel[ 1], pixel[ 2], pixel[ 3]);
   }

   return( YES);
#else
   (void) rgba;
   (void) size;
   return( NO);
#endif
}


- (void) suspendRender
{
   unsigned char   *rgba;
   id              osWindow;

   if( ! _imageContext)
      return;

   if( _cgBackend.functions.endFrame)
      _cgBackend.functions.endFrame( _cgBackend.context);

   cairo_surface_flush( _imageSurface);

   //
   // --screenshot disables presentation so automated verification does not
   // depend on a compositor accepting a wl_shm frame.
   //
   if( getenv( "MULLE_CAIRO_NO_PRESENT"))
      return;

   //
   // Hand the finished CPU frame to the OS window. This is the only window
   // coupling in the whole class. A different back end could replace this
   // with a native Cairo surface or a GL texture upload.
   //
   rgba = copy_cairo_argb32_to_rgba( _imageSurface);
   if( ! rgba)
      return;

   //
   // Preferred path on a GL window: upload the image into a texture and draw
   // one fullscreen quad. The normal GLFW swap then presents it. This avoids
   // NanoVG and the Wayland wl_shm explicit-sync issue.
   //
   if( [self _presentWithGL:rgba size:_imageSize])
   {
      free( rgba);
      return;
   }

   //
   // Fallback: CPU software blit. This is used for non-GL windows and for
   // compositors where the native software path works.
   //
   osWindow = _OSWindow;
   if( [osWindow respondsToSelector:@selector( os_presentRGBABytes:size:)])
   {
      if( ![osWindow os_presentRGBABytes:rgba size:_imageSize])
         fprintf( stderr, "CGCairoGraphicsContext: OS window could not present Cairo frame\n");
   }
   free( rgba);
}


- (void) flushRender
{
   if( _imageSurface)
      cairo_surface_flush( _imageSurface);
}


- (void) changeRender:(struct CGFrameInfo *) info
{
   assert( info);

   _currentFrameInfo = *info;
   if( info->window.pixelRatio != 0.0)
      [self _ensureCairoSurface:info->window.framebufferSize];
}


- (void) reset
{
   if( _cgBackend.functions.reset)
      _cgBackend.functions.reset( _cgBackend.context);
}


- (void) barrier
{
   [self flushRender];
}


//
// The base CGContext implementation routes this through GPU framebuffer
// functions. Cairo has only the root image surface, so bind is bookkeeping.
//
- (struct CGContextFramebuffer) bindFramebuffer:(struct CGContextFramebuffer) fb
{
   struct CGContextFramebuffer   old;

   old                 = _currentFramebuffer;
   _currentFramebuffer = fb;
   return( old);
}


- (void) clearFramebufferWithHexColor:(NSUInteger) hexColor
{
   CGColor   color;

   if( ! _imageContext)
      return;

   color = CGColorMakeWithHexColor( hexColor);

   cairo_save( _imageContext);
   cairo_set_operator( _imageContext, CAIRO_OPERATOR_SOURCE);
   cairo_set_source_rgba( _imageContext, color.r, color.g, color.b, color.a);
   cairo_paint( _imageContext);
   cairo_restore( _imageContext);
}


- (void) clearFramebufferNoColor
{
   // The demo redraws the whole background every frame. There is nothing
   // separate to clear here.
}



- (BOOL) writePNGUTF8String:(char *) path
{
   cairo_status_t   status;

   if( ! _imageSurface || ! path)
      return( NO);

   cairo_surface_flush( _imageSurface);
   status = cairo_surface_write_to_png( _imageSurface, path);
   if( status != CAIRO_STATUS_SUCCESS)
   {
      fprintf( stderr, "CGCairoGraphicsContext: PNG write failed: %s\n",
                       cairo_status_to_string( status));
      return( NO);
   }
   return( YES);
}

@end
