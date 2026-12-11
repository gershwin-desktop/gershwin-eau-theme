/*
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause OR GPL-3.0-or-later
 *
 * NSTextView keyboard editing shortcuts, theme-independent Gershwin behavior
 * Makes Cmd+A/C/V/X/Z work in every text view and dialog field editor, and
 * adds the classic navigation and find keys.
 */

#import <AppKit/AppKit.h>
#import <objc/runtime.h>

/* ESC in a search field (field editor) clears the search.
 * When the user presses ESC, the field editor receives keyDown:.
 * We detect ESC and, if this is a field editor for a search field,
 * send the clearSearch action to the delegate (the search field).
 */

/* Handle Cmd+A/C/V/X/Z directly on any text view.
 *
 * WHY: GNUstep dispatches key equivalents by asking the key window, then
 * the main menu.  When there is no Edit menu (Menu.app's search box, a
 * dialog whose Edit items are disabled, a menu-less popup), the shortcut is
 * never matched and Cmd+C/V/X/A fall through to the field editor's
 * interpretKeyEvents:, whose default keybinding table has no entries for
 * them - so the keys are inserted as plain text.  Intercepting keyDown: on
 * the text view handles the standard editing shortcuts regardless of the
 * menu state; a field editor is an NSTextView too, so search fields and
 * dialog inputs are covered as well.
 *
 * TODO: Upstream to GNUstep - NSTextView's default keybinding table
 * (interpretKeyEvents:) should map Cmd+A/C/V/X/Z to the standard editing
 * actions so this does not need to be handled ahead of it.
 *
 * Only act when this text view (or its window's field editor) is the first
 * responder, so we never steal Cmd+C from file operations in a viewer that
 * happens to contain an inactive text view.
 */

/* The classic text navigation keys.  libs-gui's key binding dictionaries
 * cannot hold them: NSInputManager masks the Command key out before it looks
 * a key up, and libs-gui has no actions that delete a word or a line.
 *
 * TODO: Upstream to GNUstep - NSInputManager should match the Command
 * modifier so these can live in DefaultKeyBindings.dict, and NSTextView
 * should implement -deleteWordBackward:, -deleteWordForward: and
 * -deleteToBeginningOfLine:. */
static SEL GBTextAction(SEL plain, SEL extending, BOOL shift)
{
  return shift ? extending : plain;
}

/* The one or two actions for a navigation key; NULL when it is not one. */
static SEL GBTextNavigationAction(NSTextView *view, unichar key, NSUInteger flags, SEL *then)
{
  BOOL shift = (flags & NSShiftKeyMask) != 0;
  NSUInteger mods = flags & (NSCommandKeyMask | NSAlternateKeyMask | NSControlKeyMask);

  *then = NULL;
  if (mods == NSCommandKeyMask)
    {
      switch (key)
        {
          case NSLeftArrowFunctionKey:
            return GBTextAction(@selector(moveToBeginningOfLine:),
                                @selector(moveToBeginningOfLineAndModifySelection:), shift);
          case NSRightArrowFunctionKey:
            return GBTextAction(@selector(moveToEndOfLine:),
                                @selector(moveToEndOfLineAndModifySelection:), shift);
          case NSUpArrowFunctionKey:
            return GBTextAction(@selector(moveToBeginningOfDocument:),
                                @selector(moveToBeginningOfDocumentAndModifySelection:), shift);
          case NSDownArrowFunctionKey:
            return GBTextAction(@selector(moveToEndOfDocument:),
                                @selector(moveToEndOfDocumentAndModifySelection:), shift);
          case NSDeleteCharacter:
          case NSBackspaceCharacter:
            return @selector(deleteToBeginningOfLine:);
          default:
            return NULL;
        }
    }
  if (mods == NSAlternateKeyMask)
    {
      switch (key)
        {
          /* Up and Down step off the paragraph first, so pressing them
           * again goes on to the next paragraph. */
          case NSUpArrowFunctionKey:
            *then = GBTextAction(@selector(moveToBeginningOfParagraph:),
                                 @selector(moveToBeginningOfParagraphAndModifySelection:), shift);
            return GBTextAction(@selector(moveBackward:),
                                @selector(moveBackwardAndModifySelection:), shift);
          case NSDownArrowFunctionKey:
            *then = GBTextAction(@selector(moveToEndOfParagraph:),
                                 @selector(moveToEndOfParagraphAndModifySelection:), shift);
            return GBTextAction(@selector(moveForward:),
                                @selector(moveForwardAndModifySelection:), shift);
          case NSDeleteCharacter:
          case NSBackspaceCharacter:
            return @selector(deleteWordBackward:);
          case NSDeleteFunctionKey:
            return @selector(deleteWordForward:);
          default:
            return NULL;
        }
    }
  /* Home and End look at the start and end of the text without leaving the
   * insertion point; a single-line field has nothing to scroll. */
  if (mods == 0 && shift == NO && [view isFieldEditor] == NO)
    {
      switch (key)
        {
          case NSHomeFunctionKey:
            return @selector(scrollToBeginningOfDocument:);
          case NSEndFunctionKey:
            return @selector(scrollToEndOfDocument:);
          default:
            return NULL;
        }
    }
  return NULL;
}

/* YES when the key was a navigation key. */
static BOOL GBTextNavigate(NSTextView *view, NSEvent *event)
{
  NSString *keys = [event charactersIgnoringModifiers];
  SEL then;
  SEL action;

  if ([keys length] != 1)
    {
      return NO;
    }
  action = GBTextNavigationAction(view, [keys characterAtIndex: 0], [event modifierFlags], &then);
  if (action == NULL)
    {
      return NO;
    }
  [view doCommandBySelector: action];
  if (then != NULL)
    {
      [view doCommandBySelector: then];
    }
  return YES;
}

/* Command-E takes the selection as the text to find, Command-G finds it
 * again forward and Command-Shift-G backward, also where no Find menu offers
 * them.  A key the view cannot act on beeps: unhandled, it would be typed. */
static void GBTextFind(NSTextView *view, NSFindPanelAction action)
{
  NSMenuItem *item = [[NSMenuItem alloc] initWithTitle: @""
                                                action: @selector(performFindPanelAction:)
                                         keyEquivalent: @""];

  [item setTag: action];
  if ([view validateUserInterfaceItem: item])
    {
      [view performFindPanelAction: item];
    }
  else
    {
      NSBeep();
    }
}

/* Extends the selection by one move, unless there is one, then deletes it. */
static void GBDeleteBy(NSTextView *view, SEL extend, BOOL backward, id sender)
{
  if ([view isEditable] == NO)
    {
      NSBeep();
      return;
    }
  if ([view selectedRange].length == 0)
    {
      [view doCommandBySelector: extend];
    }
  if (backward)
    {
      [view deleteBackward: sender];
    }
  else
    {
      [view deleteForward: sender];
    }
}

static void GBDeleteWordBackward(id self, SEL _cmd, id sender)
{
  GBDeleteBy(self, @selector(moveWordBackwardAndModifySelection:), YES, sender);
}

static void GBDeleteWordForward(id self, SEL _cmd, id sender)
{
  GBDeleteBy(self, @selector(moveWordForwardAndModifySelection:), NO, sender);
}

static void GBDeleteToBeginningOfLine(id self, SEL _cmd, id sender)
{
  GBDeleteBy(self, @selector(moveToBeginningOfLineAndModifySelection:), YES, sender);
}

static void (*s_orig_keyDown)(id, SEL, NSEvent *) = NULL;

static void s_gb_textView_keyDown(id self, SEL _cmd, NSEvent *event)
{
  if ([event type] == NSKeyDown)
    {
      /* A field editor is the NSTextView used to edit a single-line control
       * (NSTextField, NSSearchField, ...).  In such controls Tab must move
       * keyboard focus to the next/previous key view, exactly like a button,
       * not insert a literal tab character into the text.  Multi-line
       * NSTextViews are never field editors, so they keep their normal Tab
       * (insert tab) behaviour.  Advancing the key view also ends editing. */
      NSString *nav = [event charactersIgnoringModifiers];
      if ([nav length] == 1)
        {
          unichar k = [nav characterAtIndex: 0];
          if ((k == NSTabCharacter || k == NSBackTabCharacter) && [self isFieldEditor])
            {
              NSWindow *win = [self window];
              id owner = [(NSTextView *)self delegate];
              if (win != nil && [owner isKindOfClass: [NSView class]])
                {
                  /* Navigate from the control, never from the field editor:
                   * the editor sits in no key view loop of its own (its next
                   * key view is nil, which wrapped Tab to the first control),
                   * and its previous key view is the temporary clip view that
                   * ending the edit deallocates, which crashed Shift-Tab. */
                  if (k == NSTabCharacter)
                    [win selectKeyViewFollowingView: owner];
                  else
                    [win selectKeyViewPrecedingView: owner];
                  return;
                }
            }
        }
      if ([[self window] firstResponder] == self && GBTextNavigate(self, event))
        {
          return;
        }
      if (([event modifierFlags] & NSCommandKeyMask)
          && [[self window] firstResponder] == self)
        {
          NSString *key = [event charactersIgnoringModifiers];
          if ([key length] == 1)
            {
              unichar c = [key characterAtIndex: 0];
              switch (c)
                {
                  case 'a':
                    [self selectAll: self];
                    return;
                  case 'c':
                    [self copy: self];
                    return;
                  case 'v':
                    [self paste: self];
                    return;
                  case 'x':
                    [self cut: self];
                    return;
                  case 'z':
                    if ([event modifierFlags] & NSShiftKeyMask)
                      {
                        [[self undoManager] redo];
                      }
                    else
                      {
                        [[self undoManager] undo];
                      }
                    return;
                  case 'e':
                    GBTextFind(self, NSFindPanelActionSetFindString);
                    return;
                  case 'g':
                  case 'G':
                    GBTextFind(self, ([event modifierFlags] & NSShiftKeyMask)
                                       ? NSFindPanelActionPrevious : NSFindPanelActionNext);
                    return;
                  default:
                    break;
                 }
             }
         }
       /* ESC clears the search field if this is a field editor.
        * charactersIgnoringModifiers returns ESC as 0x1B. */
       NSString *escCheck = [event charactersIgnoringModifiers];
       if ([escCheck length] == 1 && [escCheck characterAtIndex: 0] == 0x1B
           && [self isFieldEditor])
         {
           id delegate = [self delegate];
           /* The delegate is the search field (NSSearchField+GB.m). */
           if (delegate && [delegate respondsToSelector: @selector(gb_clearSearch)])
             {
               [delegate performSelector: @selector(gb_clearSearch)];
               return;
             }
         }
     }
  if (s_orig_keyDown)
    s_orig_keyDown(self, _cmd, event);
}

static void (*s_orig_mouseDown)(id, SEL, NSEvent *) = NULL;

static void s_gb_textView_mouseDown(id self, SEL _cmd, NSEvent *event)
{
  if ([self isFieldEditor])
    {
      id delegate = [self delegate];
      if ([delegate isKindOfClass: objc_getClass("NSSearchField")])
        {
          NSSearchField *sf = (NSSearchField *)delegate;
          NSSearchFieldCell *cell = [sf cell];
          NSString *val = [cell stringValue];

          if ([val length] > 0)
            {
              NSRect cellFrame = [cell drawingRectForBounds: [sf bounds]];
              NSRect cancelRect = [cell cancelButtonRectForBounds: cellFrame];
              NSPoint mouseLoc = [sf convertPoint: [event locationInWindow] fromView: nil];

              /* The same clearing as ESC, so both ways behave alike. */
              if (NSMouseInRect(mouseLoc, cancelRect, [sf isFlipped])
                  && [sf respondsToSelector: @selector(gb_clearSearch)])
                {
                  [sf performSelector: @selector(gb_clearSearch)];
                  return;
                }
            }
        }
    }

  if (s_orig_mouseDown)
    s_orig_mouseDown(self, _cmd, event);
}

/* The field editor is created on demand and is an NSTextView, so swizzling
   NSTextView -keyDown: and -mouseDown: covers every editable control in the app. */
__attribute__((constructor))
static void gb_installTextViewKeyDown(void)
{
  Class cls = objc_getClass("NSTextView");
  if (!cls) return;
  Method m = class_getInstanceMethod(cls, @selector(keyDown:));
  if (m)
    {
      s_orig_keyDown = (void (*)(id, SEL, NSEvent *))method_getImplementation(m);
      method_setImplementation(m, (IMP)s_gb_textView_keyDown);
    }
  Method m2 = class_getInstanceMethod(cls, @selector(mouseDown:));
  /* Adds the delete actions libs-gui lacks, never replacing its own. */
  class_addMethod(cls, @selector(deleteWordBackward:), (IMP)GBDeleteWordBackward, "v@:@");
  class_addMethod(cls, @selector(deleteWordForward:), (IMP)GBDeleteWordForward, "v@:@");
  class_addMethod(cls, @selector(deleteToBeginningOfLine:), (IMP)GBDeleteToBeginningOfLine,
                  "v@:@");
  if (m2)
    {
      s_orig_mouseDown = (void (*)(id, SEL, NSEvent *))method_getImplementation(m2);
      method_setImplementation(m2, (IMP)s_gb_textView_mouseDown);
    }
}
