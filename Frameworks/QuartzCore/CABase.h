#import <CoreFoundation/CoreFoundation.h>

#define CA_EXPORT extern

CA_EXPORT CFTimeInterval CACurrentMediaTime(void);

/* Minkar: a range of frame rates, in frames per second, and the rate
   preferred in it (API 21). Its members, from the CAFrameRateRange
   reference documentation, written from the session's knowledge of that page, without network
   access to fetch it; to be checked by the audit. */
typedef struct CAFrameRateRange {
    float minimum;
    float maximum;
    float preferred;
} CAFrameRateRange;

CA_EXPORT CAFrameRateRange CAFrameRateRangeMake(float minimum, float maximum, float preferred);
