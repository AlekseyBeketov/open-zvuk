#import <AppKit/AppKit.h>
#import <WebKit/WebKit.h>
#import <QuartzCore/QuartzCore.h>

@interface Canvas : NSView
@end

@interface ActionButton : NSButton
@property(copy) NSString *command;
@property(strong) NSColor *restColor;
@property(strong) NSColor *overColor;
@property(strong) NSTrackingArea *tracking;
@property BOOL currentSection;
- (void)clearHover;
@end

@interface Pulse : NSObject <NSWindowDelegate, NSApplicationDelegate>
@property(strong) NSWindow *window, *mini, *popup;
@property(strong) NSPanel *preferences;
@property(strong) NSMutableArray<NSDictionary *> *menuSections;
@property(strong) Canvas *root, *sidebar, *player, *document, *header, *surface, *stage;
@property(strong) NSScrollView *scroll, *navigation;
@property(strong) Canvas *rail, *tabs;
@property(strong) Canvas *headerDivider, *playerDivider, *tabsDivider;
@property(strong) ActionButton *menuButton, *dismissButton, *refreshButton;
@property NSRect previousFrame, thirdFrame;
- (void)showDrawer:(BOOL)open;
- (void)toggleThird:(id)sender;
@property(strong) NSSearchField *search;
@property(strong) ActionButton *account, *notifications, *backButton, *toggle, *mute, *miniToggle;
@property(strong) NSTextField *trackTitle, *artist, *elapsed, *length, *miniTitle, *miniArtist;
@property(strong) NSImageView *cover, *miniCover;
@property(strong) NSSlider *progress, *volume;
@property(strong) NSMutableArray<NSArray *> *events;
@property(strong) NSMutableArray<NSDictionary *> *history;
@property(strong) NSArray<NSDictionary *> *entries;
@property(strong) NSDictionary *route, *selected, *playback, *requestedItem;
@property(copy) NSString *playbackContext;
@property(strong) WKWebView *catalogue, *audio, *presented, *challengeView;
@property(strong) WKWebsiteDataStore *bookStore;
@property(copy) NSDictionary *catalogueRoute, *flowSettings;
@property BOOL pendingFlow;
@property(copy) NSArray<NSNumber *> *gains;
@property(copy) NSArray<NSTextField *> *eqLevels;
@property(copy) NSArray<ActionButton *> *eqButtons;
@property(strong) NSSwitch *eqSwitch;
@property(strong) NSTextField *eqLabel;
@property BOOL eqEnabled;
@property NSInteger eqActive;
@property NSUInteger eqRevision;
@property(strong) NSPanel *flowPanel;
@property(strong) NSMutableArray<NSArray *> *flowEdits;
@property(copy) NSString *flowError;
@property NSInteger detailLike;
@property(strong) NSDictionary *likedDetail;
@property(strong) NSTextField *toast;
- (void)flowSliderChanged:(NSSlider *)slider;
@property(copy) NSArray *catalogueItems;
@property(strong) WKContentWorld *world;
@property(strong) NSCache *pages;
@property(copy) NSString *script, *playbackScript, *errorText, *pendingSite;
@property(copy) NSArray<NSDictionary *> *recent;
@property BOOL more, paging, loading, web, signedIn, scrollTop, waitingForPlayer;
@property NSUInteger notificationTab;
@property NSUInteger argument, generation, playRequest, pendingSection, favoritesTotal;
@property CGFloat lastScrollY;
@property(strong) NSMutableDictionary<NSNumber *,NSNumber *> *shelfOffsets;
- (void)catalogueScrolled:(NSNotification *)note;
- (void)accountMenu;
@property NSUInteger menuRequest;
@property BOOL menuActive;
@property(copy) NSString *albumPath;
- (void)setup;
- (void)emit:(NSString *)command index:(NSUInteger)index;
- (void)clicked:(ActionButton *)sender;
- (void)layout;
- (void)sliderChanged:(NSSlider *)slider;
- (void)toggleMini;
@end

@interface Pulse (Equalizer)
- (void)loadEqualizer;
- (void)applyEqualizer;
- (void)updateEQStatus;
@end

@interface Pulse (Flow)
- (void)renderFlow;
- (void)closeFlow;
- (void)flowAction:(NSString *)command index:(NSUInteger)index;
@end

@interface Pulse (TrackMenu)
- (void)showTrackMenu:(ActionButton *)anchor hover:(BOOL)hover;
- (NSMenu *)trackMenu:(NSDictionary *)info context:(NSDictionary *)context;
@end

@interface Pulse (Views)
- (void)updateTransport;
- (void)updatePlaybackHighlights;
- (void)updateTabs;
@end

@interface Pulse (Service) <WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler>
- (void)startItem:(NSDictionary *)item;
- (void)openRoute:(NSDictionary *)route push:(BOOL)push;
- (void)site:(NSString *)mode;
- (void)play:(NSString *)command index:(NSUInteger)index;
- (void)showWeb:(WKWebView *)view;
- (void)refresh;
- (void)notify:(NSString *)message;
- (void)serviceError:(NSString *)message;
- (void)changeLike:(NSDictionary *)entry inView:(WKWebView *)view;
- (void)remember:(NSDictionary *)item;
- (void)setupService;
- (void)send:(NSString *)command to:(WKWebView *)view key:(NSString *)key value:(double)value;
@end

typedef NS_ENUM(NSUInteger, PulseEvent) {
    PulseStarted, PageLoaded, HistoryRestored, PageReused, LoginRequired, LoginConfirmed,
    VerificationRequired, VerificationCompleted, LoadTimedOut, LoadFailed,
    WebProcessTerminated, PlaybackStarted, PlaybackTimedOut, CommandUnavailable, LoggingEnabled
};
void PulseLog(PulseEvent event, NSInteger code);
NSURL *PulseLogFile(void);
@interface Pulse (Preferences)
- (void)showPreferences:(id)sender;
- (void)changeLogging:(NSButton *)button;
- (void)changeSection:(NSButton *)button;
@end

extern Pulse *app;
static inline NSString *Text(const void *p, size_t n) {
    return [[NSString alloc] initWithBytes:p length:n encoding:NSUTF8StringEncoding] ?: @"";
}
static inline CGFloat CatalogInset(CGFloat width) { return (NSWidth(app.scroll.bounds) - width) / 2; }
NSColor *Color(unsigned hex);
NSTextField *Paragraph(NSView *parent, NSRect frame, NSString *title, CGFloat size);
NSImage *Symbol(NSString *name, CGFloat size);
Canvas *Panel(NSView *parent, NSRect bounds, unsigned hex);
ActionButton *Button(NSView *parent, NSRect frame, NSString *symbol, NSString *title, NSString *command, NSInteger tag, NSString *style);
NSTextField *Label(NSView *parent, NSRect frame, NSString *title, CGFloat size, NSString *style);
NSImageView *Art(NSView *parent, NSRect frame, CGFloat corner);
void LoadArt(NSImageView *view, NSString *url);
