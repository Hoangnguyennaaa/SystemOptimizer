#import <UIKit/UIKit.h>

typedef struct {
    BOOL isLandscape;
    BOOL isSplitLandscape;
    NSUInteger columns;
    NSUInteger rows;
    UIEdgeInsets insets;
    CGFloat centerGutter;
} DuoGridMetrics;

@interface DuoLayoutManager : NSObject

+ (instancetype)shared;

- (DuoGridMetrics)metricsForBounds:(CGRect)bounds orientation:(NSInteger)orientation;
- (UIEdgeInsets)layoutInsetsForIconListView:(UIView *)listView
                                orientation:(NSInteger)orientation
                             originalInsets:(UIEdgeInsets)originalInsets;
- (NSUInteger)columnsForOrientation:(NSInteger)orientation;
- (NSUInteger)rowsForOrientation:(NSInteger)orientation;

- (void)enforceColumnAlignedLayoutOnListView:(UIView *)listView;
- (void)animateRotationForRootFolderView:(UIView *)rootFolderView
                                  toSize:(CGSize)size
                             coordinator:(id<UIViewControllerTransitionCoordinator>)coordinator;

@end
