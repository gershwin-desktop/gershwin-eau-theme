/* GBRuntime.h - method swizzling shared by the behaviors
 *
 * SPDX-License-Identifier: BSD-2-Clause OR GPL-3.0-or-later
 */

#ifndef GB_RUNTIME_H
#define GB_RUNTIME_H

#import <objc/runtime.h>

/* Swaps original for swizzled on cls, so that calling swizzled from the new
 * implementation runs the original.  A method cls only inherits is added to
 * cls first, so the swap changes cls and its subclasses rather than every
 * subclass of the superclass that defines it. */
static inline void GBSwizzleMethod(Class cls, SEL original, SEL swizzled)
{
  Method origMethod = class_getInstanceMethod(cls, original);
  Method swizMethod = class_getInstanceMethod(cls, swizzled);

  if (origMethod == NULL || swizMethod == NULL) {
    return;
  }
  if (class_addMethod(cls, original, method_getImplementation(swizMethod),
                      method_getTypeEncoding(swizMethod))) {
    class_replaceMethod(cls, swizzled, method_getImplementation(origMethod),
                        method_getTypeEncoding(origMethod));
  }
  else {
    method_exchangeImplementations(origMethod, swizMethod);
  }
}

#endif
