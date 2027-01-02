#import <Foundation/Foundation.h>

@interface WKThing : NSObject
+ (instancetype)shared;
+ (NSString *)edition;
- (NSString *)edition;
- (NSString *)inherited;
@end

@interface WKThing (New)
+ (NSString *)added;
@end

// For TsumugiTestHooks.m. Only the old framework has "removed", and in the new one the class has its own "inherited".
@interface WKHooked : WKThing
+ (NSString *)kind;
- (NSString *)greet:(NSString *)name;
- (NSString *)swapped;
- (NSString *)chained;
- (NSString *)captured;
@end

@interface WKHooked (Old)
- (NSString *)removed;
@end

@interface WKView : WKThing
- (NSString *)describe;
@end

// One class for each of the libraries in TsumugiTestRacer.m, so that each needs a stand-in nobody has made yet.
#define TSUMUGI_RACED(X) X(WKRaced0) X(WKRaced1) X(WKRaced2) X(WKRaced3) X(WKRaced4) X(WKRaced5) X(WKRaced6) X(WKRaced7)
#define TSUMUGI_RACED_INTERFACE(name) \
	@interface name : WKThing \
	@end

TSUMUGI_RACED(TSUMUGI_RACED_INTERFACE)
