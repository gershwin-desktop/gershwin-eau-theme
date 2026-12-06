#import "Eau.h"

@interface Eau(EauColorWell)

@end

@implementation Eau(EauColorWell)
- (NSRect) drawColorWellBorder: (NSColorWell*)well
                    withBounds: (NSRect)bounds
                      withClip: (NSRect)clipRect
{
  NSRect aRect = bounds;
  NSColor* strokeColor = [NSColor colorWithCalibratedRed: 0.624
                                                  green: 0.624
                                                    blue: 0.624
                                                  alpha: 1];
  if ([well isBordered])
    {
      GSThemeControlState state;

      if ([[well cell] isHighlighted] || [well isActive])
        {
          state = GSThemeHighlightedState;
        }
      else
        {
          state = GSThemeNormalState;
        }

      /* A raised glass button body; the swatch sits in a recess inside it. */
      NSColor *baseColor = (state == GSThemeHighlightedState)
        ? [[NSColor controlColor] shadowWithLevel: 0.25]
        : [[NSColor controlColor] shadowWithLevel: 0.1];
      NSBezierPath *body = [NSBezierPath bezierPathWithRoundedRect: NSInsetRect(bounds, 0.5, 0.5)
                                                           xRadius: 4
                                                           yRadius: 4];
      [[self _bezelGradientWithColor: baseColor] drawInBezierPath: body angle: -90];
      [[Eau controlStrokeColor] setStroke];
      [body setLineWidth: 1];
      [body stroke];

      /* The swatch area, with a thin dark frame like a recess. */
      aRect = NSInsetRect(bounds, 6, 6);
      NSColor *recess = [NSColor colorWithCalibratedWhite: 0.45 alpha: 1];
      [recess set];
      NSFrameRectWithWidth(aRect, 1);
    }
  else
    {
      [strokeColor set];
      NSFrameRect(bounds);
    }
  if ([well isEnabled])
    {
      aRect = NSInsetRect(aRect, 1.0, 1.0);
    }
  return aRect;
}
@end
