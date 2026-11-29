/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 */

#import "CLEngine.h"
#include <ctype.h>
#include <math.h>
#include <stdlib.h>
#include <string.h>

typedef struct {
    double d;
    uint64_t u;
} CLValue;

/* An operand waiting with its operator (the left side of "3 +"). */
typedef struct {
    CLValue value;
    CLOperator op;
} CLPending;

#define CL_MAX_PENDING 64
#define CL_MAX_DEPTH 32
#define CL_MAX_DIGITS 16

typedef struct {
    CLPending pending[CL_MAX_PENDING];
    int count;
} CLFrame;

static int precedence(CLOperator op)
{
    switch (op) {
    case CLOpAnd: case CLOpOr: case CLOpXor: case CLOpNor:
        return 1;
    case CLOpShiftLeftBy: case CLOpShiftRightBy:
        return 2;
    case CLOpAdd: case CLOpSubtract:
        return 3;
    case CLOpMultiply: case CLOpDivide:
        return 4;
    case CLOpPower: case CLOpPowerOf: case CLOpRoot: case CLOpLogBase:
        return 5;
    case CLOpNone:
        break;
    }
    return 0;
}

static BOOL rightAssociative(CLOperator op)
{
    return precedence(op) == 5;
}

/* The paper tape's spelling, as the reference's tape writes it. */
static NSString *tapeSymbol(CLOperator op)
{
    switch (op) {
    case CLOpAdd: return @"+";
    case CLOpSubtract: return @"-";
    case CLOpMultiply: return @"*";
    case CLOpDivide: return @"/";
    case CLOpPower: return @"^";
    case CLOpPowerOf: return @"y^x";
    case CLOpRoot: return @"yroot";
    case CLOpLogBase: return @"logy";
    case CLOpAnd: return @"AND";
    case CLOpOr: return @"OR";
    case CLOpXor: return @"XOR";
    case CLOpNor: return @"NOR";
    case CLOpShiftLeftBy: return @"<<";
    case CLOpShiftRightBy: return @">>";
    case CLOpNone: break;
    }
    return @"";
}

static NSString *tapeFunction(CLFunction f)
{
    switch (f) {
    case CLFnNegate: return @"-(%@)";
    case CLFnPercent: return @"%@%%";
    case CLFnSquare: return @"(%@)²";
    case CLFnCube: return @"(%@)³";
    case CLFnExp: return @"e^(%@)";
    case CLFnExp10: return @"10^(%@)";
    case CLFnExp2: return @"2^(%@)";
    case CLFnReciprocal: return @"1/(%@)";
    case CLFnSqrt: return @"√(%@)";
    case CLFnCbrt: return @"∛(%@)";
    case CLFnLn: return @"ln(%@)";
    case CLFnLog10: return @"log10(%@)";
    case CLFnLog2: return @"log2(%@)";
    case CLFnFactorial: return @"(%@)!";
    case CLFnSin: return @"sin(%@)";
    case CLFnCos: return @"cos(%@)";
    case CLFnTan: return @"tan(%@)";
    case CLFnAsin: return @"asin(%@)";
    case CLFnAcos: return @"acos(%@)";
    case CLFnAtan: return @"atan(%@)";
    case CLFnSinh: return @"sinh(%@)";
    case CLFnCosh: return @"cosh(%@)";
    case CLFnTanh: return @"tanh(%@)";
    case CLFnAsinh: return @"asinh(%@)";
    case CLFnAcosh: return @"acosh(%@)";
    case CLFnAtanh: return @"atanh(%@)";
    case CLFnOnesComplement: return @"~(%@)";
    case CLFnTwosComplement: return @"-(%@)";
    case CLFnShiftLeft: return @"(%@) << 1";
    case CLFnShiftRight: return @"(%@) >> 1";
    case CLFnRotateLeft: return @"RoL(%@)";
    case CLFnRotateRight: return @"RoR(%@)";
    case CLFnByteFlip: return @"byteflip(%@)";
    case CLFnWordFlip: return @"wordflip(%@)";
    }
    return @"%@";
}

static NSString *decimalSeparator(void)
{
    NSString *s = [[NSLocale currentLocale] objectForKey:NSLocaleDecimalSeparator];
    return [s length] ? s : @".";
}

static NSString *groupingSeparator(void)
{
    NSString *s = [[NSLocale currentLocale] objectForKey:NSLocaleGroupingSeparator];
    return [s length] ? s : @",";
}

/* A double the way the display shows it: up to 15 significant digits,
 * scientific notation (1.5e20) beyond them or below 1e-9. */
static NSString *formatDouble(double v)
{
    char buf[64];
    double a = fabs(v);

    if (v == 0)
        return @"0";
    if (a >= 1e15 || a < 1e-9) {
        snprintf(buf, sizeof buf, "%.14e", v);
        /* 1.50000000000000e+20 -> 1.5e20 */
        char *e = strchr(buf, 'e');
        char mantissa[32], exponent[16];
        size_t m = (size_t)(e - buf);
        memcpy(mantissa, buf, m);
        mantissa[m] = 0;
        char *end = mantissa + m - 1;
        while (end > mantissa && *end == '0')
            *end-- = 0;
        if (*end == '.')
            *end = 0;
        snprintf(exponent, sizeof exponent, "%d", atoi(e + 1));
        return [NSString stringWithFormat:@"%se%s", mantissa, exponent];
    }
    /* 15 significant digits: 0.1 + 0.2 shows 0.3, not 0.30000000000000004. */
    snprintf(buf, sizeof buf, "%.15g", v);
    return [NSString stringWithUTF8String:buf];
}

@implementation CLEngine {
    CLFrame _frames[CL_MAX_DEPTH];
    int _depth;
    CLValue _x;
    BOOL _typing;               /* the display is the number being typed */
    NSMutableString *_entry;    /* typed decimal number: digits, '.', 'e', '-' */
    BOOL _afterOperator;        /* an operator was the last key */
    BOOL _afterEquals;          /* = was pressed and no operator since */
    BOOL _dirty;                /* something entered since the last clear */
    CLOperator _lastOp;         /* repeated by = */
    CLValue _lastOperand;
    CLValue _memory;
    BOOL _hasMemory;
    BOOL _failed;
    NSMutableString *_expr;     /* the tape's expression so far */
    NSString *_operandText;     /* the tape's text of the current value */
    NSUInteger _exprOpStart;    /* where the last operator's text begins */
    NSUInteger _parenStart[CL_MAX_DEPTH];   /* where each "(" begins */
}

- (instancetype)init
{
    if ((self = [super init])) {
        _entry = [NSMutableString new];
        _expr = [NSMutableString new];
        _operandText = @"0";
        _base = 10;
    }
    return self;
}

#pragma mark Values

- (BOOL)programmer
{
    return _mode == CLModeProgrammer;
}

- (CLValue)currentValue
{
    if (_typing && ![self programmer])
        _x.d = strtod([_entry UTF8String], NULL);
    return _x;
}

- (void)setValue:(CLValue)v
{
    _x = v;
    _typing = NO;
    if (![self programmer] && (isnan(v.d) || isinf(v.d)))
        _failed = YES;
}

- (double)doubleValue
{
    CLValue v = [self currentValue];
    return [self programmer] ? (double)(int64_t)v.u : v.d;
}

- (uint64_t)integerValue
{
    return [self currentValue].u;
}

- (void)setIntegerValue:(uint64_t)value
{
    [self start];
    _x.u = value;
    _typing = NO;
    _dirty = YES;
    _operandText = [self format:_x];
}

- (NSString *)format:(CLValue)v
{
    if ([self programmer]) {
        switch (_base) {
        case 16:
            return [NSString stringWithFormat:@"0x%llX", (unsigned long long)v.u];
        case 8:
            return [NSString stringWithFormat:@"%llo", (unsigned long long)v.u];
        default:
            return [NSString stringWithFormat:@"%lld", (long long)(int64_t)v.u];
        }
    }
    return formatDouble(v.d);
}

/* The display's form of a decimal number: the locale's separators. */
- (NSString *)localized:(NSString *)plain
{
    NSRange e = [plain rangeOfString:@"e"];
    NSString *mantissa = e.location == NSNotFound ? plain : [plain substringToIndex:e.location];
    NSString *exponent = e.location == NSNotFound ? @"" : [plain substringFromIndex:e.location];
    NSRange point = [mantissa rangeOfString:@"."];
    NSString *integer = point.location == NSNotFound ? mantissa : [mantissa substringToIndex:point.location];
    NSString *fraction = point.location == NSNotFound ? nil : [mantissa substringFromIndex:point.location + 1];

    if (_thousandsSeparators) {
        BOOL negative = [integer hasPrefix:@"-"];
        NSString *digits = negative ? [integer substringFromIndex:1] : integer;
        NSMutableString *grouped = [NSMutableString new];
        NSUInteger n = [digits length];
        for (NSUInteger i = 0; i < n; i++) {
            if (i > 0 && (n - i) % 3 == 0)
                [grouped appendString:groupingSeparator()];
            [grouped appendString:[digits substringWithRange:NSMakeRange(i, 1)]];
        }
        integer = negative ? [@"-" stringByAppendingString:grouped] : grouped;
    }
    if (fraction != nil)
        integer = [NSString stringWithFormat:@"%@%@%@", integer, decimalSeparator(), fraction];
    return [integer stringByAppendingString:exponent];
}

- (NSString *)displayString
{
    if (_failed)
        return NSLocalizedString(@"Error", nil);
    if ([self programmer])
        return [self format:_x];
    if (_typing)
        return [self localized:[_entry length] ? _entry : @"0"];
    return [self localized:formatDouble(_x.d)];
}

- (NSString *)clearTitle
{
    return _dirty ? @"C" : @"AC";
}

- (CLOperator)pendingOperator
{
    if (!_afterOperator)
        return CLOpNone;
    CLFrame *f = &_frames[_depth];
    return f->count ? f->pending[f->count - 1].op : CLOpNone;
}

- (BOOL)hasMemory
{
    return _hasMemory;
}

- (BOOL)failed
{
    return _failed;
}

#pragma mark Arithmetic

- (CLValue)apply:(CLOperator)op to:(CLValue)a and:(CLValue)b
{
    CLValue r = { 0, 0 };

    if ([self programmer]) {
        uint64_t x = a.u, y = b.u;
        switch (op) {
        case CLOpAdd: r.u = x + y; break;
        case CLOpSubtract: r.u = x - y; break;
        case CLOpMultiply: r.u = x * y; break;
        case CLOpDivide:
            if (y == 0) {
                _failed = YES;
                break;
            }
            /* Signed in decimal (as it shows), unsigned in the others. */
            if (_base == 10 && !((int64_t)x == INT64_MIN && (int64_t)y == -1))
                r.u = (uint64_t)((int64_t)x / (int64_t)y);
            else
                r.u = x / y;
            break;
        case CLOpAnd: r.u = x & y; break;
        case CLOpOr: r.u = x | y; break;
        case CLOpXor: r.u = x ^ y; break;
        case CLOpNor: r.u = ~(x | y); break;
        case CLOpShiftLeftBy: r.u = y >= 64 ? 0 : x << y; break;
        case CLOpShiftRightBy: r.u = y >= 64 ? 0 : x >> y; break;
        default: r.u = y; break;
        }
        return r;
    }
    double x = a.d, y = b.d;
    switch (op) {
    case CLOpAdd: r.d = x + y; break;
    case CLOpSubtract: r.d = x - y; break;
    case CLOpMultiply: r.d = x * y; break;
    case CLOpDivide: r.d = x / y; break;     /* x/0: inf or nan, an error */
    case CLOpPower: r.d = pow(x, y); break;
    case CLOpPowerOf: r.d = pow(y, x); break;
    case CLOpRoot:
        /* An odd root of a negative number is real. */
        if (x < 0 && fmod(y, 2) != 0 && y == floor(y))
            r.d = -pow(-x, 1 / y);
        else
            r.d = pow(x, 1 / y);
        break;
    case CLOpLogBase: r.d = log(x) / log(y); break;
    default: r.d = y; break;
    }
    return r;
}

/* The waiting operators of the current frame of at least min's precedence
 * applied to x, the right operand; right-associative ones (x^y^z) only
 * when stronger. */
- (CLValue)reduce:(CLValue)x above:(CLOperator)newOp
{
    CLFrame *f = &_frames[_depth];
    int p = newOp == CLOpNone ? 0 : precedence(newOp);

    while (f->count > 0) {
        CLPending top = f->pending[f->count - 1];
        int q = precedence(top.op);
        if (!(q > p || (q == p && newOp != CLOpNone && !rightAssociative(newOp))))
            break;
        x = [self apply:top.op to:top.value and:x];
        f->count--;
    }
    return x;
}

#pragma mark Input

/* Any key after an error starts again. */
- (void)start
{
    if (_failed)
        [self clearAll];
}

- (void)beginTyping
{
    if (!_typing) {
        [_entry setString:@""];
        _x.u = 0;
        _typing = YES;
        _afterOperator = NO;
    }
    _dirty = YES;
}

- (void)inputDigit:(unsigned)digit
{
    [self start];
    if ([self programmer]) {
        if (digit >= (unsigned)_base)
            return;
        [self beginTyping];
        uint64_t next = _x.u * (uint64_t)_base + digit;
        if (_x.u != 0 && (next - digit) / (uint64_t)_base != _x.u)
            return;                     /* 64 bits are full */
        _x.u = next;
        _operandText = [self format:_x];
        return;
    }
    if (digit > 9)
        return;
    [self beginTyping];
    NSUInteger digits = 0;
    NSRange e = [_entry rangeOfString:@"e"];
    NSString *mantissa = e.location == NSNotFound ? _entry : [_entry substringToIndex:e.location];
    for (NSUInteger i = 0; i < [mantissa length]; i++)
        if (isdigit([mantissa characterAtIndex:i]))
            digits++;
    if (e.location == NSNotFound && digits >= CL_MAX_DIGITS)
        return;
    if ([_entry isEqualToString:@"0"])
        [_entry setString:@""];
    else if ([_entry isEqualToString:@"-0"])
        [_entry setString:@"-"];
    [_entry appendFormat:@"%u", digit];
    _operandText = [_entry copy];
}

- (void)inputPoint
{
    [self start];
    if ([self programmer])
        return;
    [self beginTyping];
    if ([_entry rangeOfString:@"."].location != NSNotFound || [_entry rangeOfString:@"e"].location != NSNotFound)
        return;
    if ([_entry length] == 0 || [_entry isEqualToString:@"-"])
        [_entry appendString:@"0"];
    [_entry appendString:@"."];
    _operandText = [_entry copy];
}

- (void)inputExponent
{
    [self start];
    if ([self programmer])
        return;
    if (!_typing) {
        /* The value shown takes an exponent: 2 EE 3 is 2000. */
        NSString *shown = formatDouble(_x.d);
        [self beginTyping];
        [_entry setString:shown];
    }
    if ([_entry rangeOfString:@"e"].location != NSNotFound)
        return;
    if ([_entry length] == 0)
        [_entry setString:@"0"];
    [_entry appendString:@"e"];
    _operandText = [_entry copy];
}

- (void)inputOperator:(CLOperator)op
{
    [self start];
    CLFrame *f = &_frames[_depth];

    _afterEquals = NO;
    if (_afterOperator && f->count > 0) {
        /* Another operator in place of the one just pressed. */
        _x = f->pending[--f->count].value;
        [_expr deleteCharactersInRange:NSMakeRange(_exprOpStart, [_expr length] - _exprOpStart)];
    } else {
        [_expr appendString:_operandText];
        _x = [self currentValue];
    }
    _typing = NO;
    CLValue left = [self reduce:_x above:op];
    if (_failed)
        return;
    if (f->count < CL_MAX_PENDING)
        f->pending[f->count++] = (CLPending){ left, op };
    _x = left;
    _exprOpStart = [_expr length];
    [_expr appendFormat:@" %@ ", tapeSymbol(op)];
    _operandText = @"";
    _afterOperator = YES;
    _dirty = YES;
    if (![self programmer] && (isnan(left.d) || isinf(left.d)))
        _failed = YES;
}

- (void)inputFunction:(CLFunction)fn
{
    [self start];
    CLValue v = [self currentValue];
    CLValue r = v;
    BOOL programmer = [self programmer];

    if (fn == CLFnNegate && _typing && !programmer) {
        /* While typing, the sign of the number, or of its exponent. */
        NSRange e = [_entry rangeOfString:@"e"];
        if (e.location != NSNotFound) {
            if ([_entry length] > e.location + 1 && [_entry characterAtIndex:e.location + 1] == '-')
                [_entry deleteCharactersInRange:NSMakeRange(e.location + 1, 1)];
            else
                [_entry insertString:@"-" atIndex:e.location + 1];
        } else if ([_entry hasPrefix:@"-"])
            [_entry deleteCharactersInRange:NSMakeRange(0, 1)];
        else
            [_entry insertString:@"-" atIndex:0];
        _operandText = [_entry copy];
        return;
    }
    if (programmer) {
        uint64_t x = v.u;
        switch (fn) {
        case CLFnNegate:
        case CLFnTwosComplement: r.u = (uint64_t)0 - x; break;
        case CLFnOnesComplement: r.u = ~x; break;
        case CLFnShiftLeft: r.u = x << 1; break;
        case CLFnShiftRight: r.u = x >> 1; break;
        case CLFnRotateLeft: r.u = (x << 1) | (x >> 63); break;
        case CLFnRotateRight: r.u = (x >> 1) | (x << 63); break;
        case CLFnByteFlip:
            r.u = ((x & 0x00FF00FF00FF00FFull) << 8) | ((x >> 8) & 0x00FF00FF00FF00FFull);
            break;
        case CLFnWordFlip:
            r.u = ((x & 0x0000FFFF0000FFFFull) << 16) | ((x >> 16) & 0x0000FFFF0000FFFFull);
            break;
        default:
            return;
        }
    } else {
        double x = v.d;
        double toRadians = _radians ? 1 : M_PI / 180;
        switch (fn) {
        case CLFnNegate: r.d = -x; break;
        case CLFnPercent: {
            /* 50 + 10% is 55: a share of the operand waiting with + or -. */
            CLFrame *f = &_frames[_depth];
            CLOperator op = f->count ? f->pending[f->count - 1].op : CLOpNone;
            if (op == CLOpAdd || op == CLOpSubtract)
                r.d = f->pending[f->count - 1].value.d * x / 100;
            else
                r.d = x / 100;
            break;
        }
        case CLFnSquare: r.d = x * x; break;
        case CLFnCube: r.d = x * x * x; break;
        case CLFnExp: r.d = exp(x); break;
        case CLFnExp10: r.d = pow(10, x); break;
        case CLFnExp2: r.d = exp2(x); break;
        case CLFnReciprocal: r.d = 1 / x; break;
        case CLFnSqrt: r.d = sqrt(x); break;
        case CLFnCbrt: r.d = cbrt(x); break;
        case CLFnLn: r.d = log(x); break;
        case CLFnLog10: r.d = log10(x); break;
        case CLFnLog2: r.d = log2(x); break;
        case CLFnFactorial:
            if (x < 0 && x == floor(x))
                r.d = NAN;
            else if (x == floor(x) && x <= 170) {
                double p = 1;
                for (int i = 2; i <= (int)x; i++)
                    p *= i;
                r.d = p;
            } else
                r.d = tgamma(x + 1);
            break;
        case CLFnSin: r.d = sin(x * toRadians); break;
        case CLFnCos: r.d = cos(x * toRadians); break;
        case CLFnTan:
            /* tan 90° has no value; cos rounds to 6e-17 there. */
            if (!_radians && fmod(fabs(x), 180) == 90)
                r.d = NAN;
            else
                r.d = tan(x * toRadians);
            break;
        case CLFnAsin: r.d = asin(x) / toRadians; break;
        case CLFnAcos: r.d = acos(x) / toRadians; break;
        case CLFnAtan: r.d = atan(x) / toRadians; break;
        case CLFnSinh: r.d = sinh(x); break;
        case CLFnCosh: r.d = cosh(x); break;
        case CLFnTanh: r.d = tanh(x); break;
        case CLFnAsinh: r.d = asinh(x); break;
        case CLFnAcosh: r.d = acosh(x); break;
        case CLFnAtanh: r.d = atanh(x); break;
        default:
            return;
        }
        /* sin 180° is 0, not 1.2e-16. */
        if (fn >= CLFnSin && fn <= CLFnTan && fabs(r.d) < 1e-15)
            r.d = 0;
    }
    NSString *operand = [_operandText length] ? _operandText : [self format:v];
    _operandText = [NSString stringWithFormat:tapeFunction(fn), operand];
    [self setValue:r];
    _afterOperator = NO;
    _dirty = YES;
}

- (void)inputConstant:(CLConstant)constant
{
    [self start];
    CLValue v = { 0, 0 };

    switch (constant) {
    case CLConstPi:
        v.d = M_PI;
        _operandText = @"π";
        break;
    case CLConstE:
        v.d = M_E;
        _operandText = @"e";
        break;
    case CLConstRandom:
        v.d = (double)arc4random() / ((double)UINT32_MAX + 1);
        _operandText = formatDouble(v.d);
        break;
    }
    if ([self programmer])
        return;
    [self setValue:v];
    _afterOperator = NO;
    _dirty = YES;
}

- (void)inputMemory:(CLMemory)memory
{
    [self start];
    CLValue v = [self currentValue];
    BOOL programmer = [self programmer];

    switch (memory) {
    case CLMemoryClear:
        _memory = (CLValue){ 0, 0 };
        _hasMemory = NO;
        return;
    case CLMemoryAdd:
    case CLMemorySubtract:
        if (programmer)
            _memory.u = memory == CLMemoryAdd ? _memory.u + v.u : _memory.u - v.u;
        else
            _memory.d = memory == CLMemoryAdd ? _memory.d + v.d : _memory.d - v.d;
        _hasMemory = YES;
        /* The next digit starts a new number. */
        [self setValue:v];
        break;
    case CLMemoryRecall:
        [self setValue:_memory];
        _operandText = [self format:_memory];
        _afterOperator = NO;
        _dirty = YES;
        break;
    }
}

- (void)openParenthesis
{
    [self start];
    if (_depth + 1 >= CL_MAX_DEPTH)
        return;
    _afterEquals = NO;
    _depth++;
    _frames[_depth].count = 0;
    _parenStart[_depth] = [_expr length];
    [_expr appendString:@"("];
    _x = (CLValue){ 0, 0 };
    _typing = NO;
    _afterOperator = NO;
    _operandText = @"";
    _dirty = YES;
}

- (void)closeParenthesis
{
    [self start];
    if (_depth == 0)
        return;
    CLValue v = [self currentValue];
    /* The group becomes the operand's text: (2 + 3) * 4. */
    NSUInteger start = _parenStart[_depth];
    NSString *group = [NSString stringWithFormat:@"%@%@)", [_expr substringFromIndex:start],
        [_operandText length] ? _operandText : [self format:v]];
    [_expr deleteCharactersInRange:NSMakeRange(start, [_expr length] - start)];
    v = [self reduce:v above:CLOpNone];
    _depth--;
    [self setValue:v];
    _operandText = group;
    _afterOperator = NO;
}

- (void)equals
{
    if (_failed) {
        [self clearAll];
        return;
    }
    CLValue v = [self currentValue];
    NSString *expression;

    if (_afterEquals && _lastOp != CLOpNone && !_afterOperator) {
        /* = again: the last operation on the value shown. */
        NSString *operand = [_operandText length] ? _operandText : [self format:v];
        expression = [NSString stringWithFormat:@"%@ %@ %@", operand, tapeSymbol(_lastOp), [self format:_lastOperand]];
        v = [self apply:_lastOp to:v and:_lastOperand];
    } else {
        BOOL pending = _depth > 0 || _frames[0].count > 0;
        if (!pending) {
            [self setValue:v];
            return;
        }
        CLFrame *f = &_frames[_depth];
        if (f->count > 0) {
            _lastOp = f->pending[f->count - 1].op;
            _lastOperand = v;
        }
        /* 3 + = is 3 + 3, as on the reference. */
        [_expr appendString:[_operandText length] ? _operandText : [self format:v]];
        while (YES) {
            v = [self reduce:v above:CLOpNone];
            if (_depth == 0)
                break;
            [_expr appendString:@")"];
            _depth--;
        }
        expression = [_expr copy];
    }
    [self setValue:v];
    _frames[0].count = 0;
    _depth = 0;
    [_expr setString:@""];
    _afterOperator = NO;
    _afterEquals = YES;
    _dirty = YES;
    NSString *result = [self displayString];
    _operandText = _failed ? @"" : [self format:v];
    [_delegate engine:self finishedExpression:expression result:result];
}

- (void)clear
{
    if (!_dirty || _failed) {
        [self clearAll];
        return;
    }
    /* C: the number shown only; the operators waiting stay. */
    _x = (CLValue){ 0, 0 };
    [_entry setString:@""];
    _typing = NO;
    _operandText = @"";
    _dirty = NO;
    if (_afterOperator)
        _afterOperator = NO;
}

- (void)clearAll
{
    _depth = 0;
    _frames[0].count = 0;
    _x = (CLValue){ 0, 0 };
    [_entry setString:@""];
    [_expr setString:@""];
    _typing = NO;
    _afterOperator = NO;
    _afterEquals = NO;
    _lastOp = CLOpNone;
    _failed = NO;
    _dirty = NO;
    _operandText = @"0";
}

- (void)deleteBackward
{
    if (_failed || !_typing)
        return;
    if ([self programmer]) {
        _x.u /= (uint64_t)_base;
        _operandText = [self format:_x];
        return;
    }
    if ([_entry length])
        [_entry deleteCharactersInRange:NSMakeRange([_entry length] - 1, 1)];
    if ([_entry isEqualToString:@"-"])
        [_entry setString:@""];
    _operandText = [_entry length] ? [_entry copy] : @"0";
}

- (BOOL)inputString:(NSString *)string
{
    NSString *s = [string stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    CLValue v = { 0, 0 };
    char *end = NULL;

    if ([s length] == 0)
        return NO;
    if ([self programmer]) {
        int base = _base;
        if ([[s lowercaseString] hasPrefix:@"0x"]) {
            s = [s substringFromIndex:2];
            base = 16;
        }
        const char *c = [s UTF8String];
        if (*c == '-')
            v.u = (uint64_t)strtoll(c, &end, base);
        else
            v.u = strtoull(c, &end, base);
        if (end == c || *end != 0)
            return NO;
    } else {
        s = [s stringByReplacingOccurrencesOfString:groupingSeparator() withString:@""];
        s = [s stringByReplacingOccurrencesOfString:decimalSeparator() withString:@"."];
        const char *c = [s UTF8String];
        v.d = strtod(c, &end);
        if (end == c || *end != 0 || !isfinite(v.d))
            return NO;
    }
    [self start];
    [self setValue:v];
    _operandText = [self format:v];
    _afterOperator = NO;
    _dirty = YES;
    return YES;
}

#pragma mark Settings

- (void)setMode:(CLMode)mode
{
    if (mode == _mode)
        return;
    CLValue v = [self currentValue];
    BOOL wasProgrammer = [self programmer];

    _mode = mode;
    if ([self programmer] && !wasProgrammer)
        v.u = isfinite(v.d) && fabs(v.d) < 9.2e18 ? (uint64_t)(int64_t)trunc(v.d) : 0;
    else if (wasProgrammer && ![self programmer])
        v.d = (double)(int64_t)v.u;
    BOOL keep = !_failed;
    [self clearAll];
    if (keep) {
        _x = v;
        _operandText = [self format:v];
        _dirty = v.u != 0 || v.d != 0;
    }
    _hasMemory = NO;
    _memory = (CLValue){ 0, 0 };
}

- (void)setBase:(int)base
{
    if (base != 8 && base != 10 && base != 16)
        return;
    _base = base;
    _typing = NO;
    _operandText = [self format:_x];
}

@end
