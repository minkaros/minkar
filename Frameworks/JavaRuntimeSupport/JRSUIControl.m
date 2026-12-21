/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * JRSUI controls (JRSUIControl.h): a control keeps what it was set to; it
 * is drawn with AppKit's control style (NSGraphicsStyle, what AppKit's
 * buttons, scrollers, sliders and the rest draw with) in an
 * NSGraphicsContext made on the context given. A widget the style has
 * nothing like (a dial, the synchronization arrows, a column sizer) is a
 * noisy stub that draws nothing, a first step.
 */

#import <JavaRuntimeSupport/JRSUIControl.h>
#import <AppKit/AppKit.h>
#import <AppKit/NSGraphicsStyle.h>
#include <CoreFoundation/CFRuntime.h>
#include <math.h>
#include <pthread.h>
#include <minkar/stub.h>

/* AppKit's (NSGraphicsStyle.m): a style without a view, and the check box
   and radio button images it registers. */
@interface NSGraphicsStyle (JRSUIStyle)
- initWithView:(NSView *)view;
@end
extern void _NSGraphicsStyleRegisterButtonImages(void);

/* ---- The objects ---- */

struct __JRSUIControl {
    CFRuntimeBase base;
    pthread_mutex_t lock;
    Boolean flipped;
    Boolean showArrows;
    Boolean animating;
    JRSUIWidget widget;
    JRSUIState state;
    JRSUISize size;
    JRSUIDirection direction;
    JRSUIOrientation orientation;
    JRSUIAlignmentHorizontal alignmentHorizontal;
    JRSUIAlignmentVertical alignmentVertical;
    JRSUISegmentPosition segmentPosition;
    JRSUIVariant variant;
    JRSUIWindowType windowType;
    JRSUIScrollBarPart scrollBarPart;
    CFMutableDictionaryRef values;
};

struct __JRSUIRenderer {
    CFRuntimeBase base;
};

static void controlFinalize(CFTypeRef cf) {
    struct __JRSUIControl *control = (struct __JRSUIControl *)cf;
    if (control->values != NULL)
        CFRelease(control->values);
    pthread_mutex_destroy(&control->lock);
}

static const CFRuntimeClass kControlClass = {
    0, "JRSUIControl", NULL, NULL, controlFinalize, NULL, NULL, NULL, NULL
};
static const CFRuntimeClass kRendererClass = {
    0, "JRSUIRenderer", NULL, NULL, NULL, NULL, NULL, NULL, NULL
};

static CFTypeID sControlTypeID, sRendererTypeID;
static pthread_once_t sOnce = PTHREAD_ONCE_INIT;

static void registerClasses(void) {
    sControlTypeID = _CFRuntimeRegisterClass(&kControlClass);
    sRendererTypeID = _CFRuntimeRegisterClass(&kRendererClass);
}

JRSUIRendererRef JRSUIRendererCreate(void) {
    pthread_once(&sOnce, registerClasses);
    return (JRSUIRendererRef)_CFRuntimeCreateInstance(NULL, sRendererTypeID,
        sizeof(struct __JRSUIRenderer) - sizeof(CFRuntimeBase), NULL);
}

JRSUIControlRef JRSUIControlCreate(Boolean flipped) {
    pthread_once(&sOnce, registerClasses);
    struct __JRSUIControl *control = (struct __JRSUIControl *)_CFRuntimeCreateInstance(NULL, sControlTypeID,
        sizeof(struct __JRSUIControl) - sizeof(CFRuntimeBase), NULL);
    if (control == NULL)
        return NULL;
    pthread_mutex_init(&control->lock, NULL);
    control->flipped = flipped;
    control->widget = kJRSUIWidgetBackground;
    control->state = kJRSUIStateActive;
    control->size = kJRSUISizeRegular;
    control->direction = kJRSUIDirectionNone;
    control->orientation = kJRSUIOrientationHorizontal;
    control->alignmentHorizontal = kJRSUIAlignmentHorizontalCenter;
    control->alignmentVertical = kJRSUIAlignmentVerticalCenter;
    control->segmentPosition = kJRSUISegmentOnly;
    control->scrollBarPart = kJRSUIScrollBarPartNone;
    control->values = CFDictionaryCreateMutable(NULL, 0, &kCFTypeDictionaryKeyCallBacks,
                                                &kCFTypeDictionaryValueCallBacks);
    return control;
}

static struct __JRSUIControl *controlOf(JRSUIControlRef control) {
    if (control == NULL || CFGetTypeID(control) != sControlTypeID)
        return NULL;
    return (struct __JRSUIControl *)control;
}

void JRSUIControlRelease(JRSUIControlRef control) {
    if (control != NULL)
        CFRelease(control);
}

#define SETTER(Name, field, Type)                                   \
    void JRSUIControlSet##Name(JRSUIControlRef control, Type value) { \
        struct __JRSUIControl *c = controlOf(control);               \
        if (c == NULL)                                              \
            return;                                                 \
        pthread_mutex_lock(&c->lock);                               \
        c->field = value;                                           \
        pthread_mutex_unlock(&c->lock);                             \
    }

SETTER(Widget, widget, JRSUIWidget)
SETTER(State, state, JRSUIState)
SETTER(Size, size, JRSUISize)
SETTER(Direction, direction, JRSUIDirection)
SETTER(Orientation, orientation, JRSUIOrientation)
SETTER(AlignmentHorizontal, alignmentHorizontal, JRSUIAlignmentHorizontal)
SETTER(AlignmentVertical, alignmentVertical, JRSUIAlignmentVertical)
SETTER(SegmentPosition, segmentPosition, JRSUISegmentPosition)
SETTER(Variant, variant, JRSUIVariant)
SETTER(WindowType, windowType, JRSUIWindowType)
SETTER(ScrollBarPart, scrollBarPart, JRSUIScrollBarPart)
SETTER(ShowArrows, showArrows, Boolean)
SETTER(Animating, animating, Boolean)

/* ---- Keys and values ---- */

static CFMutableDictionaryRef sKeys;
static pthread_mutex_t sKeysLock = PTHREAD_MUTEX_INITIALIZER;

CFTypeRef JRSUIGetKey(JRSUIKeyNumber key) {
    CFTypeRef result;
    CFNumberRef number = CFNumberCreate(NULL, kCFNumberSInt32Type, &key);

    pthread_mutex_lock(&sKeysLock);
    if (sKeys == NULL)
        sKeys = CFDictionaryCreateMutable(NULL, 0, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
    result = CFDictionaryGetValue(sKeys, number);
    if (result == NULL) {
        CFStringRef name;
        switch (key) {
        case kJRSUIKeyValue: name = CFSTR("value"); break;
        case kJRSUIKeyAnimationFrame: name = CFSTR("animationFrame"); break;
        case kJRSUIKeyThumbProportion: name = CFSTR("thumbProportion"); break;
        case kJRSUIKeyThumbStart: name = CFSTR("thumbStart"); break;
        case kJRSUIKeyWindowTitleBarHeight: name = CFSTR("windowTitleBarHeight"); break;
        default: name = NULL; break;
        }
        CFStringRef made = name != NULL ? CFStringCreateCopy(NULL, name)
                                        : CFStringCreateWithFormat(NULL, NULL, CFSTR("JRSUIKey%d"), (int)key);
        CFDictionarySetValue(sKeys, number, made);
        CFRelease(made);
        result = made;      /* kept by the dictionary for the process's life */
    }
    pthread_mutex_unlock(&sKeysLock);
    CFRelease(number);
    return result;
}

void JRSUIControlSetValueByKey(JRSUIControlRef control, CFTypeRef key, CFTypeRef value) {
    struct __JRSUIControl *c = controlOf(control);
    if (c == NULL || key == NULL)
        return;
    pthread_mutex_lock(&c->lock);
    if (value != NULL)
        CFDictionarySetValue(c->values, key, value);
    else
        CFDictionaryRemoveValue(c->values, key);
    pthread_mutex_unlock(&c->lock);
}

/* A number the control keeps under the key's name, or the default. */
static double numberFor(struct __JRSUIControl *c, JRSUIKeyNumber key, double otherwise) {
    double result = otherwise;
    CFTypeRef value = CFDictionaryGetValue(c->values, JRSUIGetKey(key));
    if (value != NULL && CFGetTypeID(value) == CFNumberGetTypeID())
        CFNumberGetValue(value, kCFNumberDoubleType, &result);
    else if (value != NULL && CFGetTypeID(value) == CFBooleanGetTypeID())
        result = CFBooleanGetValue(value) ? 1 : 0;
    return result;
}

/* ---- Scroll bar geometry ---- */

typedef struct {
    CGRect arrowMin, arrowMax, track, thumb;
} ScrollBarParts;

static BOOL isVertical(const struct __JRSUIControl *c, CGRect frame) {
    if (c->orientation == kJRSUIOrientationVertical)
        return YES;
    if (c->orientation == kJRSUIOrientationHorizontal)
        return NO;
    return frame.size.height > frame.size.width;
}

/* The parts along the bar: arrows (as long as the bar is thick) at the
   two ends when shown, the track between, the thumb in it (proportion of
   the track long, at least as long as the bar is thick, at start, 0 to 1,
   of the room it has). In the frame's coordinates, the minimum end first
   along the axis. */
static ScrollBarParts scrollBarParts(const struct __JRSUIControl *c, CGRect frame, double proportion, double start) {
    ScrollBarParts parts;
    BOOL vertical = isVertical(c, frame);
    CGFloat length = vertical ? frame.size.height : frame.size.width;
    CGFloat thickness = vertical ? frame.size.width : frame.size.height;
    CGFloat arrow = c->showArrows ? fmin(thickness, length / 2) : 0;
    CGFloat trackLength = length - 2 * arrow;
    CGFloat thumbLength = fmax(fmin(trackLength * fmin(fmax(proportion, 0), 1), trackLength), fmin(thickness, trackLength));
    CGFloat thumbStart = (trackLength - thumbLength) * fmin(fmax(start, 0), 1);

    if (vertical) {
        parts.arrowMin = CGRectMake(frame.origin.x, frame.origin.y, thickness, arrow);
        parts.arrowMax = CGRectMake(frame.origin.x, CGRectGetMaxY(frame) - arrow, thickness, arrow);
        parts.track = CGRectMake(frame.origin.x, frame.origin.y + arrow, thickness, trackLength);
        parts.thumb = CGRectMake(frame.origin.x, parts.track.origin.y + thumbStart, thickness, thumbLength);
    } else {
        parts.arrowMin = CGRectMake(frame.origin.x, frame.origin.y, arrow, thickness);
        parts.arrowMax = CGRectMake(CGRectGetMaxX(frame) - arrow, frame.origin.y, arrow, thickness);
        parts.track = CGRectMake(frame.origin.x + arrow, frame.origin.y, trackLength, thickness);
        parts.thumb = CGRectMake(parts.track.origin.x + thumbStart, frame.origin.y, thumbLength, thickness);
    }
    return parts;
}

static ScrollBarParts partsOf(struct __JRSUIControl *c, CGRect frame) {
    return scrollBarParts(c, frame, numberFor(c, kJRSUIKeyThumbProportion, 1), numberFor(c, kJRSUIKeyThumbStart, 0));
}

/* ---- Drawing ---- */

static NSGraphicsStyle *style(void) {
    static NSGraphicsStyle *shared;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        shared = [[NSGraphicsStyle alloc] initWithView:nil];
    });
    return shared;
}

static void stubbedWidget(JRSUIWidget widget) {
    static pthread_mutex_t lock = PTHREAD_MUTEX_INITIALIZER;
    static uint64_t told[2];
    BOOL first = NO;
    pthread_mutex_lock(&lock);
    if (widget >= 0 && widget < 128 && !(told[widget / 64] & (1ULL << (widget % 64)))) {
        told[widget / 64] |= 1ULL << (widget % 64);
        first = YES;
    }
    pthread_mutex_unlock(&lock);
    if (first)
        MINKAR_STUB();  /* a JRSUI widget AppKit's style has nothing like */
}

static void fillRect(NSRect r, NSColor *colour) {
    [colour setFill];
    NSRectFill(r);
}

static void triangle(NSRect r, JRSUIDirection direction, BOOL flipped, NSColor *colour) {
    NSBezierPath *path = [NSBezierPath bezierPath];
    CGFloat side = fmin(r.size.width, r.size.height) * 0.6;
    CGFloat cx = NSMidX(r), cy = NSMidY(r), h = side / 2;
    BOOL down = direction == kJRSUIDirectionDown || direction == kJRSUIDirectionSouth;
    BOOL up = direction == kJRSUIDirectionUp || direction == kJRSUIDirectionNorth;
    BOOL left = direction == kJRSUIDirectionLeft || direction == kJRSUIDirectionWest;

    if (flipped) {
        BOOL t = down;
        down = up;
        up = t;
    }
    if (down) {             /* pointing to smaller y */
        [path moveToPoint:NSMakePoint(cx - h, cy + h / 2)];
        [path lineToPoint:NSMakePoint(cx + h, cy + h / 2)];
        [path lineToPoint:NSMakePoint(cx, cy - h / 2)];
    } else if (up) {
        [path moveToPoint:NSMakePoint(cx - h, cy - h / 2)];
        [path lineToPoint:NSMakePoint(cx + h, cy - h / 2)];
        [path lineToPoint:NSMakePoint(cx, cy + h / 2)];
    } else if (left) {
        [path moveToPoint:NSMakePoint(cx + h / 2, cy - h)];
        [path lineToPoint:NSMakePoint(cx + h / 2, cy + h)];
        [path lineToPoint:NSMakePoint(cx - h / 2, cy)];
    } else {                /* right, the default */
        [path moveToPoint:NSMakePoint(cx - h / 2, cy - h)];
        [path lineToPoint:NSMakePoint(cx - h / 2, cy + h)];
        [path lineToPoint:NSMakePoint(cx + h / 2, cy)];
    }
    [path closePath];
    [colour setFill];
    [path fill];
}

static void circle(NSRect r, NSColor *fill, NSColor *stroke) {
    NSBezierPath *path = [NSBezierPath bezierPathWithOvalInRect:NSInsetRect(r, 1, 1)];
    [fill setFill];
    [path fill];
    if (stroke != nil) {
        [stroke setStroke];
        [path stroke];
    }
}

static void pushButton(NSGraphicsStyle *s, NSRect r, BOOL pressed, BOOL defaulted) {
    if (pressed)
        [s drawPushButtonPressedInRect:r];
    else
        [s drawPushButtonNormalInRect:r defaulted:defaulted];
}

static void drawControl(struct __JRSUIControl *c, NSRect r) {
    NSGraphicsStyle *s = style();
    BOOL enabled = c->state != kJRSUIStateDisabled;
    BOOL pressed = c->state == kJRSUIStatePressed;
    BOOL rollover = c->state == kJRSUIStateRollover;
    double value = numberFor(c, kJRSUIKeyValue, 0);
    NSColor *text = enabled ? [NSColor controlTextColor] : [NSColor disabledControlTextColor];

    switch (c->widget) {
    case kJRSUIWidgetBackground:
    case kJRSUIWidgetWindowFrame:
        fillRect(r, [NSColor windowBackgroundColor]);
        if (c->widget == kJRSUIWidgetWindowFrame)
            [s drawBoxWithLineInRect:r];
        return;
    case kJRSUIWidgetButtonBevel:
    case kJRSUIWidgetButtonBevelInset:
    case kJRSUIWidgetButtonBevelRound:
    case kJRSUIWidgetButtonPush:
    case kJRSUIWidgetButtonPushScope:
    case kJRSUIWidgetButtonPushScope2:
    case kJRSUIWidgetButtonPushTextured:
    case kJRSUIWidgetButtonPushInset:
    case kJRSUIWidgetButtonPushInset2:
    case kJRSUIWidgetButtonRound:
    case kJRSUIWidgetButtonRoundInset:
    case kJRSUIWidgetButtonRoundInset2:
    case kJRSUIWidgetButtonSegmented:
    case kJRSUIWidgetButtonSegmentedInset:
    case kJRSUIWidgetButtonSegmentedInset2:
    case kJRSUIWidgetButtonSegmentedSCurve:
    case kJRSUIWidgetButtonSegmentedTextured:
    case kJRSUIWidgetButtonSegmentedToolbar:
    case kJRSUIWidgetToolbarItemWell:
        /* A value of 1 is a default (push) or selected (segment) button. */
        pushButton(s, r, pressed || (value >= 1 && c->widget >= kJRSUIWidgetButtonSegmented), value >= 1);
        return;
    case kJRSUIWidgetButtonRoundHelp:
        pushButton(s, r, pressed, NO);
        [[NSString stringWithUTF8String:"?"] drawInRect:NSInsetRect(r, r.size.width / 3, r.size.height / 5)
                                           withAttributes:@{ NSForegroundColorAttributeName: text }];
        return;
    case kJRSUIWidgetButtonCheckBox:
    case kJRSUIWidgetButtonRadio: {
        BOOL box = c->widget == kJRSUIWidgetButtonCheckBox;
        BOOL on = value >= 1 && value < 2, mixed = box && value >= 2;
        _NSGraphicsStyleRegisterButtonImages();
        NSImage *image = [NSImage imageNamed:box ? (on || mixed ? @"NSHighlightedSwitch" : @"NSSwitch")
                                                 : (on ? @"NSHighlightedRadioButton" : @"NSRadioButton")];
        if (image != nil)
            [s drawButtonImage:image inRect:r enabled:enabled mixed:mixed];
        return;
    }
    case kJRSUIWidgetButtonComboBox:
    case kJRSUIWidgetButtonComboBoxInset:
        [s drawComboBoxButtonInRect:r enabled:enabled bordered:YES pressed:pressed];
        return;
    case kJRSUIWidgetButtonPopDown:
    case kJRSUIWidgetButtonPopDownInset:
    case kJRSUIWidgetButtonPopDownSquare:
    case kJRSUIWidgetButtonPopUp:
    case kJRSUIWidgetButtonPopUpInset:
    case kJRSUIWidgetButtonPopUpSquare:
        pushButton(s, r, pressed, NO);
        [s drawPopUpButtonArrowInFace:r pullsDown:c->widget <= kJRSUIWidgetButtonPopDownSquare enabled:enabled];
        return;
    case kJRSUIWidgetButtonDisclosure:
    case kJRSUIWidgetDisclosureTriangle:
        triangle(r, value >= 1 ? kJRSUIDirectionDown : (c->direction != kJRSUIDirectionNone ? c->direction : kJRSUIDirectionRight),
                 c->flipped, pressed ? [NSColor controlShadowColor] : text);
        return;
    case kJRSUIWidgetButtonListHeader:
        [s drawTableViewHeaderInRect:r highlighted:pressed || value >= 1];
        return;
    case kJRSUIWidgetButtonLittleArrows: {
        NSRect top, bottom;
        NSDivideRect(r, &top, &bottom, r.size.height / 2, NSMaxYEdge);
        BOOL upPressed = pressed && c->direction == kJRSUIDirectionUp;
        BOOL downPressed = pressed && c->direction == kJRSUIDirectionDown;
        [s drawStepperButtonInRect:c->flipped ? bottom : top clipRect:r enabled:enabled highlighted:upPressed upNotDown:YES];
        [s drawStepperButtonInRect:c->flipped ? top : bottom clipRect:r enabled:enabled highlighted:downPressed upNotDown:NO];
        return;
    }
    case kJRSUIWidgetButtonSearchFieldCancel:
        circle(r, pressed ? [NSColor controlShadowColor] : [NSColor disabledControlTextColor], nil);
        return;
    case kJRSUIWidgetButtonSearchFieldFind: {
        NSRect lens = NSMakeRect(r.origin.x + r.size.width * 0.15, r.origin.y + r.size.height * 0.3,
                                 r.size.width * 0.5, r.size.height * 0.5);
        if (c->flipped)
            lens.origin.y = r.origin.y + r.size.height * 0.2;
        [text setStroke];
        [[NSBezierPath bezierPathWithOvalInRect:lens] stroke];
        return;
    }
    case kJRSUIWidgetFocus:
        [[[NSColor keyboardFocusIndicatorColor] colorWithAlphaComponent:0.6] setStroke];
        [NSBezierPath setDefaultLineWidth:3];
        [NSBezierPath strokeRect:NSInsetRect(r, 1.5, 1.5)];
        [NSBezierPath setDefaultLineWidth:1];
        return;
    case kJRSUIWidgetFrameGroupBox:
    case kJRSUIWidgetFrameGroupBoxSecondary:
        [s drawBoxWithGrooveInRect:r clipRect:r];
        return;
    case kJRSUIWidgetFrameListBox:
    case kJRSUIWidgetFramePlacard:
    case kJRSUIWidgetFrameWell:
        [s drawBoxWithBezelInRect:r clipRect:r];
        return;
    case kJRSUIWidgetFrameTextField:
    case kJRSUIWidgetFrameTextFieldRound:
        [s drawTextFieldBorderInRect:r bezeledNotLine:YES];
        return;
    case kJRSUIWidgetGrowBox:
    case kJRSUIWidgetGrowBoxTextured:
        [[NSColor controlShadowColor] setStroke];
        for (int i = 1; i <= 3; i++) {
            CGFloat d = r.size.width * i / 4;
            CGFloat y0 = c->flipped ? NSMaxY(r) : r.origin.y, dy = c->flipped ? -d : d;
            [NSBezierPath strokeLineFromPoint:NSMakePoint(NSMaxX(r) - d, y0) toPoint:NSMakePoint(NSMaxX(r), y0 + dy)];
        }
        return;
    case kJRSUIWidgetGradient:
        switch (c->variant) {
        case kJRSUIVariantListBackgroundOdd: {
            NSArray *colours = [NSColor controlAlternatingRowBackgroundColors];
            fillRect(r, [colours count] > 1 ? colours[1] : [NSColor controlBackgroundColor]);
            return;
        }
        case kJRSUIVariantSidebarSelection:
        case kJRSUIVariantSidebarFocusedSelection:
            fillRect(r, c->variant == kJRSUIVariantSidebarFocusedSelection ? [NSColor alternateSelectedControlColor]
                                                                          : [NSColor controlShadowColor]);
            return;
        case kJRSUIVariantSidebar:
            fillRect(r, [NSColor windowBackgroundColor]);
            return;
        default:
            fillRect(r, [NSColor controlBackgroundColor]);
            return;
        }
    case kJRSUIWidgetMenu:
        [s drawMenuWindowBackgroundInRect:r];
        return;
    case kJRSUIWidgetMenuItem:
    case kJRSUIWidgetMenuTitle:
        if (pressed || rollover || value >= 1)
            [s drawMenuSelectionInRect:r enabled:enabled];
        else if (c->widget == kJRSUIWidgetMenuItem)
            [s drawMenuWindowBackgroundInRect:r];
        if (c->variant == kJRSUIVariantMenuHierarchical)
            [s drawMenuBranchArrowInRect:NSMakeRect(NSMaxX(r) - r.size.height, r.origin.y, r.size.height, r.size.height)
                                 enabled:enabled selected:pressed || rollover];
        return;
    case kJRSUIWidgetMenuBar:
        [s drawMenuBarBackgroundInRect:r];
        return;
    case kJRSUIWidgetProgressBar:
    case kJRSUIWidgetProgressRelevance:
        [s drawProgressIndicatorDeterminate:r clipRect:r bezeled:c->widget == kJRSUIWidgetProgressBar
                                      value:fmin(fmax(value, 0), 1) * 100];
        return;
    case kJRSUIWidgetProgressIndeterminateBar:
        [s drawProgressIndicatorIndeterminate:r clipRect:r bezeled:YES animation:numberFor(c, kJRSUIKeyAnimationFrame, 0)];
        return;
    case kJRSUIWidgetProgressSpinner: {
        /* Twelve spokes, the brightest moving with the animation's frame. */
        int frame = (int)numberFor(c, kJRSUIKeyAnimationFrame, 0);
        CGFloat radius = fmin(r.size.width, r.size.height) / 2;
        NSPoint centre = NSMakePoint(NSMidX(r), NSMidY(r));
        NSBezierPath *spoke = [NSBezierPath bezierPath];
        [spoke setLineWidth:fmax(radius / 6, 1)];
        [spoke setLineCapStyle:NSRoundLineCapStyle];
        for (int i = 0; i < 12; i++) {
            double angle = M_PI / 2 - i * M_PI / 6;
            double fade = ((i - frame) % 12 + 12) % 12 / 12.0;
            [spoke removeAllPoints];
            [spoke moveToPoint:NSMakePoint(centre.x + cos(angle) * radius * 0.5, centre.y + sin(angle) * radius * 0.5)];
            [spoke lineToPoint:NSMakePoint(centre.x + cos(angle) * radius * 0.95, centre.y + sin(angle) * radius * 0.95)];
            [[text colorWithAlphaComponent:1.0 - 0.8 * fade] setStroke];
            [spoke stroke];
        }
        return;
    }
    case kJRSUIWidgetScrollBar: {
        BOOL vertical = isVertical(c, r);
        ScrollBarParts parts = partsOf(c, r);
        BOOL minIsUp = vertical && c->flipped;
        [s drawScrollerTrackInRect:parts.track vertical:vertical];
        if (c->showArrows) {
            [s drawScrollerButtonInRect:parts.arrowMin enabled:enabled
                                pressed:pressed && c->scrollBarPart == kJRSUIScrollBarPartArrowMin
                               vertical:vertical upOrLeft:!vertical || minIsUp];
            [s drawScrollerButtonInRect:parts.arrowMax enabled:enabled
                                pressed:pressed && c->scrollBarPart == kJRSUIScrollBarPartArrowMax
                               vertical:vertical upOrLeft:vertical && !minIsUp];
        }
        if (enabled && numberFor(c, kJRSUIKeyThumbProportion, 1) < 1)
            [s drawScrollerKnobInRect:parts.thumb vertical:vertical
                            highlight:pressed && c->scrollBarPart == kJRSUIScrollBarPartThumb];
        return;
    }
    case kJRSUIWidgetSlider:
        [s drawSliderTrackInRect:r vertical:isVertical(c, r) hasTickMarks:NO];
        return;
    case kJRSUIWidgetSliderThumb:
        [s drawSliderKnobInRect:r vertical:c->orientation == kJRSUIOrientationVertical highlighted:pressed
                   hasTickMarks:NO tickMarkPosition:NSTickMarkBelow];
        return;
    case kJRSUIWidgetTab:
        [s drawTabInRect:r clipRect:r color:[NSColor controlColor] selected:value >= 1 || pressed];
        return;
    case kJRSUIWidgetTitleBarCloseBox:
    case kJRSUIWidgetTitleBarCollapseBox:
    case kJRSUIWidgetTitleBarZoomBox:
    case kJRSUIWidgetTitleBarToolbarButton: {
        NSColor *fill = !enabled || c->state == kJRSUIStateInactive ? [NSColor controlShadowColor]
                        : c->widget == kJRSUIWidgetTitleBarCloseBox ? [NSColor controlAccentColor]
                                                                     : [NSColor controlColor];
        circle(r, pressed ? [fill shadowWithLevel:0.3] : fill, [NSColor controlShadowColor]);
        return;
    }
    case kJRSUIWidgetDividerGrabber:
        circle(NSInsetRect(r, r.size.width / 2 - 2, r.size.height / 2 - 2), [NSColor controlShadowColor], nil);
        return;
    case kJRSUIWidgetDividerSeparatorBar:
    case kJRSUIWidgetDividerSplitter:
        fillRect(r, [NSColor gridColor]);
        return;
    default:
        stubbedWidget(c->widget);
        return;
    }
}

void JRSUIControlDraw(JRSUIRendererRef renderer, JRSUIControlRef control, CGContextRef context, CGRect bounds) {
    struct __JRSUIControl *c = controlOf(control);
    (void)renderer;
    if (c == NULL || context == NULL || CGRectIsEmpty(bounds))
        return;
    @autoreleasepool {
        pthread_mutex_lock(&c->lock);
        NSGraphicsContext *saved = [NSGraphicsContext currentContext];
        NSGraphicsContext *graphics = [NSGraphicsContext graphicsContextWithCGContext:context flipped:c->flipped];
        CGContextSaveGState(context);
        [NSGraphicsContext setCurrentContext:graphics];
        drawControl(c, NSRectFromCGRect(bounds));
        [NSGraphicsContext setCurrentContext:saved];
        CGContextRestoreGState(context);
        pthread_mutex_unlock(&c->lock);
    }
}

/* ---- Hit testing and scrolling ---- */

CFIndex JRSUIControlGetHitPart(JRSUIRendererRef renderer, JRSUIControlRef control, CGRect bounds, CGPoint point) {
    struct __JRSUIControl *c = controlOf(control);
    CFIndex part = kJRSUIHitNone;
    (void)renderer;
    if (c == NULL)
        return kJRSUIHitUnknown;
    if (!CGRectContainsPoint(bounds, point))
        return kJRSUIHitNone;
    pthread_mutex_lock(&c->lock);
    if (c->widget != kJRSUIWidgetScrollBar)
        part = kJRSUIHit;
    else {
        ScrollBarParts parts = partsOf(c, bounds);
        BOOL vertical = isVertical(c, bounds);
        CGFloat along = vertical ? point.y : point.x;
        CGFloat thumbMin = vertical ? CGRectGetMinY(parts.thumb) : CGRectGetMinX(parts.thumb);
        if (c->showArrows && CGRectContainsPoint(parts.arrowMin, point))
            part = kJRSUIHitScrollBarArrowMin;
        else if (c->showArrows && CGRectContainsPoint(parts.arrowMax, point))
            part = kJRSUIHitScrollBarArrowMax;
        else if (CGRectContainsPoint(parts.thumb, point))
            part = kJRSUIHitScrollBarThumb;
        else
            part = along < thumbMin ? kJRSUIHitScrollBarTrackMin : kJRSUIHitScrollBarTrackMax;
    }
    pthread_mutex_unlock(&c->lock);
    return part;
}

Boolean JRSUIControlShouldScrollToClick(void) {
    Boolean valid = false;
    Boolean toSpot = CFPreferencesGetAppBooleanValue(CFSTR("AppleScrollerPagingBehavior"), kCFPreferencesAnyApplication, &valid);
    return valid && toSpot;
}

CGRect JRSUIControlGetScrollBarPartBounds(JRSUIControlRef control, CGRect frame, JRSUIScrollBarPart part) {
    struct __JRSUIControl *c = controlOf(control);
    CGRect result = CGRectZero;
    if (c == NULL)
        return CGRectZero;
    pthread_mutex_lock(&c->lock);
    ScrollBarParts parts = partsOf(c, frame);
    BOOL vertical = isVertical(c, frame);
    switch (part) {
    case kJRSUIScrollBarPartThumb: result = parts.thumb; break;
    case kJRSUIScrollBarPartArrowMin: result = c->showArrows ? parts.arrowMin : CGRectZero; break;
    case kJRSUIScrollBarPartArrowMax: result = c->showArrows ? parts.arrowMax : CGRectZero; break;
    case kJRSUIScrollBarPartTrackMin:
        result = vertical ? CGRectMake(parts.track.origin.x, parts.track.origin.y, parts.track.size.width,
                                       CGRectGetMinY(parts.thumb) - parts.track.origin.y)
                          : CGRectMake(parts.track.origin.x, parts.track.origin.y,
                                       CGRectGetMinX(parts.thumb) - parts.track.origin.x, parts.track.size.height);
        break;
    case kJRSUIScrollBarPartTrackMax:
        result = vertical ? CGRectMake(parts.track.origin.x, CGRectGetMaxY(parts.thumb), parts.track.size.width,
                                       CGRectGetMaxY(parts.track) - CGRectGetMaxY(parts.thumb))
                          : CGRectMake(CGRectGetMaxX(parts.thumb), parts.track.origin.y,
                                       CGRectGetMaxX(parts.track) - CGRectGetMaxX(parts.thumb), parts.track.size.height);
        break;
    default:
        /* The bar has no arrows inside its track: those are empty. */
        result = CGRectZero;
        break;
    }
    pthread_mutex_unlock(&c->lock);
    return result;
}

double JRSUIControlGetScrollBarOffsetFor(JRSUIControlRef control, CGRect frame, int offset, int visibleAmount, int extent) {
    struct __JRSUIControl *c = controlOf(control);
    if (c == NULL || extent <= 0)
        return 0;
    pthread_mutex_lock(&c->lock);
    double proportion = fmin(fmax((double)visibleAmount / extent, 0), 1);
    ScrollBarParts parts = scrollBarParts(c, frame, proportion, 0);
    BOOL vertical = isVertical(c, frame);
    pthread_mutex_unlock(&c->lock);
    double room = vertical ? parts.track.size.height - parts.thumb.size.height
                           : parts.track.size.width - parts.thumb.size.width;
    if (room <= 0)
        return 0;
    /* The thumb dragged over all its room moves the value over all of
       the range not visible. */
    return offset * (double)(extent - visibleAmount) / room;
}
