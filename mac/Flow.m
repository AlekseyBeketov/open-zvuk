#import "Pulse.h"

@interface MoodPad : Canvas
@property NSPoint point;
- (void)movePoint:(NSEvent *)event;
@end

@implementation MoodPad
- (BOOL)acceptsFirstResponder { return YES; }
- (NSRect)field { return NSInsetRect(self.bounds, 27, 38); }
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
    NSDictionary *attrs = @{NSFontAttributeName:[NSFont systemFontOfSize:13 weight:NSFontWeightSemibold],
        NSForegroundColorAttributeName:Color(0xc0eacd)};
    for (int i = 0; i < 4; i++) {
        CGFloat x = i%2 ? NSWidth(self.bounds)-18-[titles[i] sizeWithAttributes:attrs].width : 18;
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

static double Options(NSArray *options, BOOL language, CGFloat y, CGFloat width) {
    Label(app.document, NSMakeRect(32,y,width,24), language ? @"Язык" : @"Жанры", 17, @"title");
    CGFloat x = 32;
    y += 32;
    for (NSUInteger i = 0; i < options.count; i++) {
        NSDictionary *option = options[i];
        if ([option[@"language"] boolValue] != language) continue;
        NSString *title = option[@"name"];
        CGFloat size = ceil([title sizeWithAttributes:@{NSFontAttributeName:[NSFont systemFontOfSize:15 weight:NSFontWeightSemibold]}].width) + 35;
        if (x + size > width + 32) { x = 32; y += 42; }
        BOOL selected = [option[@"selected"] boolValue];
        NSButton *chip = Button(app.document, NSMakeRect(x,y,size,34), @"", title, @"flowChoice", i,
            selected ? @"primary" : @"account");
        chip.accessibilityValue = selected ? @"Выбрано" : @"Не выбрано";
        x += size + 8;
    }
    return y + 55;
}

double pulse_mixer(double width) {
    @autoreleasepool {
        NSDictionary *state = app.flowSettings;
        Label(app.document, NSMakeRect(32,14,width,42), @"Эквалайзер", 31, @"bold");
        Label(app.document, NSMakeRect(32,58,width,24), @"Мой поток   ·   Выбери настроение и музыку для рекомендаций", 15, @"muted");
        if (!state) {
            if (!app.errorText) {
                BOOL login = !app.loading && !app.signedIn;
                NSString *message = login ? @"Войди в Звук, чтобы настроить поток" :
                    app.pendingFlow && !app.loading ? @"Настройки пока недоступны на главной Звука" : @"Открываем настройки потока…";
                Label(app.document, NSMakeRect(32,116,width,28), message, 16, @"title");
                if (login) Button(app.document, NSMakeRect(32,160,130,38), @"person", @"Войти", @"login", 0, @"primary");
            }
            return 215;
        }
        MoodPad *pad = [[MoodPad alloc] initWithFrame:NSMakeRect(32,98,width,166)];
        pad.point = NSMakePoint([state[@"x"] doubleValue], [state[@"y"] doubleValue]);
        pad.wantsLayer = YES;
        pad.layer.cornerRadius = 18;
        pad.layer.masksToBounds = YES;
        pad.accessibilityElement = YES;
        pad.accessibilityLabel = @"Настроение потока. Нажми или перемести точку стрелками";
        if ([state[@"pad"] boolValue]) [app.document addSubview:pad];
        else Label(app.document, NSMakeRect(32,146,width,22), @"Поле настроения сейчас недоступно", 15, @"muted");
        Label(app.document, NSMakeRect(32,283,width,22), @"Популярность", 17, @"title");
        NSSlider *slider = [NSSlider sliderWithValue:[state[@"popularity"] doubleValue] minValue:0 maxValue:1
            target:app action:@selector(flowSliderChanged:)];
        slider.frame = NSMakeRect(32,310,width,24);
        slider.enabled = [state[@"slider"] boolValue];
        slider.continuous = NO;
        if ([state[@"steps"] integerValue] > 1) {
            slider.numberOfTickMarks = [state[@"steps"] integerValue];
            slider.allowsTickMarkValuesOnly = YES;
        }
        slider.trackFillColor = Color(0x8bf6ad);
        slider.accessibilityLabel = @"Популярность";
        [app.document addSubview:slider];
        CGFloat y = 352;
        if ([state[@"expand"] boolValue]) {
            Button(app.document, NSMakeRect(32,y,width,45), @"music.note.list", @"Выбрать жанры и язык", @"flowExpand", 0, @"account");
            y += 65;
        } else {
            y = Options(state[@"options"], NO, y, width);
            y = Options(state[@"options"], YES, y, width);
        }
        BOOL modal = [state[@"modal"] boolValue];
        Button(app.document, NSMakeRect(32,y+4,165,44), @"arrow.counterclockwise", @"Сбросить", @"flowReset", 0, @"account");
        NSButton *start = Button(app.document, NSMakeRect(208,y+4,width-176,44), modal ? @"checkmark" : @"play.fill", modal ? @"Применить" : @"Запустить поток",
            modal ? @"flowApply" : @"flow", 0, @"primary");
        start.enabled = !app.errorText;
        return y + 73;
    }
}
