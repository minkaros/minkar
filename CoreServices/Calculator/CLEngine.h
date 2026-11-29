/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The calculator's engine, without AppKit: what is typed, the operators
 * waiting by their precedence (2 + 3 × 4 is 14), parentheses, the memory,
 * the functions, and the programmer's 64-bit integers. It writes the
 * paper tape's lines as each calculation ends.
 */

#import <Foundation/Foundation.h>

typedef NS_ENUM(NSInteger, CLMode) {
    CLModeBasic = 0,
    CLModeScientific,
    CLModeProgrammer,
};

typedef NS_ENUM(NSInteger, CLOperator) {
    CLOpNone = 0,
    CLOpAdd, CLOpSubtract, CLOpMultiply, CLOpDivide,
    CLOpPower,          /* x^y */
    CLOpPowerOf,        /* y^x: the second operand raised to the first */
    CLOpRoot,           /* the y-th root of x */
    CLOpLogBase,        /* log of x in base y */
    CLOpAnd, CLOpOr, CLOpXor, CLOpNor,
    CLOpShiftLeftBy, CLOpShiftRightBy,
};

typedef NS_ENUM(NSInteger, CLFunction) {
    CLFnNegate = 0, CLFnPercent,
    CLFnSquare, CLFnCube, CLFnExp, CLFnExp10, CLFnExp2,
    CLFnReciprocal, CLFnSqrt, CLFnCbrt, CLFnLn, CLFnLog10, CLFnLog2, CLFnFactorial,
    CLFnSin, CLFnCos, CLFnTan, CLFnAsin, CLFnAcos, CLFnAtan,
    CLFnSinh, CLFnCosh, CLFnTanh, CLFnAsinh, CLFnAcosh, CLFnAtanh,
    /* Programmer */
    CLFnOnesComplement, CLFnTwosComplement, CLFnShiftLeft, CLFnShiftRight,
    CLFnRotateLeft, CLFnRotateRight, CLFnByteFlip, CLFnWordFlip,
};

typedef NS_ENUM(NSInteger, CLConstant) {
    CLConstPi = 0, CLConstE, CLConstRandom,
};

typedef NS_ENUM(NSInteger, CLMemory) {
    CLMemoryClear = 0, CLMemoryAdd, CLMemorySubtract, CLMemoryRecall,
};

@class CLEngine;

@protocol CLEngineDelegate <NSObject>
/* A finished calculation for the paper tape: its expression and result. */
- (void)engine:(CLEngine *)engine finishedExpression:(NSString *)expression result:(NSString *)result;
@end

@interface CLEngine : NSObject

@property (nonatomic, weak) id<CLEngineDelegate> delegate;
@property (nonatomic) CLMode mode;
/* The programmer's base: 8, 10 or 16. */
@property (nonatomic) int base;
/* Radians or degrees for the trigonometric functions. */
@property (nonatomic) BOOL radians;
@property (nonatomic) BOOL thousandsSeparators;

/* What the display shows, and the title of the clear key ("AC" or "C"). */
@property (nonatomic, readonly) NSString *displayString;
@property (nonatomic, readonly) NSString *clearTitle;
/* The operator waiting for its second operand, shown on its key. */
@property (nonatomic, readonly) CLOperator pendingOperator;
@property (nonatomic, readonly) BOOL hasMemory;
@property (nonatomic, readonly) BOOL failed;
/* The programmer's value, whatever is typed so far. */
@property (nonatomic) uint64_t integerValue;
@property (nonatomic, readonly) double doubleValue;

- (void)inputDigit:(unsigned)digit;
- (void)inputPoint;
- (void)inputExponent;              /* EE */
- (void)inputOperator:(CLOperator)op;
- (void)inputFunction:(CLFunction)function;
- (void)inputConstant:(CLConstant)constant;
- (void)inputMemory:(CLMemory)memory;
- (void)openParenthesis;
- (void)closeParenthesis;
- (void)equals;
- (void)clear;                      /* C, then AC */
- (void)clearAll;
- (void)deleteBackward;
/* A pasted number, in the display's form; NO when it is not one. */
- (BOOL)inputString:(NSString *)string;

@end
