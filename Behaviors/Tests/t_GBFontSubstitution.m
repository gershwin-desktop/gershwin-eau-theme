/*
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause OR GPL-3.0-or-later
 */

/* ObjectTesting coverage for NSFont+GB: a font asked for by a name this
 * system does not have is replaced by an available family, and the
 * replacement keeps the size that was asked for. Applications that let
 * users pick sizes (titles in a video editor, a text editor's font panel)
 * otherwise get 13 pt text whatever they choose. Needs an X display. */

#import <AppKit/AppKit.h>
#import <objc/runtime.h>
#import "Testing.h"

/* Counts the descriptor lookups behind a replacement: each one is a
 * fontconfig match, which a title bar redrawn per frame cannot afford. */
static int descriptorLookups = 0;

@implementation NSFont (DescriptorLookupCount)
+ (NSFont *) countingFontWithDescriptor: (NSFontDescriptor *)descriptor size: (CGFloat)size
{
  descriptorLookups++;
  return [self countingFontWithDescriptor: descriptor size: size];
}
@end

int main(void)
{
  @autoreleasepool
    {
      /* The installed GershwinBehaviors bundle (loaded directly, or by the
       * Eau theme as a fallback) would swizzle NSFont a second time; test
       * only the category linked into this tool. */
      NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
      NSMutableDictionary *arguments = [[defaults
        volatileDomainForName: NSArgumentDomain] mutableCopy];
      arguments[@"GSTheme"] = @"GNUstep";
      arguments[@"GSAppKitUserBundles"] = @[];
      [defaults removeVolatileDomainForName: NSArgumentDomain];
      [defaults setVolatileDomain: arguments forName: NSArgumentDomain];
      [NSApplication sharedApplication];

      NSFont *big = [NSFont fontWithName: @"NoSuchFamilyAnywhere" size: 96];
      PASS(big != nil, "a missing font name still yields a font");
      PASS([big pointSize] == 96,
           "the replacement has the requested size (got %.1f)",
           [big pointSize]);

      NSFont *small = [NSFont fontWithName: @"NoSuchFamilyAnywhere" size: 9];
      PASS([small pointSize] == 9,
           "another size gets its own replacement (got %.1f)",
           [small pointSize]);

      method_exchangeImplementations(
        class_getClassMethod([NSFont class], @selector(fontWithDescriptor:size:)),
        class_getClassMethod([NSFont class],
                             @selector(countingFontWithDescriptor:size:)));
      NSFont *again = [NSFont fontWithName: @"NoSuchFamilyAnywhere" size: 96];
      PASS(again == big && descriptorLookups == 0,
           "asking again reuses the replacement (%d lookups)", descriptorLookups);
    }
  return 0;
}
