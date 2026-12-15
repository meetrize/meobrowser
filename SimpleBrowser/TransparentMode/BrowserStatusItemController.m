#import "BrowserStatusItemController.h"
#import "AppDelegate.h"
#import "BrowserWindowController.h"
#import "BrowserAppInfo.h"
#import "BrowserDownloadManager.h"
#import "BrowserDownloadItem.h"

static const CGFloat kStatusItemImagePointSize = 18.0;
static const NSUInteger kStatusMenuDownloadLimit = 12;
static NSString * const kStatusIdleIconName = @"MeoBrowserStatusItemTemplate";
static NSString * const kStatusSolidIconName = @"MeoBrowserStatusItemSolidTemplate";

@interface BrowserStatusItemController () <NSMenuDelegate, BrowserDownloadManagerObserver>
@property (nonatomic, strong, nullable) NSStatusItem *statusItem;
@property (nonatomic, strong, nullable) NSMenu *statusMenu;
@property (nonatomic, strong, nullable) NSMenuItem *toggleTransparentItem;
@property (nonatomic, strong, nullable) NSMenuItem *toggleAfkItem;
@property (nonatomic, strong, nullable) NSMenuItem *forceReloadItem;
@property (nonatomic, strong, nullable) NSMenuItem *downloadsHeaderItem;
@property (nonatomic, strong) NSMutableArray<NSMenuItem *> *downloadMenuItems;
@property (nonatomic, assign) BOOL installed;
@property (nonatomic, assign) BOOL menuIsOpen;
@property (nonatomic, strong, nullable) NSTimer *spinTimer;
@property (nonatomic, assign) CGFloat spinPhase;
@property (nonatomic, strong, nullable) NSImage *idleTemplateImage;
@property (nonatomic, strong, nullable) NSImage *solidTemplateImage;
@end

@implementation BrowserStatusItemController

+ (instancetype)sharedController {
    static BrowserStatusItemController *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[BrowserStatusItemController alloc] init];
    });
    return instance;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _downloadMenuItems = [NSMutableArray array];
    }
    return self;
}

- (void)dealloc {
    [[BrowserDownloadManager sharedManager] removeObserver:self];
    [self stopSpinAnimation];
}

- (void)install {
    if (self.installed) {
        return;
    }
    self.installed = YES;

    NSStatusItem *item = [[NSStatusBar systemStatusBar] statusItemWithLength:NSSquareStatusItemLength];
    item.button.toolTip = BrowserAppDisplayName ?: @"MeoBrowser";
    item.button.imagePosition = NSImageOnly;
    item.button.imageScaling = NSImageScaleProportionallyDown;

    NSMenu *menu = [[NSMenu alloc] initWithTitle:@"MeoBrowser"];
    menu.delegate = self;
    menu.autoenablesItems = NO;

    NSMenuItem *toggleTransparent = [[NSMenuItem alloc] initWithTitle:@"进入透明模式"
                                                               action:@selector(toggleTransparentModeFromStatusItem:)
                                                        keyEquivalent:@""];
    toggleTransparent.target = self;
    self.toggleTransparentItem = toggleTransparent;
    [menu addItem:toggleTransparent];

    NSMenuItem *toggleAfk = [[NSMenuItem alloc] initWithTitle:@"进入摸鱼模式"
                                                       action:@selector(toggleAfkModeFromStatusItem:)
                                                keyEquivalent:@""];
    toggleAfk.target = self;
    self.toggleAfkItem = toggleAfk;
    [menu addItem:toggleAfk];

    NSMenuItem *forceReload = [[NSMenuItem alloc] initWithTitle:@"强制刷新"
                                                         action:@selector(forceReloadPageFromStatusItem:)
                                                  keyEquivalent:@""];
    forceReload.target = self;
    self.forceReloadItem = forceReload;
    [menu addItem:forceReload];

    [menu addItem:[NSMenuItem separatorItem]];

    NSMenuItem *downloadsHeader = [[NSMenuItem alloc] initWithTitle:@"下载"
                                                             action:NULL
                                                      keyEquivalent:@""];
    downloadsHeader.enabled = NO;
    self.downloadsHeaderItem = downloadsHeader;
    [menu addItem:downloadsHeader];

    [menu addItem:[NSMenuItem separatorItem]];

    NSMenuItem *quit = [[NSMenuItem alloc] initWithTitle:@"退出 MeoBrowser"
                                                  action:@selector(quitMeoBrowser:)
                                           keyEquivalent:@"q"];
    quit.keyEquivalentModifierMask = NSEventModifierFlagCommand;
    quit.target = self;
    [menu addItem:quit];

    item.menu = menu;
    self.statusMenu = menu;
    self.statusItem = item;

    [[BrowserDownloadManager sharedManager] addObserver:self];
    [self rebuildDownloadMenuItems];
    [self refreshStatusIcon];
    [self refreshMenuAppearance];
}

#pragma mark - Icons

- (NSString *)statusItemResourcePathForBaseName:(NSString *)baseName {
    NSBundle *bundle = [NSBundle mainBundle];
    NSString *path = [bundle pathForResource:baseName ofType:@"png" inDirectory:@"StatusItem"];
    if (path.length == 0) {
        path = [bundle pathForResource:baseName ofType:@"png"];
    }
    return path;
}

- (nullable NSString *)retinaCompanionPathForPath:(NSString *)path1x {
    if (path1x.length == 0) {
        return nil;
    }
    NSString *candidate = [[[path1x stringByDeletingPathExtension] stringByAppendingString:@"@2x"]
                           stringByAppendingPathExtension:@"png"];
    return [[NSFileManager defaultManager] fileExistsAtPath:candidate] ? candidate : nil;
}

- (NSImage *)loadBundledTemplateNamed:(NSString *)name {
    NSString *path1x = [self statusItemResourcePathForBaseName:name];
    NSString *path2x = [self retinaCompanionPathForPath:path1x];
    NSString *path1024 = [self statusItemResourcePathForBaseName:[name stringByAppendingString:@"-1024"]];

    NSImage *image = nil;
    if (path1x.length > 0 || path2x.length > 0) {
        image = [[NSImage alloc] initWithSize:NSMakeSize(kStatusItemImagePointSize, kStatusItemImagePointSize)];
        if (path1x.length > 0) {
            NSData *data = [NSData dataWithContentsOfFile:path1x];
            NSBitmapImageRep *rep = data ? [[NSBitmapImageRep alloc] initWithData:data] : nil;
            if (rep) {
                [image addRepresentation:rep];
            }
        }
        if (path2x.length > 0) {
            NSData *data = [NSData dataWithContentsOfFile:path2x];
            NSBitmapImageRep *rep = data ? [[NSBitmapImageRep alloc] initWithData:data] : nil;
            if (rep) {
                rep.size = NSMakeSize(kStatusItemImagePointSize, kStatusItemImagePointSize);
                [image addRepresentation:rep];
            }
        }
    } else if (path1024.length > 0) {
        image = [[NSImage alloc] initWithContentsOfFile:path1024];
    }
    if (!image) {
        return nil;
    }
    NSImage *copy = [image copy];
    copy.size = NSMakeSize(kStatusItemImagePointSize, kStatusItemImagePointSize);
    copy.template = YES;
    return copy;
}

- (NSImage *)idleStatusImage {
    if (!self.idleTemplateImage) {
        self.idleTemplateImage = [self loadBundledTemplateNamed:kStatusIdleIconName];
    }
    if (self.idleTemplateImage) {
        return self.idleTemplateImage;
    }
    NSImage *fallback = [NSImage imageNamed:NSImageNameApplicationIcon];
    fallback.size = NSMakeSize(kStatusItemImagePointSize, kStatusItemImagePointSize);
    fallback.template = YES;
    return fallback;
}

- (NSImage *)solidSourceImage {
    if (!self.solidTemplateImage) {
        NSString *path1024 = [self statusItemResourcePathForBaseName:[kStatusSolidIconName stringByAppendingString:@"-1024"]];
        if (path1024.length > 0) {
            self.solidTemplateImage = [[NSImage alloc] initWithContentsOfFile:path1024];
        }
        if (!self.solidTemplateImage) {
            self.solidTemplateImage = [self loadBundledTemplateNamed:kStatusSolidIconName];
        }
    }
    return self.solidTemplateImage;
}

/// 实心猫保持正向；外圈粗环挖掉后重画带断点的弧，并随 phase 旋转。
- (NSImage *)spinningDownloadImageWithPhase:(CGFloat)phase {
    NSImage *solid = [self solidSourceImage];
    if (!solid) {
        return [self idleStatusImage];
    }

    // pixelsWide/High 决定分辨率；rep.size 决定绘图坐标系（点）。
    // 必须按 pointSize 绘图，否则圆心会落到可见区域右上角，只露出左下 1/4。
    const NSInteger pixel = 36; // 18pt @2x
    const CGFloat pointSize = kStatusItemImagePointSize;
    NSBitmapImageRep *rep = [[NSBitmapImageRep alloc]
        initWithBitmapDataPlanes:NULL
                      pixelsWide:pixel
                      pixelsHigh:pixel
                   bitsPerSample:8
                 samplesPerPixel:4
                        hasAlpha:YES
                        isPlanar:NO
                  colorSpaceName:NSCalibratedRGBColorSpace
                     bytesPerRow:0
                    bitsPerPixel:0];
    rep.size = NSMakeSize(pointSize, pointSize);

    [NSGraphicsContext saveGraphicsState];
    NSGraphicsContext *gc = [NSGraphicsContext graphicsContextWithBitmapImageRep:rep];
    gc.imageInterpolation = NSImageInterpolationHigh;
    [NSGraphicsContext setCurrentContext:gc];
    CGContextRef ctx = gc.CGContext;

    CGContextClearRect(ctx, CGRectMake(0, 0, pointSize, pointSize));
    CGContextSaveGState(ctx);
    NSRect dest = NSMakeRect(0, 0, pointSize, pointSize);
    [solid drawInRect:dest
             fromRect:NSZeroRect
            operation:NSCompositingOperationSourceOver
             fraction:1.0
       respectFlipped:YES
                hints:@{NSImageHintInterpolation: @(NSImageInterpolationHigh)}];

    // 与 1024 设计稿一致：外环约 r=320…400（按点尺寸缩放）。
    CGFloat cx = pointSize / 2.0;
    CGFloat cy = pointSize / 2.0;
    CGFloat scale = pointSize / 1024.0;
    CGFloat rOuter = 400.0 * scale;
    CGFloat rInner = 320.0 * scale;
    CGFloat rMid = (rOuter + rInner) * 0.5;
    CGFloat lineWidth = MAX(1.2, rOuter - rInner);

    // 挖掉原外环（圆环区域 DestinationOut）。
    CGContextSetBlendMode(ctx, kCGBlendModeDestinationOut);
    CGContextSetGrayFillColor(ctx, 0, 1);
    CGFloat pad = 0.35;
    CGContextAddEllipseInRect(ctx, CGRectMake(cx - rOuter - pad, cy - rOuter - pad,
                                              (rOuter + pad) * 2.0, (rOuter + pad) * 2.0));
    CGContextAddEllipseInRect(ctx, CGRectMake(cx - rInner + pad, cy - rInner + pad,
                                              (rInner - pad) * 2.0, (rInner - pad) * 2.0));
    CGContextEOFillPath(ctx);
    CGContextSetBlendMode(ctx, kCGBlendModeNormal);

    // 带断点的旋转环（约 300° 弧 / 60° 缺口）。
    CGFloat gapRadians = (CGFloat)(M_PI * 2.0 * 0.18);
    CGFloat sweep = (CGFloat)(M_PI * 2.0) - gapRadians;
    CGFloat start = phase;
    CGFloat end = phase + sweep;

    CGContextSetGrayStrokeColor(ctx, 0, 1);
    CGContextSetLineWidth(ctx, lineWidth);
    CGContextSetLineCap(ctx, kCGLineCapRound);
    CGContextAddArc(ctx, cx, cy, rMid, start, end, 0);
    CGContextStrokePath(ctx);
    CGContextRestoreGState(ctx);
    [NSGraphicsContext restoreGraphicsState];

    NSImage *image = [[NSImage alloc] initWithSize:NSMakeSize(pointSize, pointSize)];
    [image addRepresentation:rep];
    image.template = YES;
    return image;
}

- (void)refreshStatusIcon {
    BOOL downloading = [BrowserDownloadManager sharedManager].hasActiveDownloads;
    if (downloading) {
        [self startSpinAnimation];
        self.statusItem.button.image = [self spinningDownloadImageWithPhase:self.spinPhase];
        NSUInteger active = [BrowserDownloadManager sharedManager].activeCount;
        self.statusItem.button.toolTip =
            [NSString stringWithFormat:@"MeoBrowser · 下载中（%lu）", (unsigned long)active];
    } else {
        [self stopSpinAnimation];
        self.spinPhase = 0;
        self.statusItem.button.image = [self idleStatusImage];
        self.statusItem.button.toolTip = BrowserAppDisplayName ?: @"MeoBrowser";
    }
}

- (void)startSpinAnimation {
    if (self.spinTimer) {
        return;
    }
    __weak typeof(self) weakSelf = self;
    self.spinTimer = [NSTimer timerWithTimeInterval:1.0 / 30.0
                                            repeats:YES
                                              block:^(__unused NSTimer *timer) {
        BrowserStatusItemController *strongSelf = weakSelf;
        if (!strongSelf) {
            return;
        }
        strongSelf.spinPhase += (CGFloat)(M_PI * 2.0 / 45.0); // ~1.5 秒一圈
        if (strongSelf.spinPhase > (CGFloat)(M_PI * 2.0)) {
            strongSelf.spinPhase -= (CGFloat)(M_PI * 2.0);
        }
        if (![BrowserDownloadManager sharedManager].hasActiveDownloads) {
            [strongSelf refreshStatusIcon];
            return;
        }
        strongSelf.statusItem.button.image = [strongSelf spinningDownloadImageWithPhase:strongSelf.spinPhase];
    }];
    [[NSRunLoop mainRunLoop] addTimer:self.spinTimer forMode:NSRunLoopCommonModes];
}

- (void)stopSpinAnimation {
    [self.spinTimer invalidate];
    self.spinTimer = nil;
}

#pragma mark - Downloads menu

- (void)rebuildDownloadMenuItems {
    NSMenu *menu = self.statusMenu;
    if (!menu || !self.downloadsHeaderItem) {
        return;
    }

    for (NSMenuItem *item in self.downloadMenuItems) {
        [menu removeItem:item];
    }
    [self.downloadMenuItems removeAllObjects];

    NSInteger insertIndex = [menu indexOfItem:self.downloadsHeaderItem] + 1;
    NSArray<BrowserDownloadItem *> *downloads = [BrowserDownloadManager sharedManager].items;
    NSUInteger shown = 0;
    for (BrowserDownloadItem *download in downloads) {
        if (download.state == BrowserDownloadStateCancelled) {
            continue;
        }
        if (shown >= kStatusMenuDownloadLimit) {
            break;
        }
        NSMenuItem *row = [self menuItemForDownload:download];
        [menu insertItem:row atIndex:insertIndex];
        [self.downloadMenuItems addObject:row];
        insertIndex += 1;
        shown += 1;

        // ⌥：已完成项显示「打开文件」；进行中显示「取消」。
        NSMenuItem *alt = [self alternateMenuItemForDownload:download];
        if (alt) {
            [menu insertItem:alt atIndex:insertIndex];
            [self.downloadMenuItems addObject:alt];
            insertIndex += 1;
        }
    }

    if (shown == 0) {
        NSMenuItem *empty = [[NSMenuItem alloc] initWithTitle:@"暂无下载"
                                                       action:NULL
                                                keyEquivalent:@""];
        empty.enabled = NO;
        [menu insertItem:empty atIndex:insertIndex];
        [self.downloadMenuItems addObject:empty];
    }
}

- (NSString *)titleForDownload:(BrowserDownloadItem *)download {
    NSString *name = download.filename.length > 0 ? download.filename : @"下载";
    if (name.length > 42) {
        name = [[name substringToIndex:39] stringByAppendingString:@"…"];
    }
    BOOL active = (download.state == BrowserDownloadStatePending
                   || download.state == BrowserDownloadStateDownloading);
    if (active) {
        return [NSString stringWithFormat:@"%@  ·  %@", name, download.statusDescription ?: @"下载中…"];
    }
    if (download.state == BrowserDownloadStateFailed) {
        return [NSString stringWithFormat:@"%@  ·  %@", name, download.statusDescription ?: @"失败"];
    }
    return [NSString stringWithFormat:@"%@  ·  完成", name];
}

- (NSMenuItem *)menuItemForDownload:(BrowserDownloadItem *)download {
    NSMenuItem *item = [[NSMenuItem alloc] initWithTitle:[self titleForDownload:download]
                                                  action:@selector(downloadMenuItemClicked:)
                                           keyEquivalent:@""];
    item.target = self;
    item.representedObject = download;
    BOOL active = (download.state == BrowserDownloadStatePending
                   || download.state == BrowserDownloadStateDownloading);
    BOOL completed = (download.state == BrowserDownloadStateCompleted && download.destinationURL != nil);
    item.enabled = active || completed || (download.state == BrowserDownloadStateFailed);
    if (completed) {
        item.toolTip = @"单击打开所在文件夹";
    } else if (active) {
        item.toolTip = download.statusDescription;
    }
    return item;
}

- (nullable NSMenuItem *)alternateMenuItemForDownload:(BrowserDownloadItem *)download {
    if (download.state == BrowserDownloadStateCompleted && download.destinationURL != nil) {
        NSMenuItem *alt = [[NSMenuItem alloc] initWithTitle:[NSString stringWithFormat:@"打开「%@」",
                                                             download.filename ?: @"文件"]
                                                     action:@selector(downloadMenuItemOpenFile:)
                                              keyEquivalent:@""];
        alt.target = self;
        alt.representedObject = download;
        alt.alternate = YES;
        alt.keyEquivalentModifierMask = NSEventModifierFlagOption;
        return alt;
    }
    if (download.state == BrowserDownloadStatePending
        || download.state == BrowserDownloadStateDownloading) {
        NSMenuItem *alt = [[NSMenuItem alloc] initWithTitle:[NSString stringWithFormat:@"取消「%@」",
                                                             download.filename ?: @"下载"]
                                                     action:@selector(downloadMenuItemCancel:)
                                              keyEquivalent:@""];
        alt.target = self;
        alt.representedObject = download;
        alt.alternate = YES;
        alt.keyEquivalentModifierMask = NSEventModifierFlagOption;
        return alt;
    }
    return nil;
}

#pragma mark - Appearance / observers

- (nullable BrowserWindowController *)targetBrowserWindowController {
    id delegate = NSApp.delegate;
    if ([delegate isKindOfClass:[AppDelegate class]]) {
        return [(AppDelegate *)delegate keyBrowserWindowController];
    }
    return nil;
}

- (void)refreshMenuAppearance {
    BrowserWindowController *wc = [self targetBrowserWindowController];
    BOOL hasWindow = (wc != nil);

    BOOL transparentOn = wc.isTransparentModeEnabled;
    self.toggleTransparentItem.title = transparentOn ? @"退出透明模式" : @"进入透明模式";
    self.toggleTransparentItem.state = transparentOn ? NSControlStateValueOn : NSControlStateValueOff;
    self.toggleTransparentItem.enabled = hasWindow;

    BOOL afkOn = wc.isAfkModeEnabled;
    self.toggleAfkItem.title = afkOn ? @"退出摸鱼模式" : @"进入摸鱼模式";
    self.toggleAfkItem.state = afkOn ? NSControlStateValueOn : NSControlStateValueOff;
    self.toggleAfkItem.enabled = hasWindow;

    self.forceReloadItem.enabled = hasWindow;
    [self refreshStatusIcon];
}

- (void)downloadManagerDidChange:(BrowserDownloadManager *)manager {
    (void)manager;
    [self refreshStatusIcon];
    if (self.menuIsOpen) {
        // 进度文案与完成态动作都需要跟上；菜单打开时允许重建项。
        [self rebuildDownloadMenuItems];
    }
}

- (void)menuNeedsUpdate:(NSMenu *)menu {
    (void)menu;
    [self refreshMenuAppearance];
    [self rebuildDownloadMenuItems];
}

- (void)menuWillOpen:(NSMenu *)menu {
    (void)menu;
    self.menuIsOpen = YES;
    [self rebuildDownloadMenuItems];
}

- (void)menuDidClose:(NSMenu *)menu {
    (void)menu;
    self.menuIsOpen = NO;
}

#pragma mark - Actions

- (void)toggleTransparentModeFromStatusItem:(id)sender {
    (void)sender;
    BrowserWindowController *wc = [self targetBrowserWindowController];
    if (!wc) {
        return;
    }
    [wc toggleTransparentMode:sender];
    [self refreshMenuAppearance];
}

- (void)toggleAfkModeFromStatusItem:(id)sender {
    (void)sender;
    BrowserWindowController *wc = [self targetBrowserWindowController];
    if (!wc) {
        return;
    }
    [wc toggleAfkMode:sender];
    [self refreshMenuAppearance];
}

- (void)forceReloadPageFromStatusItem:(id)sender {
    BrowserWindowController *wc = [self targetBrowserWindowController];
    if (!wc) {
        return;
    }
    [wc hardReloadPage:sender];
    [self refreshMenuAppearance];
}

- (void)downloadMenuItemClicked:(id)sender {
    NSMenuItem *menuItem = [sender isKindOfClass:[NSMenuItem class]] ? sender : nil;
    BrowserDownloadItem *download = menuItem.representedObject;
    if (![download isKindOfClass:[BrowserDownloadItem class]]) {
        return;
    }
    BrowserDownloadManager *manager = [BrowserDownloadManager sharedManager];
    if (download.state == BrowserDownloadStateCompleted) {
        // 单击：用默认文件管理器打开所在目录。
        [manager openContainingDirectoryForItem:download];
        return;
    }
    if (download.state == BrowserDownloadStatePending
        || download.state == BrowserDownloadStateDownloading) {
        if (download.destinationURL) {
            [manager revealItemInFinder:download];
        }
        return;
    }
}

- (void)downloadMenuItemOpenFile:(id)sender {
    NSMenuItem *menuItem = [sender isKindOfClass:[NSMenuItem class]] ? sender : nil;
    BrowserDownloadItem *download = menuItem.representedObject;
    if (![download isKindOfClass:[BrowserDownloadItem class]]) {
        return;
    }
    [[BrowserDownloadManager sharedManager] openItem:download];
}

- (void)downloadMenuItemCancel:(id)sender {
    NSMenuItem *menuItem = [sender isKindOfClass:[NSMenuItem class]] ? sender : nil;
    BrowserDownloadItem *download = menuItem.representedObject;
    if (![download isKindOfClass:[BrowserDownloadItem class]]) {
        return;
    }
    [[BrowserDownloadManager sharedManager] cancelItem:download];
}

- (void)quitMeoBrowser:(id)sender {
    (void)sender;
    [NSApp terminate:nil];
}

@end
