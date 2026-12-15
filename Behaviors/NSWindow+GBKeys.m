/*
 * NSWindow+GBKeys.m
 *
 * Window keys of the classic desktop, in every app:
 * - In a dialog (a panel, a sheet or a modal window) Escape and Command-period
 *   press Cancel, and Command-D and Command-Delete press Don't Save.  NSAlert
 *   gives those buttons their keys; this covers every other dialog, and adds
 *   Command-period and Command-Delete, which nothing in libs-gui knows.
 * - Command-` brings the app's next window to the front, sending the front one
 *   to the back, so repeating it visits every window; Command-Shift-` goes the
 *   other way.
 * - Closing a window with Option held closes the app's other windows too
 *   (GBWindowCloseAllOthers, called from NSWindow+GBSheet.m's -performClose:).
 *
 * The keys are looked at after the window's own key equivalents, so a button
 * or a control that claims one of them keeps it.
 *
 * TODO: Upstream to GNUstep - NSWindow should map Command-period to Escape
 * and press a dialog's Cancel button for it, and +[NSEvent modifierFlags]
 * (a FIXME that answers 0) should report the keyboard, so a close sent by the
 * window manager could tell that Option is held.
 *
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause OR GPL-3.0-or-later
 */

#import <AppKit/AppKit.h>
#import <GNUstepGUI/GSDisplayServer.h>
#include <X11/Xlib.h>
#include <X11/keysym.h>

#import "GBRuntime.h"
#import "GBWindowKeys.h"

/* libs-gui's bundle, which holds the translations of its own button titles. */
extern NSBundle *GSGuiBundle(void);

@interface NSWindow (GBKeys)
- (BOOL)gb_keysPerformKeyEquivalent:(NSEvent *)event;
@end

/* A title as an app may have written it: as given, as libs-gui translates
 * it, or as the app translates it. */
static BOOL GBTitleIs(NSButton *button, NSArray *titles)
{
  NSString *title = [button title];
  NSString *key;

  for (key in titles) {
    if ([title isEqualToString:key] ||
        [title isEqualToString:[GSGuiBundle() localizedStringForKey:key value:key table:nil]] ||
        [title isEqualToString:[[NSBundle mainBundle] localizedStringForKey:key
                                                                      value:key
                                                                      table:nil]]) {
      return YES;
    }
  }
  return NO;
}

/* A button the user can press now whose key equivalent is key with
 * modifiers, or whose title is one of titles. */
static NSButton *GBButtonFor(NSView *view, NSString *key, NSUInteger modifiers, NSArray *titles)
{
  NSView *subview;

  if ([view isKindOfClass:[NSButton class]]) {
    NSButton *button = (NSButton *)view;

    if ([button isEnabled] && [button isHiddenOrHasHiddenAncestor] == NO &&
        (([[button keyEquivalent] isEqualToString:key] &&
          [button keyEquivalentModifierMask] == modifiers) ||
         GBTitleIs(button, titles))) {
      return button;
    }
  }
  for (subview in [view subviews]) {
    NSButton *found = GBButtonFor(subview, key, modifiers, titles);

    if (found != nil) {
      return found;
    }
  }
  return nil;
}

static BOOL GBIsDialog(NSWindow *window)
{
  return [window isKindOfClass:[NSPanel class]] || [NSApp modalWindow] == window ||
         [window sheetParent] != nil;
}

/* YES when the key pressed a dialog button. */
static BOOL GBPressDialogButton(NSWindow *window, unichar key, NSUInteger modifiers)
{
  NSButton *button = nil;

  if (GBIsDialog(window) == NO) {
    return NO;
  }
  if ((key == 0x1b && modifiers == 0) || (key == '.' && modifiers == NSCommandKeyMask)) {
    button = GBButtonFor([window contentView], @"\e", 0, @[ @"Cancel" ]);
  }
  else if (modifiers == NSCommandKeyMask &&
           (key == 'd' || key == NSDeleteCharacter || key == NSBackspaceCharacter)) {
    button = GBButtonFor([window contentView], @"d", NSCommandKeyMask,
                         @[ @"Don't Save", @"Don’t Save" ]);
  }
  if (button == nil) {
    return NO;
  }
  [button performClick:window];
  return YES;
}

/* The windows Command-` visits and Option-close closes: the app's ordinary
 * windows the user can see, front to back.  Panels (inspectors, palettes)
 * and sheets stay out, as in the classic desktop. */
static NSArray *GBDocumentWindows(void)
{
  NSMutableArray *windows = [NSMutableArray array];
  NSWindow *window;

  /* -orderedWindows already leaves the panels out. */
  for (window in [NSApp orderedWindows]) {
    if ([window isVisible] && [window isMiniaturized] == NO && [window canBecomeKeyWindow] &&
        ([window styleMask] & NSTitledWindowMask) && [window sheetParent] == nil &&
        [window level] == NSNormalWindowLevel) {
      [windows addObject:window];
    }
  }
  return windows;
}

static void GBCycleWindows(BOOL backward)
{
  NSArray *windows = GBDocumentWindows();

  if ([windows count] < 2) {
    return;
  }
  if (backward) {
    [[windows lastObject] makeKeyAndOrderFront:nil];
  }
  else {
    [[windows objectAtIndex:1] makeKeyAndOrderFront:nil];
    [[windows objectAtIndex:0] orderBack:nil];
  }
}

BOOL GBWindowCloseAllOthers(NSWindow *window, BOOL optionHeld)
{
  /* Each window closed here comes back through -performClose: with Option
   * still held. */
  static BOOL closing = NO;
  NSWindow *other;

  if (optionHeld == NO || closing || ([window styleMask] & NSClosableWindowMask) == 0) {
    return NO;
  }
  closing = YES;
  @try {
    for (other in GBDocumentWindows()) {
      if (other != window && ([other styleMask] & NSClosableWindowMask)) {
        [other performClose:window];
      }
    }
  }
  @finally {
    closing = NO;
  }
  return YES;
}

/* The keysym an Option key default names, read the way libs-back reads it. */
static KeySym GBKeySymDefault(NSString *name, KeySym fallback)
{
  NSString *value = [[NSUserDefaults standardUserDefaults] stringForKey:name];

  return value == nil ? fallback : XStringToKeysym([value UTF8String]);
}

static BOOL GBKeyIsDown(Display *dpy, const char keys[32], KeySym sym)
{
  KeyCode code = sym == NoSymbol ? 0 : XKeysymToKeycode(dpy, sym);

  return code != 0 && (keys[code / 8] & (1 << (code % 8))) != 0;
}

BOOL GBOptionKeyHeld(void)
{
  NSEvent *event = [NSApp currentEvent];
  GSDisplayServer *server = GSCurrentServer();
  Class xgServer = NSClassFromString(@"XGServer");
  Display *dpy;
  KeySym first;
  char keys[32];

  /* A close button in the window, or a key equivalent, says so itself. */
  if ([event type] != NSAppKitDefined && ([event modifierFlags] & NSAlternateKeyMask)) {
    return YES;
  }
  if (xgServer == Nil || [server isKindOfClass:xgServer] == NO ||
      (dpy = (Display *)[server serverDevice]) == NULL) {
    return NO;
  }
  XQueryKeymap(dpy, keys);
  /* libs-back's choice of Option keys, including its stand-in for a
   * keyboard without a right Alt key. */
  first = GBKeySymDefault(@"GSFirstAlternateKey", XK_Alt_R);
  if (XKeysymToKeycode(dpy, first) == 0) {
    first = XK_Mode_switch;
  }
  return GBKeyIsDown(dpy, keys, first) ||
         GBKeyIsDown(dpy, keys, GBKeySymDefault(@"GSSecondAlternateKey", NoSymbol));
}

/* NSWindow's -keyDown: offers every key no view took to -performKeyEquivalent:
 * again with Command added.  Only a key typed with Command counts here, or a
 * plain d would press Don't Save and a plain ` switch windows. */
static BOOL GBTypedWithCommand(NSEvent *event)
{
  NSEvent *current = [NSApp currentEvent];

  return ([event modifierFlags] & NSCommandKeyMask) &&
         ([current type] != NSKeyDown || ([current modifierFlags] & NSCommandKeyMask));
}

@implementation NSWindow (GBKeys)

+ (void)load
{
  GBSwizzleMethod(objc_getClass("NSWindow"), @selector(performKeyEquivalent:),
                  @selector(gb_keysPerformKeyEquivalent:));
}

- (BOOL)gb_keysPerformKeyEquivalent:(NSEvent *)event
{
  NSString *keys = [event charactersIgnoringModifiers];
  NSUInteger modifiers = [event modifierFlags] & (NSCommandKeyMask | NSAlternateKeyMask |
                                                  NSControlKeyMask | NSShiftKeyMask);
  unichar key;

  if ([self gb_keysPerformKeyEquivalent:event]) {
    return YES;
  }
  if ([event type] != NSKeyDown || [keys length] != 1) {
    return NO;
  }
  key = [keys characterAtIndex:0];
  if ((modifiers & NSCommandKeyMask) && GBTypedWithCommand(event) == NO) {
    return NO;
  }
  if (GBPressDialogButton(self, key, modifiers)) {
    return YES;
  }
  /* Shift-` is ~ on most layouts. */
  if ((key == '`' || key == '~') && (modifiers & ~NSShiftKeyMask) == NSCommandKeyMask) {
    GBCycleWindows((modifiers & NSShiftKeyMask) != 0);
    return YES;
  }
  return NO;
}

@end
