//
//  UIPureWindow+UIResponder.h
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
#import "UIPureWindow.h"


// TODO: if the mouse pointer leaves the window we should reset the 
//       firstResponder too
//
@interface UIPureWindow (UIResponder)

- (id<UIResponder>) firstResponder;

//
// You usually don't call this method, as it's too lowlevel.
// Use [responder becomeFirstResponder] and [responder resignFirstResponder]
// so that callback methods are properly triggered
//
- (BOOL) makeFirstResponder:(id<UIResponder>)responder;

- (id <UIResponder>) previousFirstResponder;
- (id <UIResponder>) nextFirstResponder;

//
// The default button is clicked by Return, even though it does not have the
// focus. It is not retained, the view hierarchy owns it.
//
- (id <UIResponder>) defaultButton;
- (void) setDefaultButton:(id <UIResponder>) button;

- (UIInputEvent *) acceptKeyboardEvent:(UIKeyboardEvent *) event;

//
// Key equivalents (shortcuts) are offered the key before it is dispatched to
// the first responder. Returns YES if the view hierarchy took the key.
//
- (BOOL) performKeyEquivalent:(UIKeyboardEvent *) event;

@end
