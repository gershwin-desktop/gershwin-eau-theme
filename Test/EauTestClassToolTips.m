/*
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause OR GPL-3.0-or-later
 */

#import "EauTestClassToolTips.h"

@implementation EauTestClassToolTips

+ (void)addClassToolTipsUnder: (NSView *)root
{
  /* Only views without a tool tip get the class name, so a control that
   * explains itself keeps its own text. */
  if ([root toolTip] == nil || [[root toolTip] length] == 0)
    {
      [root setToolTip: NSStringFromClass([root class])];
    }
  for (NSView *subview in [root subviews])
    {
      [self addClassToolTipsUnder: subview];
    }
}

@end
