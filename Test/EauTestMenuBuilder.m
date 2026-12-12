/*
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause OR GPL-3.0-or-later
 */

#import "EauTestMenuBuilder.h"

static id<NSMenuItem> addItem(NSMenu *menu, NSString *title, SEL action, NSString *key)
{
  return [menu addItemWithTitle: title action: action keyEquivalent: key];
}

static NSMenu *addSubmenu(NSMenu *mainMenu, NSString *title)
{
  NSMenuItem *item = [[NSMenuItem alloc] initWithTitle: title
                                                action: NULL
                                         keyEquivalent: @""];
  NSMenu *submenu = [[NSMenu alloc] initWithTitle: title];
  [item setSubmenu: submenu];
  [mainMenu addItem: item];
  return submenu;
}

/* A diamond, the kind of custom state image a Window menu puts before a
   minimized window. */
static NSImage *diamondImage(void)
{
  NSImage *image = [[NSImage alloc] initWithSize: NSMakeSize(8, 8)];
  NSBezierPath *path = [NSBezierPath bezierPath];

  [image lockFocus];
  [path moveToPoint: NSMakePoint(4, 0)];
  [path lineToPoint: NSMakePoint(8, 4)];
  [path lineToPoint: NSMakePoint(4, 8)];
  [path lineToPoint: NSMakePoint(0, 4)];
  [path closePath];
  [[NSColor blackColor] set];
  [path fill];
  [image unlockFocus];
  return image;
}

static void addStateItem(NSMenu *menu, NSString *title, BOOL enabled,
                         NSInteger state, NSImage *image, NSString *key)
{
  NSMenuItem *item = (NSMenuItem *)addItem(menu, title,
                                           enabled ? @selector(toggleState:) : NULL,
                                           key);
  if (enabled)
    {
      [item setTarget: [EauTestMenuBuilder class]];
    }
  [item setState: state];
  if (image != nil)
    {
      [item setImage: image];
    }
}

@implementation EauTestMenuBuilder

/* Choosing an enabled item of the States menu turns its check on or off. */
+ (void)toggleState:(id)sender
{
  [sender setState: [sender state] == NSOnState ? NSOffState : NSOnState];
}

+ (NSMenu *)mainMenuForApplicationName:(NSString *)appName
{
  NSMenu *mainMenu = [[NSMenu alloc] initWithTitle: appName];

  NSMenu *appMenu = addSubmenu(mainMenu, appName);
  addItem(appMenu, [NSString stringWithFormat: @"About %@", appName],
          @selector(orderFrontStandardAboutPanel:), @"");
  [appMenu addItem: [NSMenuItem separatorItem]];
  NSMenu *servicesMenu = [[NSMenu alloc] initWithTitle: @"Services"];
  [addItem(appMenu, @"Services", NULL, @"") setSubmenu: servicesMenu];
  [NSApp setServicesMenu: servicesMenu];
  [appMenu addItem: [NSMenuItem separatorItem]];
  addItem(appMenu, [NSString stringWithFormat: @"Hide %@", appName],
          @selector(hide:), @"h");
  addItem(appMenu, @"Hide Others", @selector(hideOtherApplications:), @"");
  addItem(appMenu, @"Show All", @selector(unhideAllApplications:), @"");
  [appMenu addItem: [NSMenuItem separatorItem]];
  addItem(appMenu, [NSString stringWithFormat: @"Quit %@", appName],
          @selector(terminate:), @"q");

  NSMenu *fileMenu = addSubmenu(mainMenu, @"File");
  addItem(fileMenu, @"New", @selector(newDocument:), @"n");
  addItem(fileMenu, @"Open...", @selector(openDocument:), @"o");
  [fileMenu addItem: [NSMenuItem separatorItem]];
  addItem(fileMenu, @"Close", @selector(performClose:), @"w");
  addItem(fileMenu, @"Save", @selector(saveDocument:), @"s");
  addItem(fileMenu, @"Save As...", @selector(saveDocumentAs:), @"S");
  [fileMenu addItem: [NSMenuItem separatorItem]];
  addItem(fileMenu, @"Page Setup...", @selector(runPageLayout:), @"P");
  addItem(fileMenu, @"Print...", @selector(print:), @"p");

  NSMenu *editMenu = addSubmenu(mainMenu, @"Edit");
  addItem(editMenu, @"Undo", @selector(undo:), @"z");
  addItem(editMenu, @"Redo", @selector(redo:), @"Z");
  [editMenu addItem: [NSMenuItem separatorItem]];
  addItem(editMenu, @"Cut", @selector(cut:), @"x");
  addItem(editMenu, @"Copy", @selector(copy:), @"c");
  addItem(editMenu, @"Paste", @selector(paste:), @"v");
  addItem(editMenu, @"Delete", @selector(delete:), @"");
  addItem(editMenu, @"Select All", @selector(selectAll:), @"a");

  NSMenu *formatMenu = addSubmenu(mainMenu, @"Format");
  addItem(formatMenu, @"Show Fonts", @selector(orderFrontFontPanel:), @"t");
  addItem(formatMenu, @"Show Colors", @selector(orderFrontColorPanel:), @"C");

  /* Every way a menu item marks a state, enabled and disabled, next to
     items with icons, so the state column can be checked at a glance. */
  NSMenu *statesMenu = addSubmenu(mainMenu, @"States");
  NSImage *icon = [NSImage imageNamed: @"common_Home"];
  addStateItem(statesMenu, @"On", YES, NSOnState, nil, @"");
  addStateItem(statesMenu, @"Mixed", YES, NSMixedState, nil, @"");
  addStateItem(statesMenu, @"Off", YES, NSOffState, nil, @"k");
  NSMenuItem *custom = (NSMenuItem *)addItem(statesMenu, @"Custom State Image",
                                             @selector(toggleState:), @"");
  [custom setTarget: [EauTestMenuBuilder class]];
  [custom setOnStateImage: diamondImage()];
  [custom setState: NSOnState];
  [statesMenu addItem: [NSMenuItem separatorItem]];
  addStateItem(statesMenu, @"Disabled On", NO, NSOnState, nil, @"");
  addStateItem(statesMenu, @"Disabled Mixed", NO, NSMixedState, nil, @"");
  addStateItem(statesMenu, @"Disabled Off", NO, NSOffState, nil, @"");
  [statesMenu addItem: [NSMenuItem separatorItem]];
  addStateItem(statesMenu, @"Icon", YES, NSOffState, icon, @"");
  addStateItem(statesMenu, @"Icon and On", YES, NSOnState, icon, @"");
  addStateItem(statesMenu, @"Disabled Icon", NO, NSOffState, icon, @"");
  addStateItem(statesMenu, @"Disabled Icon and On", NO, NSOnState, icon, @"");

  NSMenu *windowMenu = addSubmenu(mainMenu, @"Window");
  addItem(windowMenu, @"Minimize", @selector(performMiniaturize:), @"m");
  addItem(windowMenu, @"Zoom", @selector(performZoom:), @"");
  [windowMenu addItem: [NSMenuItem separatorItem]];
  /* The showcase is a second, additional window - the uitest scripts under
   * Tests/ target the classic window this app has always opened at launch,
   * so that behavior is untouched; this is purely an extra way in. */
  addItem(windowMenu, @"Showcase", @selector(showShowcase:), @"");
  [windowMenu addItem: [NSMenuItem separatorItem]];
  addItem(windowMenu, @"Bring All to Front", @selector(arrangeInFront:), @"");
  [NSApp setWindowsMenu: windowMenu];

  NSMenu *helpMenu = addSubmenu(mainMenu, @"Help");
  addItem(helpMenu, [NSString stringWithFormat: @"%@ Help", appName],
          @selector(showHelp:), @"?");

  return mainMenu;
}

@end
