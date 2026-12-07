#import "DashboardViewController.h"

static UIColor *ColorHex(NSUInteger rgb) {
    return [UIColor colorWithRed:((rgb >> 16) & 0xFF) / 255.0
                           green:((rgb >> 8) & 0xFF) / 255.0
                            blue:(rgb & 0xFF) / 255.0
                           alpha:1.0];
}

@interface DashboardViewController () <UITextFieldDelegate>
@property (strong, nonatomic) CLLocationManager *locationManager;
@property (strong, nonatomic) UILabel *clockLabel;
@property (strong, nonatomic) UILabel *speedLabel;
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
@property (assign, nonatomic) BOOL isDimmed;
@end

@implementation DashboardViewController

- (BOOL)prefersStatusBarHidden { return YES; }
- (UIInterfaceOrientationMask)supportedInterfaceOrientations { return UIInterfaceOrientationMaskPortrait; }

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = ColorHex(0x0B0E14);
    [[UIDevice currentDevice] setBatteryMonitoringEnabled:YES];

    [self buildLayout];
    [self startClockAndBattery];
    [self startGPS];
    [self refreshNowPlaying];

    UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(dismissKeyboard)];
    tap.cancelsTouchesInView = NO;
    [self.view addGestureRecognizer:tap];

    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(refreshNowPlaying)
                                                 name:MPMusicPlayerControllerNowPlayingItemDidChangeNotification
                                               object:nil];
    [[MPMusicPlayerController systemMusicPlayer] beginGeneratingPlaybackNotifications];
}

- (void)dismissKeyboard {
    [self.view endEditing:YES];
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
    CGFloat stripW = 92.0;

    /* 1. LEFT VERTICAL STRIP */
    UIView *strip = [[UIView alloc] initWithFrame:CGRectMake(0, 0, stripW, H)];
    strip.backgroundColor = ColorHex(0x111622);
    strip.autoresizingMask = UIViewAutoresizingFlexibleHeight;
    [self.view addSubview:strip];

    self.clockLabel = [[UILabel alloc] initWithFrame:CGRectMake(4, 22, stripW - 8, 30)];
    self.clockLabel.textColor = [UIColor whiteColor];
    self.clockLabel.font = [UIFont boldSystemFontOfSize:24];
    self.clockLabel.textAlignment = NSTextAlignmentCenter;
    self.clockLabel.text = @"--:--";
    [strip addSubview:self.clockLabel];

    UIView *speedBox = [[UIView alloc] initWithFrame:CGRectMake(8, 68, stripW - 16, 74)];
    speedBox.backgroundColor = ColorHex(0x0B101B);
    speedBox.layer.cornerRadius = 14;
    speedBox.layer.borderColor = ColorHex(0x1F2A3D).CGColor;
    speedBox.layer.borderWidth = 1.0;
    [strip addSubview:speedBox];

    self.speedLabel = [[UILabel alloc] initWithFrame:CGRectMake(0, 10, stripW - 16, 36)];
    self.speedLabel.textColor = ColorHex(0x38BDF8);
    self.speedLabel.font = [UIFont boldSystemFontOfSize:32];
    self.speedLabel.textAlignment = NSTextAlignmentCenter;
    self.speedLabel.text = @"0";
    [speedBox addSubview:self.speedLabel];

    UILabel *unitLbl = [[UILabel alloc] initWithFrame:CGRectMake(0, 48, stripW - 16, 18)];
    unitLbl.textColor = ColorHex(0x94A3B8);
    unitLbl.font = [UIFont boldSystemFontOfSize:11];
    unitLbl.textAlignment = NSTextAlignmentCenter;
    unitLbl.text = @"km/sa";
    [speedBox addSubview:unitLbl];

    self.batteryLabel = [[UILabel alloc] initWithFrame:CGRectMake(6, 160, stripW - 12, 24)];
    self.batteryLabel.textColor = ColorHex(0x34D399);
    self.batteryLabel.font = [UIFont boldSystemFontOfSize:13];
    self.batteryLabel.textAlignment = NSTextAlignmentCenter;
    self.batteryLabel.text = @"Pil: --%";
    [strip addSubview:self.batteryLabel];

    UILabel *wifiLbl = [[UILabel alloc] initWithFrame:CGRectMake(8, 198, stripW - 16, 32)];
    wifiLbl.backgroundColor = ColorHex(0x161D2B);
    wifiLbl.layer.cornerRadius = 10;
    wifiLbl.clipsToBounds = YES;
    wifiLbl.textColor = ColorHex(0x38BDF8);
    wifiLbl.font = [UIFont boldSystemFontOfSize:11];
    wifiLbl.textAlignment = NSTextAlignmentCenter;
    wifiLbl.text = @"Wi-Fi";
    [strip addSubview:wifiLbl];

    UILabel *btLbl = [[UILabel alloc] initWithFrame:CGRectMake(8, 238, stripW - 16, 32)];
    btLbl.backgroundColor = ColorHex(0x161D2B);
    btLbl.layer.cornerRadius = 10;
    btLbl.clipsToBounds = YES;
    btLbl.textColor = ColorHex(0x38BDF8);
    btLbl.font = [UIFont boldSystemFontOfSize:11];
    btLbl.textAlignment = NSTextAlignmentCenter;
    btLbl.text = @"Bluetooth";
    [strip addSubview:btLbl];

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
    gridBtn.frame = CGRectMake(14, H - 82, 64, 64);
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

    /* Google Maps Search Bar */
    self.mapSearchField = [self makeSearchFieldWithFrame:CGRectMake(12, 12, rightW - 104, 40)
                                             placeholder:@"Nereye gidelim? (Klavyeden sesli söyle)"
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

    /* Quick Map Shortcuts at bottom of Map Card */
    UIButton *gasBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    gasBtn.frame = CGRectMake(12, topH - 46, 110, 34);
    gasBtn.backgroundColor = [UIColor colorWithRed:0.06 green:0.08 blue:0.13 alpha:0.88];
    gasBtn.layer.cornerRadius = 10;
    [gasBtn setTitle:@"Benzinlik" forState:UIControlStateNormal];
    [gasBtn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    gasBtn.titleLabel.font = [UIFont boldSystemFontOfSize:12];
    [gasBtn addTarget:self action:@selector(searchGasStation) forControlEvents:UIControlEventTouchUpInside];
    [mapCard addSubview:gasBtn];

    UIButton *gmapsBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    gmapsBtn.frame = CGRectMake(130, topH - 46, 130, 34);
    gmapsBtn.backgroundColor = ColorHex(0x1D4ED8);
    gmapsBtn.layer.cornerRadius = 10;
    [gmapsBtn setTitle:@"Google Maps Aç" forState:UIControlStateNormal];
    [gmapsBtn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    gmapsBtn.titleLabel.font = [UIFont boldSystemFontOfSize:12];
    [gmapsBtn addTarget:self action:@selector(openGoogleMaps) forControlEvents:UIControlEventTouchUpInside];
    [mapCard addSubview:gmapsBtn];

    UIButton *styleBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    styleBtn.frame = CGRectMake(rightW - 88, topH - 46, 76, 34);
    styleBtn.backgroundColor = [UIColor colorWithRed:0.06 green:0.08 blue:0.13 alpha:0.88];
    styleBtn.layer.cornerRadius = 10;
    [styleBtn setTitle:@"Tema" forState:UIControlStateNormal];
    [styleBtn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    styleBtn.titleLabel.font = [UIFont boldSystemFontOfSize:12];
    [styleBtn addTarget:self action:@selector(toggleMapStyle) forControlEvents:UIControlEventTouchUpInside];
    [mapCard addSubview:styleBtn];

    /* BOTTOM SWIPEABLE CARD (YOUTUBE <-> VLC) */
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

    /* Slide 0: YouTube Search + Cover + Media Controls */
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

    self.ytCoverView = [[UIImageView alloc] initWithFrame:CGRectMake(14, 54, 110, 110)];
    self.ytCoverView.backgroundColor = ColorHex(0x991B1B);
    self.ytCoverView.layer.cornerRadius = 16;
    self.ytCoverView.clipsToBounds = YES;
    self.ytCoverView.contentMode = UIViewContentModeScaleAspectFill;
    [ytSlide addSubview:self.ytCoverView];

    self.ytTrackLabel = [[UILabel alloc] initWithFrame:CGRectMake(138, 60, rightW - 152, 28)];
    self.ytTrackLabel.textColor = [UIColor whiteColor];
    self.ytTrackLabel.font = [UIFont boldSystemFontOfSize:20];
    self.ytTrackLabel.text = @"YouTube Hazır";
    [ytSlide addSubview:self.ytTrackLabel];

    self.ytArtistLabel = [[UILabel alloc] initWithFrame:CGRectMake(138, 90, rightW - 152, 20)];
    self.ytArtistLabel.textColor = ColorHex(0x94A3B8);
    self.ytArtistLabel.font = [UIFont systemFontOfSize:13];
    self.ytArtistLabel.text = @"Yukarıdan şarkı arat veya YouTube'u aç";
    [ytSlide addSubview:self.ytArtistLabel];

    UIButton *openYT = [UIButton buttonWithType:UIButtonTypeSystem];
    openYT.frame = CGRectMake(138, 122, 165, 36);
    openYT.backgroundColor = ColorHex(0x1E293B);
    openYT.layer.cornerRadius = 10;
    [openYT setTitle:@"YouTube'u Aç" forState:UIControlStateNormal];
    [openYT setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    openYT.titleLabel.font = [UIFont boldSystemFontOfSize:13];
    [openYT addTarget:self action:@selector(openYouTube) forControlEvents:UIControlEventTouchUpInside];
    [ytSlide addSubview:openYT];

    [self addPlaybackControlsToView:ytSlide width:rightW y:(scrollH - 60) accent:ColorHex(0xDC2626)];

    /* Slide 1: VLC Offline Media */
    UIView *vlcSlide = [[UIView alloc] initWithFrame:CGRectMake(rightW, 0, rightW, scrollH)];
    [self.mediaScrollView addSubview:vlcSlide];

    UIView *vlcCover = [[UIView alloc] initWithFrame:CGRectMake(16, 20, 124, 124)];
    vlcCover.backgroundColor = ColorHex(0xEA580C);
    vlcCover.layer.cornerRadius = 18;
    UILabel *vlcIcon = [[UILabel alloc] initWithFrame:vlcCover.bounds];
    vlcIcon.text = @"VLC";
    vlcIcon.textColor = [UIColor whiteColor];
    vlcIcon.font = [UIFont boldSystemFontOfSize:30];
    vlcIcon.textAlignment = NSTextAlignmentCenter;
    [vlcCover addSubview:vlcIcon];
    [vlcSlide addSubview:vlcCover];

    UILabel *vlcTitle = [[UILabel alloc] initWithFrame:CGRectMake(156, 26, rightW - 170, 28)];
    vlcTitle.textColor = [UIColor whiteColor];
    vlcTitle.font = [UIFont boldSystemFontOfSize:21];
    vlcTitle.text = @"VLC & Yerel Müzik";
    [vlcSlide addSubview:vlcTitle];

    UILabel *vlcSub = [[UILabel alloc] initWithFrame:CGRectMake(156, 58, rightW - 170, 20)];
    vlcSub.textColor = ColorHex(0x94A3B8);
    vlcSub.font = [UIFont systemFontOfSize:13];
    vlcSub.text = @"64 GB Çevrimdışı MP3 / Video";
    [vlcSlide addSubview:vlcSub];

    UIButton *openVLC = [UIButton buttonWithType:UIButtonTypeSystem];
    openVLC.frame = CGRectMake(156, 94, 150, 38);
    openVLC.backgroundColor = ColorHex(0xEA580C);
    openVLC.layer.cornerRadius = 10;
    [openVLC setTitle:@"VLC'yi Aç" forState:UIControlStateNormal];
    [openVLC setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    openVLC.titleLabel.font = [UIFont boldSystemFontOfSize:13];
    [openVLC addTarget:self action:@selector(openVLC) forControlEvents:UIControlEventTouchUpInside];
    [vlcSlide addSubview:openVLC];

    [self addPlaybackControlsToView:vlcSlide width:rightW y:(scrollH - 60) accent:ColorHex(0xEA580C)];

    self.pageControl = [[UIPageControl alloc] initWithFrame:CGRectMake(0, botH - 24, rightW, 18)];
    self.pageControl.numberOfPages = 2;
    self.pageControl.currentPage = 0;
    [mediaCard addSubview:self.pageControl];

    /* 3. APP SWITCHER DRAWER */
    self.drawerOverlay = [[UIView alloc] initWithFrame:CGRectMake(stripW, 0, W - stripW, H)];
    self.drawerOverlay.backgroundColor = [UIColor colorWithRed:0.04 green:0.05 blue:0.08 alpha:0.96];
    self.drawerOverlay.hidden = YES;
    [self.view addSubview:self.drawerOverlay];

    NSArray *titles = @[@"Google Maps", @"YouTube", @"VLC Player", @"Apple Müzik", @"Kapat"];
    SEL actions[5] = {@selector(openGoogleMaps), @selector(openYouTube), @selector(openVLC), @selector(openMusic), @selector(toggleDrawer)};
    CGFloat btnW = (W - stripW - 60) / 2.0;
    for (int i = 0; i < 5; i++) {
        int col = i % 2;
        int row = i / 2;
        UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
        b.frame = CGRectMake(20 + col * (btnW + 20), 60 + row * 100, btnW, 80);
        b.backgroundColor = (i == 4) ? ColorHex(0x2563EB) : ColorHex(0x141B29);
        b.layer.cornerRadius = 18;
        [b setTitle:titles[i] forState:UIControlStateNormal];
        [b setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
        b.titleLabel.font = [UIFont boldSystemFontOfSize:18];
        [b addTarget:self action:actions[i] forControlEvents:UIControlEventTouchUpInside];
        [self.drawerOverlay addSubview:b];
    }
}

- (void)addPlaybackControlsToView:(UIView *)parent width:(CGFloat)w y:(CGFloat)y accent:(UIColor *)accent {
    CGFloat pad = 14.0;
    CGFloat gap = 10.0;
    CGFloat sideW = (w - pad * 2 - gap * 2) * 0.28;
    CGFloat playW = (w - pad * 2 - gap * 2) * 0.44;

    UIButton *prev = [UIButton buttonWithType:UIButtonTypeSystem];
    prev.frame = CGRectMake(pad, y, sideW, 50);
    prev.backgroundColor = ColorHex(0x1A2232);
    prev.layer.cornerRadius = 13;
    [prev setTitle:@"◄◄" forState:UIControlStateNormal];
    [prev setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    prev.titleLabel.font = [UIFont boldSystemFontOfSize:17];
    [prev addTarget:self action:@selector(mediaPrev) forControlEvents:UIControlEventTouchUpInside];
    [parent addSubview:prev];

    UIButton *play = [UIButton buttonWithType:UIButtonTypeSystem];
    play.frame = CGRectMake(pad + sideW + gap, y, playW, 50);
    play.backgroundColor = accent;
    play.layer.cornerRadius = 13;
    [play setTitle:@"OYNAT / DURAKLAT" forState:UIControlStateNormal];
    [play setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    play.titleLabel.font = [UIFont boldSystemFontOfSize:14];
    [play addTarget:self action:@selector(mediaTogglePlay) forControlEvents:UIControlEventTouchUpInside];
    [parent addSubview:play];

    UIButton *next = [UIButton buttonWithType:UIButtonTypeSystem];
    next.frame = CGRectMake(pad + sideW + gap + playW + gap, y, sideW, 50);
    next.backgroundColor = ColorHex(0x1A2232);
    next.layer.cornerRadius = 13;
    [next setTitle:@"►►" forState:UIControlStateNormal];
    [next setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    next.titleLabel.font = [UIFont boldSystemFontOfSize:17];
    [next addTarget:self action:@selector(mediaNext) forControlEvents:UIControlEventTouchUpInside];
    [parent addSubview:next];
}

/* Search Actions -> Direct Google Maps & YouTube Launch */
- (BOOL)textFieldShouldReturn:(UITextField *)textField {
    [textField resignFirstResponder];
    if (textField.tag == 1) [self searchGoogleMaps];
    else if (textField.tag == 2) [self searchYouTube];
    return YES;
}

- (void)searchGoogleMaps {
    [self.view endEditing:YES];
    NSString *q = [self.mapSearchField.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (q.length == 0) {
        [self openGoogleMaps];
        return;
    }
    NSString *enc = [q stringByAddingPercentEncodingWithAllowedCharacters:[NSCharacterSet URLQueryAllowedCharacterSet]];
    NSString *urlStr = [NSString stringWithFormat:@"comgooglemaps://?daddr=%@&directionsmode=driving", enc];
    [self openScheme:urlStr];
}

- (void)searchGasStation {
    [self openScheme:@"comgooglemaps://?q=benzin+istasyonu"];
}

- (void)searchYouTube {
    [self.view endEditing:YES];
    NSString *q = [self.ytSearchField.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (q.length == 0) {
        [self openYouTube];
        return;
    }
    NSString *enc = [q stringByAddingPercentEncodingWithAllowedCharacters:[NSCharacterSet URLQueryAllowedCharacterSet]];
    NSString *urlStr = [NSString stringWithFormat:@"youtube://www.youtube.com/results?search_query=%@", enc];
    [self openScheme:urlStr];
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
    if (bat >= 0) {
        self.batteryLabel.text = [NSString stringWithFormat:@"Pil: %d%%", (int)(bat * 100)];
    }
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

- (void)locationManager:(CLLocationManager *)manager didUpdateLocations:(NSArray *)locations {
    CLLocation *loc = [locations lastObject];
    if (!loc) return;
    double kmh = loc.speed > 0 ? (loc.speed * 3.6) : 0;
    self.speedLabel.text = [NSString stringWithFormat:@"%d", (int)round(kmh)];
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
        if (art) self.ytCoverView.image = [art imageWithSize:CGSizeMake(110, 110)];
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
