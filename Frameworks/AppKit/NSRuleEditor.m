#import <AppKit/NSRuleEditor.h>
#import <Foundation/NSRaise.h>

@implementation NSRuleEditor

-initWithCoder:(NSCoder *)coder {
   [super initWithCoder:coder];
   
   return self;
}

-(void)encodeWithCoder:(NSCoder*)coder {
}

-(NSRuleEditorNestingMode)nestingMode {
   return _nestingMode;
}

-(void)setNestingMode:(NSRuleEditorNestingMode)mode {
   _nestingMode=mode;
}

-(BOOL)canRemoveAllRows {
   return _canRemoveAllRows;
}

-(void)setCanRemoveAllRows:(BOOL)value {
   _canRemoveAllRows=value;
}

-(void)addRow:(id)sender {
   NSUnimplementedMethod();
}
@end
