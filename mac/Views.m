#import "Pulse.h"
#import <ImageIO/ImageIO.h>

NSColor *Color(unsigned hex) {
    return [NSColor colorWithSRGBRed:((hex >> 16) & 255) / 255.0 green:((hex >> 8) & 255) / 255.0
        blue:(hex & 255) / 255.0 alpha:1];
}
NSImage *Symbol(NSString *name, CGFloat size) {
    NSImage *image = [NSImage imageWithSystemSymbolName:name accessibilityDescription:nil];
    return [image imageWithSymbolConfiguration:
        [NSImageSymbolConfiguration configurationWithPointSize:size weight:NSFontWeightMedium]];
}

static NSImage *ButtonSymbol(NSString *name, CGFloat size) {
    BOOL fixedIcon = [name isEqual:@"heart"] || [name isEqual:@"heart.fill"] || [name isEqual:@"ellipsis"];
    if (fixedIcon && size >= 16) size = 19;
    NSImage *glyph = Symbol(name,size);
    if (!fixedIcon) return glyph;
    if (!glyph || glyph.size.width <= 0 || glyph.size.height <= 0) return glyph;
    NSImage *fixed = [[NSImage alloc] initWithSize:NSMakeSize(size,size)];
    CGFloat scale = MIN(size/glyph.size.width,size/glyph.size.height);
    NSSize actual = NSMakeSize(glyph.size.width*scale,glyph.size.height*scale);
    [fixed lockFocus];
    [glyph drawInRect:NSMakeRect((size-actual.width)/2,(size-actual.height)/2,actual.width,actual.height)
        fromRect:NSZeroRect operation:NSCompositingOperationSourceOver fraction:1];
    [fixed unlockFocus];
    fixed.template = YES;
    return fixed;
}

// Bottom navigation uses a common icon box and a separate, fixed caption baseline.
// This avoids NSButton's automatic image/title layout giving every symbol a different scale.
@interface NavigationTabButton : ActionButton
@end
@implementation NavigationTabButton
- (BOOL)isFlipped { return YES; }
- (void)drawRect:(NSRect)dirtyRect {
    NSRect bounds = self.bounds;
    if (self.image) {
        CGFloat icon = 22;
        [self.image drawInRect:NSMakeRect(floor((NSWidth(bounds)-icon)/2),5,icon,icon)
            fromRect:NSZeroRect operation:NSCompositingOperationSourceOver fraction:1 respectFlipped:YES hints:nil];
    }
    NSMutableParagraphStyle *paragraph = [NSMutableParagraphStyle new];
    paragraph.alignment = NSTextAlignmentCenter;
    [self.title drawInRect:NSMakeRect(2,31,NSWidth(bounds)-4,16) withAttributes:@{
        NSFontAttributeName: self.font, NSForegroundColorAttributeName: self.contentTintColor,
        NSParagraphStyleAttributeName: paragraph}];
}
@end

static NSImage *NavigationGlyph(NSString *name, NSColor *color) {
    const CGFloat box = 22;
    NSImage *glyph = Symbol(name,22);
    if (!glyph || glyph.size.width <= 0 || glyph.size.height <= 0) return glyph;
    CGFloat scale = MIN(box/glyph.size.width,box/glyph.size.height);
    NSSize actual = NSMakeSize(glyph.size.width*scale,glyph.size.height*scale);
    NSImage *result = [[NSImage alloc] initWithSize:NSMakeSize(box,box)];
    [result lockFocus];
    [glyph drawInRect:NSMakeRect((box-actual.width)/2,(box-actual.height)/2,actual.width,actual.height)
        fromRect:NSZeroRect operation:NSCompositingOperationSourceOver fraction:1];
    [color setFill];
    NSRectFillUsingOperation(NSMakeRect(0,0,box,box),NSCompositingOperationSourceAtop);
    [result unlockFocus];
    result.template = NO;
    return result;
}

@implementation Canvas
- (BOOL)isFlipped { return YES; }
@end

// AppKit can discard an area during scrolling without sending mouseExited.
static __weak ActionButton *hover;
@implementation ActionButton
- (void)clearHover {
    if (hover != self) return;
    self.layer.backgroundColor = self.restColor.CGColor;
    hover = nil;
}
- (void)updateTrackingAreas {
    [self clearHover];
    if (self.tracking) [self removeTrackingArea:self.tracking];
    self.tracking = [[NSTrackingArea alloc] initWithRect:NSZeroRect
        options:NSTrackingMouseEnteredAndExited | NSTrackingActiveInKeyWindow | NSTrackingInVisibleRect
        owner:self userInfo:nil];
    [self addTrackingArea:self.tracking];
    [super updateTrackingAreas];
}
- (void)mouseEntered:(NSEvent *)event {
    if (!self.enabled || (event && event.trackingArea != self.tracking)) return;
    [hover clearHover];
    hover = self;
    self.layer.backgroundColor = self.overColor.CGColor;
    if ([self.command isEqual:@"reveal"] || [self.command isEqual:@"playerMenu"]) {
        NSUInteger request = app.menuRequest;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 220*NSEC_PER_MSEC),dispatch_get_main_queue(),^{
            if (self == hover && request == app.menuRequest && self.window.keyWindow &&
                NSPointInRect([self convertPoint:self.window.mouseLocationOutsideOfEventStream fromView:nil], self.visibleRect))
                [app showTrackMenu:self hover:YES];
        });
    }
}
- (void)mouseExited:(NSEvent *)event { [self clearHover]; }
- (void)resetCursorRects {
    if (self.enabled) [self addCursorRect:self.bounds cursor:NSCursor.pointingHandCursor];
}
@end

Canvas *Panel(NSView *parent, NSRect bounds, unsigned hex) {
    Canvas *view = [[Canvas alloc] initWithFrame:bounds];
    view.wantsLayer = YES;
    view.layer.backgroundColor = Color(hex).CGColor;
    [parent addSubview:view];
    return view;
}

NSTextField *Label(NSView *parent, NSRect frame, NSString *title, CGFloat size, NSString *style) {
    NSTextField *label = [NSTextField labelWithString:title ?: @""];
    label.frame = NSIntegralRect(frame);
    label.maximumNumberOfLines = 1;
    label.lineBreakMode = NSLineBreakByTruncatingTail;
    label.cell.usesSingleLineMode = YES;
    CGFloat weight = [style isEqual:@"bold"] ? NSFontWeightBold :
        ([style isEqual:@"cap"] || [style isEqual:@"title"]) ? NSFontWeightSemibold : NSFontWeightRegular;
    label.font = [NSFont systemFontOfSize:size weight:weight];
    label.textColor = [style isEqual:@"muted"] || [style isEqual:@"cap"] ? Color(0xa3b8ad) :
                      [style isEqual:@"light"] ? Color(0xdbf8e6) : Color(0xf5fbf7);
    [parent addSubview:label];
    return label;
}

NSTextField *Paragraph(NSView *parent, NSRect frame, NSString *title, CGFloat size) {
    NSTextField *label = Label(parent, frame, title, size, @"muted");
    label.cell.usesSingleLineMode = NO;
    label.maximumNumberOfLines = 0;
    label.lineBreakMode = NSLineBreakByWordWrapping;
    label.cell.wraps = YES;
    return label;
}

ActionButton *Button(NSView *parent, NSRect rect, NSString *symbol, NSString *title, NSString *command, NSInteger tag, NSString *style) {
    ActionButton *b = [style isEqual:@"tab"] ? [[NavigationTabButton alloc] initWithFrame:NSIntegralRect(rect)] : [[ActionButton alloc] initWithFrame:NSIntegralRect(rect)];
    b.bordered = NO;
    b.imageScaling = NSImageScaleProportionallyDown;
    b.wantsLayer = YES;
    b.target = app;
    b.action = @selector(clicked:);
    b.command = command;
    b.tag = tag;
    b.accessibilityLabel = title;
    b.toolTip = title;
    BOOL nav = [style isEqual:@"nav"] || [style isEqual:@"active"];
    BOOL more = [style isEqual:@"more"];
    BOOL bright = [style isEqual:@"play"] || [style isEqual:@"primary"];
    BOOL icon = [style isEqual:@"tab"] || [style isEqual:@"icon"] || [style isEqual:@"play"] || [style isEqual:@"logo"] || [style isEqual:@"badge"];
    BOOL overlay = [style isEqual:@"overlay"];
    b.restColor = NSColor.clearColor;
    b.currentSection = [style isEqual:@"active"];
    if (b.currentSection) b.restColor = Color(0x183f2c);
    if ([style isEqual:@"account"]) b.restColor = Color(0x20332b);
    if ([style isEqual:@"logo"]) b.restColor = Color(0x0b9650);
    if ([style isEqual:@"badge"]) b.restColor = [NSColor.blackColor colorWithAlphaComponent:.56];
    if (bright) b.restColor = Color(0x8bf6ad);
    b.overColor = bright ? Color(0xbafacf) : [style isEqual:@"badge"] ? Color(0x0b7446) :
        [NSColor.whiteColor colorWithAlphaComponent:overlay ? .075 : .13];
    b.layer.backgroundColor = b.restColor.CGColor;
    b.layer.cornerRadius = bright || [style isEqual:@"account"] || [style isEqual:@"badge"] ? rect.size.height / 2 : 11;
    b.layer.cornerCurve = kCACornerCurveContinuous;
    if (bright) b.layer.cornerCurve = kCACornerCurveCircular;
    b.font = [NSFont systemFontOfSize:nav ? 14 : bright ? 15 : 13 weight:NSFontWeightSemibold];
    b.imageHugsTitle = !nav;
    b.cell.wraps = NO;
    b.cell.lineBreakMode = NSLineBreakByTruncatingTail;
    NSColor *ink = bright ? Color(0x092314) : more || [style isEqual:@"active"] ? Color(0x85ecab) :
                   [style isEqual:@"nav"] ? Color(0xc0d3ca) : NSColor.whiteColor;
    b.contentTintColor = ink;
    b.title = @"";
    if (symbol.length) {
        b.image = ButtonSymbol(symbol, more ? 11 : [style isEqual:@"logo"] ? 22 : [style isEqual:@"badge"] ? 13 : 16);
        b.imagePosition = icon ? NSImageOnly : more ? NSImageRight : NSImageLeft;
    }
    if (!icon && !overlay) {
        b.title = [NSString stringWithFormat:more ? @"%@  " : nav ? @" %@" : @"  %@", title];
        if (nav) {
            b.alignment = NSTextAlignmentLeft;
            NSImage *padded = [[NSImage alloc] initWithSize:NSMakeSize(38, 26)];
            NSImage *glyph = b.image;
            [padded lockFocus];
            [glyph drawAtPoint:NSMakePoint(22 - glyph.size.width/2, floor((26-glyph.size.height)/2))
                fromRect:NSZeroRect operation:NSCompositingOperationSourceOver fraction:1];
            [padded unlockFocus];
            padded.template = YES;
            b.image = padded;
        }
    }
    [parent addSubview:b];
    return b;
}

@interface Wave : NSView
@end

@implementation Wave
- (void)drawRect:(NSRect)dirty {
    CGFloat w = self.bounds.size.width, h = self.bounds.size.height;
    NSGradient *bg = [[NSGradient alloc] initWithColors:@[Color(0x0b3529), Color(0x065137), Color(0x08633e), Color(0x0b594a)]];
    [bg drawInRect:self.bounds angle:8];
    NSGradient *flare = [[NSGradient alloc] initWithStartingColor:[Color(0x40b879) colorWithAlphaComponent:.85]
        endingColor:[Color(0x1d8e50) colorWithAlphaComponent:0]];
    [flare drawFromCenter:NSMakePoint(w * .77, 0) radius:0 toCenter:NSMakePoint(w * .76, 15) radius:w * .46 options:0];
    for (int band = 0; band < 3; band++) {
        NSColor *a = Color((unsigned[]){0x57fcd8,0x26d475,0x2bf185}[band]);
        NSColor *b = Color((unsigned[]){0x00a896,0x85f865,0xe1ff9f}[band]);
        for (int i = 0; i < 106; i++) {
            double t = i / 105.0;
            NSBezierPath *path = [NSBezierPath bezierPath];
            [path moveToPoint:NSMakePoint(.16*w, -70)];
            [path curveToPoint:NSMakePoint(.66*w, h*(.42+.44*t-.16*band))
                controlPoint1:NSMakePoint(.44*w, -45 + 110*t)
                controlPoint2:NSMakePoint(.49*w, h*(1.55-t*.92-band*.29))];
            [path curveToPoint:NSMakePoint(w*1.08, h*(1.26-.78*t+.25*band))
                controlPoint1:NSMakePoint(.81*w, h*(-.48+.92*t+.18*band))
                controlPoint2:NSMakePoint(.87*w, h*(1.26+.56*t-.52*band))];
            CGFloat alpha = .12 + .72 * pow(t, 6);
            [[[a blendedColorWithFraction:t ofColor:b] colorWithAlphaComponent:alpha] setStroke];
            path.lineWidth = i == 105 ? 1.6 : .88;
            [path stroke];
        }
    }
    NSGradient *shade = [[NSGradient alloc] initWithStartingColor:Color(0x103e2e)
        endingColor:[Color(0x103e2e) colorWithAlphaComponent:0]];
    [shade drawInRect:NSMakeRect(0,0,w*.51,h) angle:0];
}
@end

@interface CoverView : NSImageView
@property(copy) NSString *source;
@end
@implementation CoverView
@end

NSImageView *Art(NSView *parent, NSRect frame, CGFloat corner) {
    frame.origin = NSMakePoint(round(frame.origin.x), round(frame.origin.y));
    frame.size = NSMakeSize(round(frame.size.width), round(frame.size.height));
    CoverView *view = [[CoverView alloc] initWithFrame:frame];
    view.wantsLayer = YES;
    view.layer.backgroundColor = Color(0x1d2b24).CGColor;
    view.layer.cornerRadius = corner;
    view.layer.masksToBounds = YES;
    view.imageScaling = NSImageScaleProportionallyUpOrDown;
    [parent addSubview:view];
    return view;
}

@interface Artwork : NSObject <NSURLSessionTaskDelegate>
@property(strong) NSURLSession *session;
@property(strong) NSCache *cache;
@property(strong) NSMutableDictionary<NSString *, NSHashTable<CoverView *> *> *pending;
@end
@implementation Artwork
- (instancetype)init {
    if ((self = [super init])) {
        _pending = [NSMutableDictionary new];
        _cache = [NSCache new];
        _cache.totalCostLimit = 44 * 1024 * 1024;
        NSURLSessionConfiguration *config = NSURLSessionConfiguration.defaultSessionConfiguration;
        config.HTTPShouldSetCookies = NO;
        config.HTTPCookieStorage = nil;
        config.requestCachePolicy = NSURLRequestReturnCacheDataElseLoad;
        _session = [NSURLSession sessionWithConfiguration:config delegate:self delegateQueue:nil];
    }
    return self;
}
- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task
    willPerformHTTPRedirection:(NSHTTPURLResponse *)response newRequest:(NSURLRequest *)request
    completionHandler:(void (^)(NSURLRequest *))completionHandler { completionHandler(nil); }

- (void)load:(CoverView *)view source:(NSString *)source {
    if (!view || [view.source isEqual:source]) return;
    view.source = source;
    view.image = nil;
    NSURL *url = [NSURL URLWithString:source];
    BOOL album = [url.host isEqual:@"cdn-image.zvuk.com"] && [url.path isEqual:@"/pic"];
    BOOL station = [url.host isEqual:@"cdn-new.zvuk.com"] && [url.path isEqual:@"/desktop-data/_next/image"];
    if (![url.scheme isEqual:@"https"] || !(album || station) ||
        url.user || url.password || url.port || source.length > 1024) return;
    NSImage *cached = [self.cache objectForKey:source];
    if (cached) { view.image = cached; return; }
    if (self.pending[source]) { [self.pending[source] addObject:view]; return; }
    self.pending[source] = NSHashTable.weakObjectsHashTable;
    [self.pending[source] addObject:view];
    [[self.session dataTaskWithURL:url completionHandler:^(NSData *data, NSURLResponse *res, NSError *error) {
        CGImageRef image = NULL;
        if (!error && [res.MIMEType hasPrefix:@"image/"] && data.length <= 8 * 1024 * 1024) {
            CGImageSourceRef decoder = CGImageSourceCreateWithData((__bridge CFDataRef)data, NULL);
            if (decoder) {
                NSDictionary *options = @{(id)kCGImageSourceCreateThumbnailFromImageAlways:@YES,
                    (id)kCGImageSourceShouldCacheImmediately:@YES, (id)kCGImageSourceThumbnailMaxPixelSize:@400};
                image = CGImageSourceCreateThumbnailAtIndex(decoder, 0, (__bridge CFDictionaryRef)options);
                CFRelease(decoder);
            }
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            if (image) {
                NSImage *art = [[NSImage alloc] initWithCGImage:image size:NSZeroSize];
                [self.cache setObject:art forKey:source cost:CGImageGetBytesPerRow(image)*CGImageGetHeight(image)];
                for (CoverView *target in self.pending[source]) {
                    if ([target.source isEqual:source]) target.image = art;
                }
                CGImageRelease(image);
            }
            [self.pending removeObjectForKey:source];
        });
    }] resume];
}
@end

void LoadArt(NSImageView *view, NSString *url) {
    static Artwork *art;
    if (!art) art = [Artwork new];
    [art load:(CoverView *)view source:url ?: @""];
}

static NSString *Clock(double time) {
    NSInteger seconds = floor(time);
    return [NSString stringWithFormat:@"%ld:%02ld", seconds / 60, seconds % 60];
}

// A single visibility-scoped clock draws actual bar heights (never reads audio samples).
@interface PlaybackWave : NSView
@property BOOL animating;
- (void)updateAnimation;
- (void)tick;
@end

static NSHashTable<PlaybackWave *> *visibleWaves;
static NSTimer *waveTimer;
static BOOL WaveCanAnimate(PlaybackWave *wave) {
    return wave.window.visible && !app.web && !wave.isHiddenOrHasHiddenAncestor &&
        !NSIsEmptyRect(wave.visibleRect) && !NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceMotion;
}

@implementation PlaybackWave
- (instancetype)initWithFrame:(NSRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.identifier = @"playingWave";
    self.wantsLayer = YES;
    return self;
}
- (NSView *)hitTest:(NSPoint)point { return nil; }
- (void)drawRect:(NSRect)dirty {
    double time = NSProcessInfo.processInfo.systemUptime;
    CGFloat still[] = {7, 14, 11, 6};
    [NSColor.whiteColor setFill];
    for (NSUInteger i = 0; i < 4; i++) {
        CGFloat height = self.animating ? 5 + 13 * (.5 + .5 * sin(time*(7.2+i*.45) + 1.65*i)) : still[i];
        NSRect rect = NSMakeRect(1 + i*5, (NSHeight(self.bounds)-height)/2, 3, height);
        [[NSBezierPath bezierPathWithRoundedRect:rect xRadius:1.5 yRadius:1.5] fill];
    }
}
- (void)tick {
    if (!WaveCanAnimate(self)) { [self updateAnimation]; return; }
    [self setNeedsDisplay:YES];
}
- (void)updateAnimation {
    BOOL animate = WaveCanAnimate(self);
    if (animate == self.animating) return;
    self.animating = animate;
    [self setNeedsDisplay:YES];
    if (!visibleWaves) visibleWaves = [NSHashTable weakObjectsHashTable];
    if (animate) {
        [visibleWaves addObject:self];
        if (!waveTimer) {
            waveTimer = [NSTimer timerWithTimeInterval:1.0/20 repeats:YES block:^(NSTimer *timer) {
                for (PlaybackWave *wave in visibleWaves.allObjects) [wave tick];
                if (!visibleWaves.count) {
                    [timer invalidate];
                    waveTimer = nil;
                }
            }];
            [NSRunLoop.mainRunLoop addTimer:waveTimer forMode:NSRunLoopCommonModes];
        }
    } else {
        [visibleWaves removeObject:self];
        if (!visibleWaves.count) {
            [waveTimer invalidate];
            waveTimer = nil;
        }
    }
}
- (void)viewDidMoveToWindow {
    [super viewDidMoveToWindow];
    [self updateAnimation];
}
@end

// Keep markers attached to existing rows/cards; playback time updates do not rebuild the catalogue.
@interface PlayingHighlight : Canvas
@property(copy) NSString *path;
@property NSInteger kind;
@property(weak) ActionButton *badge;
@property(weak) PlaybackWave *wave;
@property(weak) NSTextField *title;
@property BOOL active, playing;
- (void)refresh;
@end

static NSHashTable<PlayingHighlight *> *playingHighlights;
static NSString *ItemPath(NSString *path) {
    return [path hasSuffix:@"/"] ? [path substringToIndex:path.length-1] : path;
}
@implementation PlayingHighlight
- (void)refresh {
    NSDictionary *state = app.playback;
    NSString *current = self.kind == 1 ? state[@"path"] : app.playbackContext;
    BOOL active = state && self.path.length && [ItemPath(self.path) isEqual:ItemPath(current)];
    BOOL playing = active && [state[@"playing"] boolValue];
    if (self.active == active && self.playing == playing) { [self.wave updateAnimation]; return; }
    self.active = active;
    self.playing = playing;
    self.layer.backgroundColor = active ? Color(0x203b2e).CGColor : NSColor.clearColor.CGColor;
    self.title.textColor = active ? Color(0x8bf6ad) : Color(0xf5fbf7);
    self.badge.hidden = !active;
    self.badge.image = playing ? nil : Symbol(@"play.fill", 17);
    if (playing && !self.wave) {
        NSRect bounds = self.badge.bounds;
        PlaybackWave *wave = [[PlaybackWave alloc] initWithFrame:NSMakeRect((NSWidth(bounds)-19)/2,(NSHeight(bounds)-18)/2,19,18)];
        wave.hidden = YES;
        [self.badge addSubview:wave];
        self.wave = wave;
    }
    self.wave.hidden = !playing;
    [self.wave updateAnimation];
    if (!active) {
        [self.wave removeFromSuperview];
        self.wave = nil;
    }
    self.badge.toolTip = self.badge.accessibilityLabel = playing ? @"Сейчас играет · Пауза" : @"Продолжить воспроизведение";
}
@end

@implementation Pulse (Views)
// Mirror only visible destinations, including the current selection from Blood.
- (void)updateTabs {
    self.tabs.subviews = @[];
    if (self.tabs.hidden) return;
    NSDictionary *icons = @{@"home":@"house", @"popular":@"flame", @"collection":@"rectangle.stack", @"favorites":@"heart"};
    NSMutableArray<ActionButton *> *links = [NSMutableArray new];
    for (ActionButton *b in self.sidebar.subviews) {
        if ([b isKindOfClass:ActionButton.class] && icons[b.command] && b.imagePosition == NSImageLeft)
            [links addObject:b];
    }
    CGFloat width = floor(NSWidth(self.tabs.bounds)/MAX(1,links.count));
    CGFloat x = floor((NSWidth(self.tabs.bounds) - width * links.count)/2);
    for (ActionButton *link in links) {
        NSString *title = [link.command isEqual:@"collection"] ? @"Коллекция" : link.accessibilityLabel;
        ActionButton *tab = Button(self.tabs,NSMakeRect(x,4,width,NSHeight(self.tabs.bounds)-8),@"",title,link.command,0,@"tab");
        tab.imagePosition = NSImageAbove;
        tab.font = [NSFont systemFontOfSize:11 weight:NSFontWeightRegular];
        tab.title = title;
        tab.toolTip = nil;
        tab.contentTintColor = link.currentSection ? Color(0x8bf6ad) : Color(0xa3b8ad);
        tab.image = NavigationGlyph(icons[link.command],tab.contentTintColor);
        tab.accessibilityValue = link.currentSection ? @"Выбрано" : @"";
        x += width;
    }
}

- (void)updatePlaybackHighlights {
    for (PlayingHighlight *highlight in playingHighlights) [highlight refresh];
}

- (void)updateTransport {
    [self updatePlaybackHighlights];
    NSDictionary *state = self.playback;
    BOOL playing = [state[@"playing"] boolValue];
    NSString *title = [state[@"title"] length] ? state[@"title"] : self.selected[@"title"] ?: @"Мой поток";
    NSString *artist = [state[@"artist"] length] ? state[@"artist"] : self.selected[@"subtitle"] ?: @"Звук";
    NSString *image = [state[@"image"] length] ? state[@"image"] : self.selected[@"image"];
    if (self.waitingForPlayer && !state) artist = @"Подключаемся…";
    self.trackTitle.stringValue = self.miniTitle.stringValue = title;
    self.artist.stringValue = self.miniArtist.stringValue = artist;
    self.toggle.image = self.miniToggle.image = Symbol(playing ? @"pause.fill" : @"play.fill", 18);
    self.toggle.accessibilityLabel = playing ? @"Пауза" : @"Воспроизвести";
    self.miniToggle.accessibilityLabel = self.toggle.accessibilityLabel;
    self.mute.image = Symbol(state && [state[@"volume"] doubleValue] == 0 ? @"speaker.slash.fill" : @"speaker.wave.2.fill", 16);
    if (image.length) {
        LoadArt(self.cover, image);
        LoadArt(self.miniCover, image);
    } else {
        LoadArt(self.cover, nil);
        LoadArt(self.miniCover, nil);
        self.cover.image = self.miniCover.image = NSApp.applicationIconImage;
    }
    double position = [state[@"time"] doubleValue], duration = [state[@"duration"] doubleValue];
    self.elapsed.stringValue = Clock(position);
    self.length.stringValue = duration ? Clock(duration) : @"–:––";
    self.progress.enabled = duration > 0;
    self.progress.doubleValue = duration ? position/duration : 0;
    self.volume.enabled = self.mute.enabled = state != nil;
    self.volume.doubleValue = state ? [state[@"volume"] doubleValue] : .75;
    for (ActionButton *button in self.player.subviews) {
        if (![button isKindOfClass:ActionButton.class]) continue;
        NSString *command = button.command;
        if ([@[@"next",@"previous",@"playerMenu"] containsObject:command]) button.enabled = state != nil;
        if ([command isEqual:@"repeat"] || [command isEqual:@"shuffle"]) {
            BOOL active = [state[command] boolValue];
            button.enabled = state != nil;
            button.contentTintColor = active ? Color(0x87f4ad) : Color(0xd0e7dc);
            button.accessibilityValue = active ? @"Включено" : @"Выключено";
            button.restColor = active ? Color(0x255039) : NSColor.clearColor;
            if (button != hover) button.layer.backgroundColor = button.restColor.CGColor;
        }
        if ([command isEqual:@"playerLike"]) {
            BOOL on = [state[@"like"] integerValue] == 2;
            button.enabled = [state[@"like"] integerValue] > 0;
            button.contentTintColor = on ? Color(0x87f4ad) : NSColor.whiteColor;
            button.image = ButtonSymbol(on ? @"heart.fill" : @"heart",17);
            button.toolTip = button.accessibilityLabel = on ? @"Убрать из любимого" : @"В любимое";
        }
    }
}
@end

static NSSlider *Slider(NSRect rect, NSString *title) {
    NSSlider *slider = [NSSlider sliderWithValue:0 minValue:0 maxValue:1 target:app action:@selector(sliderChanged:)];
    slider.frame = rect;
    slider.controlSize = NSControlSizeSmall;
    slider.trackFillColor = Color(0x60dc8d);
    slider.continuous = NO;
    slider.accessibilityLabel = title;
    [app.player addSubview:slider];
    return slider;
}
static void Player(void) {
    CGFloat width = app.player.bounds.size.width;
    if (NSHeight(app.player.bounds) > 86) {
        app.cover = Art(app.player, NSMakeRect(15,10,36,36), 7);
        app.trackTitle = Label(app.player, NSMakeRect(61,9,width-148,19), @"", 14, @"title");
        app.artist = Label(app.player, NSMakeRect(61,29,width-148,17), @"", 12, @"muted");
        Button(app.player, NSMakeRect(10,5,width-94,46), @"", @"Мини-плеер", @"mini", 0, @"overlay");
        Button(app.player, NSMakeRect(width-81,9,36,36), @"heart", @"В любимое", @"playerLike", 0, @"icon");
        Button(app.player, NSMakeRect(width-43,9,36,36), @"ellipsis", @"Действия с треком", @"playerMenu", 0, @"icon");
        app.elapsed = Label(app.player, NSMakeRect(15,107,42,17), @"", 11, @"muted");
        app.length = Label(app.player, NSMakeRect(width-57,107,42,17), @"", 11, @"muted");
        app.length.alignment = NSTextAlignmentRight;
        app.progress = Slider(NSMakeRect(59,106,width-118,18), @"Позиция");
        CGFloat edge = NSMinX([app.player.subviews firstObject].frame);
        for (ActionButton *b in app.player.subviews)
            if ([b isKindOfClass:ActionButton.class] && [b.command isEqual:@"repeat"]) edge = NSMinX(b.frame);
        app.volume = Slider(NSMakeRect(39,70,MIN(108,edge-45),19), @"Громкость");
        [app updateTransport];
        return;
    }
    CGFloat span = MIN(390, width - 580);
    CGFloat x = (width - span) / 2;
    app.cover = Art(app.player, NSMakeRect(24,16,54,54), 9);
    app.trackTitle = Label(app.player, NSMakeRect(92,23,x-170,21), @"", 15, @"title");
    app.artist = Label(app.player, NSMakeRect(92,46,x-170,20), @"", 13, @"muted");
    Button(app.player, NSMakeRect(18,12,x-94,62), @"", @"Мини-плеер", @"mini", 0, @"overlay");
    Button(app.player, NSMakeRect(x-76,26,32,34), @"heart", @"В любимое", @"playerLike", 0, @"icon");
    Button(app.player, NSMakeRect(x-42,26,32,34), @"ellipsis", @"Действия с треком", @"playerMenu", 0, @"icon");
    app.elapsed = Label(app.player, NSMakeRect(x,57,46,19), @"", 12, @"muted");
    app.length = Label(app.player, NSMakeRect(x+span-46,57,46,19), @"", 12, @"muted");
    app.length.alignment = NSTextAlignmentRight;
    app.volume = Slider(NSMakeRect(width-181,33,108,19), @"Громкость");
    app.progress = Slider(NSMakeRect(x+47,55,span-94,19), @"Позиция");
    [app updateTransport];
}

void pulse_begin(const void *p, size_t n) {
    @autoreleasepool {
        NSString *area = Text(p,n);
        app.surface = [area isEqual:@"sidebar"] ? app.sidebar : [area isEqual:@"player"] ? app.player : app.document;
        app.surface.subviews = @[];
    }
}
void pulse_label(double x, double y, double w, const void *p, size_t n, double size, const void *s, size_t len) {
    @autoreleasepool { Label(app.surface, NSMakeRect(x,y,w,size*1.4), Text(p,n), size, Text(s,len)); }
}
void pulse_button(double x, double y, double w, double h, const void *symbol, size_t sn, const void *title, size_t tn,
                  const void *action, size_t an, uint64_t index, const void *style, size_t len) {
    @autoreleasepool {
        ActionButton *button = Button(app.surface, NSMakeRect(x,y,w,h), Text(symbol,sn), Text(title,tn), Text(action,an), index, Text(style,len));
        if ([button.command isEqual:@"toggle"]) app.toggle = button;
        if ([button.command isEqual:@"mute"]) app.mute = button;
    }
}
void pulse_banner(double x, double y, double w, double h) {
    @autoreleasepool {
        Wave *wave = [[Wave alloc] initWithFrame:NSMakeRect(x,y,w,h)];
        wave.wantsLayer = YES;
        wave.layer.cornerRadius = 21;
        wave.layer.masksToBounds = YES;
        [app.surface addSubview:wave];
    }
}
void pulse_heading(double x, double y, double w) {
    @autoreleasepool {
        Label(app.surface, NSMakeRect(x,y,w-(app.detailLike ? 52 : 0),42), app.route[@"title"], w < 480 ? 24 : 31, @"bold");
        if (app.detailLike) Button(app.surface, NSMakeRect(x+w-46,y,40,40),
            app.detailLike == 2 ? @"heart.fill" : @"heart", app.detailLike == 2 ? @"Убрать из любимого" : @"В любимое",
            @"likeDetail", 0, @"icon");
    }
}
void pulse_reset_scroll(void) { app.scrollTop = YES; }
static void DrawItem(NSView *parent, NSUInteger index, CGFloat x, CGFloat y, CGFloat width, BOOL row, NSString *command) {
    @autoreleasepool {
        NSDictionary *entry = app.entries[index];
        NSInteger kind = [entry[@"kind"] integerValue];
        NSString *title = entry[@"title"], *subtitle = entry[@"subtitle"];
        if (kind == 7) {
            Button(parent, NSMakeRect(x,y,width,38), @"", title, @"open", index, @"account");
            return;
        }
        CGFloat size = row ? 44 : width;
        PlayingHighlight *highlight = nil;
        if (kind == 1 || kind == 2 || kind == 4) {
            highlight = [[PlayingHighlight alloc] initWithFrame:NSMakeRect(x-4,y-4,width+8,row ? 52 : size+58)];
            highlight.path = entry[@"path"];
            highlight.kind = kind;
            highlight.wantsLayer = YES;
            highlight.layer.cornerRadius = 9;
            [parent addSubview:highlight];
            if (!playingHighlights) playingHighlights = [NSHashTable weakObjectsHashTable];
            [playingHighlights addObject:highlight];
        }
        CGFloat radius = kind == 3 ? size/2 : row ? 7 : 12;
        NSImageView *image = Art(parent, NSMakeRect(x,y,size,size), radius);
        if (kind == 6) image.layer.backgroundColor = Color(0xe8f2ed).CGColor;
        LoadArt(image, entry[@"image"]);
        if (![entry[@"image"] length]) {
            image.imageScaling = NSImageScaleProportionallyDown;
            image.image = Symbol(kind == 6 ? @"radio" : @"music.note.list", 32);
            image.contentTintColor = Color(0x7deaa9);
        }
        BOOL narrow = row && width < 440;
        CGFloat tx = row ? x + (narrow ? 53 : 61) : x, ty = row ? y+1 : y+size+11;
        CGFloat textWidth = row ? width - (narrow ? 124 : 202) : width;
        NSTextField *titleLabel = Label(parent, NSMakeRect(tx,ty,textWidth,20), title, 15, @"title");
        Label(parent, NSMakeRect(tx,ty+22,textWidth,19), subtitle, 13, @"muted");
        if (row && !narrow) Label(parent, NSMakeRect(x+width-133,y+14,58,18),entry[@"duration"],13,@"muted");
        Button(parent, NSMakeRect(x-4,y-4,width+8,row ? 52 : size+58), @"",
            [NSString stringWithFormat:@"%@ · %@", title, subtitle], command, index, @"overlay");
        if (highlight) {
            CGFloat badgeSize = row ? 36 : 32;
            CGFloat bx = row ? x+4 : x+7;
            CGFloat by = row ? y+4 : y+size-39;
            ActionButton *badge = Button(parent, NSMakeRect(bx,by,badgeSize,badgeSize), @"waveform",
                @"Сейчас играет", @"toggle", index, @"badge");
            badge.identifier = @"playingBadge";
            badge.hidden = YES;
            highlight.title = titleLabel;
            highlight.badge = badge;
            [highlight refresh];
        }
        if (row && ![command isEqual:@"playRecent"]) {
            Button(parent, NSMakeRect(x+width-69,y+7,29,29), @"ellipsis", @"Действия с записью",
                @"reveal", index, @"icon");
        }
        if (kind == 1 || kind == 2 || kind == 4 || [entry[@"like"] integerValue]) {
            BOOL liked = [entry[@"like"] integerValue] == 2;
            ActionButton *heart = Button(parent, NSMakeRect(x+width-36,y+7,29,29),
                liked ? @"heart.fill" : @"heart", liked ? @"Убрать из любимого" : @"В любимое",
                @"like", index, row ? @"icon" : @"badge");
            if (liked) heart.contentTintColor = Color(0x87f4ad);
        }
    }
}
void pulse_item(uint64_t index, double x, double y, double width, bool row, const void *action, size_t length) {
    @autoreleasepool { DrawItem(app.surface, index, x, y, width, row, Text(action,length)); }
}

@interface TrackList : Canvas
@property(copy) NSArray<NSNumber *> *indices;
@property(copy) NSString *command;
@property(strong) NSMutableDictionary<NSNumber *,Canvas *> *visibleRows;
- (void)updateRows:(NSNotification *)note;
@end

@implementation TrackList
- (void)updateRows:(NSNotification *)note {
    if (!self.superview) return;
    NSRect visible = [self convertRect:app.scroll.documentVisibleRect fromView:app.document];
    NSInteger first = MAX(0, floor(NSMinY(visible)/58)-3);
    NSInteger end = MIN((NSInteger)self.indices.count, ceil(NSMaxY(visible)/58)+3);
    for (NSNumber *i in self.visibleRows.allKeys) {
        if (i.integerValue < first || i.integerValue >= end) {
            [self.visibleRows[i] removeFromSuperview];
            [self.visibleRows removeObjectForKey:i];
        }
    }
    for (NSInteger i = first; i < end; i++) {
        if (self.visibleRows[@(i)]) continue;
        NSUInteger index = self.indices[i].unsignedIntegerValue;
        if (index >= app.entries.count) continue;
        Canvas *row = Panel(self, NSMakeRect(0,i*58,NSWidth(self.bounds),58), 0x0b1410);
        self.visibleRows[@(i)] = row;
        DrawItem(row, index, 4, 4, NSWidth(self.bounds)-8, YES, self.command);
    }
}
@end

void pulse_tracks(double y, double width, const void *action, size_t length) {
    @autoreleasepool {
        NSMutableArray *indices = [NSMutableArray new];
        for (NSUInteger i = 0; i < app.entries.count; i++)
            if ([app.entries[i][@"kind"] integerValue] == 1) [indices addObject:@(i)];
        TrackList *list = [[TrackList alloc] initWithFrame:NSMakeRect(CatalogInset(width)-4,y-4,width+8,indices.count*58)];
        list.indices = indices;
        list.command = Text(action,length);
        list.visibleRows = [NSMutableDictionary new];
        [app.document addSubview:list];
        [NSNotificationCenter.defaultCenter addObserver:list selector:@selector(updateRows:)
            name:NSViewBoundsDidChangeNotification object:app.scroll.contentView];
        [list updateRows:nil];
    }
}

@interface Shelf : NSScrollView
@property NSUInteger kind;
@end
@implementation Shelf
- (void)scrollWheel:(NSEvent *)event {
    CGFloat dx = event.scrollingDeltaX, dy = event.scrollingDeltaY;
    CGFloat delta = fabs(dx) > fabs(dy) ? dx : dy;
    CGFloat x = self.contentView.bounds.origin.x;
    CGFloat end = MAX(0,NSWidth(self.documentView.frame)-NSWidth(self.contentView.bounds));
    if ((delta > 0 && x <= 0) || (delta < 0 && x >= end)) {
        [self.nextResponder scrollWheel:event];
        return;
    }
    CGFloat next = MIN(end,MAX(0,x - delta * (event.hasPreciseScrollingDeltas ? 1 : 38)));
    [self.contentView scrollToPoint:NSMakePoint(next,0)];
    [self reflectScrolledClipView:self.contentView];
}
- (void)reflectScrolledClipView:(NSClipView *)clip {
    [super reflectScrolledClipView:clip];
    if (self.kind && self.superview) {
        app.shelfOffsets[@(self.kind)] = @(clip.bounds.origin.x);
        [app updatePlaybackHighlights];
    }
}
@end

void pulse_shelf(uint64_t kind, double y, double width, double size, double gap, const void *action, size_t length) {
    @autoreleasepool {
        Shelf *shelf = [[Shelf alloc] initWithFrame:NSMakeRect(CatalogInset(width)-4,y-4,width+8,size+76)];
        shelf.drawsBackground = NO;
        shelf.hasHorizontalScroller = YES;
        shelf.scrollerStyle = NSScrollerStyleOverlay;
        shelf.automaticallyAdjustsContentInsets = NO;
        shelf.horizontalScrollElasticity = NSScrollElasticityNone;
        CGFloat x = 4;
        Canvas *strip = Panel(nil,NSZeroRect,0x0b1410);
        for (NSUInteger i = 0; i < app.entries.count; i++) {
            if ([app.entries[i][@"kind"] unsignedIntegerValue] != kind) continue;
            DrawItem(strip,i,x,4,size,NO,Text(action,length));
            x += size + gap;
        }
        strip.frame = NSMakeRect(0,0,x-gap+4,size+66);
        shelf.documentView = strip;
        CGFloat offset = [app.shelfOffsets[@(kind)] doubleValue];
        shelf.kind = kind;
        [app.document addSubview:shelf];
        [strip scrollPoint:NSMakePoint(MIN(offset,MAX(0,NSWidth(strip.frame)-width-8)),0)];
    }
}

double pulse_notices(double width) {
    @autoreleasepool {
        CGFloat inset = CatalogInset(width);
        BOOL narrow = width < 480;
        Label(app.document, NSMakeRect(inset,16,width,42), @"Уведомления", narrow ? 24 : 31, @"bold");
        NSArray *labels = @[@"Все", @"Музыка", @"Подкасты", @"Книги", @"Профили"];
        CGFloat x = inset, y = narrow ? 60 : 73;
        for (NSUInteger i = 0; i < labels.count; i++) {
            CGFloat w = narrow ? (CGFloat[]){56,92,112,80,104}[i] : (CGFloat[]){76,108,124,94,116}[i];
            if (x + w > inset + width) { x = inset; y += 44; }
            Button(app.document, NSMakeRect(x,y,w,36), @"", labels[i], @"noticeTab", i,
                app.notificationTab == i ? @"primary" : @"account");
            x += w + 9;
        }
        y += 59;
        NSString *group = @"";
        for (NSUInteger i = 0; i < app.entries.count; i++) {
            NSDictionary *row = app.entries[i];
            if ([row[@"group"] length] && ![row[@"group"] isEqual:group]) {
                group = row[@"group"];
                Label(app.document, NSMakeRect(inset,y+8,width,30), group, 21, @"bold");
                y += 52;
            }
            Panel(app.document, NSMakeRect(inset,y,width,1), 0x20382c);
            NSImageView *cover = Art(app.document, NSMakeRect(inset,y+14,48,48), 9);
            LoadArt(cover, row[@"image"]);
            if (![row[@"image"] length]) {
                cover.image = Symbol(@"bell.fill", 22);
                cover.imageScaling = NSImageScaleProportionallyDown;
                cover.contentTintColor = Color(0x85ecab);
            }
            CGFloat textWidth = width - (narrow ? 143 : 245);
            Label(app.document, NSMakeRect(inset+58,y+15,textWidth,22), row[@"title"], narrow ? 14 : 16, @"title");
            Label(app.document, NSMakeRect(inset+58,y+39,textWidth,20), row[@"subtitle"], narrow ? 12 : 14, @"muted");
            if (!narrow) Label(app.document, NSMakeRect(inset+width-171,y+28,76,20), row[@"age"], 13, @"muted");
            Button(app.document, NSMakeRect(inset-4,y+3,width-78,70), @"", row[@"title"], @"open", i, @"overlay").toolTip = row[@"age"];
            NSInteger like = [row[@"like"] integerValue];
            if (like) Button(app.document, NSMakeRect(inset+width-79,y+19,36,36),
                like == 2 ? @"heart.fill" : @"heart", like == 2 ? @"Убрать из любимого" : @"В любимое", @"like", i, @"icon");
            BOOL track = [row[@"playable"] boolValue] || [row[@"kind"] integerValue] == 1;
            Button(app.document, NSMakeRect(inset+width-37,y+19,36,36), track ? @"play.fill" : @"chevron.right",
                track ? @"Слушать" : @"Открыть", track ? @"play" : @"open", i, @"icon");
            y += 76;
        }
        return y + 10;
    }
}

void pulse_finish(double height) {
    @autoreleasepool {
        if (app.surface == app.player) { Player(); return; }
        if (app.surface == app.sidebar) {
            app.sidebar.frame = NSMakeRect(0,0,208,height);
            [app updateTabs];
            return;
        }
        if (app.surface != app.document) return;
        CGFloat width = app.scroll.bounds.size.width;
        if ((!app.entries.count && [app.route[@"page"] integerValue] != 16) || app.errorText) {
            NSUInteger page = [app.route[@"page"] unsignedIntegerValue];
            NSString *message = app.errorText ?: (app.loading ? @"Загружаем музыку…" :
                page == 5 ? @"Здесь появятся недавно открытые альбомы и треки" :
                page == 12 ? (app.signedIn ? @"В этом разделе пока нет уведомлений" : @"Войди в Звук, чтобы увидеть уведомления") :
                page == 1 ? @"По этому запросу ничего не найдено" : @"В этом разделе пока нет записей");
            CGFloat inset = width < 620 ? 22 : 32;
            CGFloat span = width - 2*inset;
            NSTextField *text = Paragraph(app.document, NSMakeRect(inset,height,span,60), message, 16);
            CGFloat lines = ceil([text.cell cellSizeForBounds:NSMakeRect(0,0,span,CGFLOAT_MAX)].height);
            text.frame = NSMakeRect(inset,height,span,lines);
            height += lines + 18;
            if (app.errorText) Button(app.document, NSMakeRect(inset,height,154,40), @"arrow.clockwise", @"Повторить", @"refresh",0,@"account");
            if (!app.loading && (!app.signedIn || app.challengeView) && page != 5) {
                if (app.errorText && span < 359) height += 48;
                CGFloat x = inset + (app.errorText && span >= 359 ? 164 : 0);
                Button(app.document, NSMakeRect(x,height,195,40),@"person.crop.circle",app.challengeView ? @"Пройти проверку" : @"Войти",@"login",0,@"account");
            }
            height += 76;
        }
        app.document.frame = NSMakeRect(0,0,width,MAX(height,app.scroll.bounds.size.height));
        if (app.scrollTop) { [app.document scrollPoint:NSZeroPoint]; app.scrollTop = NO; }
    }
}
