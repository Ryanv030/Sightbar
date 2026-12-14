#import <Foundation/Foundation.h>
#import <Security/Security.h>
#include "quickjs.h"
#include <time.h>
#include <stdatomic.h>

// Keep this wire interface data-only. Each request gets a fresh JS heap. There
// is no cached context, filesystem module, module resolver or native callback.
@protocol DrawingWorker
- (void)frame:(NSString *)script input:(NSData *)input reply:(void (^)(NSData *, NSString *))reply;
@end

typedef struct { uint64_t end; BOOL expired; } Budget;
static int interrupt(JSRuntime *rt, void *opaque) {
    Budget *budget = opaque;
    budget->expired |= clock_gettime_nsec_np(CLOCK_MONOTONIC) >= budget->end;
    return budget->expired;
}

static NSData *render(NSString *script, NSData *input, NSString **error) {
    NSData *body = [script dataUsingEncoding:NSUTF8StringEncoding];
    // Reuse only the bundled API source bytes. Each frame still has its own JS heap.
    static NSData *api;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSURL *url = [NSBundle.mainBundle URLForResource:@"Drawing" withExtension:@"js"];
        NSMutableData *js = url ? [NSMutableData dataWithContentsOfURL:url] : nil;
        if (js.length) {
            [js increaseLengthBy:1];
            api = [js copy];
        }
    });
    if (!body.length || body.length > 49152 || !input.length || input.length > 96 * 1024 || !api.length) {
        *error = @"Invalid drawing request.";
        return nil;
    }
    JSRuntime *rt = JS_NewRuntime();
    if (!rt) { *error = @"Unable to create the drawing runtime."; return nil; }
    JS_SetMemoryLimit(rt, 8 * 1024 * 1024);
    JS_SetMaxStackSize(rt, 192 * 1024);
    JS_SetCanBlock(rt, 0);
    Budget budget = { clock_gettime_nsec_np(CLOCK_MONOTONIC) + 30000000, NO };
    JS_SetInterruptHandler(rt, interrupt, &budget);
    JSContext *ctx = JS_NewContext(rt);
    if (!ctx) { JS_FreeRuntime(rt); *error = @"Unable to start drawing."; return nil; }
    // QuickJS requires a trailing NUL even with explicit lengths.
    NSMutableData *json = [input mutableCopy];
    [json increaseLengthBy:1];
    JSValue program = JS_Eval(ctx, api.bytes, api.length-1, "Drawing.js", JS_EVAL_TYPE_GLOBAL);
    JSValue args[2] = { JS_NewStringLen(ctx,body.bytes,body.length), JS_ParseJSON(ctx,json.bytes,input.length,"frame") };
    JSValue result = JS_EXCEPTION;
    if (JS_IsFunction(ctx, program) && !JS_IsException(args[0]) && !JS_IsException(args[1])) {
        result = JS_Call(ctx, program, JS_UNDEFINED, 2, args);
    }
    NSData *output = nil;
    if (JS_IsString(result)) {
        size_t length = 0;
        const char *bytes = JS_ToCStringLen(ctx, &length, result);
        if (bytes && length <= 131072) output = [NSData dataWithBytes:bytes length:length];
        if (bytes) JS_FreeCString(ctx, bytes);
        if (!output) *error = @"Drawing too large. Reduce detail or state.";
    } else {
        // Never pass script-controlled exception text into system messages.
        JSValue exception = JS_GetException(ctx);
        *error = @"Script error. Check the JavaScript and drawing calls.";
        if (JS_IsError(ctx,exception)) {
            JSValue name = JS_GetPropertyStr(ctx,exception,"name");
            const char *s = JS_IsString(name) ? JS_ToCString(ctx,name) : NULL;
            if (s && !strcmp(s,"SyntaxError")) *error = @"Syntax error in the drawing script.";
            if (s && !strcmp(s,"InternalError")) *error = @"Drawing exceeded a runtime limit.";
            if (s) JS_FreeCString(ctx,s);
            JS_FreeValue(ctx,name);
        }
        JS_FreeValue(ctx,exception);
    }
    JS_FreeValue(ctx,result);
    JS_FreeValue(ctx,args[0]);
    JS_FreeValue(ctx,args[1]);
    JS_FreeValue(ctx,program);
    JS_FreeContext(ctx);
    JS_FreeRuntime(rt);
    if (budget.expired) { *error = @"Drawing took too long. Simplify this frame."; return nil; }
    return output;
}

@interface Service : NSObject <NSXPCListenerDelegate, DrawingWorker>
@end
@implementation Service
- (BOOL)listener:(NSXPCListener *)listener shouldAcceptNewConnection:(NSXPCConnection *)connection {
    connection.exportedInterface = [NSXPCInterface interfaceWithProtocol:@protocol(DrawingWorker)];
    connection.exportedObject = self;
    [connection resume];
    return YES;
}
- (void)frame:(NSString *)script input:(NSData *)input reply:(void (^)(NSData *, NSString *))reply {
    @autoreleasepool {
        // Backstop for operations outside the interpreter's interrupt checks.
        // A stuck worker can be restarted independently by launchd.
        dispatch_source_t fuse = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER,0,0,
            dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0));
        dispatch_source_set_timer(fuse,dispatch_time(DISPATCH_TIME_NOW,500*NSEC_PER_MSEC),DISPATCH_TIME_FOREVER,0);
        __block atomic_bool finished = false;
        dispatch_source_set_event_handler(fuse, ^{
            if (!atomic_load(&finished)) _exit(70);
        });
        dispatch_resume(fuse);
        NSString *error = nil;
        NSData *output = render(script,input,&error);
        atomic_store(&finished, true);
        dispatch_source_cancel(fuse);
        reply(output,error);
    }
}
@end

int main(void) {
    @autoreleasepool {
        SecTaskRef me = SecTaskCreateFromSelf(NULL);
        if (!me) return 1;
        CFTypeRef enabled = SecTaskCopyValueForEntitlement(me, CFSTR("com.apple.security.app-sandbox"), NULL);
        CFRelease(me);
        if (enabled != kCFBooleanTrue) return 1;
        CFRelease(enabled);
        Service *delegate = [Service new];
        NSXPCListener *listener = NSXPCListener.serviceListener;
        listener.delegate = delegate;
        [listener resume];
    }
    return 0;
}
