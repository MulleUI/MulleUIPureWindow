//
//  UIPureWindow+UIResponder.m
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
#import "UIPureWindow+UIResponder.h"

#import "UIPureWindow+DebugPrivate.h"

//#define FIRST_RESPONDER_DEBUG

@implementation UIPureWindow( UIResponder)

- (id <UIResponder>) firstResponder
{
   return( _firstResponder);
}


- (BOOL) makeFirstResponder:(id <UIResponder>) responder
{
   BOOL   changed;

   // the original _firstResponder if present must have resigned before
   // we can set any non-nil value
   assert( ! responder || ! _firstResponder);

   changed = responder != _firstResponder;
   _firstResponder = responder;

   if( changed)
   {
      UIWindowEventLog( nil, "change firstResponder to %#@", responder);

      // MEMO: this is obscure, but for views that do mouse tracking, they
      //       need to have the window subscribed to mouse motion events.
      //       But mouse motion events subscription is only passed down to
      //       the OSWindow when a display occurs. If you do
      //       makeFirstResponder: in mouseDown: and no other changes, the
      //       request for mouseMotion events will not propagate.
      [self setNeedsDisplay];
   }
   return( YES);
}


- (id <UIResponder>) previousFirstResponder
{
   id <UIResponder>  responder;

   if( [_firstResponder respondsToSelector:_cmd])
   {
      responder = [(id) _firstResponder previousFirstResponder];
      if( responder)
         return( responder);
   }

   return( nil);
}


- (id <UIResponder>) nextFirstResponder
{
   id <UIResponder>  responder;

   if( [_firstResponder respondsToSelector:_cmd])
   {
      responder = [(id) _firstResponder nextFirstResponder];
      if( responder)
         return( responder);
   }
   return( nil);
}


- (id <UIResponder>) defaultButton
{
   return( _defaultButton);
}


// not retained, the view hierarchy owns the button
- (void) setDefaultButton:(id <UIResponder>) button
{
   UIWindowEventLog( nil, "defaultButton: %#@", button);

   _defaultButton = button;
}


//
// A key equivalent is a shortcut, so it is not tied to the focus: ask the
// whole view hierarchy (which starts at the root view) and let the first view
// that wants the key have it. Only the key down counts, a key up would run the
// shortcut a second time.
//
- (BOOL) performKeyEquivalent:(UIKeyboardEvent *) event
{
   if( ! _responder)
      return( NO);
   if( [event action] == UIEventButtonActionUp)
      return( NO);

   return( [_responder performKeyEquivalent:event]);
}


- (UIInputEvent *) acceptKeyboardEvent:(UIKeyboardEvent *) event
{
   NSUInteger   key;
   NSUInteger   modifiers;

   UIWindowEventLog( event, "key: %ld scanCode: %ld modifiers: %ld",
                        (long) [event key], 
                        (long) [event scanCode],
                        (long) [event keyModifiers]);

   // only react to the key going down (repeat included), or a Tab would
   // traverse twice, once for keyDown and once for keyUp
   if( [event action] == UIEventButtonActionUp)
      return( event);

   key       = [event key];
   modifiers = [event keyModifiers];
   switch( key)
   {
   case UIEventKeyTab :
      if( modifiers & UIEventKeyModifierShift)
         [[self previousFirstResponder] becomeFirstResponder];
      else
         [[self nextFirstResponder] becomeFirstResponder];
      return( nil);

   case UIEventKeyEscape :
      //
      // Everything above the first responder has had its chance (a menu
      // closes on Escape in its own responder chain), so this is only the
      // default: end what is going on by dropping the focus, which stops
      // text editing and clears a focus ring. Without a focus there is
      // nothing to cancel.
      //
      if( ! _firstResponder || ! [_firstResponder canResignFirstResponder])
         return( event);
      [_firstResponder resignFirstResponder];
      return( nil);

   case UIEventKeyEnter :
   case UIEventKeyKeypadEnter :
      //
      // The default button acts for the whole window, that is the point of
      // it. A control that has the focus clicks itself and consumes Return
      // before this runs, so a focused button still wins.
      //
      if( ! _defaultButton)
         return( event);
      if( ! [((id) _defaultButton) respondsToSelector:@selector( performClickAndTargetActionCallbacks:)])
      {
         UIWindowEventLog( event, "defaultButton %#@ can not click", _defaultButton);
         return( event);
      }
      [((id) _defaultButton) performClickAndTargetActionCallbacks:event];
      return( nil);
   }
   return( event);
}

@end
