#import <Foundation/Foundation.h>

@interface WKThing : NSObject
+ (instancetype)shared;
+ (NSString *)edition;
- (NSString *)edition;
@end

@interface WKThing (New)
+ (NSString *)added;
@end

@interface WKView : WKThing
- (NSString *)describe;
@end
