/*
 * SPDX-License-Identifier: BSD-2-Clause OR GPL-3.0-or-later
 */

/* ObjectTesting coverage for the text keys of NSTextView+GB: Command with
 * the arrows moves to the ends of the line and the document; Option with
 * Up and Down moves by paragraph; Option and Command with the delete keys
 * delete a word or back to the start of the line; Home and End scroll
 * without moving the insertion point; Command-E, Command-G and
 * Command-Shift-G find the selection again.  Needs an X display; run with
 * -GSTheme GNUstep so the Eau theme bundle is not loaded on top. */

#import "Testing.h"
#import <AppKit/AppKit.h>

static NSEvent *keyEvent(NSWindow *w, unichar c, NSUInteger mods)
{
  NSString *chars = [NSString stringWithCharacters:&c length:1];

  return [NSEvent keyEventWithType:NSKeyDown
                          location:NSZeroPoint
                     modifierFlags:mods
                         timestamp:0
                      windowNumber:[w windowNumber]
                           context:nil
                        characters:chars
       charactersIgnoringModifiers:chars
                         isARepeat:NO
                           keyCode:0];
}

static NSUInteger caret(NSTextView *text)
{
  return [text selectedRange].location;
}

static void put(NSTextView *text, NSString *string, NSUInteger at)
{
  [text setString:string];
  [text setSelectedRange:NSMakeRange(at, 0)];
}

int main(void)
{
  NSAutoreleasePool *arp = [NSAutoreleasePool new];
  NSWindow *window;
  NSScrollView *scroll;
  NSTextView *text;
  NSUInteger fn = NSFunctionKeyMask;
  NSUInteger cmd = NSCommandKeyMask;
  NSUInteger opt = NSAlternateKeyMask;

  [NSApplication sharedApplication];
  window = [[NSWindow alloc] initWithContentRect:NSMakeRect(100, 100, 300, 200)
                                       styleMask:NSTitledWindowMask
                                         backing:NSBackingStoreBuffered
                                           defer:NO];
  scroll = [[[NSScrollView alloc] initWithFrame:NSMakeRect(0, 0, 300, 200)] autorelease];
  text = [[[NSTextView alloc] initWithFrame:NSMakeRect(0, 0, 280, 200)] autorelease];
  [text setVerticallyResizable:YES];
  [text setUsesFindPanel:YES];
  [scroll setHasVerticalScroller:YES];
  [scroll setDocumentView:text];
  [window setContentView:scroll];
  [window makeFirstResponder:text];

  START_SET("Command with the arrows goes to the ends")
  put(text, @"one two three\nfour five\nsix", 5);
  [text keyDown:keyEvent(window, NSLeftArrowFunctionKey, fn | cmd)];
  PASS(caret(text) == 0, "Command-Left goes to the start of the line (%lu)",
       (unsigned long)caret(text));
  [text keyDown:keyEvent(window, NSRightArrowFunctionKey, fn | cmd)];
  PASS(caret(text) == 13, "Command-Right goes to its end (%lu)", (unsigned long)caret(text));
  [text keyDown:keyEvent(window, NSDownArrowFunctionKey, fn | cmd)];
  PASS(caret(text) == 27, "Command-Down goes to the end of the text (%lu)",
       (unsigned long)caret(text));
  [text keyDown:keyEvent(window, NSUpArrowFunctionKey, fn | cmd)];
  PASS(caret(text) == 0, "Command-Up goes to its start (%lu)", (unsigned long)caret(text));
  [text keyDown:keyEvent(window, NSRightArrowFunctionKey, fn | cmd | NSShiftKeyMask)];
  PASS(NSEqualRanges([text selectedRange], NSMakeRange(0, 13)),
       "with Shift it selects to the end of the line");
  [text keyDown:keyEvent(window, NSDownArrowFunctionKey, fn | cmd | NSShiftKeyMask)];
  PASS(NSEqualRanges([text selectedRange], NSMakeRange(0, 27)), "and on to the end of the text");
  END_SET("Command with the arrows goes to the ends")

  START_SET("Option with Up and Down goes by paragraph")
  put(text, @"one two three\nfour five\nsix", 5);
  [text keyDown:keyEvent(window, NSDownArrowFunctionKey, fn | opt)];
  PASS(caret(text) == 13, "Option-Down goes to the end of the paragraph (%lu)",
       (unsigned long)caret(text));
  [text keyDown:keyEvent(window, NSDownArrowFunctionKey, fn | opt)];
  PASS(caret(text) == 23, "and again to the end of the next one (%lu)", (unsigned long)caret(text));
  [text keyDown:keyEvent(window, NSUpArrowFunctionKey, fn | opt)];
  PASS(caret(text) == 14, "Option-Up goes to the start of the paragraph (%lu)",
       (unsigned long)caret(text));
  [text keyDown:keyEvent(window, NSUpArrowFunctionKey, fn | opt)];
  PASS(caret(text) == 0, "and again to the start of the one before (%lu)",
       (unsigned long)caret(text));
  END_SET("Option with Up and Down goes by paragraph")

  START_SET("Option and Command delete words and lines")
  put(text, @"one two three", 7);
  [text keyDown:keyEvent(window, NSDeleteCharacter, opt)];
  PASS([[text string] isEqualToString:@"one  three"], "Option-Delete deletes the word before (%s)",
       [[text string] UTF8String]);
  put(text, @"one two three", 4);
  [text keyDown:keyEvent(window, NSDeleteFunctionKey, fn | opt)];
  PASS([[text string] isEqualToString:@"one  three"],
       "Option-Forward Delete deletes the word after (%s)", [[text string] UTF8String]);
  put(text, @"zero\none two three", 12);
  [text keyDown:keyEvent(window, NSDeleteCharacter, cmd)];
  PASS([[text string] isEqualToString:@"zero\n three"],
       "Command-Delete deletes to the start of the line (%s)", [[text string] UTF8String]);
  [text setSelectedRange:NSMakeRange(0, 4)];
  [text keyDown:keyEvent(window, NSDeleteCharacter, opt)];
  PASS([[text string] isEqualToString:@"\n three"], "a selection is deleted alone (%s)",
       [[text string] UTF8String]);
  END_SET("Option and Command delete words and lines")

  START_SET("Home and End scroll and keep the insertion point")
  {
    NSMutableString *lines = [NSMutableString string];
    int i;

    for (i = 0; i < 200; i++) {
      [lines appendFormat:@"line %d\n", i];
    }
    put(text, lines, 10);
    [[text layoutManager] glyphRangeForTextContainer:[text textContainer]];
    [text sizeToFit];
    PASS(NSHeight([text bounds]) > 1000, "the text is taller than its view (%.0f)",
         NSHeight([text bounds]));
    [text keyDown:keyEvent(window, NSEndFunctionKey, fn)];
    PASS(NSMaxY([text visibleRect]) >= NSMaxY([text bounds]) - 1,
         "End shows the end (%.0f of %.0f)", NSMaxY([text visibleRect]), NSMaxY([text bounds]));
    PASS(caret(text) == 10, "and leaves the insertion point (%lu)", (unsigned long)caret(text));
    [text keyDown:keyEvent(window, NSHomeFunctionKey, fn)];
    PASS(NSMinY([text visibleRect]) == 0, "Home shows the start (%.0f)",
         NSMinY([text visibleRect]));
    PASS(caret(text) == 10, "and leaves the insertion point (%lu)", (unsigned long)caret(text));
  }
  END_SET("Home and End scroll and keep the insertion point")

  START_SET("Command-E and Command-G find the selection again")
  put(text, @"pear four plum four fig", 0);
  [text setSelectedRange:NSMakeRange(5, 4)];
  [text keyDown:keyEvent(window, 'e', cmd)];
  [text keyDown:keyEvent(window, 'g', cmd)];
  PASS(NSEqualRanges([text selectedRange], NSMakeRange(15, 4)),
       "Command-G finds the next one (%lu)", (unsigned long)caret(text));
  [text keyDown:keyEvent(window, 'G', cmd | NSShiftKeyMask)];
  PASS(NSEqualRanges([text selectedRange], NSMakeRange(5, 4)),
       "Command-Shift-G the one before (%lu)", (unsigned long)caret(text));
  PASS([[text string] isEqualToString:@"pear four plum four fig"], "and no letter is typed (%s)",
       [[text string] UTF8String]);
  END_SET("Command-E and Command-G find the selection again")

  [arp release];
  return 0;
}
