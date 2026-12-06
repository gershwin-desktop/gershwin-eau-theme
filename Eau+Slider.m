#import "Eau.h"

@interface GSTheme()

- (void) drawCircularBezel: (NSRect)cellFrame
                 withColor: (NSColor*)backgroundColor;
@end

@interface Eau (EauSliderPrivate)
- (NSColor *) fadedForDisabled: (NSColor *)color;
- (void) _eau_drawTickMarksInCell: (NSSliderCell *)cell
                       horizontal: (BOOL)horizontal
                          flipped: (BOOL)flipped
                       trackFrame: (NSRect)track
                        cellFrame: (NSRect)cellFrame;
@end

@implementation Eau (EauSlider)
- (void) drawSliderBorderAndBackground: (NSBorderType)aType
				 frame: (NSRect)cellFrame
				inCell: (NSCell *)cell
			  isHorizontal: (BOOL)horizontal
{
}

/* libs-gui lays the tick marks out but never draws them.  They sit on the side
   the knob points to, a short gap from the groove. */
- (void) _eau_drawTickMarksInCell: (NSSliderCell *)cell
                       horizontal: (BOOL)horizontal
                          flipped: (BOOL)flipped
                       trackFrame: (NSRect)track
                        cellFrame: (NSRect)cellFrame
{
  NSInteger count = [cell numberOfTickMarks];

  if (count < 1)
    {
      return;
    }

  BOOL towardMax = ([cell tickMarkPosition] == NSTickMarkAbove);
  /* +1 is the way "up" or "right" runs in view coordinates. */
  CGFloat upSign = flipped ? -1 : 1;
  NSBezierPath *marks = [NSBezierPath bezierPath];
  CGFloat gap = 3.5;
  CGFloat length = 4;
  /* The knob's center travels over the cell minus the knob itself, so the
     marks are spread over that range to line up with it. */
  NSRect knob = [cell knobRectFlipped: flipped];
  CGFloat thickness = horizontal ? NSWidth(knob) : NSHeight(knob);

  for (NSInteger i = 0; i < count; i++)
    {
      CGFloat fraction = (count > 1) ? (CGFloat)i / (count - 1) : 0.5;
      /* libs-gui mirrors the value of a vertical slider in a flipped view, so the
         mark for the largest value sits where the knob goes for it. */
      if (!horizontal && flipped)
        {
          fraction = 1.0 - fraction;
        }

      if (horizontal)
        {
          CGFloat x = floor(NSMinX(cellFrame) + thickness / 2
                            + (NSWidth(cellFrame) - thickness) * fraction) + 0.5;
          CGFloat direction = towardMax ? upSign : -upSign;
          CGFloat y = NSMidY(track) + direction * (NSHeight(track) / 2 + gap);

          [marks moveToPoint: NSMakePoint(x, y)];
          [marks lineToPoint: NSMakePoint(x, y + direction * length)];
        }
      else
        {
          CGFloat y = floor(NSMinY(cellFrame) + thickness / 2
                            + (NSHeight(cellFrame) - thickness) * fraction) + 0.5;
          CGFloat direction = towardMax ? -1 : 1;
          CGFloat x = NSMidX(track) + direction * (NSWidth(track) / 2 + gap);

          [marks moveToPoint: NSMakePoint(x, y)];
          [marks lineToPoint: NSMakePoint(x + direction * length, y)];
        }
    }
  [[NSColor colorWithCalibratedWhite: [cell isEnabled] ? 0.35 : 0.65 alpha: 1] setStroke];
  [marks setLineWidth: 1];
  [marks stroke];
}

- (void) drawBarInside: (NSRect)rect
		inCell: (NSCell *)cell
	       flipped: (BOOL)flipped
{
  NSSliderType type = [(NSSliderCell *)cell sliderType];
  if (type == NSLinearSlider)
    {
      BOOL horizontal = (rect.size.width > rect.size.height);
      NSRect cellRect = rect;

      //// Color Declarations
      NSColor* strokeBaseColor = [NSColor colorWithCalibratedRed: 0.733 green: 0.733 blue: 0.733 alpha: 1];
      NSColor* strokeLight = [strokeBaseColor shadowWithLevel: 0.2];
      NSColor* strokeDark = [strokeBaseColor shadowWithLevel: 0.5];
      NSColor* strokeDark2 = [strokeBaseColor shadowWithLevel: 0.4];
      NSColor* strokeLight2 = [strokeBaseColor highlightWithLevel: 0.1];
      /* A disabled slider was drawn exactly like an enabled one, so a
       * setting that could not be changed looked as if it could. */
      if (![cell isEnabled])
        {
          strokeLight = [self fadedForDisabled: strokeLight];
          strokeDark = [self fadedForDisabled: strokeDark];
          strokeDark2 = [self fadedForDisabled: strokeDark2];
          strokeLight2 = [self fadedForDisabled: strokeLight2];
        }

      //// Gradient Declarations
      NSGradient* strokeGradient = [[NSGradient alloc] initWithStartingColor: strokeDark endingColor: strokeLight];
      NSGradient* fillGradient = [[NSGradient alloc] initWithColorsAndLocations:
          strokeDark2, 0.0,
          strokeLight2, 1.0, nil];
      int w,h,a,x,y;
      if(horizontal)
      {
        w = NSWidth(rect) - 4;
        h = 6;
        a = 90;
        x = NSMinX(rect) + 2;
        y = NSMinY(rect) + NSHeight(rect)/2 - h/2;
      }
      else
      {
        w = 6;
        h = NSHeight(rect) - 4;
        a = 0;
        x = NSMinX(rect) + NSWidth(rect)/2 - floor(w * 0.5 - 0.5) ;
        y = NSMinY(rect);
      }
      rect.size.height = 8;
      NSRect r = NSMakeRect(x, y, w, h);
      NSRect r2 = NSMakeRect(x+1, y+1, w-2, h-2 );
      //// border Drawing
      NSBezierPath* borderPath = [NSBezierPath bezierPathWithRoundedRect:r  xRadius: 3 yRadius: 3];
      [strokeGradient drawInBezierPath: borderPath angle: a];


      //// fill Drawing
      NSBezierPath* fillPath = [NSBezierPath bezierPathWithRoundedRect:r2  xRadius: 3 yRadius: 3];
      [fillGradient drawInBezierPath: fillPath angle: a];

      [self _eau_drawTickMarksInCell: (NSSliderCell *)cell
                          horizontal: horizontal
                             flipped: flipped
                          trackFrame: r
                           cellFrame: cellRect];
    }
}

/* The knob of a linear slider is a pentagon whose point faces the tick marks
   (down for a horizontal slider and right for a vertical one when the marks
   are at their default side).  The shape is described once with `across`
   running along the base and `along` from the base to the tip, then mapped
   into the knob rectangle for the direction it points. */
typedef enum { EauKnobPointsDown, EauKnobPointsUp, EauKnobPointsLeft, EauKnobPointsRight } EauKnobDirection;

static NSBezierPath *EauArrowKnobPath(NSRect r, EauKnobDirection direction, BOOL flipped)
{
  static const CGFloat shape[5][2] = {
    {0.2, 0.0}, {0.8, 0.0}, {0.8, 0.6}, {0.5, 1.0}, {0.2, 0.6}
  };
  NSBezierPath *path = [NSBezierPath bezierPath];

  for (int i = 0; i < 5; i++)
    {
      CGFloat across = shape[i][0];
      CGFloat along = shape[i][1];
      CGFloat x, y;

      switch (direction)
        {
          case EauKnobPointsDown:
            x = across; y = 1.0 - along;
            break;
          case EauKnobPointsUp:
            x = across; y = along;
            break;
          case EauKnobPointsLeft:
            x = 1.0 - along; y = across;
            break;
          default:
            x = along; y = across;
            break;
        }
      if (flipped)
        {
          y = 1.0 - y;
        }
      NSPoint point = NSMakePoint(NSMinX(r) + x * NSWidth(r), NSMinY(r) + y * NSHeight(r));
      if (i == 0)
        {
          [path moveToPoint: point];
        }
      else
        {
          [path lineToPoint: point];
        }
    }
  [path closePath];
  [path setLineJoinStyle: NSRoundLineJoinStyle];
  return path;
}

- (void) drawKnobInCell: (NSCell *)cell
{
  NSView *controlView = [cell controlView];
  NSSliderCell *sliderCell = (NSSliderCell *)cell;
  BOOL flipped = [controlView isFlipped];
  NSRect r = 	[sliderCell knobRectFlipped: flipped];
  r.size.height += 2;
  r.size.width += 2;
  r.origin.x -= 1;
  r.origin.y -= 1;
  NSColor	*color = [NSColor colorWithCalibratedRed: 0.9
                                             green: 0.9
                                              blue: 0.9
                                             alpha: 1];
  BOOL enabled = [cell isEnabled];

  if ([sliderCell sliderType] != NSLinearSlider)
    {
      [self drawCircularBezel: r withColor: color];
      return;
    }

  BOOL horizontal = ([sliderCell isVertical] == NO);
  BOOL marksTowardMax = ([sliderCell tickMarkPosition] == NSTickMarkAbove);
  EauKnobDirection direction;
  if (horizontal)
    {
      direction = marksTowardMax ? EauKnobPointsUp : EauKnobPointsDown;
    }
  else
    {
      direction = marksTowardMax ? EauKnobPointsLeft : EauKnobPointsRight;
    }

  NSBezierPath *knob = EauArrowKnobPath(NSInsetRect(r, 1.5, 1.5), direction, flipped);
  CGFloat dim = [cell isHighlighted] ? 0.86 : 1.0;
  NSColor *top = [NSColor colorWithCalibratedWhite: 0.99 * dim alpha: 1];
  NSColor *bottom = [NSColor colorWithCalibratedWhite: 0.80 * dim alpha: 1];
  NSColor *stroke = [Eau controlStrokeColor];
  if (!enabled)
    {
      top = [self fadedForDisabled: top];
      bottom = [self fadedForDisabled: bottom];
      stroke = [self fadedForDisabled: stroke];
    }
  [[[NSGradient alloc] initWithStartingColor: top endingColor: bottom]
    drawInBezierPath: knob angle: flipped ? 90 : -90];
  [stroke setStroke];
  [knob setLineWidth: 1];
  [knob stroke];
}

/* Halfway to the window's background: still there, clearly not usable. */
- (NSColor *) fadedForDisabled: (NSColor *)color
{
  return [color blendedColorWithFraction: 0.55
                                 ofColor: [NSColor windowBackgroundColor]];
}
@end
