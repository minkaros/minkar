/* Copyright (c) 2007 Christopher J. W. Lloyd
   Modifications Copyright (c) 2026 The Minkar contributors

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */

#import <CoreGraphics/CGDataProvider.h>
#import <Onyx2D/O2DataProvider.h>

CGDataProviderRef CGDataProviderRetain(CGDataProviderRef provider) {
   return O2DataProviderRetain(provider);
}

void CGDataProviderRelease(CGDataProviderRef provider) {
   return O2DataProviderRelease(provider);
}

CGDataProviderRef CGDataProviderCreateWithURL(CFURLRef url) {
   return (url!=NULL)?O2DataProviderCreateWithURL((NSURL *)url):NULL;
}

CGDataProviderRef CGDataProviderCreateWithFilename(const char *filename) {
   return (filename!=NULL)?O2DataProviderCreateWithFilename(filename):NULL;
}

CGDataProviderRef CGDataProviderCreateWithCFData(CFDataRef data) {
   return O2DataProviderCreateWithCFData(data);
}

COREGRAPHICS_EXPORT CGDataProviderRef CGDataProviderCreateWithData(void *info,const void *data,size_t size,CGDataProviderReleaseDataCallback releaseCallback) {
   return O2DataProviderCreateWithData(info,data,size,releaseCallback);
}

COREGRAPHICS_EXPORT CFDataRef CGDataProviderCopyData(CGDataProviderRef self) {
   return (CFDataRef)O2DataProviderCopyData(self);
}


/*
 * A sequential provider: its data is read through the callbacks, from the
 * start to the end (getBytes giving 0), when it is made, and kept; then
 * the info is released. Onyx2D's providers hold their bytes, so the data
 * is not read again as it is needed: a source with no end is not one
 * this provider can take.
 */
CGDataProviderRef CGDataProviderCreateSequential(void *info,const CGDataProviderSequentialCallbacks *callbacks) {
   if(callbacks==NULL || callbacks->version!=0 || callbacks->getBytes==NULL)
    return NULL;
   CFMutableDataRef data=CFDataCreateMutable(NULL,0);
   UInt8 buffer[65536];
   size_t got;
   while(data!=NULL && (got=callbacks->getBytes(info,buffer,sizeof(buffer)))>0)
    CFDataAppendBytes(data,buffer,(CFIndex)(got<sizeof(buffer)?got:sizeof(buffer)));
   if(callbacks->releaseInfo!=NULL)
    callbacks->releaseInfo(info);
   if(data==NULL)
    return NULL;
   CGDataProviderRef provider=O2DataProviderCreateWithCFData(data);
   CFRelease(data);
   return provider;
}
