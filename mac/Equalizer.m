#import "Pulse.h"

static NSArray *Presets(void) {
    return @[
        @[@"Ровно", @[@0,@0,@0,@0,@0,@0]],
        @[@"Бас", @[@6,@4,@1,@0,@0,@1]],
        @[@"Рок", @[@4,@2,@-2,@1,@3,@3]],
        @[@"Поп", @[@1,@2,@-1,@3,@2,@1]],
        @[@"Джаз", @[@3,@1,@0,@2,@1,@3]],
        @[@"Классика", @[@2,@0,@-1,@0,@2,@3]],
        @[@"Электроника", @[@5,@3,@-2,@0,@3,@4]],
        @[@"Вокал", @[@-3,@-1,@1,@4,@3,@0]]
    ];
}

static NSString *Level(double gain) {
    return [NSString stringWithFormat:gain == 0 ? @"%.0f дБ" : @"%+.0f дБ", gain];
}

@implementation Pulse (Equalizer)
- (void)loadEqualizer {
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    NSArray *values = [defaults arrayForKey:@"eqBands"];
    BOOL valid = values.count == 6;
    for (id n in values)
        if (![n isKindOfClass:NSNumber.class] || !isfinite([n doubleValue]) || fabs([n doubleValue]) > 12) valid = NO;
    self.gains = valid ? values : Presets()[0][1];
    self.eqEnabled = [defaults boolForKey:@"eqEnabled"];
}

- (void)updateEQStatus {
    self.eqLabel.stringValue = !self.eqEnabled ? @"Выключен" :
        !self.audio ? @"Включится при воспроизведении" :
        self.eqActive == 1 ? @"Обрабатывает звук в Пульсе" :
        self.eqActive < 0 ? @"Для этой записи доступен только исходный звук" : @"Подключаем…";
}

- (void)applyEqualizer {
    [self updateEQStatus];
    if (!self.audio || self.audio == self.challengeView) return;
    WKWebView *view = self.audio;
    NSUInteger request = ++self.eqRevision;
    [view callAsyncJavaScript:@"return await globalThis.pulseEQ?.({enabled,gains})"
        arguments:@{@"enabled":@(self.eqEnabled), @"gains":self.gains} inFrame:nil inContentWorld:self.world
        completionHandler:^(id ok, NSError *error) {
            if (request != self.eqRevision || view != self.audio) return;
            self.eqActive = !error && [ok isEqual:@YES] ? 1 : -1;
            [self updateEQStatus];
        }];
}

- (void)storeEqualizer {
    [NSUserDefaults.standardUserDefaults setObject:self.gains forKey:@"eqBands"];
    [NSUserDefaults.standardUserDefaults setBool:self.eqEnabled forKey:@"eqEnabled"];
    [self applyEqualizer];
}

- (void)eqSwitchChanged:(NSSwitch *)sender {
    self.eqEnabled = sender.state == NSControlStateValueOn;
    [self storeEqualizer];
}
- (void)eqPreset:(NSButton *)sender {
    self.gains = Presets()[sender.tag][1];
    self.eqEnabled = YES;
    [self storeEqualizer];
    [self emit:@"draw" index:0];
}
- (void)eqBandChanged:(NSSlider *)sender {
    NSInteger db = lround(sender.doubleValue);
    if (db == [self.gains[sender.tag] integerValue] && self.eqEnabled) return;
    NSMutableArray *values = self.gains.mutableCopy;
    values[sender.tag] = @(db);
    self.gains = values;
    self.eqEnabled = YES;
    self.eqSwitch.state = NSControlStateValueOn;
    self.eqLevels[sender.tag].stringValue = Level(db);
    for (ActionButton *preset in self.eqButtons) {
        BOOL selected = [self.gains isEqual:Presets()[preset.tag][1]];
        preset.restColor = selected ? Color(0x8bf6ad) : Color(0x20332b);
        preset.overColor = selected ? Color(0xbafacf) : Color(0x32513f);
        preset.layer.backgroundColor = preset.restColor.CGColor;
        preset.contentTintColor = selected ? Color(0x092314) : NSColor.whiteColor;
    }
    [self storeEqualizer];
}
@end

double pulse_mixer(double width) {
    @autoreleasepool {
        Label(app.document,NSMakeRect(32,16,width-110,42),@"Эквалайзер",31,@"bold");
        app.eqLabel = Label(app.document,NSMakeRect(32,64,width-60,24),@"",15,@"muted");
        [app updateEQStatus];
        app.eqSwitch = [[NSSwitch alloc] initWithFrame:NSMakeRect(width-20,28,52,30)];
        app.eqSwitch.target = app;
        app.eqSwitch.action = @selector(eqSwitchChanged:);
        app.eqSwitch.state = app.eqEnabled;
        app.eqSwitch.accessibilityLabel = @"Эквалайзер в Пульсе";
        [app.document addSubview:app.eqSwitch];
        NSMutableArray *buttons = [NSMutableArray new];
        NSArray *presets = Presets();
        NSUInteger columns = width > 950 ? 8 : 4;
        CGFloat chip = floor((width+8)/columns)-8;
        for (NSUInteger i = 0; i < presets.count; i++) {
            BOOL selected = [app.gains isEqual:presets[i][1]];
            ActionButton *b = Button(app.document,NSMakeRect(32+(i%columns)*(chip+8),106+44*(i/columns),chip,36),
                @"",presets[i][0],@"",i,selected ? @"primary" : @"account");
            b.action = @selector(eqPreset:);
            [buttons addObject:b];
        }
        app.eqButtons = buttons;
        CGFloat y = columns == 8 ? 166 : 210;
        Canvas *board = Panel(app.document,NSMakeRect(32,y,width,316),0x132a20);
        board.layer.cornerRadius = 20;
        NSArray *hz = @[@"60 Гц",@"160 Гц",@"500 Гц",@"1,5 кГц",@"4,5 кГц",@"12 кГц"];
        NSArray *names = @[@"Бас",@"Низкие",@"Середина",@"Вокал",@"Чёткость",@"Высокие"];
        NSMutableArray *levels = [NSMutableArray new];
        for (NSInteger i=0; i<5; i++)
            Panel(board, NSMakeRect(20,54+44*i,width-40,1), i == 2 ? 0x417456 : 0x213f30);
        for (NSInteger i=0; i<6; i++) {
            CGFloat center = (i+.5)*width/6;
            double gain = [app.gains[i] doubleValue];
            NSTextField *level = Label(board,NSMakeRect(center-44,18,88,22),Level(gain),15,@"title");
            level.textColor = Color(0x8bf6ad);
            level.alignment = NSTextAlignmentCenter;
            [levels addObject:level];
            NSSlider *slider = [NSSlider sliderWithValue:gain minValue:-12 maxValue:12 target:app action:@selector(eqBandChanged:)];
            slider.frame = NSMakeRect(center-14,44,28,196);
            slider.vertical = YES;
            slider.continuous = YES;
            slider.tag = i;
            slider.accessibilityLabel = [NSString stringWithFormat:@"%@, %@",names[i],hz[i]];
            slider.trackFillColor = Color(0x78ed9c);
            [board addSubview:slider];
            Label(board,NSMakeRect(center-47,250,94,22),hz[i],14,@"title").alignment = NSTextAlignmentCenter;
            Label(board,NSMakeRect(center-47,274,94,22),names[i],13,@"muted").alignment = NSTextAlignmentCenter;
        }
        app.eqLevels = levels;
        Label(app.document,NSMakeRect(32,y+335,width,22),@"Только в Пульсе. Выбери «Ровно», чтобы сбросить все полосы.",14,@"muted");
        return y + 390;
    }
}
