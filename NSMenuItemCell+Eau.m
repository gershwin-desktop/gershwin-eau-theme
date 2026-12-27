// The purpose of this code is to draw command key equivalents in the menu using the Command key symbol

#import "Eau.h"
#import "NSMenuItemCell+Eau.h"
#import "AppearanceMetrics.h"
#import <objc/runtime.h>

// Category on NSMenuItemCell used for method swizzling
@interface NSMenuItemCell (EauSwizzling)
- (CGFloat)eau_titleWidth;
- (NSRect)eau_titleRectForBounds:(NSRect)cellFrame;
- (NSColor *)eau_textColor;
- (void)eau_drawImageWithFrame:(NSRect)cellFrame inView:(NSView*)controlView;
- (CGFloat)eau_imageWidth;
- (NSRect)eau_imageRectForBounds:(NSRect)cellFrame;
- (CGFloat)eau_keyEquivalentWidth;
- (void)eau_drawStateImageWithFrame:(NSRect)cellFrame inView:(NSView*)controlView;
- (CGFloat)eau_stateImageWidth;
@end

/* libs-gui's own, undeclared: the pop-up button a menu belongs to. */
@interface NSMenu (EauPopUpOwner)
- (BOOL) _ownedByPopUp;
- (NSPopUpButtonCell *) _owningPopUp;
@end

@interface NSPopUpButtonCell (EauPopUpArrow)
- (NSImage *) _currentArrowImage;
@end

/* Centering an image in a cell whose frame is fractional (menu bar items are
   as wide as their text) leaves its origin between device pixels, and the
   backend then resamples the bitmap, smearing it.  Snap the origin to the
   pixel grid but keep the size so the image is never rescaled. */
/* libs-gui insets a horizontal menu cell by two points at its bottom edge, to
   clear a menu border that a horizontal menu does not draw.  Centering an icon
   in that inset rect leaves it one point above the middle of the menu bar, so
   the icon is centered on the whole bar instead.  The inset stays for the
   title, where it lifts the text off the descender and looks right. */
static CGFloat EauImageCenterY(NSRect drawnRect, NSMenuItemCell *cell, NSView *controlView)
{
  if ([[cell menuView] isHorizontal])
    return NSMidY([controlView bounds]);
  return NSMidY(drawnRect);
}

static NSRect EauPixelAlignedImageRect(NSView *view, NSPoint origin, NSSize size)
{
  NSRect rect = [view centerScanRect: NSMakeRect(origin.x, origin.y,
                                                 size.width, size.height)];
  rect.size = size;
  return rect;
}

/* The checkmark artwork (NSMenuCheckmark and its highlighted twin) leaves
   this many empty rows under the tip of the check. */
#define EAU_CHECKMARK_ROWS_BELOW_TIP 2.0

/* How far a dropdown's titles stand in from its left edge: the menu's
   border, the view's edge padding and half the item padding.  A menu bar
   title gets the same on both sides, and its menu opens at its left edge,
   so the title stands over the titles of its items. */
static CGFloat EauMenuBarTitleInset(NSMenuView *view)
{
  return 1.0 + [view horizontalEdgePadding] + EAU_MENU_ITEM_PADDING / 2.0;
}

@interface NSMenuItemCell (EauKeyEquivalentParts)
- (NSString*) EAUmodifierSymbolsForKeyEquivalent: (NSString*)keyEquivalent
                                   withModifiers: (NSUInteger)modifierMask;
+ (NSString*) EAUsymbolForKeyEquivalent: (NSString*)keyEquivalent;
@end

/* The modifier symbols and the key of an item's key equivalent, drawn
   apart so the key gets a column of its own; both empty for none. */
static void EauSplitKeyEquivalent(NSMenuItemCell *cell, NSMenuItem *item,
                                  NSString **modifiers, NSString **key)
{
  NSString *keyEquivalent = [item keyEquivalent];

  *modifiers = @"";
  *key = @"";
  if ([keyEquivalent length] == 0)
    {
      return;
    }
  /* The old "#key" format carries Command in the string itself. */
  if ([keyEquivalent hasPrefix: @"#"] && [keyEquivalent length] > 1)
    {
      *modifiers = @"⌘";
      *key = [[keyEquivalent substringFromIndex: 1] uppercaseString];
      return;
    }
  *modifiers = [cell EAUmodifierSymbolsForKeyEquivalent: keyEquivalent
                                          withModifiers: [item keyEquivalentModifierMask]];
  *key = [NSMenuItemCell EAUsymbolForKeyEquivalent: keyEquivalent];
}

/* The key column is as wide as the widest capital, so the narrow letters
   do not pull the modifiers to the right; a wider key (F12, Ins) widens
   it for its own item only. */
static CGFloat EauKeyColumnWidth(NSString *key, NSDictionary *attributes)
{
  CGFloat widest = MAX([@"M" sizeWithAttributes: attributes].width,
                       [@"W" sizeWithAttributes: attributes].width);
  return ceil(MAX(widest, [key sizeWithAttributes: attributes].width));
}

BOOL EauCellIsInPopUpList(NSMenuItemCell *cell)
{
  NSMenu *menu;

  if ([cell isKindOfClass: [NSPopUpButtonCell class]])
    {
      return NO;
    }
  menu = [[cell menuView] menu];
  if (menu == nil || ![menu respondsToSelector: @selector(_ownedByPopUp)]
      || ![menu _ownedByPopUp])
    {
      return NO;
    }
  return ![[menu _owningPopUp] pullsDown];
}

CGFloat EauPopUpCheckColumnWidth(NSMenuView *view)
{
  NSMenu *menu = [view menu];

  if (view == nil || menu == nil || ![menu respondsToSelector: @selector(_ownedByPopUp)]
      || ![menu _ownedByPopUp] || [[menu _owningPopUp] pullsDown]
      || [view stateImageWidth] <= 0.0)
    {
      return 0.0;
    }
  return MAX(0.0, [view imageAndTitleOffset] - [view stateImageOffset]);
}

/* The image a pop-up button's selected item brings along.  libs-gui lends an
   item without one the button's arrow, so a cell showing anything else shows
   the item's own.
   TODO: Upstream to GNUstep - NSPopUpButtonCell should draw its arrow itself
   instead of through the image of the selected item, which hides the arrow
   behind an item's own image. */
static NSImage *EauPopUpItemImage(NSMenuItemCell *cell)
{
  NSImage *image;

  if (![cell isKindOfClass: [NSPopUpButtonCell class]])
    {
      return nil;
    }
  image = [[cell menuItem] image];
  return image == [(NSPopUpButtonCell *)cell _currentArrowImage] ? nil : image;
}

/* The width an item's own image takes before the title of the button. */
static CGFloat EauPopUpItemImageColumn(NSImage *image)
{
  return MIN([image size].width, METRICS_PATH_ICON_SIDE) + METRICS_SPACE_8;
}

CGFloat EauPopUpWidestImageColumn(NSPopUpButtonCell *cell)
{
  NSImage *arrow = [cell _currentArrowImage];
  CGFloat widest = 0.0;

  for (NSMenuItem *item in [cell itemArray])
    {
      NSImage *image = [item image];
      if (image != nil && image != arrow)
        {
          widest = MAX(widest, EauPopUpItemImageColumn(image));
        }
    }
  return widest;
}

/* An image centered in rect. */
static void EauDrawPopUpImage(NSPopUpButtonCell *cell, NSImage *image, NSRect rect, CGFloat scale,
                              BOOL flips, NSView *controlView)
{
  NSSize size = [image size];
  NSPoint origin;

  if (image == nil)
    {
      return;
    }
  if (![cell isEnabled])
    {
      image = EauDisabledIconCopy(image);
    }
  size = NSMakeSize(size.width * scale, size.height * scale);
  origin = NSMakePoint(NSMidX(rect) - size.width / 2, NSMidY(rect) - size.height / 2);
  [image drawInRect: EauPixelAlignedImageRect(controlView, origin, size)
           fromRect: NSZeroRect
          operation: NSCompositeSourceOver
           fraction: 1.0
     respectFlipped: flips
              hints: nil];
}

/* How much the arrow is scaled down.  The pair of arrows takes only the middle
   EAU_NIBBLE_ROWS rows of its artwork, so scaling all of the artwork to the
   frame left a speck on a small button: there the arrows keep the size they
   have on a regular one as long as they fit within the border. */
#define EAU_NIBBLE_ROWS 13.0
static CGFloat EauPopUpArrowScale(NSImage *arrow, NSRect frame, NSView *controlView)
{
  CGFloat high = [arrow size].height;
  CGFloat scale = MIN(1.0, NSHeight(frame) / high);

  if (high > EAU_NIBBLE_ROWS)
    {
      scale = MAX(scale, MIN((METRICS_BUTTON_HEIGHT - 2.0) / high,
                             (NSHeight([controlView bounds]) - 5.0) / EAU_NIBBLE_ROWS));
    }
  return scale;
}

/* The closed face of a pop-up button: the arrow at the right and the selected
   item's own image before the title.  A button that shows only an image has it
   in the space the arrow leaves, or alone where both would not fit. */
static void EauDrawPopUpFace(NSPopUpButtonCell *cell, NSRect frame, NSView *controlView)
{
  NSImage *image = EauPopUpItemImage(cell);
  NSImage *arrow = [cell arrowPosition] == NSPopUpNoArrow ? nil : [cell _currentArrowImage];
  CGFloat side = MIN(NSHeight(frame), METRICS_PATH_ICON_SIDE);
  CGFloat width = MIN([image size].width, side);
  NSRect arrowRect = [cell imageRectForBounds: frame];
  NSRect imageRect;

  if ([[[cell menuItem] title] length] > 0)
    {
      NSRect title = [cell titleRectForBounds: frame];
      imageRect = NSMakeRect(NSMinX(title) - EauPopUpItemImageColumn(image), NSMinY(frame),
                             width, NSHeight(frame));
    }
  else
    {
      imageRect = frame;
      if (arrow != nil && NSMinX(arrowRect) - NSMinX(frame) >= width)
        {
          imageRect.size.width = NSMinX(arrowRect) - NSMinX(frame);
        }
      else if (image != nil)
        {
          arrow = nil;
        }
    }
  /* The arrow's artwork is stored the other way up. */
  EauDrawPopUpImage(cell, arrow, arrowRect, EauPopUpArrowScale(arrow, frame, controlView), NO,
                    controlView);
  EauDrawPopUpImage(cell, image, imageRect,
                    MIN(1.0, side / MAX([image size].width, [image size].height)), YES,
                    controlView);
}

@implementation NSMenuItemCell (EauSwizzling)

// Swizzled implementation for titleWidth - adds padding
- (CGFloat)eau_titleWidth {
  NSDebugLog(@"NSMenuItemCell+Eau: eau_titleWidth called");

  // After swizzling, this message sends the original titleWidth implementation
  CGFloat originalWidth = [self eau_titleWidth];
  CGFloat paddedWidth;

  if (!EauThemeIsActive())
    return originalWidth;

  if ([[self menuView] isHorizontal])
    {
      /* The menu view adds its edge padding on both sides itself. */
      paddedWidth = originalWidth + 2.0 * (EauMenuBarTitleInset([self menuView])
                                           - [[self menuView] horizontalEdgePadding]);
    }
  else
    {
      paddedWidth = originalWidth + EAU_MENU_ITEM_PADDING;
    }

  NSDebugLog(@"NSMenuItemCell+Eau: eau_titleWidth originalWidth=%f paddedWidth=%f", originalWidth, paddedWidth);

  return paddedWidth;
}

// Swizzled implementation for titleRectForBounds: - shifts title to center in
// padded space and corrects the title offset for a capped icon width.
- (NSRect)eau_titleRectForBounds:(NSRect)cellFrame {
  NSDebugLog(@"NSMenuItemCell+Eau: eau_titleRectForBounds: called with cellFrame=(%f, %f, %f, %f)",
        cellFrame.origin.x, cellFrame.origin.y, cellFrame.size.width, cellFrame.size.height);

  // After swizzling, this message sends the original titleRectForBounds: implementation
  NSRect originalRect = [self eau_titleRectForBounds:cellFrame];

  if (!EauThemeIsActive())
    return originalRect;

  // GNUstep's original offsets the title by the RAW image width (_imageWidth),
  // which is the full icon size (e.g. 128px).  The image column is capped to
  // the theme's icon size, so pull the title back left by the difference,
  // otherwise text lands far to the right of a small icon.
  NSMenuItem *item = [self menuItem];
  NSImage *image = [item image];
  NSString *title = [item title];
  if (image && title && [title length] > 0)
    {
      NSSize imgSize = [image size];
      CGFloat rawWidth = imgSize.width;
      CGFloat iconSize = [(Eau *)[GSTheme theme] menuItemIconSize];
      CGFloat cappedWidth = MIN(rawWidth, iconSize);
      if (rawWidth > cappedWidth)
        {
          CGFloat delta = rawWidth - cappedWidth;
          originalRect.origin.x -= delta;
          originalRect.size.width += delta;
        }
    }

  if ([[self menuView] isHorizontal] && image == nil && [title length] > 0)
    {
      /* Centered, so a menu bar title has as much highlight on its right as
         on its left, and with the bar's padding that puts it straight above
         the titles of its own menu. */
      CGFloat textWidth = [self eau_titleWidth];
      originalRect.origin.x = floor(NSMidX(cellFrame) - textWidth / 2.0 + 0.5);
      originalRect.size.width = textWidth;
      return originalRect;
    }

  // Shift by half padding to horizontally center in padded space
  originalRect.origin.x += (EAU_MENU_ITEM_PADDING / 2.0);

  if ([self isKindOfClass: [NSPopUpButtonCell class]])
    {
      /* The button takes its title's place from its menu, which now has a
         column for the check; the title stays where it was, and the menu
         opens that much further left instead. */
      NSImage *own = EauPopUpItemImage(self);
      originalRect.origin.x -= EauPopUpCheckColumnWidth([self menuView]);
      if (own != nil)
        {
          originalRect.origin.x += EauPopUpItemImageColumn(own);
        }
    }

  if ([self isKindOfClass: [NSPopUpButtonCell class]]
      && [(NSPopUpButtonCell *)self arrowPosition] != NSPopUpNoArrow)
    {
      /* libs-gui gives a pop-up button's title its whole width, so a long one
         runs on under the arrows.  It ends before them and is shortened. */
      CGFloat limit = NSMinX([self imageRectForBounds: cellFrame]) - 4.0;
      if (NSMaxX(originalRect) > limit)
        {
          originalRect.size.width = MAX(0.0, limit - NSMinX(originalRect));
        }
    }

  NSDebugLog(@"NSMenuItemCell+Eau: eau_titleRectForBounds: returning rect=(%f, %f, %f, %f)",
        originalRect.origin.x, originalRect.origin.y, originalRect.size.width, originalRect.size.height);

  return originalRect;
}

NSColor *EauDisabledMenuTextColor(void)
{
  return [NSColor colorWithCalibratedWhite: 0.65 alpha: 1.0];
}

/* Dark artwork keeps its black next to a gray disabled title, so a copy painted
   in the title's gray stands in for it. */
/* A copy of one-color artwork painted in another color, kept for the next
   time the same artwork is drawn in that color. */
static NSImage *EauTintedCopy(NSImage *image, NSColor *color)
{
  static NSMutableDictionary *cache;
  NSString *key;
  NSImage *copy;

  if (image == nil)
    {
      return nil;
    }
  key = [NSString stringWithFormat: @"%p %@", (void *)image, color];
  copy = [cache objectForKey: key];
  if (copy != nil)
    {
      return copy;
    }
  copy = [[NSImage alloc] initWithSize: [image size]];
  [copy lockFocus];
  [color set];
  NSRectFill(NSMakeRect(0, 0, [image size].width, [image size].height));
  [image drawAtPoint: NSZeroPoint fromRect: NSZeroRect
           operation: NSCompositeDestinationIn fraction: 1.0];
  [copy unlockFocus];
  if (cache == nil)
    {
      cache = [NSMutableDictionary new];
    }
  [cache setObject: copy forKey: key];
  return copy;
}

/* A disabled icon is drawn in the gray of a disabled title: every pixel
   keeps its alpha and takes a gray between the title's gray (for black) and
   white (for white), so one-color artwork matches the title exactly and a
   colored icon keeps its shape and shading, only in gray. */
NSImage *EauDisabledIconCopy(NSImage *image)
{
  static NSMapTable *cache;
  NSImage *copy;
  NSSize size;
  NSBitmapImageRep *rep;
  CGFloat gray = [[EauDisabledMenuTextColor()
                    colorUsingColorSpaceName: NSCalibratedWhiteColorSpace] whiteComponent];
  NSInteger x, y, wide, high;

  if (image == nil)
    {
      return nil;
    }
  if (cache == nil)
    {
      cache = [NSMapTable weakToStrongObjectsMapTable];
    }
  copy = [cache objectForKey: image];
  if (copy != nil)
    {
      return copy;
    }
  size = [image size];
  wide = (NSInteger)ceil(size.width);
  high = (NSInteger)ceil(size.height);
  if (wide < 1 || high < 1)
    {
      return image;
    }
  copy = [[NSImage alloc] initWithSize: NSMakeSize(wide, high)];
  [copy lockFocus];
  [image drawInRect: NSMakeRect(0, 0, wide, high)
           fromRect: NSZeroRect
          operation: NSCompositeSourceOver
           fraction: 1.0];
  rep = [[NSBitmapImageRep alloc]
          initWithFocusedViewRect: NSMakeRect(0, 0, wide, high)];
  [copy unlockFocus];
  if (rep == nil)
    {
      return image;
    }
  for (y = 0; y < high; y++)
    {
      for (x = 0; x < wide; x++)
        {
          NSColor *c = [[rep colorAtX: x y: y]
                         colorUsingColorSpaceName: NSDeviceRGBColorSpace];
          CGFloat alpha = [c alphaComponent];
          CGFloat light;

          if (c == nil || alpha <= 0.0)
            {
              continue;
            }
          light = 0.299 * [c redComponent] + 0.587 * [c greenComponent]
                  + 0.114 * [c blueComponent];
          light = gray + (1.0 - gray) * light;
          [rep setColor: [NSColor colorWithDeviceRed: light green: light blue: light alpha: alpha]
                    atX: x
                      y: y];
        }
    }
  copy = [[NSImage alloc] initWithSize: size];
  [copy addRepresentation: rep];
  [cache setObject: copy forKey: image];
  return copy;
}

// Swizzled implementation for textColor - returns lighter grey for disabled menu items
- (NSColor *)eau_textColor {
  /* A title in the menu bar is never grayed out, even when every item below
     it is disabled; only the items inside the menu are. */
  if (EauThemeIsActive() && ![self isEnabled]
      && !([[self menuView] isHorizontal] && [[self menuItem] hasSubmenu])) {
    return EauDisabledMenuTextColor();
  }
  return [self eau_textColor];
}

// Swizzled implementation for drawImageWithFrame:inView: —
// when image IS the title (image + empty title), draw centered in full cell;
// when the item has both an icon and a title, scale the icon down to the
// theme's menuItemIconSize so a large app/prefPane icon renders small.
/* libs-gui draws the on-state image in one color whatever the row looks like;
   the highlighted row has white text, so the check needs a white variant. */
/* libs-gui takes the check off every pop-up item so it never shows; a list
   pop-up keeps a column for it all the same, and the selected item is
   checked in it. */
- (CGFloat)eau_stateImageWidth
{
  CGFloat width = [self eau_stateImageWidth];

  if (EauThemeIsActive() && EauCellIsInPopUpList(self))
    {
      width = MAX(width, [[NSImage imageNamed: @"NSMenuCheckmark"] size].width);
    }
  return width;
}

- (void)eau_drawStateImageWithFrame:(NSRect)cellFrame inView:(NSView*)controlView
{
  NSMenuItem *item = [self menuItem];
  NSImage *image;
  BOOL isCheck, isDash;
  NSRect titleRect;
  CGFloat contentLeft;
  NSSize size;
  NSPoint origin;

  switch ([item state])
    {
      case NSOnState:
        image = [item onStateImage];
        break;
      case NSMixedState:
        image = [item mixedStateImage];
        break;
      default:
        image = [item offStateImage];
        break;
    }
  if (image == nil && [item onStateImage] == nil && [item state] == NSOnState
      && EauCellIsInPopUpList(self))
    {
      image = [NSImage imageNamed: @"NSMenuCheckmark"];
    }
  if (!EauThemeIsActive() || image == nil || [[self menuView] isHorizontal])
    {
      [self eau_drawStateImageWithFrame: cellFrame inView: controlView];
      return;
    }
  isCheck = (image == [NSImage imageNamed: @"NSMenuCheckmark"]);
  isDash = (image == [NSImage imageNamed: @"NSMenuMixedState"]);

  /* A state image is gray beside a disabled title; the check and the dash,
     black artwork, turn white on the highlight like the title. */
  if (![self isEnabled])
    {
      image = EauDisabledIconCopy(image);
    }
  else if ([self isHighlighted] && isCheck
           && [NSImage imageNamed: @"NSHighlightedMenuCheckmark"] != nil)
    {
      image = [NSImage imageNamed: @"NSHighlightedMenuCheckmark"];
    }
  else if ([self isHighlighted] && isDash)
    {
      image = EauTintedCopy(image, [NSColor whiteColor]);
    }

  /* libs-gui puts a state image at the left end of its column, against the
     menu's edge and far from its title.  It stands in the middle of the space
     before the title (or the title's icon) instead. */
  cellFrame = [self drawingRectForBounds: cellFrame];
  titleRect = [self titleRectForBounds: cellFrame];
  contentLeft = NSMinX(titleRect);
  if ([item image] != nil && [self imageWidth] > 0.0)
    {
      /* An icon stands before the title; the state image goes before it. */
      contentLeft = MIN(contentLeft, NSMinX([self imageRectForBounds: cellFrame]));
    }
  size = [image size];
  origin.x = (NSMinX(cellFrame) + contentLeft) / 2.0 - size.width / 2.0;
  origin.y = NSMidY(cellFrame) - size.height / 2.0;
  if (isCheck)
    {
      /* Centered on the row the check stands a point above the title's
         baseline; its tip goes on the baseline, found the way
         -_drawAttributedText:inFrame: centers the title on its rect. */
      NSFont *font = [self font] != nil ? [self font] : [NSFont menuFontOfSize: 0];
      CGFloat textHeight = [@"X" sizeWithAttributes: @{ NSFontAttributeName: font }].height;
      CGFloat baseline;

      if ([controlView isFlipped])
        {
          baseline = NSMidY(titleRect) - textHeight / 2.0 + [font ascender];
          origin.y = baseline + EAU_CHECKMARK_ROWS_BELOW_TIP - size.height;
        }
      else
        {
          baseline = NSMidY(titleRect) + textHeight / 2.0 - [font ascender];
          origin.y = baseline - EAU_CHECKMARK_ROWS_BELOW_TIP;
        }
    }
  [image drawInRect: EauPixelAlignedImageRect(controlView, origin, size)
           fromRect: NSZeroRect
          operation: NSCompositeSourceOver
           fraction: 1.0];
}

- (void)eau_drawImageWithFrame:(NSRect)cellFrame inView:(NSView*)controlView
{
  NSMenuItem *item = [self menuItem];
  NSImage *image = [item image];
  NSString *title = [item title];
  if (EauThemeIsActive() && [self isKindOfClass: [NSPopUpButtonCell class]])
    {
      EauDrawPopUpFace((NSPopUpButtonCell *)self, cellFrame, controlView);
      return;
    }
  if (image && EauThemeIsActive())
    {
      /* A disabled item's icon, and a pop-up button's arrow, take the gray
         of the title beside them. */
      if (![self isEnabled])
        {
          image = EauDisabledIconCopy(image);
        }
      else if ([self isHighlighted] && EauCellIsInPopUpList(self))
        {
          /* The selected item of an open pop-up carries the button's arrows;
             on the highlight they turn white like the title beside them. */
          NSPopUpButtonCell *owner = [[[self menuView] menu] _owningPopUp];
          if ([owner respondsToSelector: @selector(_currentArrowImage)]
              && image == [owner _currentArrowImage])
            {
              image = EauTintedCopy(image, [NSColor whiteColor]);
            }
        }
      NSSize imgSize = [image size];
      if (!title || [title length] == 0)
        {
          /* Image is the whole item - draw centered in the full cell. */
          CGFloat scale = MIN(cellFrame.size.width / imgSize.width,
                              cellFrame.size.height / imgSize.height);
          if (scale > 1.0) scale = 1.0;
          NSSize drawSize = NSMakeSize(imgSize.width * scale,
                                       imgSize.height * scale);
          NSPoint drawPoint = NSMakePoint(NSMidX(cellFrame) - drawSize.width / 2,
                                          EauImageCenterY(cellFrame, self, controlView)
                                            - drawSize.height / 2);
          [image drawInRect: EauPixelAlignedImageRect(controlView, drawPoint, drawSize)
                   fromRect: NSZeroRect
                  operation: NSCompositeSourceOver
                   fraction: 1.0];
          return;
        }
      else
        {
          /* Icon next to a title: draw in the (capped) image column rect,
             scaled down (never up) to fit the theme's icon size. */
          NSRect imageRect = [self imageRectForBounds: cellFrame];
          CGFloat iconSize = [(Eau *)[GSTheme theme] menuItemIconSize];
          if (imageRect.size.width > iconSize)
            imageRect.size.width = iconSize;
          CGFloat scale = MIN(imageRect.size.width / imgSize.width,
                              imageRect.size.height / imgSize.height);
          if (scale > 1.0) scale = 1.0;
          NSSize drawSize = NSMakeSize(imgSize.width * scale,
                                       imgSize.height * scale);
          NSPoint drawPoint = NSMakePoint(NSMidX(imageRect) - drawSize.width / 2,
                                          EauImageCenterY(imageRect, self, controlView)
                                            - drawSize.height / 2);
          [image drawInRect: EauPixelAlignedImageRect(controlView, drawPoint, drawSize)
                   fromRect: NSZeroRect
                  operation: NSCompositeSourceOver
                   fraction: 1.0];
          return;
        }
    }
  [self eau_drawImageWithFrame: cellFrame inView: controlView];
}

/* GNUstep sizes the key equivalent column from its own rendering, which drops
   function keys entirely and spells modifiers differently from the symbols we
   draw.  Reserve room for what is actually drawn, never less than before.
   TODO: Upstream to GNUstep - NSMenuItemCell should measure and draw function-key
   and modifier-less key equivalents instead of dropping them. */
- (CGFloat)eau_keyEquivalentWidth
{
  CGFloat width = [self eau_keyEquivalentWidth];
  NSMenuItem *menuItem = [self menuItem];

  if (EauThemeIsActive() && menuItem != nil && ![menuItem hasSubmenu])
    {
      NSString *modifiers = nil;
      NSString *key = nil;
      EauSplitKeyEquivalent(self, menuItem, &modifiers, &key);
      if ([key length] > 0)
        {
          NSDictionary *attributes = @{ NSFontAttributeName: [NSFont menuFontOfSize: 0] };
          CGFloat drawnWidth = [modifiers sizeWithAttributes: attributes].width
            + EauKeyColumnWidth(key, attributes) + 2.0 * EAU_MENU_KEY_EQUIVALENT_MARGIN;
          width = MAX(width, drawnWidth);
        }
    }

  return width;
}

/* Cap the image column width so a large app/prefPane icon does not widen the
   whole menu.  NSMenuView lays out the menu using imageWidth, so it must be
   capped too - not just the drawn image. */
- (CGFloat)eau_imageWidth
{
  CGFloat width = [self eau_imageWidth];
  CGFloat iconSize;

  if (!EauThemeIsActive())
    return width;

  iconSize = [(Eau *)[GSTheme theme] menuItemIconSize];
  if (width > iconSize)
    return iconSize;
  return width;
}

/* Cap the image rect width to the same icon size.  The default rect is as
   wide as the image itself; drawing into a capped rect keeps the icon small
   and aligned in the image column. */
- (NSRect)eau_imageRectForBounds:(NSRect)cellFrame
{
  NSRect rect = [self eau_imageRectForBounds: cellFrame];
  CGFloat iconSize;

  if (!EauThemeIsActive())
    return rect;

  if (EauPopUpItemImage(self) != nil)
    {
      /* The arrow keeps its place whatever image the item has. */
      CGFloat width = [[(NSPopUpButtonCell *)self _currentArrowImage] size].width;
      rect.origin.x = NSMaxX(cellFrame) - width - 4.0;
      rect.size.width = width;
      return rect;
    }
  iconSize = [(Eau *)[GSTheme theme] menuItemIconSize];
  if (rect.size.width > iconSize)
    rect.size.width = iconSize;
  return rect;
}

@end

@interface NSMenuView (EauPopUpCheck)
- (void) eau_setWindowFrameForAttachingToRect: (NSRect)screenRect
                                     onScreen: (NSScreen *)screen
                                preferredEdge: (NSRectEdge)edge
                            popUpSelectedItem: (NSInteger)selectedItemIndex;
@end

@implementation NSMenuView (EauPopUpCheck)

/* A list pop-up's menu has a column for the check before its titles; it
   opens that much further left (and wider), so the selected title stands
   over the button's title and the check beside the button. */
- (void) eau_setWindowFrameForAttachingToRect: (NSRect)screenRect
                                     onScreen: (NSScreen *)screen
                                preferredEdge: (NSRectEdge)edge
                            popUpSelectedItem: (NSInteger)selectedItemIndex
{
  if (EauThemeIsActive() && ![self isHorizontal])
    {
      CGFloat column;

      [self update];
      [self sizeToFit];
      column = EauPopUpCheckColumnWidth(self);
      screenRect.origin.x -= column;
      screenRect.size.width += column;
    }
  [self eau_setWindowFrameForAttachingToRect: screenRect
                                    onScreen: screen
                               preferredEdge: edge
                           popUpSelectedItem: selectedItemIndex];
}

@end

// This function runs when the bundle is loaded
__attribute__((constructor))
static void initMenuItemCellSwizzling(void) {
  // NSLog(@"NSMenuItemCell+Eau: Constructor called - setting up swizzling");

  Class menuItemCellClass = objc_getClass("NSMenuItemCell");
  if (!menuItemCellClass) {
    NSLog(@"NSMenuItemCell+Eau: ERROR - NSMenuItemCell class not found");
    return;
  }

  // Swizzle titleWidth - this is what NSMenuView uses to calculate item widths
  SEL titleWidthSelector = sel_registerName("titleWidth");
  Method originalTitleWidthMethod = class_getInstanceMethod(menuItemCellClass, titleWidthSelector);
  Method swizzledTitleWidthMethod = class_getInstanceMethod(menuItemCellClass, @selector(eau_titleWidth));
  if (originalTitleWidthMethod && swizzledTitleWidthMethod) {
    // Avoid double-swizzling
    IMP originalIMP = method_getImplementation(originalTitleWidthMethod);
    IMP swizzledIMP = method_getImplementation(swizzledTitleWidthMethod);
    if (originalIMP != swizzledIMP) {
      method_exchangeImplementations(originalTitleWidthMethod, swizzledTitleWidthMethod);
      // NSLog(@"NSMenuItemCell+Eau: Successfully swizzled titleWidth method");
    } else {
      // NSLog(@"NSMenuItemCell+Eau: titleWidth already swizzled, skipping");
    }
  } else {
    if (!originalTitleWidthMethod) {
      NSLog(@"NSMenuItemCell+Eau: ERROR - Could not find original titleWidth method");
    }
    if (!swizzledTitleWidthMethod) {
      NSLog(@"NSMenuItemCell+Eau: ERROR - Could not find eau_titleWidth method on NSMenuItemCell");
    }
  }

  // Swizzle titleRectForBounds: - this positions the title text
  SEL titleRectSelector = sel_registerName("titleRectForBounds:");
  Method originalTitleRectMethod = class_getInstanceMethod(menuItemCellClass, titleRectSelector);
  Method swizzledTitleRectMethod = class_getInstanceMethod(menuItemCellClass, @selector(eau_titleRectForBounds:));
  if (originalTitleRectMethod && swizzledTitleRectMethod) {
    // Avoid double-swizzling
    IMP originalIMP = method_getImplementation(originalTitleRectMethod);
    IMP swizzledIMP = method_getImplementation(swizzledTitleRectMethod);
    if (originalIMP != swizzledIMP) {
      method_exchangeImplementations(originalTitleRectMethod, swizzledTitleRectMethod);
      // NSLog(@"NSMenuItemCell+Eau: Successfully swizzled titleRectForBounds: method");
    } else {
      // NSLog(@"NSMenuItemCell+Eau: titleRectForBounds: already swizzled, skipping");
    }
  } else {
    if (!originalTitleRectMethod) {
      NSLog(@"NSMenuItemCell+Eau: ERROR - Could not find original titleRectForBounds: method");
    }
    if (!swizzledTitleRectMethod) {
      NSLog(@"NSMenuItemCell+Eau: ERROR - Could not find eau_titleRectForBounds: method on NSMenuItemCell");
    }
  }

  // Swizzle textColor - returns lighter grey for disabled items
  SEL textColorSelector = sel_registerName("textColor");
  Method originalTextColorMethod = class_getInstanceMethod(menuItemCellClass, textColorSelector);
  Method swizzledTextColorMethod = class_getInstanceMethod(menuItemCellClass, @selector(eau_textColor));
  if (originalTextColorMethod && swizzledTextColorMethod) {
    IMP originalIMP = method_getImplementation(originalTextColorMethod);
    IMP swizzledIMP = method_getImplementation(swizzledTextColorMethod);
    if (originalIMP != swizzledIMP) {
      method_exchangeImplementations(originalTextColorMethod, swizzledTextColorMethod);
    }
  } else {
    if (!originalTextColorMethod) {
      NSLog(@"NSMenuItemCell+Eau: ERROR - Could not find original textColor method");
    }
    if (!swizzledTextColorMethod) {
      NSLog(@"NSMenuItemCell+Eau: ERROR - Could not find eau_textColor method on NSMenuItemCell");
    }
  }

  // Swizzle drawImageWithFrame:inView: — draws image centered in full cell
  // when the image IS the menu title (image + empty title)
  SEL drawImageSelector = sel_registerName("drawImageWithFrame:inView:");
  Method originalDrawImageMethod = class_getInstanceMethod(menuItemCellClass, drawImageSelector);
  Method swizzledDrawImageMethod = class_getInstanceMethod(menuItemCellClass, @selector(eau_drawImageWithFrame:inView:));
  if (originalDrawImageMethod && swizzledDrawImageMethod) {
    IMP originalIMP = method_getImplementation(originalDrawImageMethod);
    IMP swizzledIMP = method_getImplementation(swizzledDrawImageMethod);
    if (originalIMP != swizzledIMP) {
      method_exchangeImplementations(originalDrawImageMethod, swizzledDrawImageMethod);
    }
  } else {
    if (!originalDrawImageMethod) {
      NSLog(@"NSMenuItemCell+Eau: ERROR - Could not find original drawImageWithFrame:inView: method");
    }
    if (!swizzledDrawImageMethod) {
      NSLog(@"NSMenuItemCell+Eau: ERROR - Could not find eau_drawImageWithFrame:inView: method on NSMenuItemCell");
    }
  }

  // Swizzle drawStateImageWithFrame:inView: - the checkmark turns white on the
  // highlighted row, like the text
  {
    Method orig = class_getInstanceMethod(menuItemCellClass, sel_registerName("drawStateImageWithFrame:inView:"));
    Method swiz = class_getInstanceMethod(menuItemCellClass, @selector(eau_drawStateImageWithFrame:inView:));
    if (orig && swiz && method_getImplementation(orig) != method_getImplementation(swiz)) {
      method_exchangeImplementations(orig, swiz);
    }
  }

  // Swizzle the pop-up menu placement - it opens left of its button by the
  // width of the check column
  {
    Class viewClass = objc_getClass("NSMenuView");
    SEL sel = sel_registerName("setWindowFrameForAttachingToRect:onScreen:preferredEdge:popUpSelectedItem:");
    Method orig = class_getInstanceMethod(viewClass, sel);
    Method swiz = class_getInstanceMethod(viewClass, @selector(eau_setWindowFrameForAttachingToRect:onScreen:preferredEdge:popUpSelectedItem:));
    if (orig && swiz && method_getImplementation(orig) != method_getImplementation(swiz)) {
      method_exchangeImplementations(orig, swiz);
    }
  }

  // Swizzle stateImageWidth - a list pop-up keeps a column for its check
  {
    Method orig = class_getInstanceMethod(menuItemCellClass, sel_registerName("stateImageWidth"));
    Method swiz = class_getInstanceMethod(menuItemCellClass, @selector(eau_stateImageWidth));
    if (orig && swiz && method_getImplementation(orig) != method_getImplementation(swiz)) {
      method_exchangeImplementations(orig, swiz);
    }
  }

  // Swizzle imageWidth - caps the image column so large icons stay small
  SEL imageWidthSelector = sel_registerName("imageWidth");
  Method originalImageWidthMethod = class_getInstanceMethod(menuItemCellClass, imageWidthSelector);
  Method swizzledImageWidthMethod = class_getInstanceMethod(menuItemCellClass, @selector(eau_imageWidth));
  if (originalImageWidthMethod && swizzledImageWidthMethod) {
    IMP originalIMP = method_getImplementation(originalImageWidthMethod);
    IMP swizzledIMP = method_getImplementation(swizzledImageWidthMethod);
    if (originalIMP != swizzledIMP) {
      method_exchangeImplementations(originalImageWidthMethod, swizzledImageWidthMethod);
    }
  } else {
    NSLog(@"NSMenuItemCell+Eau: WARNING - Could not swizzle imageWidth (orig=%p swiz=%p)",
      originalImageWidthMethod, swizzledImageWidthMethod);
  }

  // Swizzle keyEquivalentWidth - reserves room for the symbols we draw
  SEL keyEquivalentWidthSelector = sel_registerName("keyEquivalentWidth");
  Method originalKeyEquivalentWidthMethod = class_getInstanceMethod(menuItemCellClass, keyEquivalentWidthSelector);
  Method swizzledKeyEquivalentWidthMethod = class_getInstanceMethod(menuItemCellClass, @selector(eau_keyEquivalentWidth));
  if (originalKeyEquivalentWidthMethod && swizzledKeyEquivalentWidthMethod) {
    IMP originalIMP = method_getImplementation(originalKeyEquivalentWidthMethod);
    IMP swizzledIMP = method_getImplementation(swizzledKeyEquivalentWidthMethod);
    if (originalIMP != swizzledIMP) {
      method_exchangeImplementations(originalKeyEquivalentWidthMethod, swizzledKeyEquivalentWidthMethod);
    }
  } else {
    NSLog(@"NSMenuItemCell+Eau: WARNING - Could not swizzle keyEquivalentWidth (orig=%p swiz=%p)",
      originalKeyEquivalentWidthMethod, swizzledKeyEquivalentWidthMethod);
  }

  // Swizzle imageRectForBounds: - caps the image draw rect to icon size
  SEL imageRectSelector = sel_registerName("imageRectForBounds:");
  Method originalImageRectMethod = class_getInstanceMethod(menuItemCellClass, imageRectSelector);
  Method swizzledImageRectMethod = class_getInstanceMethod(menuItemCellClass, @selector(eau_imageRectForBounds:));
  if (originalImageRectMethod && swizzledImageRectMethod) {
    IMP originalIMP = method_getImplementation(originalImageRectMethod);
    IMP swizzledIMP = method_getImplementation(swizzledImageRectMethod);
    if (originalIMP != swizzledIMP) {
      method_exchangeImplementations(originalImageRectMethod, swizzledImageRectMethod);
    }
  } else {
    NSLog(@"NSMenuItemCell+Eau: WARNING - Could not swizzle imageRectForBounds: (orig=%p swiz=%p)",
      originalImageRectMethod, swizzledImageRectMethod);
  }
}

@implementation Eau(NSMenuItemCell)

// Override drawKeyEquivalentWithFrame to intercept just the key equivalent drawing
- (void) _overrideNSMenuItemCellMethod_drawKeyEquivalentWithFrame: (NSRect)cellFrame inView: (NSView*)controlView {
  NSDebugLog(@"_overrideNSMenuItemCellMethod_drawKeyEquivalentWithFrame:inView:");
  NSMenuItemCell *xself = (NSMenuItemCell*)self;
  [xself EAUdrawKeyEquivalentWithFrame:cellFrame inView:controlView];
}

@end

@implementation NSMenuItemCell (EauTheme)

- (void) EAUdrawKeyEquivalentWithFrame: (NSRect)cellFrame inView: (NSView*)controlView
{
  NSMenuItem *menuItem = [self menuItem];
  NSRect keyEquivRect = [self keyEquivalentRectForBounds: cellFrame];
  
  // First, draw the submenu arrow if this item has a submenu
  if ([menuItem hasSubmenu]) {
    NSImage *arrow = nil;
    
    if ([self isHighlighted]) {
      arrow = [NSImage imageNamed: @"NSHighlightedMenuArrow"];
    }
    if (arrow == nil) {
      arrow = [NSImage imageNamed: @"NSMenuArrow"];
    }
    // Fall back to common arrow images if NSMenuArrow is not found
    if (arrow == nil) {
      if ([self isHighlighted]) {
        arrow = [NSImage imageNamed: @"common_3DArrowRightH"];
      } else {
        arrow = [NSImage imageNamed: @"common_3DArrowRight"];
      }
    }
    
    if (arrow != nil) {
      NSSize size = [arrow size];
      NSPoint position;
      
      position.x = keyEquivRect.origin.x + keyEquivRect.size.width - size.width;
      position.y = MAX(NSMidY(keyEquivRect) - (size.height / 2.0), 0.0);
      
      // Adjust for flipped view
      if ([controlView isFlipped]) {
        position.y += size.height;
      }
      
      [arrow compositeToPoint: position operation: NSCompositeSourceOver];
      
      NSDebugLog(@"NSMenuItemCell+Eau: Drew submenu arrow at position: {%.1f, %.1f} size: {%.1f, %.1f}",
             position.x, position.y, size.width, size.height);
    } else {
      NSDebugLog(@"NSMenuItemCell+Eau: WARNING - No arrow image found for submenu item '%@'", [menuItem title]);
    }
    return; // Submenu items don't have key equivalents, so we're done
  }
  
  // For non-submenu items, handle key equivalents
  if (menuItem != nil) {
    NSString *modifiers = nil;
    NSString *key = nil;
    EauSplitKeyEquivalent(self, menuItem, &modifiers, &key);

    /* This method replaces NSMenuItemCell's own drawKeyEquivalentWithFrame:,
       so whatever is not drawn here is not drawn at all - including the
       function keys and modifier-less equivalents GNUstep itself refuses to
       render. */
    if ([key length] > 0) {
      NSDictionary *attributes = @{
        NSFontAttributeName: [NSFont menuFontOfSize: 0],
        NSForegroundColorAttributeName: [self textColor]
      };

      /* The key stands left-aligned in a column as wide as the widest
         letter and the modifiers right-aligned against that column, as
         menus have always shown them: the Command symbols of all items
         line up whatever the letter after them, and the letters start in
         one line. */
      CGFloat columnRight = NSMaxX(keyEquivRect) - EAU_MENU_KEY_EQUIVALENT_MARGIN;
      CGFloat keyLeft = floor(columnRight - EauKeyColumnWidth(key, attributes));
      NSSize keySize = [key sizeWithAttributes: attributes];
      CGFloat y = keyEquivRect.origin.y + (keyEquivRect.size.height - keySize.height) / 2;

      [key drawInRect: NSMakeRect(keyLeft, y, keySize.width, keySize.height)
       withAttributes: attributes];
      if ([modifiers length] > 0) {
        NSSize modifiersSize = [modifiers sizeWithAttributes: attributes];
        [modifiers drawInRect: NSMakeRect(keyLeft - modifiersSize.width, y,
                                          modifiersSize.width, modifiersSize.height)
               withAttributes: attributes];
      }

      NSDebugLog(@"NSMenuItemCell+Eau: Drew key equivalent '%@%@' with the key at x %.1f",
             modifiers, key, keyLeft);
    }
  }
}

/* The symbol a key equivalent is shown with.  Foreign menus arrive as X11
   keysym names ("Up", "Page_Up", "F5") because that is what the toolkits and
   the global key grab speak; nothing else in the system can turn them into
   something a user recognises. */
+ (NSString*) EAUsymbolForKeyEquivalent: (NSString*)keyEquivalent
{
  if ([keyEquivalent length] == 1)
    {
      unichar ch = [keyEquivalent characterAtIndex: 0];

      if (ch >= 'a' && ch <= 'z') { return [keyEquivalent uppercaseString]; }
      if (ch == 8)   { return @"⌫"; }   // Backspace
      if (ch == 127) { return @"⌫"; }
      if (ch == 27)  { return @"⎋"; }   // Escape
      if (ch == 9)   { return @"⇥"; }   // Tab
      if (ch == 13)  { return @"↵"; }   // Return
      if (ch == 32)  { return @"␣"; }   // Space
      return keyEquivalent;
    }

  NSString *lower = [keyEquivalent lowercaseString];
  if ([lower isEqualToString: @"left"])      { return @"←"; }
  if ([lower isEqualToString: @"right"])     { return @"→"; }
  if ([lower isEqualToString: @"up"])        { return @"↑"; }
  if ([lower isEqualToString: @"down"])      { return @"↓"; }
  if ([lower isEqualToString: @"page_up"])   { return @"⇞"; }
  if ([lower isEqualToString: @"page_down"]) { return @"⇟"; }
  if ([lower isEqualToString: @"home"])      { return @"↖"; }
  if ([lower isEqualToString: @"end"])       { return @"↘"; }
  if ([lower isEqualToString: @"insert"])    { return @"Ins"; }
  if ([lower isEqualToString: @"delete"])    { return @"⌦"; }
  if ([lower isEqualToString: @"escape"])    { return @"⎋"; }
  if ([lower isEqualToString: @"return"])    { return @"↵"; }
  if ([lower isEqualToString: @"tab"])       { return @"⇥"; }
  if ([lower isEqualToString: @"space"])     { return @"␣"; }
  if ([lower isEqualToString: @"backspace"]) { return @"⌫"; }

  return keyEquivalent;
}

- (NSString*) EAUconvertKeyEquivalentToMacStyle: (NSString*)keyEquivalent withModifiers: (NSUInteger)modifierMask
{
  if ([keyEquivalent length] == 0)
    {
      return keyEquivalent;
    }

  // Handle the old "#key" format, in which the modifier is part of the string
  if ([keyEquivalent hasPrefix: @"#"] && [keyEquivalent length] > 1)
    {
      NSString *key = [keyEquivalent substringFromIndex: 1];
      return [NSString stringWithFormat: @"⌘%@", [key uppercaseString]];
    }

  NSMutableString *result = [NSMutableString string];
  [result appendString: [self EAUmodifierSymbolsForKeyEquivalent: keyEquivalent
                                                   withModifiers: modifierMask]];
  [result appendString: [NSMenuItemCell EAUsymbolForKeyEquivalent: keyEquivalent]];

  NSDebugLog(@"NSMenuItemCell+Eau: Key equivalent '%@' with modifiers %lu shows as '%@'",
         keyEquivalent, (unsigned long)modifierMask, result);
  return result;
}

- (NSString*) EAUmodifierSymbolsForKeyEquivalent: (NSString*)keyEquivalent
                                   withModifiers: (NSUInteger)modifierMask
{
  /* Modifier symbols in the order menus have always shown them: Control,
     Option, Shift, Command, so the Command symbol stands right before the
     key in every item. */
  NSMutableString *result = [NSMutableString string];
  if (modifierMask & NSControlKeyMask)   { [result appendString: @"⌃"]; }
  if (modifierMask & NSAlternateKeyMask) { [result appendString: @"⌥"]; }
  /* An uppercase letter is how an application asks for Shift (libs-gui
     matches "O" against Shift-O), so it is shown like Shift in the mask;
     otherwise Command-O and Shift-Command-O look the same. */
  BOOL shift = (modifierMask & NSShiftKeyMask) != 0;
  if ([keyEquivalent length] == 1
      && [[NSCharacterSet uppercaseLetterCharacterSet]
           characterIsMember: [keyEquivalent characterAtIndex: 0]])
    {
      shift = YES;
    }
  if (shift)                             { [result appendString: @"⇧"]; }
  if (modifierMask & NSCommandKeyMask)   { [result appendString: @"⌘"]; }
  return result;
}

@end
