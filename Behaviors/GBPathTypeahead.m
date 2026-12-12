/*
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause
 */

#import "GBPathTypeahead.h"
#import "GBFileListing.h"

@implementation GBPathTypeahead
{
  __weak NSControl *_control;
  NSString *_suggestion;
  BOOL _deleting;
  BOOL _pending;
}

- (instancetype)initWithControl:(NSControl *)control
{
  if ((self = [super init]) != nil)
    {
      _control = control;
      _completesNames = YES;
    }
  return self;
}

/* The field editor while it edits the control, else nil. */
- (NSTextView *)editor
{
  NSWindow *window = [_control window];
  NSText *editor = [window fieldEditor: NO forObject: _control];
  if (editor == nil || [editor delegate] != (id)_control || [window firstResponder] != editor
      || ![editor isKindOfClass: [NSTextView class]])
    {
      return nil;
    }
  return (NSTextView *)editor;
}

- (NSString *)suggestion
{
  return _suggestion;
}

- (void)reset
{
  _suggestion = nil;
  _deleting = NO;
}

- (void)dropSuggestion
{
  if (_suggestion == nil)
    {
      return;
    }
  NSTextView *editor = [self editor];
  NSString *text = [[editor string] copy];
  NSUInteger len = [_suggestion length];
  if (editor != nil && [text hasSuffix: _suggestion])
    {
      NSRange selected = [editor selectedRange];
      NSUInteger typed = [text length] - len;
      [[editor textStorage] deleteCharactersInRange: NSMakeRange(typed, len)];
      [editor setSelectedRange: NSMakeRange(MIN(selected.location, typed), 0)];
    }
  _suggestion = nil;
}

/* The grey text becomes typed text, with the insertion point after it, and
 * what follows it is offered next. */
- (void)acceptSuggestion
{
  NSTextView *editor = [self editor];
  NSString *text = [[editor string] copy];
  if (editor != nil && [text hasSuffix: _suggestion])
    {
      NSRange all = NSMakeRange(0, [text length]);
      [[editor textStorage] addAttribute: NSForegroundColorAttributeName
                                   value: [editor textColor] ?: [NSColor textColor]
                                   range: all];
      [editor setSelectedRange: NSMakeRange([text length], 0)];
    }
  _suggestion = nil;
  _deleting = NO;
  [self showSuggestion];
}

- (BOOL)handleEvent:(NSEvent *)event
{
  if ([event type] == NSKeyDown)
    {
      NSString *chars = [event charactersIgnoringModifiers];
      unichar ch = [chars length] == 1 ? [chars characterAtIndex: 0] : 0;
      /* Nothing is offered for what is left after deleting, or the text
       * could not be deleted past the suggestion. */
      _deleting = (ch == NSDeleteCharacter || ch == NSBackspaceCharacter
                   || ch == NSDeleteFunctionKey);
    }
  if (_suggestion == nil)
    {
      return NO;
    }
  if ([event type] == NSKeyDown)
    {
      NSString *chars = [event charactersIgnoringModifiers];
      unichar ch = [chars length] == 1 ? [chars characterAtIndex: 0] : 0;
      NSUInteger mods = [event modifierFlags]
        & (NSCommandKeyMask | NSControlKeyMask | NSAlternateKeyMask | NSShiftKeyMask);
      if ((ch == '\t' || ch == NSRightArrowFunctionKey) && mods == 0 && [self editor] != nil)
        {
          [self acceptSuggestion];
          return YES;
        }
      [self dropSuggestion];
      return NO;
    }
  if ([event type] == NSLeftMouseDown || [event type] == NSRightMouseDown
      || [event type] == NSOtherMouseDown)
    {
      [self dropSuggestion];
    }
  return NO;
}

- (void)textDidChange
{
  /* The text storage is not to be changed while it reports a change. */
  if (_pending)
    {
      return;
    }
  _pending = YES;
  [self performSelector: @selector(deferredUpdate) withObject: nil afterDelay: 0
                inModes: @[NSDefaultRunLoopMode, NSModalPanelRunLoopMode, NSEventTrackingRunLoopMode]];
}

- (void)deferredUpdate
{
  _pending = NO;
  [self showSuggestion];
}

- (void)showSuggestion
{
  NSTextView *editor = [self editor];
  if (editor == nil)
    {
      return;
    }
  [self dropSuggestion];
  /* A copy: the editor's string is its live text storage. */
  NSString *typed = [[editor string] copy];
  NSRange selected = [editor selectedRange];
  /* Only at the end of what is typed, and not while deleting it. */
  if (selected.length > 0 || selected.location != [typed length] || _deleting)
    {
      return;
    }
  if (!_completesNames && [typed rangeOfString: @"/"].location == NSNotFound && ![typed hasPrefix: @"~"])
    {
      return;
    }
  NSString *rest = [GBFileListing completionForTypedPath: typed base: _baseDirectory];
  if ([rest length] == 0)
    {
      return;
    }
  NSDictionary *grey = @{
    NSForegroundColorAttributeName: [NSColor disabledControlTextColor],
    NSFontAttributeName: [editor font] ?: [NSFont userFontOfSize: 0]
  };
  NSAttributedString *shown = [[NSAttributedString alloc] initWithString: rest attributes: grey];
  NSTextStorage *storage = [editor textStorage];
  [storage beginEditing];
  [storage appendAttributedString: shown];
  [storage endEditing];
  [editor setSelectedRange: NSMakeRange([typed length], 0)];
  _suggestion = [rest copy];

}

@end
