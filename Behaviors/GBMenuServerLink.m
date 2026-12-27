/* GBMenuServerLink.m - sends menu updates to Menu.app off the main thread
 *
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause OR GPL-3.0-or-later
 */

#import "GBMenuServerLink.h"
#import "GBMenuClient.h"

#import <AppKit/NSApplication.h>
#import <Foundation/NSConnection.h>

/* Long enough for a Menu.app that is merely busy rebuilding a big menu,
 * short enough that a hung one does not keep the slots waiting. */
static const NSTimeInterval GBLinkTimeout = 0.5;
static const NSTimeInterval GBLinkFirstBackoff = 0.5;
static const NSTimeInterval GBLinkMaxBackoff = 10.0;
/* Slots are per window, so this only matters for an app that keeps
 * hundreds of windows; the oldest slot then goes first. */
static const NSUInteger GBLinkMaxSlots = 64;

typedef enum
{
  GBLinkWindowMenu,
  GBLinkWindowStates,
  GBLinkWindowUnregister,
  GBLinkApplicationMenu,
  GBLinkApplicationStates,
  GBLinkApplicationUnregister,
  GBLinkTitleBlink
} GBLinkKind;

@interface GBLinkUpdate : NSObject
{
@public
  GBLinkKind kind;
  NSNumber *windowId;
  NSDictionary *menuData;
}
@end

@implementation GBLinkUpdate
@end

@interface GBMenuServerLink ()
{
  NSString *serverName;
  NSString *clientName;
  __weak id<GBMenuServerLinkDelegate> delegate;

  /* Everything below is guarded by condition. */
  NSCondition *condition;
  NSMutableArray *order;
  NSMutableDictionary *slots;
  BOOL lookupDone;
  BOOL serverFound;
  BOOL connected;
  BOOL sending;
  BOOL wantsConnect;
  BOOL retryPending;
  NSTimeInterval retryAt;
  NSTimeInterval backoff;

  /* Only touched on the link thread. */
  NSConnection *connection;
  id proxy;
}
@end

@implementation GBMenuServerLink

- (id) initWithServerName: (NSString *)aServerName
               clientName: (NSString *)aClientName
                 delegate: (id<GBMenuServerLinkDelegate>)aDelegate
{
  if ((self = [super init]) != nil)
    {
      serverName = [aServerName copy];
      clientName = [aClientName copy];
      delegate = aDelegate;
      condition = [NSCondition new];
      order = [NSMutableArray new];
      slots = [NSMutableDictionary new];
      backoff = GBLinkFirstBackoff;
      /* Connect right away so the first lookup answers
       * -serverFoundWaitingAtMost: and the first pushes find a link. */
      wantsConnect = YES;
      [NSThread detachNewThreadSelector: @selector(run)
                               toTarget: self
                             withObject: nil];
    }
  return self;
}

- (BOOL) serverFoundWaitingAtMost: (NSTimeInterval)seconds
{
  NSDate *limit = [NSDate dateWithTimeIntervalSinceNow: seconds];
  BOOL found;

  [condition lock];
  while (!lookupDone && [condition waitUntilDate: limit])
    {
    }
  found = serverFound;
  [condition unlock];
  return found;
}

#pragma mark - Main thread side

- (void) _put: (GBLinkUpdate *)update key: (NSString *)key
{
  NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];

  [condition lock];
  if (!connected && now < retryAt)
    {
      /* Menu.app did not take the last message: drop rather than pile up.
       * The delegate pushes everything again after the reconnect. */
      [condition unlock];
      return;
    }
  if (!connected)
    {
      wantsConnect = YES;
    }

  NSString *windowKey = nil;
  NSString *statesKey = nil;
  if (update->windowId != nil)
    {
      windowKey = [@"w" stringByAppendingString: [update->windowId stringValue]];
      statesKey = [@"s" stringByAppendingString: [update->windowId stringValue]];
    }
  else
    {
      windowKey = @"a";
      statesKey = @"as";
    }

  switch (update->kind)
    {
      case GBLinkWindowMenu:
      case GBLinkWindowUnregister:
      case GBLinkApplicationMenu:
      case GBLinkApplicationUnregister:
        /* A whole menu, or its removal, supersedes unsent states. */
        [slots removeObjectForKey: statesKey];
        [order removeObject: statesKey];
        break;
      case GBLinkWindowStates:
      case GBLinkApplicationStates:
        {
          GBLinkUpdate *pending = [slots objectForKey: windowKey];
          if (pending != nil
            && (pending->kind == GBLinkWindowUnregister
              || pending->kind == GBLinkApplicationUnregister))
            {
              [condition unlock];
              return;
            }
        }
        break;
      case GBLinkTitleBlink:
        break;
    }

  /* Latest wins, and goes to the back so the order of different windows'
   * updates is kept. */
  [order removeObject: key];
  [order addObject: key];
  [slots setObject: update forKey: key];
  while ([order count] > GBLinkMaxSlots)
    {
      [slots removeObjectForKey: [order objectAtIndex: 0]];
      [order removeObjectAtIndex: 0];
    }
  [condition signal];
  [condition unlock];
}

- (void) _put: (GBLinkKind)kind window: (NSNumber *)windowId data: (NSDictionary *)data
{
  GBLinkUpdate *update = [GBLinkUpdate new];
  NSString *key;

  update->kind = kind;
  update->windowId = windowId;
  update->menuData = data;
  switch (kind)
    {
      case GBLinkWindowStates:
        key = [@"s" stringByAppendingString: [windowId stringValue]];
        break;
      case GBLinkApplicationStates:
        key = @"as";
        break;
      case GBLinkApplicationMenu:
      case GBLinkApplicationUnregister:
        key = @"a";
        break;
      case GBLinkTitleBlink:
        /* Only the latest shortcut's title is worth showing. */
        key = @"b";
        break;
      default:
        key = [@"w" stringByAppendingString: [windowId stringValue]];
        break;
    }
  [self _put: update key: key];
}

- (void) updateMenu: (NSDictionary *)menuData forWindow: (NSNumber *)windowId
{
  [self _put: GBLinkWindowMenu window: windowId data: menuData];
}

- (void) updateStates: (NSDictionary *)menuData forWindow: (NSNumber *)windowId
{
  [self _put: GBLinkWindowStates window: windowId data: menuData];
}

- (void) unregisterWindow: (NSNumber *)windowId
{
  [self _put: GBLinkWindowUnregister window: windowId data: nil];
}

- (void) updateApplicationMenu: (NSDictionary *)menuData
{
  [self _put: GBLinkApplicationMenu window: nil data: menuData];
}

- (void) updateApplicationStates: (NSDictionary *)menuData
{
  [self _put: GBLinkApplicationStates window: nil data: menuData];
}

- (void) blinkMenuTitle: (NSString *)title
{
  [self _put: GBLinkTitleBlink window: nil
        data: [NSDictionary dictionaryWithObject: title forKey: @"Title"]];
}

- (void) unregisterApplication
{
  [self _put: GBLinkApplicationUnregister window: nil data: nil];
}

- (void) flushWaitingAtMost: (NSTimeInterval)seconds
{
  NSDate *limit = [NSDate dateWithTimeIntervalSinceNow: seconds];

  [condition lock];
  while (([order count] > 0 || sending) && (connected || wantsConnect)
    && [condition waitUntilDate: limit])
    {
    }
  [condition unlock];
}

#pragma mark - Link thread

/* Called with the condition locked. */
- (void) _failWithBackoff
{
  connected = NO;
  wantsConnect = NO;
  lookupDone = YES;
  /* A Menu.app that restarts asks the applications for their menus while
   * this link still holds the dead connection, so those pushes fail and
   * are dropped: keep trying on our own instead of waiting for the next
   * push. */
  retryPending = YES;
  retryAt = [NSDate timeIntervalSinceReferenceDate] + backoff;
  backoff = MIN(backoff * 2, GBLinkMaxBackoff);
  [order removeAllObjects];
  [slots removeAllObjects];
  [condition broadcast];
}

- (void) _dropConnection
{
  NSPort *sendPort = [connection sendPort];

  [connection invalidate];
  /* A message that timed out half written stays in the port's socket;
   * closing it gives the next connection a clean stream. */
  [sendPort invalidate];
  connection = nil;
  proxy = nil;
}

- (BOOL) _connect
{
  NSConnection *c = nil;
  id p = nil;

  @try
    {
      c = [NSConnection connectionWithRegisteredName: serverName host: nil];
      [condition lock];
      lookupDone = YES;
      if (c != nil)
        {
          serverFound = YES;
        }
      [condition broadcast];
      [condition unlock];
      if (c == nil)
        {
          return NO;
        }
      [c setRequestTimeout: GBLinkTimeout];
      /* rootProxy waits on the reply timeout, which is all but infinite by
       * default. */
      [c setReplyTimeout: GBLinkTimeout];
      p = [c rootProxy];
      [p setProtocolForProxy: @protocol(GSGNUstepMenuServer)];
    }
  @catch (NSException *e)
    {
      NSDebugLog(@"GBMenuServerLink: cannot reach %@: %@", serverName, e);
      p = nil;
    }
  if (p == nil)
    {
      connection = c;
      [self _dropConnection];
      return NO;
    }
  connection = c;
  proxy = p;
  return YES;
}

- (void) _send: (GBLinkUpdate *)u
{
  id<GSGNUstepMenuServer> server = (id<GSGNUstepMenuServer>)proxy;

  switch (u->kind)
    {
      case GBLinkWindowMenu:
        [server updateMenuForWindow: u->windowId
                           menuData: u->menuData
                         clientName: clientName];
        break;
      case GBLinkWindowStates:
        [server updateMenuEnabledStatesForWindow: u->windowId
                                        menuData: u->menuData
                                      clientName: clientName];
        break;
      case GBLinkWindowUnregister:
        [server unregisterWindow: u->windowId clientName: clientName];
        break;
      case GBLinkApplicationMenu:
        [server updateMenuForApplication: u->menuData clientName: clientName];
        break;
      case GBLinkApplicationStates:
        [server updateApplicationMenuEnabledStates: u->menuData
                                        clientName: clientName];
        break;
      case GBLinkApplicationUnregister:
        [server unregisterApplication: clientName];
        break;
      case GBLinkTitleBlink:
        [server blinkMenuTitle: [u->menuData objectForKey: @"Title"]
                    clientName: clientName];
        break;
    }
}

- (void) run
{
  [[NSThread currentThread] setName: @"GBMenuServerLink"];
  while (YES)
    {
      @autoreleasepool
        {
          GBLinkUpdate *update = nil;
          BOOL needConnect = NO;

          [condition lock];
          while (!(connected && [order count] > 0) && !(!connected && wantsConnect))
            {
              if (!connected && retryPending)
                {
                  NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
                  if (now >= retryAt)
                    {
                      wantsConnect = YES;
                      continue;
                    }
                  [condition waitUntilDate:
                    [NSDate dateWithTimeIntervalSinceReferenceDate: retryAt]];
                }
              else
                {
                  [condition wait];
                }
            }
          if (connected)
            {
              NSString *key = [order objectAtIndex: 0];
              update = [slots objectForKey: key];
              [slots removeObjectForKey: key];
              [order removeObjectAtIndex: 0];
              sending = YES;
            }
          else
            {
              needConnect = YES;
            }
          [condition unlock];

          if (needConnect)
            {
              BOOL ok = [self _connect];
              [condition lock];
              if (ok)
                {
                  connected = YES;
                  wantsConnect = NO;
                  retryPending = NO;
                  backoff = GBLinkFirstBackoff;
                  [condition broadcast];
                }
              else
                {
                  [self _failWithBackoff];
                }
              [condition unlock];
              if (ok)
                {
                  /* An application that starts with a question must not be
                   * without menus until it is answered; unless the modes
                   * are named, a modal panel holds the message back. */
                  [(NSObject *)delegate performSelectorOnMainThread: @selector(menuServerLinkDidConnect:)
                                                         withObject: self
                                                      waitUntilDone: NO
                                                              modes: @[NSDefaultRunLoopMode,
                                                                       NSModalPanelRunLoopMode]];
                }
              continue;
            }

          BOOL ok = YES;
          @try
            {
              if (![connection isValid])
                {
                  ok = NO;
                }
              else
                {
                  [self _send: update];
                }
            }
          @catch (NSException *e)
            {
              NSDebugLog(@"GBMenuServerLink: send to %@ failed: %@", serverName, e);
              ok = NO;
            }
          if (!ok)
            {
              [self _dropConnection];
            }
          [condition lock];
          sending = NO;
          if (!ok)
            {
              [self _failWithBackoff];
            }
          [condition broadcast];
          [condition unlock];
        }
    }
}

@end
