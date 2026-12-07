#import "DashboardViewController.h"
#import <sys/socket.h>
#import <netinet/in.h>
#import <arpa/inet.h>
#import <ifaddrs.h>
#import <unistd.h>

static UIColor *ColorHex(NSUInteger rgb) {
    return [UIColor colorWithRed:((rgb >> 16) & 0xFF) / 255.0
                           green:((rgb >> 8) & 0xFF) / 255.0
                            blue:(rgb & 0xFF) / 255.0
                           alpha:1.0];
}

@interface DashboardViewController () <UITextFieldDelegate>
@property (strong, nonatomic) CLLocationManager *locationManager;
@property (strong, nonatomic) CLLocation *lastLocation;
@property (assign, nonatomic) double tripKm;
@property (assign, nonatomic) NSInteger speedLimit;
@property (strong, nonatomic) UILabel *clockLabel;
@property (strong, nonatomic) UIView *speedBox;
@property (strong, nonatomic) UILabel *speedLabel;
@property (strong, nonatomic) UILabel *limitLabel;
@property (strong, nonatomic) UILabel *tripLabel;
@property (strong, nonatomic) UILabel *batteryLabel;
@property (strong, nonatomic) UIWebView *mapWebView;
@property (strong, nonatomic) UITextField *mapSearchField;
@property (strong, nonatomic) UITextField *ytSearchField;
@property (strong, nonatomic) UIScrollView *mediaScrollView;
@property (strong, nonatomic) UIPageControl *pageControl;
@property (strong, nonatomic) UIButton *tabYT;
@property (strong, nonatomic) UIButton *tabVLC;
@property (strong, nonatomic) UILabel *ytTrackLabel;
@property (strong, nonatomic) UILabel *ytArtistLabel;
@property (strong, nonatomic) UIImageView *ytCoverView;
@property (strong, nonatomic) UIView *drawerOverlay;
@property (strong, nonatomic) UIView *notifBanner;
@property (strong, nonatomic) UILabel *notifTitleLabel;
@property (strong, nonatomic) UILabel *notifBodyLabel;
@property (strong, nonatomic) MPVolumeView *hiddenVolumeView;
@property (assign, nonatomic) BOOL isDimmed;
@property (assign, nonatomic) BOOL isNightMap;
@end

@implementation DashboardViewController

- (BOOL)prefersStatusBarHidden { return YES; }
- (UIInterfaceOrientationMask)supportedInterfaceOrientations { return UIInterfaceOrientationMaskPortrait; }

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = ColorHex(0x0B0E14);
    [[UIDevice currentDevice] setBatteryMonitoringEnabled:YES];

    NSInteger savedLim = [[NSUserDefaults standardUserDefaults] integerForKey:@"arac_speed_limit"];
    self.speedLimit = (savedLim > 0) ? savedLim : 90;

    [self buildLayout];
    [self applyAutoDayNight];
    [self startClockAndBattery];
    [self startGPS];
    [self refreshNowPlaying];
    [self startAndroidNotificationServer];

    UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(dismissKeyboard)];
    tap.cancelsTouchesInView = NO;
    [self.view addGestureRecognizer:tap];

    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(refreshNowPlaying)
                                                 name:MPMusicPlayerControllerNowPlayingItemDidChangeNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(keyboardWillShow:)
                                                 name:UIKeyboardWillShowNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(keyboardWillHide:)
                                                 name:UIKeyboardWillHideNotification object:nil];
    [[MPMusicPlayerController systemMusicPlayer] beginGeneratingPlaybackNotifications];
}

- (void)dismissKeyboard { [self.view endEditing:YES]; }

- (void)keyboardWillShow:(NSNotification *)n {
    if ([self.ytSearchField isFirstResponder]) {
        [UIView animateWithDuration:0.25 animations:^{
            self.view.frame = CGRectMake(0, -240, self.view.bounds.size.width, self.view.bounds.size.height);
        }];
    }
}

- (void)keyboardWillHide:(NSNotification *)n {
    [UIView animateWithDuration:0.25 animations:^{
        self.view.frame = [[UIScreen mainScreen] bounds];
    }];
}

- (void)applyAutoDayNight {
    NSCalendar *cal = [NSCalendar currentCalendar];
    NSInteger hour = [cal component:NSCalendarUnitHour fromDate:[NSDate date]];
    BOOL night = (hour >= 19 || hour < 7);
    self.isNightMap = night;
    self.isDimmed = night;
    [UIScreen mainScreen].brightness = night ? 0.35 : 0.85;
    if (!night) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            [self.mapWebView stringByEvaluatingJavaScriptFromString:@"window.toggleMapTheme();"];
        });
    }
}

- (UITextField *)makeSearchFieldWithFrame:(CGRect)frame placeholder:(NSString *)ph tag:(NSInteger)tag {
    UITextField *tf = [[UITextField alloc] initWithFrame:frame];
    tf.backgroundColor = [UIColor colorWithRed:0.06 green:0.08 blue:0.13 alpha:0.92];
    tf.textColor = [UIColor whiteColor];
    tf.font = [UIFont systemFontOfSize:14];
    tf.layer.cornerRadius = 11;
    tf.layer.borderColor = ColorHex(0x334155).CGColor;
    tf.layer.borderWidth = 1.0;
    tf.leftView = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 10, 10)];
    tf.leftViewMode = UITextFieldViewModeAlways;
    tf.clearButtonMode = UITextFieldViewModeWhileEditing;
    tf.returnKeyType = UIReturnKeySearch;
    tf.delegate = self;
    tf.tag = tag;
    tf.attributedPlaceholder = [[NSAttributedString alloc] initWithString:ph
                                                               attributes:@{NSForegroundColorAttributeName: ColorHex(0x94A3B8)}];
    return tf;
}

- (void)buildLayout {
    CGFloat W = self.view.bounds.size.width;
    CGFloat H = self.view.bounds.size.height;
    CGFloat stripW = 94.0;

    /* Hidden MPVolumeView for real system volume +/- */
    self.hiddenVolumeView = [[MPVolumeView alloc] initWithFrame:CGRectMake(-200, -200, 100, 30)];
    [self.view addSubview:self.hiddenVolumeView];

    /* 1. LEFT VERTICAL STRIP */
    UIView *strip = [[UIView alloc] initWithFrame:CGRectMake(0, 0, stripW, H)];
    strip.backgroundColor = ColorHex(0x111622);
    strip.autoresizingMask = UIViewAutoresizingFlexibleHeight;
    [self.view addSubview:strip];

    self.clockLabel = [[UILabel alloc] initWithFrame:CGRectMake(4, 18, stripW - 8, 30)];
    self.clockLabel.textColor = [UIColor whiteColor];
    self.clockLabel.font = [UIFont boldSystemFontOfSize:24];
    self.clockLabel.textAlignment = NSTextAlignmentCenter;
    self.clockLabel.text = @"--:--";
    [strip addSubview:self.clockLabel];

    /* Speed + Limit + Trip Box */
    self.speedBox = [[UIView alloc] initWithFrame:CGRectMake(7, 56, stripW - 14, 98)];
    self.speedBox.backgroundColor = ColorHex(0x0B101B);
    self.speedBox.layer.cornerRadius = 14;
    self.speedBox.layer.borderColor = ColorHex(0x1F2A3D).CGColor;
    self.speedBox.layer.borderWidth = 1.5;
    UITapGestureRecognizer *limTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(cycleSpeedLimit)];
    [self.speedBox addGestureRecognizer:limTap];
    [strip addSubview:self.speedBox];

    self.speedLabel = [[UILabel alloc] initWithFrame:CGRectMake(0, 6, stripW - 14, 38)];
    self.speedLabel.textColor = ColorHex(0x38BDF8);
    self.speedLabel.font = [UIFont boldSystemFontOfSize:34];
    self.speedLabel.textAlignment = NSTextAlignmentCenter;
    self.speedLabel.text = @"0";
    [self.speedBox addSubview:self.speedLabel];

    UILabel *unitLbl = [[UILabel alloc] initWithFrame:CGRectMake(0, 44, stripW - 14, 16)];
    unitLbl.textColor = ColorHex(0x94A3B8);
    unitLbl.font = [UIFont boldSystemFontOfSize:10];
    unitLbl.textAlignment = NSTextAlignmentCenter;
    unitLbl.text = @"km/sa";
    [self.speedBox addSubview:unitLbl];

    self.limitLabel = [[UILabel alloc] initWithFrame:CGRectMake(0, 62, stripW - 14, 15)];
    self.limitLabel.textColor = ColorHex(0xFBBF24);
    self.limitLabel.font = [UIFont boldSystemFontOfSize:10];
    self.limitLabel.textAlignment = NSTextAlignmentCenter;
    self.limitLabel.text = [NSString stringWithFormat:@"Limit: %ld", (long)self.speedLimit];
    [self.speedBox addSubview:self.limitLabel];

    self.tripLabel = [[UILabel alloc] initWithFrame:CGRectMake(0, 78, stripW - 14, 15)];
    self.tripLabel.textColor = ColorHex(0x34D399);
    self.tripLabel.font = [UIFont boldSystemFontOfSize:10];
    self.tripLabel.textAlignment = NSTextAlignmentCenter;
    self.tripLabel.text = @"K • 0.0 km";
    [self.speedBox addSubview:self.tripLabel];

    self.batteryLabel = [[UILabel alloc] initWithFrame:CGRectMake(4, 164, stripW - 8, 20)];
    self.batteryLabel.textColor = ColorHex(0x34D399);
    self.batteryLabel.font = [UIFont boldSystemFontOfSize:12];
    self.batteryLabel.textAlignment = NSTextAlignmentCenter;
    self.batteryLabel.text = @"Pil: --%";
    [strip addSubview:self.batteryLabel];

    UIButton *wifiBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    wifiBtn.frame = CGRectMake(8, 192, stripW - 16, 32);
    wifiBtn.backgroundColor = ColorHex(0x161D2B);
    wifiBtn.layer.cornerRadius = 10;
    [wifiBtn setTitle:@"Wi-Fi / IP" forState:UIControlStateNormal];
    [wifiBtn setTitleColor:ColorHex(0x38BDF8) forState:UIControlStateNormal];
    wifiBtn.titleLabel.font = [UIFont boldSystemFontOfSize:11];
    [wifiBtn addTarget:self action:@selector(showIPPopup) forControlEvents:UIControlEventTouchUpInside];
    [strip addSubview:wifiBtn];

    /* Volume + / - Controls on Left Strip */
    UIButton *volUp = [UIButton buttonWithType:UIButtonTypeSystem];
    volUp.frame = CGRectMake(8, 240, stripW - 16, 40);
    volUp.backgroundColor = ColorHex(0x1A2334);
    volUp.layer.cornerRadius = 12;
    [volUp setTitle:@"Ses +" forState:UIControlStateNormal];
    [volUp setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    volUp.titleLabel.font = [UIFont boldSystemFontOfSize:13];
    [volUp addTarget:self action:@selector(volumeUp) forControlEvents:UIControlEventTouchUpInside];
    [strip addSubview:volUp];

    UIButton *volDn = [UIButton buttonWithType:UIButtonTypeSystem];
    volDn.frame = CGRectMake(8, 288, stripW - 16, 40);
    volDn.backgroundColor = ColorHex(0x1A2334);
    volDn.layer.cornerRadius = 12;
    [volDn setTitle:@"Ses -" forState:UIControlStateNormal];
    [volDn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    volDn.titleLabel.font = [UIFont boldSystemFontOfSize:13];
    [volDn addTarget:self action:@selector(volumeDown) forControlEvents:UIControlEventTouchUpInside];
    [strip addSubview:volDn];

    UIButton *dimBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    dimBtn.frame = CGRectMake(8, H - 134, stripW - 16, 38);
    dimBtn.backgroundColor = ColorHex(0x161D2B);
    dimBtn.layer.cornerRadius = 12;
    [dimBtn setTitle:@"Parlaklık" forState:UIControlStateNormal];
    [dimBtn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    dimBtn.titleLabel.font = [UIFont boldSystemFontOfSize:11];
    [dimBtn addTarget:self action:@selector(toggleBrightness) forControlEvents:UIControlEventTouchUpInside];
    [strip addSubview:dimBtn];

    UIButton *gridBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    gridBtn.frame = CGRectMake(15, H - 82, 64, 64);
    gridBtn.backgroundColor = ColorHex(0x2563EB);
    gridBtn.layer.cornerRadius = 18;
    [gridBtn setTitle:@"⊞" forState:UIControlStateNormal];
    [gridBtn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    gridBtn.titleLabel.font = [UIFont boldSystemFontOfSize:30];
    [gridBtn addTarget:self action:@selector(toggleDrawer) forControlEvents:UIControlEventTouchUpInside];
    [strip addSubview:gridBtn];

    /* 2. RIGHT MAIN AREA (TOP MAP + BOTTOM SWIPEABLE MEDIA) */
    CGFloat rightX = stripW + 12.0;
    CGFloat rightW = W - stripW - 24.0;
    CGFloat topH = (H - 36.0) * 0.55;
    CGFloat botY = 12.0 + topH + 12.0;
    CGFloat botH = H - botY - 12.0;

    UIView *mapCard = [[UIView alloc] initWithFrame:CGRectMake(rightX, 12.0, rightW, topH)];
    mapCard.backgroundColor = ColorHex(0x131926);
    mapCard.layer.cornerRadius = 20;
    mapCard.clipsToBounds = YES;
    [self.view addSubview:mapCard];

    self.mapWebView = [[UIWebView alloc] initWithFrame:mapCard.bounds];
    self.mapWebView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.mapWebView.backgroundColor = ColorHex(0x0F172A);
    NSString *mapPath = [[NSBundle mainBundle] pathForResource:@"map" ofType:@"html"];
    if (mapPath) {
        [self.mapWebView loadRequest:[NSURLRequest requestWithURL:[NSURL fileURLWithPath:mapPath]]];
    }
    [mapCard addSubview:self.mapWebView];

    self.mapSearchField = [self makeSearchFieldWithFrame:CGRectMake(12, 12, rightW - 104, 40)
                                             placeholder:@"Nereye gidelim? (Sesli veya yazılı)"
                                                     tag:1];
    [mapCard addSubview:self.mapSearchField];

    UIButton *goBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    goBtn.frame = CGRectMake(rightW - 84, 12, 72, 40);
    goBtn.backgroundColor = ColorHex(0x2563EB);
    goBtn.layer.cornerRadius = 11;
    [goBtn setTitle:@"GİT" forState:UIControlStateNormal];
    [goBtn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    goBtn.titleLabel.font = [UIFont boldSystemFontOfSize:14];
    [goBtn addTarget:self action:@selector(searchGoogleMaps) forControlEvents:UIControlEventTouchUpInside];
    [mapCard addSubview:goBtn];

    /* 1-Tap Driving Shortcuts: Ev | Benzinlik | Market | Tema */
    CGFloat sY = topH - 46;
    [mapCard addSubview:[self makeMapShortcut:@"Ev" frame:CGRectMake(12, sY, 72, 34) bg:ColorHex(0x059669) action:@selector(goHome)]];
    [mapCard addSubview:[self makeMapShortcut:@"Benzinlik" frame:CGRectMake(90, sY, 96, 34) bg:[UIColor colorWithRed:0.06 green:0.08 blue:0.13 alpha:0.9] action:@selector(searchGasStation)]];
    [mapCard addSubview:[self makeMapShortcut:@"Market" frame:CGRectMake(192, sY, 84, 34) bg:[UIColor colorWithRed:0.06 green:0.08 blue:0.13 alpha:0.9] action:@selector(searchMarket)]];
    [mapCard addSubview:[self makeMapShortcut:@"Maps" frame:CGRectMake(282, sY, 76, 34) bg:ColorHex(0x1D4ED8) action:@selector(openGoogleMaps)]];
    [mapCard addSubview:[self makeMapShortcut:@"Tema" frame:CGRectMake(rightW - 82, sY, 70, 34) bg:[UIColor colorWithRed:0.06 green:0.08 blue:0.13 alpha:0.9] action:@selector(toggleMapStyle)]];

    /* BOTTOM SWIPEABLE CARD */
    UIView *mediaCard = [[UIView alloc] initWithFrame:CGRectMake(rightX, botY, rightW, botH)];
    mediaCard.backgroundColor = ColorHex(0x131926);
    mediaCard.layer.cornerRadius = 20;
    mediaCard.layer.borderColor = ColorHex(0x222C3D).CGColor;
    mediaCard.layer.borderWidth = 1.0;
    [self.view addSubview:mediaCard];

    self.tabYT = [UIButton buttonWithType:UIButtonTypeSystem];
    self.tabYT.frame = CGRectMake(14, 12, 100, 34);
    self.tabYT.backgroundColor = ColorHex(0xDC2626);
    self.tabYT.layer.cornerRadius = 10;
    [self.tabYT setTitle:@"YouTube" forState:UIControlStateNormal];
    [self.tabYT setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    self.tabYT.titleLabel.font = [UIFont boldSystemFontOfSize:13];
    [self.tabYT addTarget:self action:@selector(selectYouTubeSlide) forControlEvents:UIControlEventTouchUpInside];
    [mediaCard addSubview:self.tabYT];

    self.tabVLC = [UIButton buttonWithType:UIButtonTypeSystem];
    self.tabVLC.frame = CGRectMake(120, 12, 90, 34);
    self.tabVLC.backgroundColor = ColorHex(0x1E293B);
    self.tabVLC.layer.cornerRadius = 10;
    [self.tabVLC setTitle:@"VLC" forState:UIControlStateNormal];
    [self.tabVLC setTitleColor:ColorHex(0x94A3B8) forState:UIControlStateNormal];
    self.tabVLC.titleLabel.font = [UIFont boldSystemFontOfSize:13];
    [self.tabVLC addTarget:self action:@selector(selectVLCSlide) forControlEvents:UIControlEventTouchUpInside];
    [mediaCard addSubview:self.tabVLC];

    CGFloat scrollY = 54.0;
    CGFloat scrollH = botH - 80.0;
    self.mediaScrollView = [[UIScrollView alloc] initWithFrame:CGRectMake(0, scrollY, rightW, scrollH)];
    self.mediaScrollView.pagingEnabled = YES;
    self.mediaScrollView.showsHorizontalScrollIndicator = NO;
    self.mediaScrollView.delegate = self;
    self.mediaScrollView.contentSize = CGSizeMake(rightW * 2, scrollH);
    [mediaCard addSubview:self.mediaScrollView];

    /* Slide 0: YouTube */
    UIView *ytSlide = [[UIView alloc] initWithFrame:CGRectMake(0, 0, rightW, scrollH)];
    [self.mediaScrollView addSubview:ytSlide];

    self.ytSearchField = [self makeSearchFieldWithFrame:CGRectMake(14, 4, rightW - 104, 38)
                                            placeholder:@"YouTube'da şarkı ara (sesli/yazılı)..."
                                                    tag:2];
    [ytSlide addSubview:self.ytSearchField];

    UIButton *ytGo = [UIButton buttonWithType:UIButtonTypeSystem];
    ytGo.frame = CGRectMake(rightW - 82, 4, 68, 38);
    ytGo.backgroundColor = ColorHex(0xDC2626);
    ytGo.layer.cornerRadius = 10;
    [ytGo setTitle:@"ARA" forState:UIControlStateNormal];
    [ytGo setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    ytGo.titleLabel.font = [UIFont boldSystemFontOfSize:13];
    [ytGo addTarget:self action:@selector(searchYouTube) forControlEvents:UIControlEventTouchUpInside];
    [ytSlide addSubview:ytGo];

    self.ytCoverView = [[UIImageView alloc] initWithFrame:CGRectMake(14, 54, 108, 108)];
    self.ytCoverView.backgroundColor = ColorHex(0x991B1B);
    self.ytCoverView.layer.cornerRadius = 16;
    self.ytCoverView.clipsToBounds = YES;
    self.ytCoverView.contentMode = UIViewContentModeScaleAspectFill;
    [ytSlide addSubview:self.ytCoverView];

    self.ytTrackLabel = [[UILabel alloc] initWithFrame:CGRectMake(136, 58, rightW - 150, 28)];
    self.ytTrackLabel.textColor = [UIColor whiteColor];
    self.ytTrackLabel.font = [UIFont boldSystemFontOfSize:20];
    self.ytTrackLabel.text = @"YouTube Hazır";
    [ytSlide addSubview:self.ytTrackLabel];

    self.ytArtistLabel = [[UILabel alloc] initWithFrame:CGRectMake(136, 88, rightW - 150, 20)];
    self.ytArtistLabel.textColor = ColorHex(0x94A3B8);
    self.ytArtistLabel.font = [UIFont systemFontOfSize:13];
    self.ytArtistLabel.text = @"Şarkı ara veya YouTube'u aç";
    [ytSlide addSubview:self.ytArtistLabel];

    UIButton *openYT = [UIButton buttonWithType:UIButtonTypeSystem];
    openYT.frame = CGRectMake(136, 120, 155, 36);
    openYT.backgroundColor = ColorHex(0x1E293B);
    openYT.layer.cornerRadius = 10;
    [openYT setTitle:@"YouTube'u Aç" forState:UIControlStateNormal];
    [openYT setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    openYT.titleLabel.font = [UIFont boldSystemFontOfSize:13];
    [openYT addTarget:self action:@selector(openYouTube) forControlEvents:UIControlEventTouchUpInside];
    [ytSlide addSubview:openYT];

    [self addPlaybackControlsToView:ytSlide width:rightW y:(scrollH - 58) accent:ColorHex(0xDC2626)];

    /* Slide 1: VLC */
    UIView *vlcSlide = [[UIView alloc] initWithFrame:CGRectMake(rightW, 0, rightW, scrollH)];
    [self.mediaScrollView addSubview:vlcSlide];

    UIView *vlcCover = [[UIView alloc] initWithFrame:CGRectMake(16, 20, 120, 120)];
    vlcCover.backgroundColor = ColorHex(0xEA580C);
    vlcCover.layer.cornerRadius = 18;
    UILabel *vlcIcon = [[UILabel alloc] initWithFrame:vlcCover.bounds];
    vlcIcon.text = @"VLC";
    vlcIcon.textColor = [UIColor whiteColor];
    vlcIcon.font = [UIFont boldSystemFontOfSize:30];
    vlcIcon.textAlignment = NSTextAlignmentCenter;
    [vlcCover addSubview:vlcIcon];
    [vlcSlide addSubview:vlcCover];

    UILabel *vlcTitle = [[UILabel alloc] initWithFrame:CGRectMake(152, 26, rightW - 166, 28)];
    vlcTitle.textColor = [UIColor whiteColor];
    vlcTitle.font = [UIFont boldSystemFontOfSize:21];
    vlcTitle.text = @"VLC & Yerel Müzik";
    [vlcSlide addSubview:vlcTitle];

    UILabel *vlcSub = [[UILabel alloc] initWithFrame:CGRectMake(152, 58, rightW - 166, 20)];
    vlcSub.textColor = ColorHex(0x94A3B8);
    vlcSub.font = [UIFont systemFontOfSize:13];
    vlcSub.text = @"64 GB Çevrimdışı MP3 / Video";
    [vlcSlide addSubview:vlcSub];

    UIButton *openVLC = [UIButton buttonWithType:UIButtonTypeSystem];
    openVLC.frame = CGRectMake(152, 92, 150, 38);
    openVLC.backgroundColor = ColorHex(0xEA580C);
    openVLC.layer.cornerRadius = 10;
    [openVLC setTitle:@"VLC'yi Aç" forState:UIControlStateNormal];
    [openVLC setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    openVLC.titleLabel.font = [UIFont boldSystemFontOfSize:13];
    [openVLC addTarget:self action:@selector(openVLC) forControlEvents:UIControlEventTouchUpInside];
    [vlcSlide addSubview:openVLC];

    [self addPlaybackControlsToView:vlcSlide width:rightW y:(scrollH - 58) accent:ColorHex(0xEA580C)];

    self.pageControl = [[UIPageControl alloc] initWithFrame:CGRectMake(0, botH - 24, rightW, 18)];
    self.pageControl.numberOfPages = 2;
    self.pageControl.currentPage = 0;
    [mediaCard addSubview:self.pageControl];

    /* 3. APP SWITCHER DRAWER */
    self.drawerOverlay = [[UIView alloc] initWithFrame:CGRectMake(stripW, 0, W - stripW, H)];
    self.drawerOverlay.backgroundColor = [UIColor colorWithRed:0.04 green:0.05 blue:0.08 alpha:0.96];
    self.drawerOverlay.hidden = YES;
    [self.view addSubview:self.drawerOverlay];

    NSArray *titles = @[@"Google Maps", @"YouTube", @"VLC Player", @"Apple Müzik", @"Ev Adresini Ayarla", @"Kapat"];
    SEL actions[6] = {@selector(openGoogleMaps), @selector(openYouTube), @selector(openVLC), @selector(openMusic), @selector(editHomeAddress), @selector(toggleDrawer)};
    CGFloat btnW = (W - stripW - 60) / 2.0;
    for (int i = 0; i < 6; i++) {
        int col = i % 2;
        int row = i / 2;
        UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
        b.frame = CGRectMake(20 + col * (btnW + 20), 60 + row * 100, btnW, 80);
        b.backgroundColor = (i == 5) ? ColorHex(0x2563EB) : ColorHex(0x141B29);
        b.layer.cornerRadius = 18;
        [b setTitle:titles[i] forState:UIControlStateNormal];
        [b setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
        b.titleLabel.font = [UIFont boldSystemFontOfSize:17];
        [b addTarget:self action:actions[i] forControlEvents:UIControlEventTouchUpInside];
        [self.drawerOverlay addSubview:b];
    }

    /* 4. ANDROID CARPLAY NOTIFICATION BANNER */
    self.notifBanner = [[UIView alloc] initWithFrame:CGRectMake(rightX + 10, -110, rightW - 20, 82)];
    self.notifBanner.backgroundColor = [UIColor colorWithRed:0.09 green:0.13 blue:0.22 alpha:0.96];
    self.notifBanner.layer.cornerRadius = 18;
    self.notifBanner.layer.borderColor = ColorHex(0x38BDF8).CGColor;
    self.notifBanner.layer.borderWidth = 1.5;
    UITapGestureRecognizer *hideNotif = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(hideNotifBanner)];
    [self.notifBanner addGestureRecognizer:hideNotif];
    [self.view addSubview:self.notifBanner];

    self.notifTitleLabel = [[UILabel alloc] initWithFrame:CGRectMake(16, 12, rightW - 52, 24)];
    self.notifTitleLabel.textColor = ColorHex(0x38BDF8);
    self.notifTitleLabel.font = [UIFont boldSystemFontOfSize:15];
    [self.notifBanner addSubview:self.notifTitleLabel];

    self.notifBodyLabel = [[UILabel alloc] initWithFrame:CGRectMake(16, 38, rightW - 52, 34)];
    self.notifBodyLabel.textColor = [UIColor whiteColor];
    self.notifBodyLabel.font = [UIFont systemFontOfSize:14];
    self.notifBodyLabel.numberOfLines = 2;
    [self.notifBanner addSubview:self.notifBodyLabel];
}

- (UIButton *)makeMapShortcut:(NSString *)title frame:(CGRect)f bg:(UIColor *)bg action:(SEL)sel {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    b.frame = f;
    b.backgroundColor = bg;
    b.layer.cornerRadius = 10;
    [b setTitle:title forState:UIControlStateNormal];
    [b setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    b.titleLabel.font = [UIFont boldSystemFontOfSize:12];
    [b addTarget:self action:sel forControlEvents:UIControlEventTouchUpInside];
    return b;
}

- (void)addPlaybackControlsToView:(UIView *)parent width:(CGFloat)w y:(CGFloat)y accent:(UIColor *)accent {
    CGFloat pad = 14.0, gap = 10.0;
    CGFloat sideW = (w - pad * 2 - gap * 2) * 0.28;
    CGFloat playW = (w - pad * 2 - gap * 2) * 0.44;

    UIButton *prev = [UIButton buttonWithType:UIButtonTypeSystem];
    prev.frame = CGRectMake(pad, y, sideW, 48);
    prev.backgroundColor = ColorHex(0x1A2232);
    prev.layer.cornerRadius = 13;
    [prev setTitle:@"◄◄" forState:UIControlStateNormal];
    [prev setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    prev.titleLabel.font = [UIFont boldSystemFontOfSize:17];
    [prev addTarget:self action:@selector(mediaPrev) forControlEvents:UIControlEventTouchUpInside];
    [parent addSubview:prev];

    UIButton *play = [UIButton buttonWithType:UIButtonTypeSystem];
    play.frame = CGRectMake(pad + sideW + gap, y, playW, 48);
    play.backgroundColor = accent;
    play.layer.cornerRadius = 13;
    [play setTitle:@"OYNAT / DURAKLAT" forState:UIControlStateNormal];
    [play setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    play.titleLabel.font = [UIFont boldSystemFontOfSize:14];
    [play addTarget:self action:@selector(mediaTogglePlay) forControlEvents:UIControlEventTouchUpInside];
    [parent addSubview:play];

    UIButton *next = [UIButton buttonWithType:UIButtonTypeSystem];
    next.frame = CGRectMake(pad + sideW + gap + playW + gap, y, sideW, 48);
    next.backgroundColor = ColorHex(0x1A2232);
    next.layer.cornerRadius = 13;
    [next setTitle:@"►►" forState:UIControlStateNormal];
    [next setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    next.titleLabel.font = [UIFont boldSystemFontOfSize:17];
    [next addTarget:self action:@selector(mediaNext) forControlEvents:UIControlEventTouchUpInside];
    [parent addSubview:next];
}

/* Volume Controls */
- (UISlider *)systemVolumeSlider {
    for (UIView *v in self.hiddenVolumeView.subviews) {
        if ([v isKindOfClass:[UISlider class]]) return (UISlider *)v;
    }
    return nil;
}
- (void)volumeUp {
    UISlider *s = [self systemVolumeSlider];
    if (s) s.value = MIN(1.0f, s.value + 0.1f);
}
- (void)volumeDown {
    UISlider *s = [self systemVolumeSlider];
    if (s) s.value = MAX(0.0f, s.value - 0.1f);
}

/* Speed Limit & Home Address */
- (void)cycleSpeedLimit {
    if (self.speedLimit == 50) self.speedLimit = 70;
    else if (self.speedLimit == 70) self.speedLimit = 90;
    else if (self.speedLimit == 90) self.speedLimit = 110;
    else if (self.speedLimit == 110) self.speedLimit = 0;
    else self.speedLimit = 50;
    [[NSUserDefaults standardUserDefaults] setInteger:self.speedLimit forKey:@"arac_speed_limit"];
    self.limitLabel.text = (self.speedLimit > 0) ? [NSString stringWithFormat:@"Limit: %ld", (long)self.speedLimit] : @"Limit: Yok";
}

- (void)goHome {
    NSString *home = [[NSUserDefaults standardUserDefaults] stringForKey:@"arac_home_addr"];
    if (!home || home.length == 0) {
        [self editHomeAddress];
        return;
    }
    NSString *enc = [home stringByAddingPercentEncodingWithAllowedCharacters:[NSCharacterSet URLQueryAllowedCharacterSet]];
    [self openScheme:[NSString stringWithFormat:@"comgooglemaps://?daddr=%@&directionsmode=driving", enc]];
}

- (void)editHomeAddress {
    self.drawerOverlay.hidden = YES;
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"Ev Adresi"
                                                                message:@"Tek tıkla rota için ev adresinizi veya mahallenizi yazın:"
                                                         preferredStyle:UIAlertControllerStyleAlert];
    [ac addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.placeholder = @"Örn: Selçuklu, Konya";
        tf.text = [[NSUserDefaults standardUserDefaults] stringForKey:@"arac_home_addr"];
    }];
    [ac addAction:[UIAlertAction actionWithTitle:@"İptal" style:UIAlertActionStyleCancel handler:nil]];
    [ac addAction:[UIAlertAction actionWithTitle:@"Kaydet" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        NSString *txt = ac.textFields.firstObject.text;
        [[NSUserDefaults standardUserDefaults] setObject:txt forKey:@"arac_home_addr"];
    }]];
    [self presentViewController:ac animated:YES completion:nil];
}

/* Search Actions */
- (BOOL)textFieldShouldReturn:(UITextField *)textField {
    [textField resignFirstResponder];
    if (textField.tag == 1) [self searchGoogleMaps];
    else if (textField.tag == 2) [self searchYouTube];
    return YES;
}

- (void)searchGoogleMaps {
    [self.view endEditing:YES];
    NSString *q = [self.mapSearchField.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (q.length == 0) { [self openGoogleMaps]; return; }
    NSString *enc = [q stringByAddingPercentEncodingWithAllowedCharacters:[NSCharacterSet URLQueryAllowedCharacterSet]];
    [self openScheme:[NSString stringWithFormat:@"comgooglemaps://?daddr=%@&directionsmode=driving", enc]];
}
- (void)searchGasStation { [self openScheme:@"comgooglemaps://?q=benzin+istasyonu"]; }
- (void)searchMarket { [self openScheme:@"comgooglemaps://?q=market"]; }

- (void)searchYouTube {
    [self.view endEditing:YES];
    NSString *q = [self.ytSearchField.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (q.length == 0) { [self openYouTube]; return; }
    [UIPasteboard generalPasteboard].string = q;
    NSString *enc = [q stringByAddingPercentEncodingWithAllowedCharacters:[NSCharacterSet URLQueryAllowedCharacterSet]];
    [self openScheme:[NSString stringWithFormat:@"youtube://results?search_query=%@", enc]];
}

/* Android Local Notification Receiver (HTTP Port 8787) */
- (NSString *)getWifiIPAddress {
    NSString *addr = @"Bağlı Değil";
    struct ifaddrs *interfaces = NULL;
    if (getifaddrs(&interfaces) == 0) {
        struct ifaddrs *temp = interfaces;
        while (temp != NULL) {
            if (temp->ifa_addr && temp->ifa_addr->sa_family == AF_INET) {
                if ([[NSString stringWithUTF8String:temp->ifa_name] isEqualToString:@"en0"]) {
                    addr = [NSString stringWithUTF8String:inet_ntoa(((struct sockaddr_in *)temp->ifa_addr)->sin_addr)];
                }
            }
            temp = temp->ifa_next;
        }
    }
    freeifaddrs(interfaces);
    return addr;
}

- (void)showIPPopup {
    NSString *ip = [self getWifiIPAddress];
    NSString *msg = [NSString stringWithFormat:@"Android MacroDroid bildirim adresi:\nhttp://%@:8787/notify?title=BASLIK&text=MESAJ", ip];
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"Android Bildirim Köprüsü" message:msg preferredStyle:UIAlertControllerStyleAlert];
    [ac addAction:[UIAlertAction actionWithTitle:@"Tamam" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:ac animated:YES completion:nil];
}

- (void)startAndroidNotificationServer {
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_BACKGROUND, 0), ^{
        int sock = socket(AF_INET, SOCK_STREAM, 0);
        if (sock < 0) return;
        int opt = 1;
        setsockopt(sock, SOL_SOCKET, SO_REUSEADDR, &opt, sizeof(opt));
        struct sockaddr_in addr;
        memset(&addr, 0, sizeof(addr));
        addr.sin_family = AF_INET;
        addr.sin_addr.s_addr = INADDR_ANY;
        addr.sin_port = htons(8787);
        if (bind(sock, (struct sockaddr *)&addr, sizeof(addr)) < 0) { close(sock); return; }
        listen(sock, 5);
        while (1) {
            int client = accept(sock, NULL, NULL);
            if (client < 0) continue;
            char buf[2048];
            ssize_t n = read(client, buf, sizeof(buf) - 1);
            if (n > 0) {
                buf[n] = '\0';
                NSString *req = [NSString stringWithUTF8String:buf];
                NSArray *lines = [req componentsSeparatedByString:@"\r\n"];
                if (lines.count > 0) {
                    NSArray *parts = [lines[0] componentsSeparatedByString:@" "];
                    if (parts.count > 1) {
                        NSString *path = parts[1];
                        NSURLComponents *comps = [NSURLComponents componentsWithString:[@"http://localhost" stringByAppendingString:path]];
                        NSString *t = @"Android Bildirimi";
                        NSString *m = @"";
                        for (NSURLQueryItem *qi in comps.queryItems) {
                            if ([qi.name isEqualToString:@"title"] && qi.value.length > 0) t = qi.value;
                            if ([qi.name isEqualToString:@"text"] && qi.value.length > 0) m = qi.value;
                        }
                        if (m.length > 0 || ![t isEqualToString:@"Android Bildirimi"]) {
                            dispatch_async(dispatch_get_main_queue(), ^{
                                [self showNotifWithTitle:t body:m];
                            });
                        }
                    }
                }
            }
            const char *resp = "HTTP/1.1 200 OK\r\nContent-Length: 2\r\n\r\nOK";
            write(client, resp, strlen(resp));
            close(client);
        }
    });
}

- (void)showNotifWithTitle:(NSString *)title body:(NSString *)body {
    self.notifTitleLabel.text = title;
    self.notifBodyLabel.text = body;
    [UIView animateWithDuration:0.3 animations:^{
        CGRect f = self.notifBanner.frame;
        f.origin.y = 18;
        self.notifBanner.frame = f;
    }];
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(hideNotifBanner) object:nil];
    [self performSelector:@selector(hideNotifBanner) withObject:nil afterDelay:7.0];
}

- (void)hideNotifBanner {
    [UIView animateWithDuration:0.3 animations:^{
        CGRect f = self.notifBanner.frame;
        f.origin.y = -110;
        self.notifBanner.frame = f;
    }];
}

/* Timers & GPS */
- (void)startClockAndBattery {
    [self updateStatus];
    [NSTimer scheduledTimerWithTimeInterval:5.0 target:self selector:@selector(updateStatus) userInfo:nil repeats:YES];
}

- (void)updateStatus {
    NSDateFormatter *df = [[NSDateFormatter alloc] init];
    df.dateFormat = @"HH:mm";
    self.clockLabel.text = [df stringFromDate:[NSDate date]];
    float bat = [[UIDevice currentDevice] batteryLevel];
    if (bat >= 0) self.batteryLabel.text = [NSString stringWithFormat:@"Pil: %d%%", (int)(bat * 100)];
}

- (void)startGPS {
    self.locationManager = [[CLLocationManager alloc] init];
    self.locationManager.delegate = self;
    self.locationManager.desiredAccuracy = kCLLocationAccuracyBestForNavigation;
    if ([self.locationManager respondsToSelector:@selector(requestWhenInUseAuthorization)]) {
        [self.locationManager requestWhenInUseAuthorization];
    }
    [self.locationManager startUpdatingLocation];
}

- (NSString *)dirFromCourse:(double)deg {
    if (deg < 0) return @"K";
    NSArray *dirs = @[@"K", @"KD", @"D", @"GD", @"G", @"GB", @"B", @"KB"];
    NSInteger idx = ((NSInteger)llround(deg / 45.0)) % 8;
    return dirs[idx];
}

- (void)locationManager:(CLLocationManager *)manager didUpdateLocations:(NSArray *)locations {
    CLLocation *loc = [locations lastObject];
    if (!loc) return;
    if (self.lastLocation) {
        double d = [loc distanceFromLocation:self.lastLocation];
        if (d > 5.0 && d < 500.0) self.tripKm += (d / 1000.0);
    }
    self.lastLocation = loc;

    double kmh = loc.speed > 0 ? (loc.speed * 3.6) : 0;
    NSInteger sp = (NSInteger)llround(kmh);
    self.speedLabel.text = [NSString stringWithFormat:@"%ld", (long)sp];
    self.tripLabel.text = [NSString stringWithFormat:@"%@ • %.1f km", [self dirFromCourse:loc.course], self.tripKm];

    BOOL over = (self.speedLimit > 0 && sp > self.speedLimit);
    self.speedBox.backgroundColor = over ? ColorHex(0x7F1D1D) : ColorHex(0x0B101B);
    self.speedBox.layer.borderColor = over ? ColorHex(0xEF4444).CGColor : ColorHex(0x1F2A3D).CGColor;
    self.speedLabel.textColor = over ? [UIColor whiteColor] : ColorHex(0x38BDF8);

    NSString *js = [NSString stringWithFormat:@"window.updateCarLocation(%f, %f);", loc.coordinate.latitude, loc.coordinate.longitude];
    [self.mapWebView stringByEvaluatingJavaScriptFromString:js];
}

/* Media & UI Actions */
- (void)refreshNowPlaying {
    MPMediaItem *item = [[MPMusicPlayerController systemMusicPlayer] nowPlayingItem];
    if (item) {
        self.ytTrackLabel.text = item.title ?: @"Çalan Parça";
        self.ytArtistLabel.text = item.artist ?: @"Medya";
        MPMediaItemArtwork *art = item.artwork;
        if (art) self.ytCoverView.image = [art imageWithSize:CGSizeMake(108, 108)];
    }
}
- (void)mediaTogglePlay {
    MPMusicPlayerController *p = [MPMusicPlayerController systemMusicPlayer];
    if (p.playbackState == MPMusicPlaybackStatePlaying) [p pause];
    else [p play];
}
- (void)mediaNext { [[MPMusicPlayerController systemMusicPlayer] skipToNextItem]; }
- (void)mediaPrev { [[MPMusicPlayerController systemMusicPlayer] skipToPreviousItem]; }

- (void)toggleBrightness {
    self.isDimmed = !self.isDimmed;
    [UIScreen mainScreen].brightness = self.isDimmed ? 0.25 : 0.85;
}
- (void)toggleMapStyle { [self.mapWebView stringByEvaluatingJavaScriptFromString:@"window.toggleMapTheme();"]; }
- (void)toggleDrawer { self.drawerOverlay.hidden = !self.drawerOverlay.hidden; }
- (void)selectYouTubeSlide { [self.mediaScrollView setContentOffset:CGPointZero animated:YES]; }
- (void)selectVLCSlide { [self.mediaScrollView setContentOffset:CGPointMake(self.mediaScrollView.bounds.size.width, 0) animated:YES]; }

- (void)scrollViewDidScroll:(UIScrollView *)scrollView {
    NSInteger page = lround(scrollView.contentOffset.x / MAX(1.0, scrollView.bounds.size.width));
    self.pageControl.currentPage = page;
    self.tabYT.backgroundColor = (page == 0) ? ColorHex(0xDC2626) : ColorHex(0x1E293B);
    self.tabVLC.backgroundColor = (page == 1) ? ColorHex(0xEA580C) : ColorHex(0x1E293B);
}

- (void)openScheme:(NSString *)scheme {
    NSURL *u = [NSURL URLWithString:scheme];
    if (u && [[UIApplication sharedApplication] canOpenURL:u]) {
        [[UIApplication sharedApplication] openURL:u];
    }
}
- (void)openGoogleMaps { [self openScheme:@"comgooglemaps://"]; }
- (void)openYouTube { [self openScheme:@"youtube://"]; }
- (void)openVLC { [self openScheme:@"vlc://"]; }
- (void)openMusic { [self openScheme:@"music://"]; }

@end
