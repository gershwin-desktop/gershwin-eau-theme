/*
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause OR GPL-3.0-or-later
 */

/* ObjectTesting coverage for how often the menu client validates and
 * serializes the main menu for Menu.app.  While an application starts, its
 * main menu is set, its window becomes key, it becomes active and its items
 * change, all within a moment: that must cost one validation and one
 * serialization, the last state must be the one sent, nothing may be done
 * while no Menu.app has answered, and the check for changed enabled states
 * must not repeat what the push of the whole menu just sent.  Needs an X
 * display; run with -GSTheme GNUstep so the Eau theme bundle is not loaded
 * on top. */

#import <AppKit/AppKit.h>
#import "Testing.h"
#import "GBMenuClient.h"

@interface GBMenuClient (TestedPrivate)
- (NSNumber *)_windowIdentifierForWindow:(NSWindow *)window;
- (NSDictionary *)_serializeMenu:(NSMenu *)menu;
- (void)macintoshMenuDidChange:(NSNotification *)notification;
- (void)windowDidBecomeKey:(NSNotification *)notification;
- (void)applicationDidBecomeActive:(NSNotification *)notification;
- (void)_pushMenuEnabledStatesIfChanged;
- (BOOL)_ensureMenuClientRegistered:(BOOL)verify;
@end

@interface PCView : NSView
{
@public
  int validations;
  BOOL mode;
  BOOL allowed;
}
@end

@implementation PCView
- (BOOL) acceptsFirstResponder { return YES; }
- (void) first: (id)sender {}
- (void) second: (id)sender {}
- (void) toggleMode: (id)sender { mode = !mode; }
- (BOOL) validateMenuItem: (NSMenuItem *)item
{
  validations++;
  if ([item action] == @selector(toggleMode:))
    {
      [item setState: mode ? NSOnState : NSOffState];
    }
  if ([item action] == @selector(second:))
    {
      return allowed;
    }
  return YES;
}
@end

/* Stands in for the link to Menu.app (GBMenuServerLink) and keeps what was
 * sent. */
@interface PCServer : NSObject
{
@public
  int windowMenus;
  int applicationMenus;
  int windowStates;
  int applicationStates;
  NSDictionary *lastWindowMenu;
  NSDictionary *lastApplicationMenu;
  NSDictionary *lastWindowStates;
  NSDictionary *lastApplicationStates;
  NSNumber *lastWindow;
}
- (void) forget;
@end

@implementation PCServer
- (void) updateMenu: (NSDictionary *)menuData forWindow: (NSNumber *)windowId
{
  windowMenus++;
  ASSIGN(lastWindowMenu, menuData);
  ASSIGN(lastWindow, windowId);
}
- (void) updateApplicationMenu: (NSDictionary *)menuData
{
  applicationMenus++;
  ASSIGN(lastApplicationMenu, menuData);
}
- (void) updateStates: (NSDictionary *)menuData forWindow: (NSNumber *)windowId
{
  windowStates++;
  ASSIGN(lastWindowStates, menuData);
}
- (void) updateApplicationStates: (NSDictionary *)menuData
{
  applicationStates++;
  ASSIGN(lastApplicationStates, menuData);
}
- (void) unregisterWindow: (NSNumber *)windowId
{
}
- (void) forget
{
  windowMenus = applicationMenus = windowStates = applicationStates = 0;
  DESTROY(lastWindowMenu);
  DESTROY(lastApplicationMenu);
  DESTROY(lastWindowStates);
  DESTROY(lastApplicationStates);
}
@end

static void spin(void)
{
  [[NSRunLoop currentRunLoop]
    runUntilDate: [NSDate dateWithTimeIntervalSinceNow: 0.4]];
}

/* Only what may run while a modal panel is open. */
static void spinModally(void)
{
  NSDate *end = [NSDate dateWithTimeIntervalSinceNow: 0.4];

  while ([end timeIntervalSinceNow] > 0)
    {
      [[NSRunLoop currentRunLoop] runMode: NSModalPanelRunLoopMode beforeDate: end];
    }
}

static NSDictionary *itemIn(NSDictionary *menuData, NSUInteger top, NSUInteger idx)
{
  NSDictionary *sub = [[[menuData objectForKey: @"items"] objectAtIndex: top]
                        objectForKey: @"submenu"];
  return [[sub objectForKey: @"items"] objectAtIndex: idx];
}

int main(void)
{
  NSAutoreleasePool *pool = [NSAutoreleasePool new];
  [NSApplication sharedApplication];
  [NSApp finishLaunching];

  NSMenu *main = [[NSMenu alloc] initWithTitle: @"Main"];
  NSMenuItem *edit = (NSMenuItem *)[main addItemWithTitle: @"Edit" action: NULL keyEquivalent: @""];
  NSMenu *sub = [[NSMenu alloc] initWithTitle: @"Edit"];
  NSMenuItem *first = (NSMenuItem *)[sub addItemWithTitle: @"First" action: @selector(first:) keyEquivalent: @""];
  [sub addItemWithTitle: @"Second" action: @selector(second:) keyEquivalent: @""];
  [sub addItemWithTitle: @"Mode" action: @selector(toggleMode:) keyEquivalent: @""];
  [main setSubmenu: sub forItem: edit];
  [NSApp setMainMenu: main];
  /* AppKit may put an application menu in front of ours. */
  NSUInteger e = [main indexOfItem: edit];

  NSWindow *win = [[NSWindow alloc]
    initWithContentRect: NSMakeRect(100, 100, 200, 100)
              styleMask: NSTitledWindowMask
                backing: NSBackingStoreBuffered
                  defer: NO];
  PCView *view = [[PCView alloc] initWithFrame: NSMakeRect(0, 0, 200, 100)];
  view->allowed = YES;
  [win setContentView: view];
  [NSApp activateIgnoringOtherApps: YES];
  [win makeKeyAndOrderFront: nil];
  spin();
  [win makeFirstResponder: view];
  PASS([NSApp keyWindow] == win && [win firstResponder] == view,
       "test window is key and its view is first responder");

  /* Not -init: that would register with the user's live Menu.app.  A
     connection that is there keeps the client from registering its name. */
  GBMenuClient *client = [GBMenuClient alloc];
  NSMutableDictionary *menus = [NSMutableDictionary dictionary];
  PCServer *server = [PCServer new];
  [client setValue: menus forKey: @"menuByWindowId"];
  [client setValue: server forKey: @"serverLink"];
  [client setValue: [NSObject new] forKey: @"menuClientConnection"];
  [client setValue: [NSNumber numberWithBool: YES] forKey: @"menuServerAvailable"];
  NSNumber *wid = [client _windowIdentifierForWindow: win];
  PASS(wid != nil, "window has an identifier");

  NSNotification *menuChanged =
    [NSNotification notificationWithName: @"NSMacintoshMenuDidChangeNotification" object: main];
  NSNotification *becameKey =
    [NSNotification notificationWithName: NSWindowDidBecomeKeyNotification object: win];
  NSNotification *becameActive =
    [NSNotification notificationWithName: NSApplicationDidBecomeActiveNotification object: NSApp];

  /* What one validation of the whole menu costs, and what it produces. */
  view->validations = 0;
  NSUInteger before = [GBMenuClient fullSerializationCount];
  NSDictionary *reference = [client _serializeMenu: main];
  int onePass = view->validations;
  PASS(onePass > 0, "serializing the menu validates its items");
  PASS([GBMenuClient fullSerializationCount] == before + 1,
       "the serialization of a whole menu is counted once, submenus included");

  /* 1. Everything an application does while it starts, in one pass of the
        run loop. */
  view->validations = 0;
  before = [GBMenuClient fullSerializationCount];
  [client macintoshMenuDidChange: menuChanged];
  [client setMenu: main forWindow: win];
  [client windowDidBecomeKey: becameKey];
  [client applicationDidBecomeActive: becameActive];
  [client macintoshMenuDidChange: menuChanged];
  [client macintoshMenuDidChange: menuChanged];
  spin();
  PASS([GBMenuClient fullSerializationCount] == before + 1,
       "several triggers in one pass serialize the menu once");
  PASS(server->windowMenus == 1 && server->applicationMenus == 1,
       "and send the window's menu and the application's menu once each");

  /* The same when the window becomes key a little after the main menu was
     set, as it does while an application starts. */
  view->validations = 0;
  before = [GBMenuClient fullSerializationCount];
  [server forget];
  [client macintoshMenuDidChange: menuChanged];
  [client applicationDidBecomeActive: becameActive];
  [[NSRunLoop currentRunLoop] runUntilDate: [NSDate dateWithTimeIntervalSinceNow: 0.06]];
  PASS(server->applicationMenus == 0, "the application's menu waits for the first trigger to settle");
  [client windowDidBecomeKey: becameKey];
  [client macintoshMenuDidChange: menuChanged];
  spin();
  PASS([GBMenuClient fullSerializationCount] == before + 1,
       "triggers a moment apart serialize the menu once");
  PASS(view->validations == onePass, "several triggers in one pass validate the items once");
  PASS(server->windowMenus == 1 && server->applicationMenus == 1,
       "the window's menu and the application's menu are each sent once");
  PASS([server->lastWindow isEqual: wid], "the menu is sent for the key window");
  PASS([server->lastWindowMenu isEqual: reference] && [server->lastApplicationMenu isEqual: reference],
       "what is sent is what a serialization of its own would have produced");

  /* The states check that follows must not send, validate twice or
     serialize the whole menu again for what was just sent. */
  view->validations = 0;
  before = [GBMenuClient fullSerializationCount];
  [server forget];
  [client _pushMenuEnabledStatesIfChanged];
  spin();
  PASS(server->windowStates == 0 && server->applicationStates == 0,
       "unchanged states are not sent again after the whole menu");
  PASS(view->validations <= onePass, "the states check validates the items at most once");
  PASS([GBMenuClient fullSerializationCount] == before && server->windowMenus == 0,
       "the states check serializes no whole menu");

  /* A state that did change is sent, with one validation. */
  view->mode = YES;
  view->allowed = NO;
  view->validations = 0;
  [client _pushMenuEnabledStatesIfChanged];
  PASS(server->windowStates == 1 && server->applicationStates == 1, "changed states are sent once");
  PASS(view->validations == onePass, "changed states are validated once, not once more to send them");
  PASS([[itemIn(server->lastWindowStates, e, 2) objectForKey: @"state"] integerValue] == NSOnState
       && ![[itemIn(server->lastWindowStates, e, 1) objectForKey: @"enabled"] boolValue]
       && [[itemIn(server->lastWindowStates, e, 0) objectForKey: @"enabled"] boolValue],
       "the states sent are the new ones");
  PASS([server->lastApplicationStates isEqual: server->lastWindowStates],
       "the application's menu gets the same states");
  /* Validating changed items, which asks for the whole menu once more. */
  spin();

  /* 2. The last state reaches Menu.app. */
  [server forget];
  before = [GBMenuClient fullSerializationCount];
  [client macintoshMenuDidChange: menuChanged];
  [first setTitle: @"Renamed"];
  view->allowed = YES;
  [client macintoshMenuDidChange: menuChanged];
  spin();
  PASS([GBMenuClient fullSerializationCount] == before + 1, "changes in one pass are serialized once");
  PASS([[itemIn(server->lastWindowMenu, e, 0) objectForKey: @"title"] isEqual: @"Renamed"]
       && [[itemIn(server->lastApplicationMenu, e, 0) objectForKey: @"title"] isEqual: @"Renamed"],
       "the last title is the one sent");
  PASS([[itemIn(server->lastWindowMenu, e, 1) objectForKey: @"enabled"] boolValue],
       "the last enabled state is the one sent");

  /* A trigger after a push is not swallowed by it. */
  [server forget];
  before = [GBMenuClient fullSerializationCount];
  [client applicationDidBecomeActive: becameActive];
  spin();
  PASS(server->applicationMenus == 1 && [GBMenuClient fullSerializationCount] == before + 1,
       "a trigger after a push is pushed again");
  [server forget];
  [client windowDidBecomeKey: becameKey];
  spin();
  PASS(server->windowMenus == 1, "a window that becomes key later gets its menu");
  PASS(server->applicationStates == 1 && server->applicationMenus == 0
       && [[itemIn(server->lastApplicationStates, e, 1) objectForKey: @"enabled"] boolValue],
       "the application's menu gets the states validated for the window");

  /* The states in every state the menu bar validates items in must be the
     ones a serialization of its own produces there. */
  [NSApp deactivate];
  spin();
  PASS([NSApp keyWindow] == nil, "the application is deactivated");
  reference = [client _serializeMenu: main];
  [server forget];
  [client macintoshMenuDidChange: menuChanged];
  [client applicationDidBecomeActive: becameActive];
  spin();
  PASS(server->applicationMenus == 1 && [server->lastApplicationMenu isEqual: reference],
       "a deactivated application sends the states validated while deactivated");
  [NSApp activateIgnoringOtherApps: YES];
  [win makeKeyAndOrderFront: nil];
  spin();
  spin();

  /* 3. No Menu.app has answered: nothing is validated or serialized, and
        everything is sent once it answers. */
  [client setValue: [NSNumber numberWithBool: YES] forKey: @"awaitingMenuServer"];
  [server forget];
  view->validations = 0;
  before = [GBMenuClient fullSerializationCount];
  [client macintoshMenuDidChange: menuChanged];
  [client setMenu: main forWindow: win];
  [client windowDidBecomeKey: becameKey];
  [client applicationDidBecomeActive: becameActive];
  [client _pushMenuEnabledStatesIfChanged];
  spin();
  PASS([GBMenuClient fullSerializationCount] == before && view->validations == 0,
       "nothing is validated or serialized while no Menu.app has answered");
  PASS(server->windowMenus == 0 && server->applicationMenus == 0 && server->windowStates == 0,
       "nothing is sent while no Menu.app has answered");

  [first setTitle: @"Late"];
  /* AppKit validates a menu whose item changed by itself; that is not the
     client's doing. */
  spin();
  view->validations = 0;
  [client menuServerLinkDidConnect: nil];
  spin();
  PASS(server->windowMenus == 1 && server->applicationMenus == 1,
       "the menus are sent once Menu.app answers");
  PASS([GBMenuClient fullSerializationCount] == before + 1 && view->validations == onePass,
       "with one validation and one serialization");
  PASS([[itemIn(server->lastWindowMenu, e, 0) objectForKey: @"title"] isEqual: @"Late"]
       && [[itemIn(server->lastApplicationMenu, e, 0) objectForKey: @"title"] isEqual: @"Late"],
       "in the state they have by then");

  [server forget];
  [client macintoshMenuDidChange: menuChanged];
  spin();
  PASS(server->windowMenus == 1 && server->applicationMenus == 1,
       "later changes are sent as before");

  /* 4. An application that starts with a question (whether to recover what a
        crash left) runs it before its run loop ever ran in the default mode:
        its menus must not wait until the question is answered. */
  [server forget];
  [client macintoshMenuDidChange: menuChanged];
  [client windowDidBecomeKey: becameKey];
  spinModally();
  PASS(server->windowMenus == 1 && server->applicationMenus == 1,
       "the menus are sent while a modal panel is open");
  [server forget];
  [client applicationDidBecomeActive: becameActive];
  spinModally();
  PASS(server->applicationMenus == 1 && server->windowMenus == 0,
       "also the application's menu on its own");
  spin();
  PASS(server->applicationMenus == 1, "and not a second time once the panel is gone");

  /* Menu.app shows them, so what is chosen there (Quit, or Paste into a save
     panel) must arrive while the panel is open, not after it. */
  [client setValue: nil forKey: @"menuClientConnection"];
  PASS([client _ensureMenuClientRegistered: NO]
       && [[[client valueForKey: @"menuClientConnection"] requestModes]
            containsObject: NSModalPanelRunLoopMode],
       "a menu item chosen in the menu bar arrives while a modal panel is open");

  [pool release];
  return 0;
}
