#import "Pulse.h"
#import <fcntl.h>
#import <sys/stat.h>
#import <unistd.h>

NSURL *PulseLogFile(void) {
    NSURL *library = [NSFileManager.defaultManager URLsForDirectory:NSLibraryDirectory inDomains:NSUserDomainMask].firstObject;
    NSString *bundle = NSBundle.mainBundle.bundleIdentifier;
    NSURL *root = [[library URLByAppendingPathComponent:@"Logs"] URLByAppendingPathComponent:bundle];
    return [root URLByAppendingPathComponent:@"Pulse.log"];
}

// Only event identifiers and numeric error/build codes can enter this file.
void PulseLog(PulseEvent event, NSInteger code) {
    if (![NSUserDefaults.standardUserDefaults boolForKey:@"logging"]) return;
    static const char *names[] = {
        "started", "page.load", "page.history", "page.reuse", "login.required", "login.confirmed",
        "verification.required", "verification.completed", "load.timeout", "load.failed",
        "web.process-ended", "player.started", "player.timeout", "command.unavailable", "logging.enabled"
    };
    if (event >= sizeof(names) / sizeof(*names)) return;
    NSURL *file = PulseLogFile();
    if (![NSFileManager.defaultManager createDirectoryAtURL:file.URLByDeletingLastPathComponent
        withIntermediateDirectories:YES attributes:@{NSFilePosixPermissions:@0700} error:nil]) return;
    int fd = open(file.fileSystemRepresentation, O_WRONLY | O_APPEND | O_CREAT | O_NOFOLLOW | O_CLOEXEC, 0600);
    if (fd < 0) return;
    struct stat status;
    if (fstat(fd, &status) == 0 && S_ISREG(status.st_mode) && status.st_nlink == 1) {
        if (status.st_size > 512 * 1024) ftruncate(fd, 0);
        NSString *stamp = [[NSISO8601DateFormatter new] stringFromDate:NSDate.date];
        dprintf(fd, "%s %s %ld\n", stamp.UTF8String, names[event], (long)code);
    }
    close(fd);
}

@implementation Pulse (Preferences)
- (void)changeLogging:(NSButton *)button {
    BOOL enabled = button.state == NSControlStateValueOn;
    [NSUserDefaults.standardUserDefaults setBool:enabled forKey:@"logging"];
    if (enabled) PulseLog(LoggingEnabled, 0);
}

- (void)manageLog:(NSButton *)button {
    NSURL *file = PulseLogFile();
    if (![NSFileManager.defaultManager fileExistsAtPath:file.path]) {
        button.title = @"Журнал пуст";
    } else if (button.tag == 1) {
        [NSWorkspace.sharedWorkspace activateFileViewerSelectingURLs:@[file]];
    } else {
        NSError *error;
        BOOL ok = [NSFileManager.defaultManager removeItemAtURL:file error:&error];
        button.title = ok ? @"Журнал удалён" : @"Ошибка удаления";
    }
}

- (void)showPreferences:(id)sender {
    if (self.preferences.visible) { [self.preferences makeKeyAndOrderFront:nil]; return; }
    CGFloat width = 548, height = 235;
    self.preferences = [[NSPanel alloc] initWithContentRect:NSMakeRect(0,0,width,height)
        styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable backing:NSBackingStoreBuffered defer:NO];
    self.preferences.title = @"Настройки Пульса";
    self.preferences.releasedWhenClosed = NO;
    self.preferences.floatingPanel = YES;
    Canvas *body = Panel(nil, NSMakeRect(0,0,width,height), 0x0b1410);
    self.preferences.contentView = body;
    Label(body, NSMakeRect(26,22,430,30), @"Диагностика", 21, @"bold");
    NSButton *toggle = [NSButton checkboxWithTitle:@"Вести локальный журнал ошибок и событий"
        target:self action:@selector(changeLogging:)];
    toggle.frame = NSMakeRect(27,62,490,24);
    toggle.state = [NSUserDefaults.standardUserDefaults boolForKey:@"logging"];
    [body addSubview:toggle];
    Label(body, NSMakeRect(27,98,500,20), @"Время, тип события и числовой код. Журнал остаётся на Mac.", 14, @"muted");
    Label(body, NSMakeRect(27,121,500,20), @"Отключение остановит запись. Старые записи можно удалить.", 14, @"muted");
    for (NSInteger i = 0; i < 2; i++) {
        NSButton *b = Button(body, NSMakeRect(26 + i*243,164,230,38), i ? @"trash" : @"folder",
            i ? @"Удалить журнал" : @"Показать в Finder", @"", i+1, @"account");
        b.action = @selector(manageLog:);
    }
    [self.preferences center];
    [self.preferences makeKeyAndOrderFront:nil];
}
@end
