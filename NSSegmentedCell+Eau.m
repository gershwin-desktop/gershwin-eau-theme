#include "Eau.h"
#import "EauInsetGlyph.h"
#import <objc/runtime.h>

/* NSCell hands its typing attributes out retained, which its name does
 * not tell ARC; called through a type that says so, ARC releases them. */
typedef NSDictionary *(*EauRetainedAttributesIMP)(id, SEL) __attribute__((ns_returns_retained));

static NSDictionary *EauTypingAttributes(NSCell *cell)
{
  SEL sel = @selector(_nonAutoreleasedTypingAttributes);
  EauRetainedAttributesIMP imp = (EauRetainedAttributesIMP)[cell methodForSelector: sel];

  return imp(cell, sel);
}

/* A momentary control is a row of push buttons, but libs-gui leaves the
 * clicked segment selected (so the action can read which one it was).
 * TODO: Upstream to GNUstep. */
static BOOL EauShowsSelected(NSSegmentedCell *cell, NSInteger segment)
{
  return [cell isSelectedForSegment: segment]
    && [cell trackingMode] != NSSegmentSwitchTrackingMomentary;
}

// @interface NSSegmentedCell(EauTheme)
@interface Eau(NSSegmentedCell)
@end
@interface Eau(NSSegmentedCellDrawing)
@end
@implementation Eau(NSSegmentedCell)


// - (NSColor*) textColor
- (NSColor*) _overrideNSSegmentedCellMethod_textColor
{
  NSDebugLog(@"_overrideNSSegmentedCellMethod_textColor");
  //IT DOES NOT WORKS
  NSSegmentedCell *xself = (NSSegmentedCell*) self;
  
  if([xself state] == GSThemeSelectedState)
    return [NSColor whiteColor];
  if ([xself isEnabled] == NO)
    return [NSColor disabledControlTextColor];
  else
    return [NSColor controlTextColor];
}
// - (void) _drawBorderAndBackgroundWithFrame: (NSRect)cellFrame
//                                     inView: (NSView*)controlView
- (void) _overrideNSSegmentedCellMethod__drawBorderAndBackgroundWithFrame: (NSRect)cellFrame
                                    inView: (NSView*)controlView
{
  NSDebugLog(@"_overrideNSSegmentedCellMethod__drawBorderAndBackgroundWithFrame");
  NSSegmentedCell *xself = (NSSegmentedCell*) self;
  CGFloat radius = EauSegmentedCornerRadius;
  cellFrame = NSInsetRect(cellFrame, 0.5, 0.5);
  NSColor* strokeColorButton = [Eau controlStrokeColor];
  NSBezierPath* roundedRectanglePath = [NSBezierPath bezierPathWithRoundedRect: cellFrame
                                                                       xRadius: radius
                                                                       yRadius: radius];
  [strokeColorButton setStroke];
  [roundedRectanglePath setLineWidth: 1];
  [roundedRectanglePath stroke];
  NSInteger i;
  NSUInteger count = [xself segmentCount];
  NSRect frame = cellFrame;
  NSRect controlFrame = [controlView frame];

  NSBezierPath* linesPath = [NSBezierPath bezierPath];
  [linesPath setLineWidth: 1];
  CGFloat offsetX = 0;
  for (i = 0; i < (NSInteger)count - 1; i++)
    {
      frame.size.width = [xself widthForSegment: i];
      if(frame.size.width == 0.0)
        {
          frame.size.width = (controlFrame.size.width - frame.origin.x) / (count);
        }
      offsetX += frame.size.width;
      offsetX = floor(offsetX) + 0.5;
      [linesPath moveToPoint: NSMakePoint(offsetX, NSMinY(frame) + 1)];
      [linesPath lineToPoint: NSMakePoint(offsetX, NSMaxY(frame) - 1)];
    }
  [linesPath stroke];
}
@end

/* libs-gui draws every segment as enabled, so a disabled one (Back with
 * nothing to go back to) looked exactly like an enabled one.  Redraw those
 * segments with a plain bezel and a faded image.  The frames follow
 * -[NSSegmentedCell drawInteriorWithFrame:inView:].
 * TODO: Upstream to GNUstep - -drawSegment:inFrame:withView: should honour
 * -isEnabledForSegment: and -isEnabled. */
static void EauDimDisabledSegments(NSSegmentedCell *xself, NSRect cellFrame,
                                   NSView *controlView)
{
  NSInteger count = [xself segmentCount];
  NSRect frame = cellFrame;
  NSRect controlFrame = [controlView frame];
  BOOL controlEnabled = [xself isEnabled];
  NSInteger i;

  for (i = 0; i < count; i++)
    {
      frame.size.width = [xself widthForSegment: i];
      if (frame.size.width == 0.0)
        {
          frame.size.width = (controlFrame.size.width - frame.origin.x) / (count - i);
        }

      if (controlEnabled == NO || [xself isEnabledForSegment: i] == NO)
        {
          NSRect segmentFrame = EauSegmentFrameToEdge(xself, i, frame, NSMaxX(cellFrame));
          NSImage *image = [xself imageForSegment: i];
          BOOL selected = EauShowsSelected(xself, i);
          CGFloat fraction = 0.35;

          /* A selected segment keeps its inset so the choice stays
             visible; its glyph stays white, only fainter. */
          if (selected && image != nil)
            {
              NSImage *inset = EauInsetImage(image);

              if (inset != image)
                {
                  image = inset;
                  fraction = EAU_INSET_GLYPH_DISABLED_FRACTION;
                }
            }
          [[GSTheme theme] drawSegmentedControlSegment: xself
                                             withFrame: segmentFrame
                                                inView: controlView
                                                 style: [xself segmentStyle]
                                                 state: (selected ? GSThemeSelectedState
                                                                  : GSThemeDisabledState)
                                           roundedLeft: (i == 0)
                                          roundedRight: (i == count - 1)];
          if (image != nil)
            {
              NSSize size = [image size];
              NSRect dest = NSMakeRect(MAX(NSMidX(segmentFrame) - size.width / 2., 0.),
                                       MAX(NSMidY(segmentFrame) - size.height / 2., 0.),
                                       size.width, size.height);

              [image drawInRect: [controlView centerScanRect: dest]
                       fromRect: NSZeroRect
                      operation: NSCompositeSourceOver
                       fraction: fraction];
            }
        }

      frame.origin.x += frame.size.width;
      if (frame.origin.x >= cellFrame.size.width)
        break;
    }
}

@implementation Eau(NSSegmentedCellDrawing)

// - (void) drawWithFrame: (NSRect)cellFrame inView: (NSView*)controlView
- (void) _overrideNSSegmentedCellMethod_drawWithFrame: (NSRect)cellFrame inView: (NSView*)controlView
{
  NSDebugLog(@"_overrideNSSegmentedCellMethod_drawWithFrame");
  NSCell *xself = (NSCell*) self;
  if (NSIsEmptyRect(cellFrame))
    return;
// i want to draw the border for last
  [xself drawInteriorWithFrame: cellFrame inView: controlView];
  EauDimDisabledSegments((NSSegmentedCell *) self, cellFrame, controlView);
  [xself _drawBorderAndBackgroundWithFrame: cellFrame inView: controlView];
  EauFadeControlInInactiveToolbar(controlView, cellFrame);
  [xself _drawFocusRingWithFrame: cellFrame inView: controlView];
}
@end

/* TODO: Upstream to GNUstep - NSSegmentedCell -drawSegment:inFrame:withView:
   shifts the label frame by half the free space and the cell then centers the
   label again (alignment is center), so labels sit right of the middle.  It
   should pass the full segment frame to -_drawText:inFrame:. */
@interface NSSegmentedCell (EauLabelCentering)
- (void) EAU_drawText: (NSString *)string inFrame: (NSRect)frame;
- (void) EAU_drawSegment: (NSInteger)segment inFrame: (NSRect)frame withView: (NSView *)view;
@end

/* -_drawText:inFrame: does not say which segment it draws, and a selected
   segment needs light text on its dark fill. */
static NSInteger EauSegmentBeingDrawn = -1;

@implementation NSSegmentedCell (EauLabelCentering)

+ (void) load
{
  Class cls = objc_getClass("NSSegmentedCell");
  {
    Method drawSegment = class_getInstanceMethod(cls, @selector(drawSegment:inFrame:withView:));
    Method eauDrawSegment = class_getInstanceMethod(cls, @selector(EAU_drawSegment:inFrame:withView:));

    if (drawSegment != NULL && eauDrawSegment != NULL)
      {
        method_exchangeImplementations(drawSegment, eauDrawSegment);
      }
  }
  SEL origSel = @selector(_drawText:inFrame:);
  SEL swizSel = @selector(EAU_drawText:inFrame:);
  Method orig = class_getInstanceMethod(cls, origSel);
  Method swiz = class_getInstanceMethod(cls, swizSel);

  if (orig == NULL || swiz == NULL)
    {
      return;
    }
  /* _drawText:inFrame: is inherited from NSCell; add-then-replace so the
     swap does not hit every cell in the application. */
  if (class_addMethod(cls, origSel, method_getImplementation(swiz),
                      method_getTypeEncoding(swiz)))
    {
      class_replaceMethod(cls, swizSel, method_getImplementation(orig),
                          method_getTypeEncoding(orig));
    }
  else
    {
      method_exchangeImplementations(orig, swiz);
    }
}

- (void) EAU_drawSegment: (NSInteger)segment inFrame: (NSRect)frame withView: (NSView *)view
{
  NSImage *image = nil;
  NSImage *inset = nil;

  /* The selected segment's glyph goes white on the dark inset.  libs-gui
     draws the image itself, so hand it the white copy for this one draw;
     -setImage:forSegment: does not mark the control for display. */
  /* libs-gui picks the bezel from the selection itself, so a momentary
     segment is unselected for this one draw. */
  BOOL pressedLooking = EauThemeIsActive()
    && [self isSelectedForSegment: segment]
    && !EauShowsSelected(self, segment);

  if (pressedLooking)
    {
      [self setSelected: NO forSegment: segment];
    }
  if (EauThemeIsActive() && EauShowsSelected(self, segment))
    {
      image = [self imageForSegment: segment];
      inset = EauInsetImage(image);
    }
  if (inset != image)
    {
      [self setImage: inset forSegment: segment];
    }
  /* libs-gui ends the last segment at its own width; in a control wider
     than its segments that left a gap before the border. */
  if (EauThemeIsActive() && view != nil)
    {
      frame = EauSegmentFrameToEdge(self, segment, frame, NSMaxX([view bounds]));
    }
  EauSegmentBeingDrawn = segment;
  [self EAU_drawSegment: segment inFrame: frame withView: view];
  EauSegmentBeingDrawn = -1;
  if (inset != image)
    {
      [self setImage: image forSegment: segment];
    }
  if (pressedLooking)
    {
      [self setSelected: YES forSegment: segment];
    }
}

- (void) EAU_drawText: (NSString *)string inFrame: (NSRect)frame
{
  if (EauThemeIsActive() && [self alignment] == NSCenterTextAlignment)
    {
      /* The caller passed x + off and w - off with off = (W - textWidth) / 2,
         which solves to off = w - textWidth; undo it to get the segment frame. */
      CGFloat textWidth = [string sizeWithAttributes: EauTypingAttributes(self)].width;
      CGFloat off = frame.size.width - textWidth;

      frame.origin.x -= off;
      frame.size.width += off;
    }
  if (EauThemeIsActive() && EauSegmentBeingDrawn >= 0
      && [self isSelectedForSegment: EauSegmentBeingDrawn] && [self isEnabled])
    {
      /* Light text with a soft dark shadow on the dark selected fill. */
      NSMutableDictionary *attributes =
        [EauTypingAttributes(self) mutableCopy];
      NSSize size = [string sizeWithAttributes: attributes];
      NSShadow *shadow = [[NSShadow alloc] init];

      [shadow setShadowColor: [NSColor colorWithCalibratedWhite: 0 alpha: 0.45]];
      [shadow setShadowOffset: NSMakeSize(0, -1)];
      [shadow setShadowBlurRadius: 0];
      [attributes setObject: [NSColor whiteColor] forKey: NSForegroundColorAttributeName];
      [attributes setObject: shadow forKey: NSShadowAttributeName];
      frame.origin.y = NSMidY(frame) - size.height / 2;
      frame.size.height = size.height;
      [string drawInRect: frame withAttributes: attributes];
      return;
    }
  [self EAU_drawText: string inFrame: frame];
}

@end
