#import <Foundation/Foundation.h>
#import <Metal/Metal.h>
int main(void) { @autoreleasepool {
id<MTLDevice> gpu=MTLCreateSystemDefaultDevice();
if (!gpu) return 2;
printf("name=%s unified=%d recommended_working_set_bytes=%llu max_buffer_bytes=%llu current_allocation_this_process=%llu\n", [[gpu name] UTF8String], (int)[gpu hasUnifiedMemory], (unsigned long long)[gpu recommendedMaxWorkingSetSize], (unsigned long long)[gpu maxBufferLength], (unsigned long long)[gpu currentAllocatedSize]);
} return 0; }
