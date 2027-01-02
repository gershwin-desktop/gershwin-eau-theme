/*
 * NSButtonCell+Eau.m
 * Eau Theme - Button Cell Enhancements
 *
 * This file uses the method swizzling pattern for NSButtonCell to:
 * 1. Intercept common_ret/common_retH images and hide them
 * 2. Automatically set buttons with these images as default buttons
 * 3. Enable pulsing animation for default buttons
 * 4. Make default buttons appear selected with highlighted border
 * 5. Ensure crash-safe operation even when windows/buttons cannot be found
 * While 2, 3, and 4 could be done by the application,
 * most applications will not do this, so we handle it here. 
 */

#import "Eau.h"
#import "NSCell+Eau.h"
#import "NSButtonCell+Eau.h"
#import "Eau+Button.h"
#import "AppearanceMetrics.h"
#import "Behaviors/NSButtonCell+GB.h"
#import <Foundation/Foundation.h>
#import <AppKit/AppKit.h>
#import <objc/runtime.h>

// Prevent the specific "return" images from ever being drawn by intercepting common draw methods.
@interface NSImage(EauSuppressReturnImageDraw)
@end

@implementation NSImage(EauSuppressReturnImageDraw)

+ (void)load
{
  // Grand Central Dispatch may not be available in all build environments; use a simple synchronized guard.
  static BOOL EAU_swizzled = NO;
  @synchronized([NSImage class]) {
    if (EAU_swizzled) return;
    EAU_swizzled = YES;

    Class cls = [self class];
    Method orig, swiz;

    orig = class_getInstanceMethod(cls, @selector(drawInRect:));
    swiz = class_getInstanceMethod(cls, @selector(EAU_drawInRect:));
    if (orig && swiz) method_exchangeImplementations(orig, swiz);

    orig = class_getInstanceMethod(cls, @selector(drawInRect:fromRect:operation:fraction:));
    swiz = class_getInstanceMethod(cls, @selector(EAU_drawInRect:fromRect:operation:fraction:));
    if (orig && swiz) method_exchangeImplementations(orig, swiz);

    orig = class_getInstanceMethod(cls, @selector(drawInRect:fromRect:operation:fraction:respectFlipped:hints:));
    swiz = class_getInstanceMethod(cls, @selector(EAU_drawInRect:fromRect:operation:fraction:respectFlipped:hints:));
    if (orig && swiz) method_exchangeImplementations(orig, swiz);
  }
}

- (BOOL)EAU_isReturnImage
{
  NSString *name = [self name];
  if (!name) return NO;
  NSString *base = [name stringByDeletingPathExtension];
  return [base isEqualToString:@"common_ret"] || [base isEqualToString:@"common_retH"];
}

- (void)EAU_drawInRect:(NSRect)rect
{
  if (EauThemeIsActive() && [self EAU_isReturnImage]) {
    NSDebugLog(@"NSImage: Suppressing drawInRect for %@", [self name]);
    return;
  }
  [self EAU_drawInRect:rect];
}

- (void)EAU_drawInRect:(NSRect)rect fromRect:(NSRect)srcRect operation:(NSCompositingOperation)op fraction:(CGFloat)delta
{
  if (EauThemeIsActive() && [self EAU_isReturnImage]) {
    NSDebugLog(@"NSImage: Suppressing drawInRect:fromRect:operation:fraction: for %@", [self name]);
    return;
  }
  [self EAU_drawInRect:rect fromRect:srcRect operation:op fraction:delta];
}

- (void)EAU_drawInRect:(NSRect)rect fromRect:(NSRect)srcRect operation:(NSCompositingOperation)op fraction:(CGFloat)delta respectFlipped:(BOOL)respectFlipped hints:(NSDictionary *)hints
{
  if (EauThemeIsActive() && [self EAU_isReturnImage]) {
    NSDebugLog(@"NSImage: Suppressing drawInRect:respectFlipped:hints: for %@", [self name]);
    return;
  }
  [self EAU_drawInRect:rect fromRect:srcRect operation:op fraction:delta respectFlipped:respectFlipped hints:hints];
}

@end

@implementation Eau(NSButtonCell)

/* A Return key equivalent is what makes a button the default one, so this is
 * where the cell learns to draw with the default-button colour.  GSTheme's own
 * implementation still runs first and hands the cell the common_ret image,
 * which -setImage: below hides. */
- (void) setKeyEquivalent: (NSString *)key forButtonCell: (NSButtonCell *)cell
{
  [super setKeyEquivalent: key forButtonCell: cell];
  if ([key isEqualToString: @"\r"])
    {
      [cell setIsDefaultButton: @YES];
    }
}

// Override image method using GSTheme method swizzling pattern
- (NSImage *) _overrideNSButtonCellMethod_image
{
  NSButtonCell *xself = (NSButtonCell*) self;
  return [xself EAUimage];
}

// Override alternateImage method using GSTheme method swizzling pattern
- (NSImage *) _overrideNSButtonCellMethod_alternateImage
{
  NSButtonCell *xself = (NSButtonCell*) self;
  return [xself EAUalternateImage];
}
@end

/* The images a switch or a radio button is drawn with, by the names AppKit
 * and the theme give them. */
static BOOL EAUIsSwitchOrRadioImage(NSImage *image)
{
  NSString *name = [image name];
  if (name == nil)
    return NO;
  return [name hasPrefix: @"GSSwitch"] || [name hasPrefix: @"NSSwitch"]
    || [name hasPrefix: @"NSHighlightedSwitch"]
    || [name hasPrefix: @"GSRadio"] || [name hasPrefix: @"NSRadio"]
    || [name hasPrefix: @"NSHighlightedRadio"];
}

/* A disabled switch or radio button draws its box and its mark at half
 * strength.  AppKit does that for a disabled cell's image, but -setButtonType:
 * turns the flag off for these two types, so the theme draws a half strength
 * copy instead.  A copy of the image itself, with its own transparency kept:
 * washing the rectangle of the image with a color would tint the surface
 * around the box too, and that is not the window background inside a box, a
 * tab or a table. */
static NSImage *EAUHalfStrengthImage(NSImage *image)
{
  static NSMutableDictionary *cache = nil;
  NSValue *key = [NSValue valueWithNonretainedObject: image];
  NSImage *dimmed;

  @synchronized ([NSButtonCell class])
    {
      if (cache == nil)
        cache = [[NSMutableDictionary alloc] init];
      dimmed = [cache objectForKey: key];
      if (dimmed == nil)
        {
          NSSize size = [image size];

          dimmed = [[NSImage alloc] initWithSize: size];
          [dimmed lockFocus];
          [image drawInRect: NSMakeRect(0, 0, size.width, size.height)
                   fromRect: NSZeroRect
                  operation: NSCompositeCopy
                   fraction: 0.5];
          [dimmed unlockFocus];
          [cache setObject: dimmed forKey: key];
          RELEASE(dimmed);
        }
    }
  return dimmed;
}

@implementation NSButtonCell(EauTheme)

/* Per-cell flags.  These used to be global sets of raw cell pointers, which
 * needed a -dealloc override to prune them - and that override shadowed
 * -[NSButtonCell dealloc], leaking the cell's alternate title, images, key
 * equivalent and sound.  Associated objects die with the cell, so the sets and
 * the -dealloc that maintained them are gone. */
static const void *kEAUProcessingReturnKey = &kEAUProcessingReturnKey;
static const void *kEAUReturnImageKey = &kEAUReturnImageKey;
static const void *kEAUPulsingKey = &kEAUPulsingKey;

+ (void)load
{
  // Swizzle -drawInteriorWithFrame:inView: so we can ignore return images for
  // layout calculations (prevents title shifting when mouse is pressed).
  Class cls = objc_getClass("NSButtonCell");
  Method orig = class_getInstanceMethod(cls, @selector(drawInteriorWithFrame:inView:));
  Method swiz = class_getInstanceMethod(cls, @selector(EAU_drawInteriorWithFrame:inView:));
  if (orig && swiz) method_exchangeImplementations(orig, swiz);

  // Swizzle -cellSize so buttons always request at least the minimum width
  // (METRICS_BUTTON_MIN_WIDTH), giving the pill shape enough horizontal room.
  orig = class_getInstanceMethod(cls, @selector(cellSize));
  swiz = class_getInstanceMethod(cls, @selector(EAU_cellSize));
  if (orig && swiz) method_exchangeImplementations(orig, swiz);

  // Swizzle -setImage: rather than overriding it in this category: a category
  // method replaces -[NSButtonCell setImage:], whose image position update
  // buttons created in code rely on to show their image at all.
  orig = class_getInstanceMethod(cls, @selector(setImage:));
  swiz = class_getInstanceMethod(cls, @selector(EAU_setImage:));
  if (orig && swiz) method_exchangeImplementations(orig, swiz);
}

// Helper methods to track processing state
- (BOOL) isProcessingReturnButton
{
  return [objc_getAssociatedObject(self, kEAUProcessingReturnKey) boolValue];
}

- (void) setIsProcessingReturnButton:(BOOL)processing
{
  objc_setAssociatedObject(self, kEAUProcessingReturnKey,
                           processing ? [NSNumber numberWithBool: YES] : nil,
                           OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

// The cell carries one of the return-arrow images that Eau suppresses.
- (BOOL) EAUhasSuppressedReturnImage
{
  return [objc_getAssociatedObject(self, kEAUReturnImageKey) boolValue];
}

- (void) EAUmarkSuppressedReturnImage
{
  objc_setAssociatedObject(self, kEAUReturnImageKey, [NSNumber numberWithBool: YES],
                           OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

// Handle common_ret/common_retH images: hide them and enable button pulsing
- (NSImage *) EAUimage
{
  NSImage *originalImage = [super image];
  if (originalImage)
    {
      NSString *imageName = [originalImage name];
      NSString *baseName = imageName ? [imageName stringByDeletingPathExtension] : nil;
      
      if (baseName && ([baseName isEqualToString:@"common_ret"] || 
                       [baseName isEqualToString:@"common_retH"]))
        {
          // Remember that this cell is using the suppressed return image so
          // we can treat layout differently while it's highlighted.
          [self EAUmarkSuppressedReturnImage];

          // Prevent infinite loops
          if (![self isProcessingReturnButton]) {
            [self setIsProcessingReturnButton:YES];
            [self setIsDefaultButton:@YES];
            [self enablePulsing];
            [self setIsProcessingReturnButton:NO];
          }
          
          return nil; // Hide the image
        }
    }
  
  return originalImage;
}


/* Pushes, checkboxes and radios take the small system font at the small size
 * and the regular one otherwise, as AppearanceMetrics.h's font rules say.
 * GNUstep leaves the font as it was when the size changes, so every control
 * would keep the regular font at the small size. Applications that want
 * another font set it after the size. This is a plain override in the
 * category, not a swizzle: NSButtonCell inherits -setControlSize: from NSCell,
 * and exchanging an inherited method would change every cell class. */

- (void) setControlSize: (NSControlSize)size
{
  [super setControlSize: size];
  if (EauThemeIsActive())
    {
      [self setFont: (size == NSSmallControlSize)
        ? METRICS_FONT_SYSTEM_REGULAR_11 : METRICS_FONT_SYSTEM_REGULAR_13];
    }
}



// Intercept setImage to handle common_ret/common_retH images
- (void) EAU_setImage:(NSImage *)image
{
  if (EauThemeIsActive() && image) {
    NSString *imageName = [image name];
    NSString *baseName = imageName ? [imageName stringByDeletingPathExtension] : nil;
    
    if (baseName && ([baseName isEqualToString:@"common_ret"] || 
                     [baseName isEqualToString:@"common_retH"])) {
      
      // Remember that this cell is using the suppressed return image so
      // we can treat layout differently while it's highlighted.
      [self EAUmarkSuppressedReturnImage];

      // Prevent infinite loops
      if (![self isProcessingReturnButton]) {
        [self setIsProcessingReturnButton:YES];
        [self setIsDefaultButton:@YES];
        // Keep the guard set ACROSS enablePulsing: it re-drives setKeyEquivalent:,
        // which routes through GSTheme back into setImage: (the return-arrow image).
        // Clearing the flag before enablePulsing left that re-entry unguarded and
        // produced an infinite setImage:/setKeyEquivalent: recursion (stack overflow).
        [self enablePulsing];
        [self setIsProcessingReturnButton:NO];
      }
      
      return; // Don't set the image
    }
  }
  
  [self EAU_setImage:image];
}

// Handle common_ret/common_retH alternate images
- (NSImage *) EAUalternateImage
{
  // The theme installs this method as -[NSButtonCell alternateImage], so
  // asking the cell for its alternate image would call us again forever;
  // read the cell's own storage instead (what -alternateImage returns).
  NSImage *originalImage = _altImage;

  if (originalImage)
    {
      NSString *imageName = [originalImage name];
      NSString *baseName = imageName ? [imageName stringByDeletingPathExtension] : nil;
      
      if (baseName && ([baseName isEqualToString:@"common_ret"] || 
                       [baseName isEqualToString:@"common_retH"]))
        {
          // Remember that this cell is using the suppressed return image so
          // we can treat layout differently while it's highlighted.
          [self EAUmarkSuppressedReturnImage];

          // Prevent infinite loops
          if (![self isProcessingReturnButton]) {
            [self setIsProcessingReturnButton:YES];
            [self setIsDefaultButton:@YES];
            [self enablePulsing];
            [self setIsProcessingReturnButton:NO];
          }
          
          return nil; // Hide the image
        }
    }
  
  return originalImage;
}

// Intercept setAlternateImage to handle common_ret/common_retH images
- (void) EAU_setAlternateImage:(NSImage *)alternateImage
{
  if (EauThemeIsActive() && alternateImage) {
    NSString *imageName = [alternateImage name];
    NSString *baseName = imageName ? [imageName stringByDeletingPathExtension] : nil;
    
    if (baseName && ([baseName isEqualToString:@"common_ret"] || 
                     [baseName isEqualToString:@"common_retH"])) {
      // Remember that this cell is using the suppressed return image so
      // we can treat layout differently while it's highlighted.
      [self EAUmarkSuppressedReturnImage];

      // Prevent infinite loops
      if (![self isProcessingReturnButton]) {
        [self setIsProcessingReturnButton:YES];
        [self setIsDefaultButton:@YES];
        // Keep the guard set ACROSS enablePulsing: it re-drives setKeyEquivalent:,
        // which routes through GSTheme back into setImage: (the return-arrow image).
        // Clearing the flag before enablePulsing left that re-entry unguarded and
        // produced an infinite setImage:/setKeyEquivalent: recursion (stack overflow).
        [self enablePulsing];
        [self setIsProcessingReturnButton:NO];
      }
      
      return; // Don't set the image
    }
  }
  if ([self respondsToSelector:@selector(setAlternateImage:)]) {
    [(NSButtonCell *)self setAlternateImage:alternateImage];
  }
}

/* Mark the cell so the theme draws it with the pulsing default-button colour.
 *
 * Finding the window that should adopt this cell as its default button is the
 * button's job, not the cell's: -[NSButtonCell controlView] stays nil until the
 * cell has been drawn once, so a cell cannot reliably reach its window at the
 * moment the return image arrives.  -[NSButton gb_becomeWindowDefaultButton]
 * in GershwinBehaviors does it from the view side, where the window is known. */
- (void) enablePulsing
{
  /* -EAUimage runs from the drawing path, so for a cell that was decoded with
   * the return image still in place this is reached on every single draw.  Do
   * the one-off wiring once: -gb_adoptReturnKeyEquivalent marks the button
   * for display, and redrawing from inside a draw would spin. */
  if ([objc_getAssociatedObject(self, kEAUPulsingKey) boolValue])
    {
      return;
    }
  objc_setAssociatedObject(self, kEAUPulsingKey, [NSNumber numberWithBool: YES],
                           OBJC_ASSOCIATION_RETAIN_NONATOMIC);

  NSDebugLog(@"NSButtonCell+Eau: enablePulsing called for button cell %p", self);

  [self setIsDefaultButton:@YES];

  /* Answering Return is behavior, so GershwinBehaviors does the keyboard side;
   * the theme only knows that the cell shows the (hidden) return arrow. */
  if ([self respondsToSelector: @selector(gb_adoptReturnKeyEquivalent)])
    {
      [self gb_adoptReturnKeyEquivalent];
    }
}

// When highlighted, if this cell has a return icon image set internally, compute
// the title rect as if there was no image so the title doesn't shift while
// clicking. This mirrors NSCell's text layout and only applies for the highlighted
// state and when the stored images are the suppressed return images.
- (NSRect) titleRectForBounds:(NSRect)theRect
{
  BOOL hasReturnImage = [self EAUhasSuppressedReturnImage];

  if (hasReturnImage && [self isHighlighted]) {
    NSDebugLog(@"NSButtonCell+Eau: Suppressing layout image space for highlighted cell %p (return image), title rect adjusted", self);
    NSRect frame = [self drawingRectForBounds: theRect];
    if ([self isBordered] || [self isBezeled]) {
      frame.origin.x += 3;
      frame.size.width -= 6;
      frame.origin.y += 1;
      frame.size.height -= 2;
    }
    return frame;
  }

  return [super titleRectForBounds: theRect];
}

// Replace layout-influencing image data while drawing so buttons don't shift as if the
// return icon were present. This temporarily clears private ivars that hold the images
// only if those images are the return images, then calls the original implementation.
- (void) EAU_drawInteriorWithFrame:(NSRect)cellFrame inView:(NSView*)controlView
{
  BOOL shouldRemoveImagePosition = NO;

  if (!EauThemeIsActive())
    {
      [self EAU_drawInteriorWithFrame:cellFrame inView:controlView];
      return;
    }

  // The bezel draws the whole face of a disclosure button; interfaces still
  // carry a placeholder title for them that must not show.
  if ([self bezelStyle] == NSDisclosureBezelStyle
    || [self bezelStyle] == NSRoundedDisclosureBezelStyle)
    return;

  NSCellImagePosition oldPos = [self imagePosition];

  if ([self EAUhasSuppressedReturnImage] && oldPos != NSNoImage) {
    shouldRemoveImagePosition = YES;
  }

  if (shouldRemoveImagePosition) {
    @try {
      [self setImagePosition: NSNoImage];
    }
    @catch (NSException *e) {
      NSDebugLog(@"NSButtonCell+Eau: ERROR setting imagePosition to NSNoImage for cell %p: %@", self, e);
      shouldRemoveImagePosition = NO; // avoid restoring to wrong state
    }
  }

  // A disabled switch or radio button is drawn with half strength copies of
  // its images (see EAUHalfStrengthImage); the cell gets its own images back
  // right after the draw.
  NSImage *originalImage = nil, *originalAlternate = nil;
  BOOL dimmedImages = NO;
  if (![self isEnabled] && [self imagePosition] != NSNoImage
      && EAUIsSwitchOrRadioImage([self image]))
    {
      /* The alternate image is read from the cell's instance variable: the
       * accessor is overridden by the theme for the return button images and
       * must not be called from here. */
      originalImage = RETAIN([self image]);
      originalAlternate = RETAIN([self valueForKey: @"_altImage"]);
      [self setImage: EAUHalfStrengthImage(originalImage)];
      if (EAUIsSwitchOrRadioImage(originalAlternate))
        [self setValue: EAUHalfStrengthImage(originalAlternate) forKey: @"_altImage"];
      dimmedImages = YES;
    }

  // Call original implementation (swizzled). Keep this one guarded: it runs on
  // AppKit's display path, so an exception here must not escape into the draw
  // loop, and must not skip the imagePosition restore below (which would leave
  // the cell stuck at NSNoImage).
  @try {
    [self EAU_drawInteriorWithFrame:cellFrame inView:controlView];
  }
  @catch (NSException *e) {
    NSDebugLog(@"NSButtonCell+Eau: ERROR in EAU_drawInteriorWithFrame (original): %@", e);
  }

  if (dimmedImages)
    {
      [self setImage: originalImage];
      [self setValue: originalAlternate forKey: @"_altImage"];
      RELEASE(originalImage);
      RELEASE(originalAlternate);
    }
  if (shouldRemoveImagePosition) {
    [self setImagePosition: oldPos];

  }

  /* The interior is drawn over the bezel, so this fades both. */
  if ([self isBordered])
    {
      EauFadeControlInInactiveToolbar(controlView, cellFrame);
    }
}

// Ensure the cell is never narrower than its title text plus bezel padding,
// so translated strings (which can be much longer than the English source)
// always fit horizontally.  Also enforce at least METRICS_BUTTON_MIN_WIDTH
// for bezeled buttons so pill-shaped buttons have room around their text.
- (NSSize) EAU_cellSize
{
  NSSize size = [self EAU_cellSize]; // call original (swizzled)

  /* The pill shape and its minimum width belong to Eau; another theme sizes
   * its own buttons. */
  if (!EauThemeIsActive())
    return size;

  // Width needed for the title as actually rendered (using the cell's font)
  // plus horizontal bezel margins.  GNUstep's cellSize already adds border
  // + 6px, but recompute from the attributed title so the theme guarantees
  // translated text never clips regardless of the base implementation.
  if ([self respondsToSelector: @selector(attributedTitle)])
    {
      NSAttributedString *title = [self attributedTitle];
      if (title && [title length])
        {
          NSSize titleSize = [title size];
          GSThemeMargins m = [[GSTheme theme] buttonMarginsForCell: self
                                                             style: [self bezelStyle]
                                                             state: GSThemeNormalState];
          CGFloat minWidth = titleSize.width + m.left + m.right + 6 + 6;
          if (size.width < minWidth)
            size.width = minWidth;
        }
    }

  if (size.width < METRICS_BUTTON_MIN_WIDTH && [self isBezeled])
    {
      size.width = METRICS_BUTTON_MIN_WIDTH;
    }
  return size;
}

@end
