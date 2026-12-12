/* GBMenuServerLink.h - sends menu updates to Menu.app off the main thread
 *
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause OR GPL-3.0-or-later
 */

#import <Foundation/Foundation.h>

@class GBMenuServerLink;

@protocol GBMenuServerLinkDelegate
/* On the main thread, after the link (re)connected to Menu.app: whatever
 * was dropped while it was unreachable has to be pushed again. */
- (void) menuServerLinkDidConnect: (GBMenuServerLink *)link;
@end

/* Every push to Menu.app used to be a Distributed Objects message sent
 * from the main thread.  Even a oneway message waits there until the
 * kernel takes it, and a Menu.app that is busy or stopped stops reading:
 * then each window change held the app for the full request timeout.
 *
 * The link owns its own connection on a thread of its own.  The main
 * thread only drops the latest state into a slot (one per window and kind,
 * the newest replaces what is still unsent) and returns.  When a send fails
 * the link drops everything, refuses new updates for a back-off time, and
 * reconnects with the next update after it; the delegate then pushes the
 * full state again. */
@interface GBMenuServerLink : NSObject

- (id) initWithServerName: (NSString *)serverName
               clientName: (NSString *)clientName
                 delegate: (id<GBMenuServerLinkDelegate>)delegate;

/* YES once the server name was found on the name server.  Waits at most
 * the given time for the first lookup. */
- (BOOL) serverFoundWaitingAtMost: (NSTimeInterval)seconds;

- (void) updateMenu: (NSDictionary *)menuData forWindow: (NSNumber *)windowId;
- (void) updateStates: (NSDictionary *)menuData forWindow: (NSNumber *)windowId;
- (void) unregisterWindow: (NSNumber *)windowId;
- (void) updateApplicationMenu: (NSDictionary *)menuData;
- (void) updateApplicationStates: (NSDictionary *)menuData;
- (void) unregisterApplication;
/* A shortcut chose an item of the menu with this title: Menu.app highlights
 * the title for a moment. */
- (void) blinkMenuTitle: (NSString *)title;

/* Waits at most the given time for the unsent updates to go out; for the
 * last message before the app exits. */
- (void) flushWaitingAtMost: (NSTimeInterval)seconds;

@end
