#import "O2PDFCharWidths.h"
#import <Onyx2D/O2PDFArray.h>

@implementation O2PDFCharWidths

/* Minkar: FirstChar and LastChar are the font dictionary's numbers (-1
   when absent), and _widths holds only the 256 one-byte codes. They were
   used as they came: a LastChar past 255 (or a FirstChar past 256) wrote
   the Widths array's numbers past the object, and LastChar INT_MAX never
   stopped (i++ wrapped). Each code from 0 to 255 now takes the same entry
   as before; codes past 255 are not stored, as no one-byte code reaches
   them. */
-initWithArray:(O2PDFArray *)array firstChar:(int)firstChar lastChar:(int)lastChar missingWidth:(CGFloat)missingWidth {
   int first=(firstChar<0)?0:firstChar;
   int i;

   for(i=0;i<256;i++){
    if(i<first || i>lastChar)
     _widths[i]=missingWidth;
    else {
     O2PDFReal real=0;

     [array getNumberAtIndex:(unsigned)(i-first) value:&real];
     _widths[i]=real/1000.0;
    }
   }
   return self;
}

void O2PDFCharWidthsGetAdvances(O2PDFCharWidths *self,O2Size *advances,const uint8_t *bytes,int length) {
   int i;
   
   for(i=0;i<length;i++){
    advances[i].width=self->_widths[bytes[i]];
    advances[i].height=0;
   }
}

@end
