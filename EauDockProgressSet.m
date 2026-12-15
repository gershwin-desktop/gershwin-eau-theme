/*
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause OR GPL-3.0-or-later
 */

#import "EauDockProgressSet.h"

/* One bar: held weakly, so a freed bar reads as nil. */
@interface EauDockProgressEntry : NSObject
{
@public
  __weak id bar;
  double value;
  NSTimeInterval drawn;
}
@end

@implementation EauDockProgressEntry
@end

@implementation EauDockProgressSet
{
  NSMutableArray *_entries;
  NSTimeInterval _lifetime;
}

- (instancetype)initWithLifetime:(NSTimeInterval)lifetime
{
  self = [super init];
  if (self != nil)
    {
      _entries = [NSMutableArray new];
      _lifetime = lifetime;
    }
  return self;
}

- (void)noteBar:(id)bar value:(double)value at:(NSTimeInterval)now
{
  EauDockProgressEntry *entry = nil;

  for (EauDockProgressEntry *e in _entries)
    {
      if (e->bar == bar)
        {
          entry = e;
          break;
        }
    }
  if (entry == nil)
    {
      entry = [EauDockProgressEntry new];
      entry->bar = bar;
      [_entries addObject: entry];
    }
  entry->value = value;
  entry->drawn = now;
}

- (double)shownValueAt:(NSTimeInterval)now isShown:(BOOL (^)(id bar))isShown
{
  NSMutableIndexSet *gone = [NSMutableIndexSet indexSet];
  double least = EAU_DOCK_PROGRESS_NONE;
  NSUInteger i;

  for (i = 0; i < [_entries count]; i++)
    {
      EauDockProgressEntry *e = [_entries objectAtIndex: i];
      id bar = e->bar;

      if (bar == nil || now - e->drawn > _lifetime)
        {
          [gone addIndex: i];
        }
      else if (isShown(bar))
        {
          if (e->value < 0.0)
            {
              least = fmax(least, EAU_DOCK_PROGRESS_INDETERMINATE);
            }
          else if (least < 0.0 || e->value < least)
            {
              least = e->value;
            }
        }
    }
  [_entries removeObjectsAtIndexes: gone];
  return least;
}

- (NSUInteger)count
{
  return [_entries count];
}

@end
