#import "Pulse.h"

@interface MoodPad : Canvas
@property NSPoint point;
- (void)movePoint:(NSEvent *)event;
@end

@implementation MoodPad
- (BOOL)acceptsFirstResponder { return YES; }
- (BOOL)compact { return NSWidth(self.bounds) < 260; }
- (NSRect)field { return self.compact ? NSInsetRect(self.bounds, 18, 30) : NSInsetRect(self.bounds, 27, 38); }
- (void)drawRect:(NSRect)dirty {
    NSRect area = self.field;
    NSGradient *green = [[NSGradient alloc] initWithColors:@[Color(0x144733), Color(0x13533c), Color(0x155346)]];
    [green drawInRect:self.bounds angle:19];
    NSPoint pos = NSMakePoint(area.origin.x + area.size.width*self.point.x, area.origin.y + area.size.height*self.point.y);
    NSGradient *glow = [[NSGradient alloc] initWithStartingColor:[Color(0x89ffb2) colorWithAlphaComponent:.52]
        endingColor:[Color(0x5de98f) colorWithAlphaComponent:0]];
    [glow drawFromCenter:pos radius:0 toCenter:pos radius:112 options:0];
    [[Color(0xceffde) colorWithAlphaComponent:.38] setFill];
    for (CGFloat x = NSMinX(area); x <= NSMaxX(area); x += 11)
        for (CGFloat y = NSMinY(area); y <= NSMaxY(area); y += 11)
            [[NSBezierPath bezierPathWithOvalInRect:NSMakeRect(x-1,y-1,2,2)] fill];
    [Color(0xc0eacd) setStroke];
    NSArray *titles = @[@"Энергичное", @"Весёлое", @"Грустное", @"Спокойное"];
    NSDictionary *attrs = @{NSFontAttributeName:[NSFont systemFontOfSize:self.compact ? 11 : 13 weight:NSFontWeightSemibold],
        NSForegroundColorAttributeName:Color(0xc0eacd)};
    for (int i = 0; i < 4; i++) {
        CGFloat x = i%2 ? NSWidth(self.bounds)-11-[titles[i] sizeWithAttributes:attrs].width : 11;
        [titles[i] drawAtPoint:NSMakePoint(x,i<2 ? 11 : NSHeight(self.bounds)-27) withAttributes:attrs];
    }
    [Color(0x97ffbb) setFill];
    [[NSBezierPath bezierPathWithOvalInRect:NSMakeRect(pos.x-13,pos.y-13,26,26)] fill];
    [Color(0x0e452d) setFill];
    [[NSBezierPath bezierPathWithOvalInRect:NSMakeRect(pos.x-4,pos.y-4,8,8)] fill];
    if (self.window.firstResponder == self) {
        [Color(0x97ffbb) setStroke];
        [[NSBezierPath bezierPathWithRoundedRect:NSInsetRect(self.bounds,2,2) xRadius:15 yRadius:15] stroke];
    }
}
- (void)movePoint:(NSEvent *)event {
    NSPoint pos = [self convertPoint:event.locationInWindow fromView:nil];
    NSRect area = self.field;
    self.point = NSMakePoint(fmin(1,fmax(0,(pos.x-NSMinX(area))/NSWidth(area))),
        fmin(1,fmax(0,(pos.y-NSMinY(area))/NSHeight(area))));
    self.needsDisplay = YES;
}
- (void)commit {
    [app emit:@"flowMood" index:lround(1000*self.point.x)*1001 + lround(1000*self.point.y)];
}
- (void)mouseDown:(NSEvent *)event { [self.window makeFirstResponder:self]; [self movePoint:event]; }
- (void)mouseDragged:(NSEvent *)event { [self movePoint:event]; }
- (void)mouseUp:(NSEvent *)event { [self movePoint:event]; [self commit]; }
- (void)keyDown:(NSEvent *)event {
    CGFloat x = self.point.x, y = self.point.y;
    switch (event.keyCode) {
        case 123: x -= .05; break;
        case 124: x += .05; break;
        case 125: y += .05; break;
        case 126: y -= .05; break;
        default: [super keyDown:event]; return;
    }
    self.point = NSMakePoint(fmin(1,fmax(0,x)),fmin(1,fmax(0,y)));
    self.needsDisplay = YES;
    [self commit];
}
@end

static double Options(NSView *body, NSArray *options, BOOL language, CGFloat y, CGFloat width) {
    CGFloat inset = (NSWidth(body.bounds) - width) / 2;
    Label(body, NSMakeRect(inset,y,width,24), language ? @"Язык" : @"Жанры", 17, @"title");
    CGFloat x = inset;
    y += 32;
    for (NSUInteger i = 0; i < options.count; i++) {
        NSDictionary *option = options[i];
        if ([option[@"language"] boolValue] != language) continue;
        NSString *title = option[@"name"];
        CGFloat size = ceil([title sizeWithAttributes:@{NSFontAttributeName:[NSFont systemFontOfSize:15 weight:NSFontWeightSemibold]}].width) + 35;
        size = MIN(size,width);
        if (x + size > width + inset) { x = inset; y += 42; }
        BOOL selected = [option[@"selected"] boolValue];
        NSButton *chip = Button(body, NSMakeRect(x,y,size,34), @"", title, @"flowChoice", i,
            selected ? @"primary" : @"account");
        chip.accessibilityValue = selected ? @"Выбрано" : @"Не выбрано";
        x += size + 8;
    }
    return y + 55;
}

static MoodPad *Pad(NSView *body, NSRect bounds, NSDictionary *state) {
    MoodPad *pad = [[MoodPad alloc] initWithFrame:bounds];
    pad.point = state ? NSMakePoint([state[@"x"] doubleValue], [state[@"y"] doubleValue]) : NSMakePoint(.5,.5);
    pad.wantsLayer = YES;
    pad.layer.cornerRadius = 18;
    pad.layer.masksToBounds = YES;
    pad.accessibilityElement = YES;
    pad.accessibilityLabel = @"Настроение потока. Нажми или перемести точку стрелками";
    [body addSubview:pad];
    return pad;
}

static void Popularity(NSView *body, NSRect frame, NSDictionary *state) {
    NSSlider *slider = [NSSlider sliderWithValue:state ? [state[@"popularity"] doubleValue] : .5
        minValue:0 maxValue:1 target:app action:@selector(flowSliderChanged:)];
    slider.frame = frame;
    slider.enabled = !state || [state[@"slider"] boolValue];
    slider.continuous = NO;
    NSInteger steps = state ? [state[@"steps"] integerValue] : 3;
    if (steps > 1) {
        slider.numberOfTickMarks = steps;
        slider.allowsTickMarkValuesOnly = YES;
    }
    slider.trackFillColor = Color(0x8bf6ad);
    slider.accessibilityLabel = @"Популярность";
    [body addSubview:slider];
}

void pulse_quick_flow(double x, double y, double size) {
    @autoreleasepool {
        Canvas *tile = Panel(app.document,NSMakeRect(x,y,size,size),0x15382c);
        tile.layer.cornerRadius = 21;
        tile.layer.masksToBounds = YES;
        Pad(tile,NSMakeRect(0,0,size,size-66),app.flowSettings);
        Label(tile,NSMakeRect(12,size-56,134,18),@"Популярность",12,@"title");
        Popularity(tile,NSMakeRect(12,size-34,size-61,23),app.flowSettings);
        Button(tile,NSMakeRect(size-42,size-50,34,34),@"slider.horizontal.3",@"Жанры и язык",@"flowOpen",0,@"icon");
    }
}

@interface FlowPanel : NSPanel
@end
@implementation FlowPanel
- (void)cancelOperation:(id)sender { [app emit:@"flowClose" index:0]; }
@end

@implementation Pulse (Flow)
- (void)closeFlow {
    if (self.flowPanel) [self.window endSheet:self.flowPanel];
    self.flowPanel = nil;
    self.pendingFlow = NO;
    self.flowError = nil;
    [self.flowEdits removeAllObjects];
}

- (void)flowAction:(NSString *)command index:(NSUInteger)index {
    if ([command isEqual:@"flowClose"]) {
        if ([self.flowSettings[@"modal"] boolValue]) {
            [self send:@"flowCancel" to:self.catalogue key:nil value:0];
            self.flowSettings = nil;
        }
        [self closeFlow];
        return;
    }
    if ([command isEqual:@"flowOpen"]) {
        if (!self.flowPanel) {
            CGFloat gap = NSWidth(self.root.bounds) < 510 ? 16 : 60;
            NSRect frame = NSMakeRect(0,0,MIN(760,NSWidth(self.root.bounds)-gap),MIN(700,NSHeight(self.root.bounds)-75));
            self.flowPanel = [[FlowPanel alloc] initWithContentRect:frame styleMask:NSWindowStyleMaskTitled
                backing:NSBackingStoreBuffered defer:NO];
            self.flowPanel.title = @"Мой поток";
            self.flowPanel.releasedWhenClosed = NO;
            Canvas *container = Panel(nil,frame,0x0b1410);
            NSRect viewport = NSMakeRect(0,0,NSWidth(frame),NSHeight(frame)-76);
            NSScrollView *scroll = [[NSScrollView alloc] initWithFrame:viewport];
            scroll.hasVerticalScroller = YES;
            scroll.scrollerStyle = NSScrollerStyleOverlay;
            scroll.backgroundColor = Color(0x0b1410);
            scroll.documentView = Panel(nil,viewport,0x0b1410);
            [container addSubview:scroll];
            Panel(container,NSMakeRect(0,NSHeight(viewport),NSWidth(frame),76),0x12251c);
            self.flowPanel.contentView = container;
            [self.window beginSheet:self.flowPanel completionHandler:nil];
        }
        self.flowError = nil;
        [self renderFlow];
        if (self.flowSettings) return;
    }
    if (!self.flowSettings) {
        if (!self.flowEdits) self.flowEdits = [NSMutableArray new];
        if ([command isEqual:@"flowMood"] || [command isEqual:@"flowPopularity"])
            [self.flowEdits addObject:@[command,@(index)]];
        if (self.pendingFlow && ![command isEqual:@"flowLoad"]) return;
        self.pendingFlow = YES;
        if (self.loading) return;
        [self send:@"settings" to:self.catalogue key:nil value:0];
        return;
    }
    NSString *key = nil;
    if ([command isEqual:@"flowChoice"]) {
        NSArray *options = self.flowSettings[@"options"];
        if (index >= options.count) return;
        key = options[index][@"name"];
    }
    [self send:command to:self.catalogue key:key value:index];
}

- (void)renderFlow {
    if (!self.flowPanel) return;
    NSScrollView *scroll = self.flowPanel.contentView.subviews.firstObject;
    NSView *footer = self.flowPanel.contentView.subviews.lastObject;
    footer.subviews = @[];
    NSView *body = scroll.documentView;
    body.subviews = @[];
    BOOL narrow = NSWidth(scroll.bounds) < 490;
    CGFloat inset = narrow ? 14 : 32;
    CGFloat width = NSWidth(scroll.bounds) - 2*inset;
    NSDictionary *state = self.flowSettings;
    Label(body, NSMakeRect(inset,18,width-50,38), @"Настроить поток", narrow ? 21 : 27, @"bold");
    Button(body,NSMakeRect(inset+width-36,17,36,36),@"xmark",@"Закрыть",@"flowClose",0,@"icon");
    Paragraph(body,NSMakeRect(inset,55,width,42),self.flowError ?: @"Выбери настроение, популярность и стиль музыки",14);
    if (!state) {
        if (self.flowError) Button(body,NSMakeRect(inset,110,180,40),@"arrow.clockwise",@"Повторить",@"flowOpen",0,@"account");
        else Label(body,NSMakeRect(inset,110,width,24),@"Загружаем настройки…",16,@"title");
        return;
    }
    if ([state[@"pad"] boolValue]) Pad(body, NSMakeRect(inset,98,width,166),state);
    else Label(body, NSMakeRect(inset,146,width,22), @"Поле настроения сейчас недоступно", 15, @"muted");
    Label(body, NSMakeRect(inset,283,width,22), @"Популярность", 17, @"title");
    Popularity(body, NSMakeRect(inset,310,width,24),state);
    CGFloat y = 352;
    if ([state[@"expand"] boolValue]) {
        Button(body, NSMakeRect(inset,y,width,45), @"music.note.list", @"Выбрать жанры и язык", @"flowExpand", 0, @"account");
        y += 65;
    } else {
        y = Options(body,state[@"options"], NO, y, width);
        y = Options(body,state[@"options"], YES, y, width);
    }
    BOOL modal = [state[@"modal"] boolValue];
    CGFloat reset = narrow ? 44 : 165;
    Button(footer, NSMakeRect(inset,16,reset,44), @"arrow.counterclockwise", @"Сбросить", @"flowReset", 0, narrow ? @"icon" : @"account");
    Button(footer, NSMakeRect(inset+reset+11,16,width-reset-11,44), modal ? @"checkmark" : @"play.fill", modal ? @"Применить" : @"Запустить поток",
        modal ? @"flowApply" : @"flow", 0, @"primary").enabled = !self.flowError;
    body.frame = NSMakeRect(0,0,NSWidth(scroll.bounds),MAX(y,NSHeight(scroll.bounds)));
}
@end
