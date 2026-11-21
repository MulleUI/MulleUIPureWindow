//
//  CGFunctionTable+cairo-demo.m
//  demo
//
//  Compile MulleCGCairo's Cairo CGFunctionTable into the demo without
//  compiling MulleCGCairo's CGContext(cairo) category.
//
//  The demo source tree has its own generic/import.h. A quoted import from
//  MulleCGCairo's CGFunctionTable+cairo.h would otherwise pick up the demo's
//  import.h first, which does not define MULLE_CG_CAIRO_GLOBAL. Including the
//  MulleCGCairo import headers explicitly here makes the external .m file
//  self-contained in this project.
//
#import "../../../MulleCGCairo/src/generic/import.h"
#import "../../../MulleCGCairo/src/generic/import-private.h"

#include "../../../MulleCGCairo/src/CGFunctionTable+cairo.m"
