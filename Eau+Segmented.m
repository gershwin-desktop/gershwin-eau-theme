#import "Eau.h"
#import "Eau+Button.h"

@implementation Eau(EauSegmented)

- (void) drawSegmentedControlSegment: (NSCell *)cell
                           withFrame: (NSRect)cellFrame
                              inView: (NSView *)controlView
                               style: (NSSegmentStyle)style
                               state: (GSThemeControlState)state
                         roundedLeft: (BOOL)roundedLeft
                        roundedRight: (BOOL)roundedRight
{
    NSColor * c = [EauSafeCalibratedRGB([NSColor controlBackgroundColor]) shadowWithLevel: 0.1];
    NSGradient* normalButtongradient = [self _bezelGradientWithColor: c];

    // TS: unused
    // NSColor* buttonStroke = [Eau controlStrokeColor];
    /* A selected segment reads as pressed in: darker toward the top, with a
       soft shadow falling from the top edge. */
    NSGradient* buttonGradient = [[NSGradient alloc] initWithColorsAndLocations:
      [NSColor colorWithCalibratedWhite: 0.64 alpha: 1], 0.0,
      [NSColor colorWithCalibratedWhite: 0.55 alpha: 1], 0.5,
      [NSColor colorWithCalibratedWhite: 0.46 alpha: 1], 1.0, nil];

    CGFloat button2CornerRadius = 4;
    NSRect button2Rect = cellFrame;
    NSRect button2InnerRect = NSInsetRect(button2Rect, button2CornerRadius, button2CornerRadius);
    NSBezierPath* buttonPath;
    if(roundedRight)
      {
        buttonPath = [NSBezierPath bezierPath];
        [buttonPath moveToPoint: NSMakePoint(NSMinX(button2Rect), NSMinY(button2Rect))];
        [buttonPath appendBezierPathWithArcWithCenter: NSMakePoint(NSMaxX(button2InnerRect), NSMinY(button2InnerRect)) radius: button2CornerRadius startAngle: 270 endAngle: 360];
        [buttonPath appendBezierPathWithArcWithCenter: NSMakePoint(NSMaxX(button2InnerRect), NSMaxY(button2InnerRect)) radius: button2CornerRadius startAngle: 0 endAngle: 90];
        [buttonPath lineToPoint: NSMakePoint(NSMinX(button2Rect), NSMaxY(button2Rect))];
        [buttonPath closePath];
      }
    else if(roundedLeft)
      {
        buttonPath = [NSBezierPath bezierPath];
        [buttonPath appendBezierPathWithArcWithCenter: NSMakePoint(NSMinX(button2InnerRect), NSMinY(button2InnerRect)) radius: button2CornerRadius startAngle: 180 endAngle: 270];
        [buttonPath lineToPoint: NSMakePoint(NSMaxX(button2Rect), NSMinY(button2Rect))];
        [buttonPath lineToPoint: NSMakePoint(NSMaxX(button2Rect), NSMaxY(button2Rect))];
        [buttonPath appendBezierPathWithArcWithCenter: NSMakePoint(NSMinX(button2InnerRect), NSMaxY(button2InnerRect)) radius: button2CornerRadius startAngle: 90 endAngle: 180];
        [buttonPath closePath];
      }
    else
      {
        buttonPath = [NSBezierPath bezierPathWithRect: button2Rect];
      }
    if(state == GSThemeSelectedState)
      {
        [buttonGradient drawInBezierPath: buttonPath angle: 90];
        [NSGraphicsContext saveGraphicsState];
        [buttonPath addClip];
        NSGradient *innerShadow = [[NSGradient alloc] initWithStartingColor:
                                       [NSColor colorWithCalibratedWhite: 0 alpha: 0.0]
                                                                endingColor:
                                       [NSColor colorWithCalibratedWhite: 0 alpha: 0.35]];
        [innerShadow drawInRect: NSMakeRect(NSMinX(button2Rect), NSMaxY(button2Rect) - 5,
                                            NSWidth(button2Rect), 5)
                          angle: 90];
        [NSGraphicsContext restoreGraphicsState];
      }
    else
      [normalButtongradient drawInBezierPath: buttonPath angle: 90];

}
@end
