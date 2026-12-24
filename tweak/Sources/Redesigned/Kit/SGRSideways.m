#import "Core/SGCore.h"
#import "SGRSideways.h"
#import "SGRHeaderInfo.h"
#import "SGRTokens.h"
#import <objc/runtime.h>

// No phone is this wide upright (440pt at most), and none is narrower on its side (667pt at least).
static const CGFloat kSidewaysWidth = 500;
// The short side of a window on a folding iPhone's inner display: no other iPhone window reaches it (440pt at most),
// and half of the inner display in Split View (about 385pt) does not either.
static const CGFloat kInnerShortSide = 600, kInnerCover = 260;
static BOOL sg_seenInner;
// The cover, level with the back button, and what is left under it before the first song: with 20pt, a playlist's bar
// began to show its title before the page was scrolled (from a header of 247pt down, 9.2.10, 2026-12-22).
static const CGFloat kCover = 200, kCoverBelow = 24, kCoverGap = 28;
// How far in the text of Spotify's column of songs is (9.2.10, 2026-12-22).
static const CGFloat kColumnInset = 16;
const CGFloat SGRSidewaysCornerTop = 24;

BOOL SGRAppTurns(void) {
    static BOOL on;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ on = SGHidden(SGRKeyAppLandscape) && UIDevice.currentDevice.userInterfaceIdiom == UIUserInterfaceIdiomPhone; });
    return on;
}

BOOL SGRInnerSize(CGSize size) {
    if (UIDevice.currentDevice.userInterfaceIdiom != UIUserInterfaceIdiomPhone) return NO;
    if (MIN(size.width, size.height) < kInnerShortSide) return NO;
    sg_seenInner = YES;
    return YES;
}

BOOL SGRInnerDisplay(void) {
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        // Not an external display's scene, which can be any size.
        if (![scene isKindOfClass:UIWindowScene.class] || ![scene.session.role isEqualToString:UIWindowSceneSessionRoleApplication]) continue;
        if (SGRInnerSize(((UIWindowScene *)scene).coordinateSpace.bounds.size)) return YES;
    }
    return NO;
}

BOOL SGRMayBeWide(void) {
    return SGRAppTurns() || sg_seenInner || SGRInnerDisplay();
}

BOOL SGRSidewaysWidth(CGFloat width) {
    return width > kSidewaysWidth && (SGRAppTurns() || SGRInnerDisplay());
}

BOOL SGRSidewaysShort(UIView *view) {
    return SGRSideways(view) && !SGRInnerDisplay();
}

BOOL SGRSideways(UIView *view) {
    return SGRSidewaysWidth(view.bounds.size.width);
}

UIEdgeInsets SGRSideInsets(UIView *view) {
    // The window's: a page that turned under the player has its own only after its last pass.
    UIEdgeInsets safe = SGRSideways(view) ? view.window.safeAreaInsets : UIEdgeInsetsZero;
    return UIEdgeInsetsMake(0, safe.left, 0, safe.right);
}

CGFloat SGRSidewaysCornerSide(UIView *page) {
    return MAX(16, (page.window ?: page).safeAreaInsets.left - 24);
}

static CGFloat coverSide(void) {
    if (SGRInnerDisplay()) return kInnerCover;
    CGSize screen = UIScreen.mainScreen.bounds.size;
    return round(MIN(kCover, MIN(screen.width, screen.height) / 2));
}

CGFloat SGRSidewaysHeaderHeight(void) {
    return SGRSidewaysCornerTop + coverSide() + kCoverBelow;
}

SGRSidewaysHeader SGRSidewaysHeaderIn(UIView *header) {
    CGFloat width = header.bounds.size.width, side = coverSide();
    UIEdgeInsets safe = (header.window ?: header).safeAreaInsets;
    CGFloat edge = (width - MIN(SGRHeaderColumn, width - safe.left - safe.right)) / 2 + kColumnInset;
    // In line with the songs, or past the back button where the column starts under it.
    CGFloat corner = SGRSidewaysCornerSide(header) + SGRGlassCircleSize + kColumnInset;
    CGRect cover = CGRectMake(round(MAX(edge, corner)), SGRSidewaysCornerTop, side, side);
    CGFloat x = CGRectGetMaxX(cover) + kCoverGap;
    CGRect text = CGRectMake(x, CGRectGetMinY(cover), MAX(0, width - MAX(edge, corner) - x), side + SGRHeaderInfoBottom);
    if (header.effectiveUserInterfaceLayoutDirection == UIUserInterfaceLayoutDirectionRightToLeft) {
        cover.origin.x = width - CGRectGetMaxX(cover);
        text.origin.x = width - CGRectGetMaxX(text);
    }
    return (SGRSidewaysHeader){cover, text};
}

CGRect SGRSidewaysCoverIn(UIView *header) {
    return SGRSideways(header) ? SGRSidewaysHeaderIn(header).cover : CGRectZero;
}

void SGRForgetSideways(UIView *header, void (^forget)(void)) {
    static char kWasKey;
    BOOL sideways = SGRSideways(header), was = objc_getAssociatedObject(header, &kWasKey) != nil;
    if (sideways == was) return;
    objc_setAssociatedObject(header, &kWasKey, sideways ? @YES : nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (sideways) return;
    forget();
    __weak UIView *weakHeader = header;
    void (^again)(void) = ^{
        if (!weakHeader || SGRSideways(weakHeader)) return;
        forget();
        // Up to the page: Spotify observes an album's header, which then no longer tells of its own passes.
        for (UIView *up = weakHeader; up; up = up.superview) [up setNeedsLayout];
    };
    dispatch_async(dispatch_get_main_queue(), again);
    // An album's header has its height back only late in the turn.
    [header.window.rootViewController.transitionCoordinator animateAlongsideTransition:nil completion:^(id<UIViewControllerTransitionCoordinatorContext> context) { again(); }];
}
