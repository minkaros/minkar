#import <CoreFoundation/CoreFoundation.h>

#define CA_EXPORT extern

CA_EXPORT CFTimeInterval CACurrentMediaTime(void);

/* Minkar: a range of frame rates, in frames per second, and the rate
   preferred in it (API 21). Its members, from the CAFrameRateRange
   reference documentation, written from the session's knowledge of that
   page, without network access to fetch it; to be checked by the audit. */
typedef struct CAFrameRateRange {
    float minimum;
    float maximum;
    float preferred;
} CAFrameRateRange;

CA_EXPORT CAFrameRateRange CAFrameRateRangeMake(float minimum, float maximum, float preferred);

/* Minkar: the default range (its name from the CAFrameRateRange reference
   documentation; see the definition for its value), and whether two
   ranges are the same (their three members equal), from the
   CAFrameRateRangeIsEqualToRange page; both API 21, written from the
   session's knowledge of those pages, without network access to fetch
   them; to be checked by the audit. */
CA_EXPORT const CAFrameRateRange CAFrameRateRangeDefault;
CA_EXPORT bool CAFrameRateRangeIsEqualToRange(CAFrameRateRange range, CAFrameRateRange other);
