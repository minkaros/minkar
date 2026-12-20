/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The Core Image Kernel Language (CIKernelLanguage.h): a recursive
 * descent parser into a tree whose names are resolved when it is parsed
 * (variables to slots of their function's frame, calls to built-ins or
 * functions of the program), and an interpreter of that tree.
 *
 * What it takes: kernel routines and the functions they call; the types
 * float, int, bool, vec2, vec3, vec4, sampler, __sample and __color;
 * declarations, assignment (=, +=, -=, *=, /=), ++ and --, if, for,
 * while, break, continue and return; the arithmetic, comparison, logical
 * and conditional operators; constructors; swizzles (xyzw, rgba, stpq);
 * and the built-ins below. Anything else (matrices, the preprocessor,
 * out parameters) is an error the caller is told, never run wrongly.
 */

#include "CIKernelLanguage.h"
#include <ctype.h>
#include <math.h>
#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define kMaxParameters 32
#define kMaxScope 512
#define kMaxIterations (1 << 20)
#define kMaxDepth 64

/* ---- The tree ---- */

enum {
    N_NUM = 1, N_VAR, N_SWIZZLE, N_BINARY, N_UNARY, N_AND, N_OR, N_COND, N_ASSIGN,
    N_INCDEC, N_BUILTIN, N_CALL, N_CONSTRUCT,
    S_BLOCK, S_DECL, S_EXPR, S_IF, S_FOR, S_RETURN, S_BREAK, S_CONTINUE
};

enum { OP_ADD = 1, OP_SUB, OP_MUL, OP_DIV, OP_LT, OP_GT, OP_LE, OP_GE, OP_EQ, OP_NE, OP_NEG, OP_NOT };

typedef struct Node Node;
struct Node {
    unsigned char kind, op, width;      /* width: 0 a sampler, 1 to 4 numbers */
    unsigned char swizzleCount, swizzle[4];
    unsigned char isInt, prefix, delta; /* ++/--: prefix, +1 or -1 (delta 1 or 2) */
    int slot;                           /* a variable's; a built-in's or a function's index */
    int count;                          /* of list */
    float k[4];                         /* a constant */
    Node *a, *b, *c, *d;
    Node **list;
};

typedef struct {
    char name[64];
    int isKernel;
    int returnWidth;                    /* -1 void */
    int parameterCount;
    int parameterWidth[kMaxParameters];
    int slotCount;
    Node *body;
} Function;

struct CIKLProgram {
    int references;
    Function *functions;
    int functionCount;
    void **allocations;
    size_t allocationCount, allocationCapacity;
};

/* ---- Built-ins (the Kernel Language Reference's) ---- */

enum { R_FIRST, R_WIDEST, R_LAST, R_FLOAT, R_VEC2, R_VEC3, R_VEC4 };

typedef struct {
    const char *name;
    int minimum, maximum;
    int rule;           /* the result's width */
    int sampler;        /* the first argument is a sampler */
} Builtin;

enum {
    B_SAMPLE, B_SAMPLERCOORD, B_SAMPLEREXTENT, B_SAMPLERORIGIN, B_SAMPLERSIZE, B_SAMPLERTRANSFORM,
    B_DESTCOORD, B_PREMULTIPLY, B_UNPREMULTIPLY, B_COMPARE, B_MIX, B_CLAMP, B_MIN, B_MAX, B_MOD,
    B_STEP, B_SMOOTHSTEP, B_POW, B_ATAN, B_ABS, B_SIGN, B_FLOOR, B_CEIL, B_FRACT, B_SIN, B_COS,
    B_TAN, B_ASIN, B_ACOS, B_EXP, B_EXP2, B_LOG, B_LOG2, B_SQRT, B_INVERSESQRT, B_RADIANS,
    B_DEGREES, B_NORMALIZE, B_SIN_, B_COS_, B_TAN_, B_SINCOS, B_COSSIN, B_DOT, B_LENGTH,
    B_DISTANCE, B_CROSS
};

static const Builtin kBuiltins[] = {
    [B_SAMPLE] = { "sample", 2, 2, R_VEC4, 1 },
    [B_SAMPLERCOORD] = { "samplerCoord", 1, 1, R_VEC2, 1 },
    [B_SAMPLEREXTENT] = { "samplerExtent", 1, 1, R_VEC4, 1 },
    [B_SAMPLERORIGIN] = { "samplerOrigin", 1, 1, R_VEC2, 1 },
    [B_SAMPLERSIZE] = { "samplerSize", 1, 1, R_VEC2, 1 },
    [B_SAMPLERTRANSFORM] = { "samplerTransform", 2, 2, R_VEC2, 1 },
    [B_DESTCOORD] = { "destCoord", 0, 0, R_VEC2, 0 },
    [B_PREMULTIPLY] = { "premultiply", 1, 1, R_VEC4, 0 },
    [B_UNPREMULTIPLY] = { "unpremultiply", 1, 1, R_VEC4, 0 },
    [B_COMPARE] = { "compare", 3, 3, R_WIDEST, 0 },
    [B_MIX] = { "mix", 3, 3, R_FIRST, 0 },
    [B_CLAMP] = { "clamp", 3, 3, R_FIRST, 0 },
    [B_MIN] = { "min", 2, 2, R_FIRST, 0 },
    [B_MAX] = { "max", 2, 2, R_FIRST, 0 },
    [B_MOD] = { "mod", 2, 2, R_FIRST, 0 },
    [B_STEP] = { "step", 2, 2, R_LAST, 0 },
    [B_SMOOTHSTEP] = { "smoothstep", 3, 3, R_LAST, 0 },
    [B_POW] = { "pow", 2, 2, R_FIRST, 0 },
    [B_ATAN] = { "atan", 1, 2, R_FIRST, 0 },
    [B_ABS] = { "abs", 1, 1, R_FIRST, 0 },
    [B_SIGN] = { "sign", 1, 1, R_FIRST, 0 },
    [B_FLOOR] = { "floor", 1, 1, R_FIRST, 0 },
    [B_CEIL] = { "ceil", 1, 1, R_FIRST, 0 },
    [B_FRACT] = { "fract", 1, 1, R_FIRST, 0 },
    [B_SIN] = { "sin", 1, 1, R_FIRST, 0 },
    [B_COS] = { "cos", 1, 1, R_FIRST, 0 },
    [B_TAN] = { "tan", 1, 1, R_FIRST, 0 },
    [B_ASIN] = { "asin", 1, 1, R_FIRST, 0 },
    [B_ACOS] = { "acos", 1, 1, R_FIRST, 0 },
    [B_EXP] = { "exp", 1, 1, R_FIRST, 0 },
    [B_EXP2] = { "exp2", 1, 1, R_FIRST, 0 },
    [B_LOG] = { "log", 1, 1, R_FIRST, 0 },
    [B_LOG2] = { "log2", 1, 1, R_FIRST, 0 },
    [B_SQRT] = { "sqrt", 1, 1, R_FIRST, 0 },
    [B_INVERSESQRT] = { "inversesqrt", 1, 1, R_FIRST, 0 },
    [B_RADIANS] = { "radians", 1, 1, R_FIRST, 0 },
    [B_DEGREES] = { "degrees", 1, 1, R_FIRST, 0 },
    [B_NORMALIZE] = { "normalize", 1, 1, R_FIRST, 0 },
    [B_SIN_] = { "sin_", 1, 1, R_FIRST, 0 },
    [B_COS_] = { "cos_", 1, 1, R_FIRST, 0 },
    [B_TAN_] = { "tan_", 1, 1, R_FIRST, 0 },
    [B_SINCOS] = { "sincos", 1, 1, R_VEC2, 0 },
    [B_COSSIN] = { "cossin", 1, 1, R_VEC2, 0 },
    [B_DOT] = { "dot", 2, 2, R_FLOAT, 0 },
    [B_LENGTH] = { "length", 1, 1, R_FLOAT, 0 },
    [B_DISTANCE] = { "distance", 2, 2, R_FLOAT, 0 },
    [B_CROSS] = { "cross", 2, 2, R_VEC3, 0 },
};

#define kBuiltinCount ((int)(sizeof(kBuiltins) / sizeof(kBuiltins[0])))

/* ---- Lexer ---- */

enum { T_EOF, T_IDENT, T_NUMBER, T_PUNCT };

typedef struct {
    int kind;
    char text[64];
    double number;
    int isInt;
    int line;
} Token;

typedef struct {
    char name[64];
    int slot, width, isInt;
} Variable;

typedef struct {
    const char *source;
    size_t position;
    int line;
    Token token, next;
    char *error;
    size_t errorSize;
    int failed;
    CIKLProgram *program;
    Function *function;
    Variable scope[kMaxScope];
    int scopeCount;
    int loopDepth;
} Parser;

static void fail(Parser *p, const char *format, ...) {
    if (p->failed)
        return;
    p->failed = 1;
    if (p->error != NULL && p->errorSize > 0) {
        char message[256];
        va_list ap;
        va_start(ap, format);
        vsnprintf(message, sizeof(message), format, ap);
        va_end(ap);
        snprintf(p->error, p->errorSize, "line %d: %s", p->token.line, message);
    }
}

static void *allocate(Parser *p, size_t size) {
    CIKLProgram *program = p->program;
    void *block = calloc(1, size);
    if (block == NULL) {
        fail(p, "out of memory");
        return NULL;
    }
    if (program->allocationCount == program->allocationCapacity) {
        size_t capacity = program->allocationCapacity ? 2 * program->allocationCapacity : 64;
        void **grown = realloc(program->allocations, capacity * sizeof(void *));
        if (grown == NULL) {
            free(block);
            fail(p, "out of memory");
            return NULL;
        }
        program->allocations = grown;
        program->allocationCapacity = capacity;
    }
    program->allocations[program->allocationCount++] = block;
    return block;
}

static void lex(Parser *p, Token *t) {
    static const char *const twoCharacter[] = {
        "+=", "-=", "*=", "/=", "==", "!=", "<=", ">=", "&&", "||", "++", "--", NULL
    };
    const char *s = p->source;

    for (;;) {
        while (s[p->position] != '\0' && isspace((unsigned char)s[p->position])) {
            if (s[p->position] == '\n')
                p->line++;
            p->position++;
        }
        if (s[p->position] == '/' && s[p->position + 1] == '/') {
            while (s[p->position] != '\0' && s[p->position] != '\n')
                p->position++;
            continue;
        }
        if (s[p->position] == '/' && s[p->position + 1] == '*') {
            p->position += 2;
            while (s[p->position] != '\0' && !(s[p->position] == '*' && s[p->position + 1] == '/')) {
                if (s[p->position] == '\n')
                    p->line++;
                p->position++;
            }
            if (s[p->position] != '\0')
                p->position += 2;
            continue;
        }
        break;
    }
    memset(t, 0, sizeof(*t));
    t->line = p->line;
    char ch = s[p->position];
    if (ch == '\0') {
        t->kind = T_EOF;
        return;
    }
    if (isalpha((unsigned char)ch) || ch == '_') {
        size_t length = 0;
        while (isalnum((unsigned char)s[p->position]) || s[p->position] == '_') {
            if (length < sizeof(t->text) - 1)
                t->text[length++] = s[p->position];
            p->position++;
        }
        t->kind = T_IDENT;
        return;
    }
    if (isdigit((unsigned char)ch) || (ch == '.' && isdigit((unsigned char)s[p->position + 1]))) {
        char *end;
        const char *start = s + p->position;
        t->number = strtod(start, &end);
        t->isInt = 1;
        for (const char *c = start; c < end; c++)
            if (*c == '.' || *c == 'e' || *c == 'E')
                t->isInt = 0;
        p->position += (size_t)(end - start);
        if (s[p->position] == 'f' || s[p->position] == 'F') {
            t->isInt = 0;
            p->position++;
        }
        t->kind = T_NUMBER;
        snprintf(t->text, sizeof(t->text), "%g", t->number);
        return;
    }
    if (ch == '#') {
        t->kind = T_PUNCT;
        t->text[0] = '#';
        p->position++;
        return;
    }
    for (int i = 0; twoCharacter[i] != NULL; i++)
        if (s[p->position] == twoCharacter[i][0] && s[p->position + 1] == twoCharacter[i][1]) {
            t->kind = T_PUNCT;
            memcpy(t->text, twoCharacter[i], 2);
            p->position += 2;
            return;
        }
    t->kind = T_PUNCT;
    t->text[0] = ch;
    p->position++;
}

static void advance(Parser *p) {
    p->token = p->next;
    lex(p, &p->next);
}

static int is(const Parser *p, const char *text) {
    return (p->token.kind == T_PUNCT || p->token.kind == T_IDENT) && strcmp(p->token.text, text) == 0;
}

static int accept(Parser *p, const char *text) {
    if (!is(p, text))
        return 0;
    advance(p);
    return 1;
}

static void expect(Parser *p, const char *text) {
    if (!accept(p, text))
        fail(p, "'%s' expected before '%s'", text, p->token.kind == T_EOF ? "end" : p->token.text);
}

/* A type's width (0 a sampler, -1 void), or -2 when the name is no type. */
static int typeWidth(const char *name, int *isInt) {
    static const struct { const char *name; int width, isInt; } kTypes[] = {
        { "float", 1, 0 }, { "int", 1, 1 }, { "bool", 1, 1 }, { "vec2", 2, 0 }, { "vec3", 3, 0 },
        { "vec4", 4, 0 }, { "__sample", 4, 0 }, { "__color", 4, 0 }, { "sampler", 0, 0 },
        { "void", -1, 0 },
    };
    for (size_t i = 0; i < sizeof(kTypes) / sizeof(kTypes[0]); i++)
        if (strcmp(name, kTypes[i].name) == 0) {
            if (isInt != NULL)
                *isInt = kTypes[i].isInt;
            return kTypes[i].width;
        }
    return -2;
}

static int isQualifier(const char *name) {
    return strcmp(name, "const") == 0 || strcmp(name, "__table") == 0 || strcmp(name, "in") == 0 ||
           strcmp(name, "highp") == 0 || strcmp(name, "mediump") == 0 || strcmp(name, "lowp") == 0;
}

static int startsType(const Parser *p) {
    if (p->token.kind != T_IDENT)
        return 0;
    return isQualifier(p->token.text) || typeWidth(p->token.text, NULL) != -2;
}

/* The type after its qualifiers; -2 with an error when there is none. */
static int parseType(Parser *p, int *isInt) {
    while (p->token.kind == T_IDENT && isQualifier(p->token.text))
        advance(p);
    if (p->token.kind == T_IDENT && (strcmp(p->token.text, "out") == 0 || strcmp(p->token.text, "inout") == 0)) {
        fail(p, "'%s' parameters are not supported", p->token.text);
        return -2;
    }
    int width = p->token.kind == T_IDENT ? typeWidth(p->token.text, isInt) : -2;
    if (width == -2) {
        fail(p, "unknown type '%s'", p->token.text);
        return -2;
    }
    advance(p);
    return width;
}

static Node *node(Parser *p, int kind, int width) {
    Node *n = allocate(p, sizeof(Node));
    if (n != NULL) {
        n->kind = (unsigned char)kind;
        n->width = (unsigned char)width;
    }
    return n;
}

static Variable *lookup(Parser *p, const char *name) {
    for (int i = p->scopeCount - 1; i >= 0; i--)
        if (strcmp(p->scope[i].name, name) == 0)
            return &p->scope[i];
    return NULL;
}

static int declare(Parser *p, const char *name, int width, int isInt) {
    if (p->scopeCount == kMaxScope) {
        fail(p, "too many variables");
        return -1;
    }
    Variable *v = &p->scope[p->scopeCount++];
    snprintf(v->name, sizeof(v->name), "%s", name);
    v->slot = p->function->slotCount++;
    v->width = width;
    v->isInt = isInt;
    return v->slot;
}

static Node *expression(Parser *p);
static Node *assignment(Parser *p);

/* Numbers of widths a and b combine when equal or when one is a scalar. */
static int combined(Parser *p, int a, int b) {
    if (a == 0 || b == 0) {
        fail(p, "a sampler is not a number");
        return 1;
    }
    if (a != b && a != 1 && b != 1) {
        fail(p, "vectors of %d and %d components do not combine", a, b);
        return 1;
    }
    return a > b ? a : b;
}

static Node *arguments(Parser *p, Node *call) {
    Node *list[kMaxParameters];
    int count = 0;

    if (!accept(p, ")")) {
        do {
            if (count == kMaxParameters) {
                fail(p, "too many arguments");
                return call;
            }
            list[count++] = assignment(p);
        } while (!p->failed && accept(p, ","));
        expect(p, ")");
    }
    if (p->failed)
        return call;
    call->count = count;
    call->list = allocate(p, (count ? count : 1) * sizeof(Node *));
    if (call->list != NULL)
        memcpy(call->list, list, count * sizeof(Node *));
    return call;
}

static Node *constructor(Parser *p, int width, int isInt) {
    Node *n = node(p, N_CONSTRUCT, width);
    if (n == NULL)
        return NULL;
    n->isInt = (unsigned char)isInt;
    arguments(p, n);
    if (p->failed)
        return n;
    int total = 0;
    for (int i = 0; i < n->count; i++) {
        if (n->list[i]->width == 0)
            fail(p, "a sampler is not a number");
        total += n->list[i]->width;
    }
    if (n->count == 0 || (total < width && !(n->count == 1 && total == 1)))
        fail(p, "not enough components to construct a vector of %d", width);
    return n;
}

static Node *callBuiltin(Parser *p, int index) {
    const Builtin *b = &kBuiltins[index];
    Node *n = node(p, N_BUILTIN, 1);
    if (n == NULL)
        return NULL;
    n->slot = index;
    arguments(p, n);
    if (p->failed)
        return n;
    if (n->count < b->minimum || n->count > b->maximum) {
        fail(p, "%s takes %d argument%s", b->name, b->minimum, b->minimum == 1 ? "" : "s");
        return n;
    }
    for (int i = 0; i < n->count; i++)
        if ((n->list[i]->width == 0) != (b->sampler && i == 0)) {
            fail(p, b->sampler && i == 0 ? "%s takes a sampler first" : "%s takes no sampler there", b->name);
            return n;
        }
    switch (b->rule) {
    case R_FIRST: n->width = n->list[0]->width; break;
    case R_LAST: n->width = n->list[n->count - 1]->width; break;
    case R_FLOAT: n->width = 1; break;
    case R_VEC2: n->width = 2; break;
    case R_VEC3: n->width = 3; break;
    case R_VEC4: n->width = 4; break;
    case R_WIDEST:
        n->width = 1;
        for (int i = 0; i < n->count; i++)
            if (n->list[i]->width > n->width)
                n->width = n->list[i]->width;
        break;
    }
    /* Arguments wider than the result do not fit it. */
    if (!b->sampler && b->rule != R_FLOAT && b->rule != R_VEC2 && b->rule != R_VEC3 && b->rule != R_VEC4)
        for (int i = 0; i < n->count; i++)
            if (n->list[i]->width != 1 && n->list[i]->width != n->width)
                fail(p, "%s: arguments of %d and %d components", b->name, n->list[i]->width, n->width);
    if (index == B_SAMPLE || index == B_SAMPLERTRANSFORM) {
        if (n->list[1]->width != 2)
            fail(p, "%s takes a vec2", b->name);
    }
    if ((index == B_PREMULTIPLY || index == B_UNPREMULTIPLY) && n->list[0]->width != 4)
        fail(p, "%s takes a vec4", b->name);
    if (index == B_CROSS && (n->list[0]->width != 3 || n->list[1]->width != 3))
        fail(p, "cross takes two vec3");
    if ((index == B_DOT || index == B_DISTANCE) && n->list[0]->width != n->list[1]->width)
        fail(p, "%s takes two of the same width", b->name);
    if ((index == B_SINCOS || index == B_COSSIN) && n->list[0]->width != 1)
        fail(p, "%s takes a float", b->name);
    return n;
}

static Node *callFunction(Parser *p, const char *name) {
    Node *n = node(p, N_CALL, 1);
    if (n == NULL)
        return NULL;
    arguments(p, n);
    if (p->failed)
        return n;
    for (int f = 0; f < p->program->functionCount; f++) {
        Function *function = &p->program->functions[f];
        if (strcmp(function->name, name) != 0 || function->parameterCount != n->count)
            continue;
        int matches = 1;
        for (int i = 0; i < n->count; i++)
            if (function->parameterWidth[i] != n->list[i]->width)
                matches = 0;
        if (!matches)
            continue;
        if (function->isKernel) {
            fail(p, "a kernel routine cannot be called");
            return n;
        }
        n->slot = f;
        n->width = (unsigned char)(function->returnWidth < 0 ? 1 : function->returnWidth);
        return n;
    }
    fail(p, "no function '%s' for these arguments", name);
    return n;
}

static Node *primary(Parser *p) {
    Token t = p->token;

    if (t.kind == T_NUMBER) {
        advance(p);
        Node *n = node(p, N_NUM, 1);
        if (n != NULL) {
            n->k[0] = (float)t.number;
            n->isInt = (unsigned char)t.isInt;
        }
        return n;
    }
    if (accept(p, "(")) {
        Node *n = expression(p);
        expect(p, ")");
        return n;
    }
    if (t.kind != T_IDENT) {
        fail(p, "unexpected '%s'", t.kind == T_EOF ? "end" : t.text);
        return NULL;
    }
    advance(p);
    if (strcmp(t.text, "true") == 0 || strcmp(t.text, "false") == 0) {
        Node *n = node(p, N_NUM, 1);
        if (n != NULL) {
            n->k[0] = t.text[0] == 't';
            n->isInt = 1;
        }
        return n;
    }
    if (accept(p, "(")) {
        int isInt = 0, width = typeWidth(t.text, &isInt);
        if (width > 0)
            return constructor(p, width, isInt);
        for (int i = 0; i < kBuiltinCount; i++)
            if (strcmp(kBuiltins[i].name, t.text) == 0)
                return callBuiltin(p, i);
        return callFunction(p, t.text);
    }
    Variable *v = lookup(p, t.text);
    if (v == NULL) {
        fail(p, "unknown name '%s'", t.text);
        return NULL;
    }
    Node *n = node(p, N_VAR, v->width);
    if (n != NULL) {
        n->slot = v->slot;
        n->isInt = (unsigned char)v->isInt;
    }
    return n;
}

static int isLvalue(const Node *n) {
    return n != NULL && (n->kind == N_VAR || (n->kind == N_SWIZZLE && n->a->kind == N_VAR));
}

static Node *postfix(Parser *p) {
    Node *n = primary(p);

    while (!p->failed) {
        if (accept(p, ".")) {
            static const char *const sets[] = { "xyzw", "rgba", "stpq" };
            const char *letters = p->token.text;
            size_t count = strlen(letters);
            if (p->token.kind != T_IDENT || count == 0 || count > 4 || n->width == 0) {
                fail(p, "bad swizzle '%s'", letters);
                return n;
            }
            Node *s = node(p, N_SWIZZLE, (int)count);
            if (s == NULL)
                return n;
            s->a = n;
            s->swizzleCount = (unsigned char)count;
            for (size_t i = 0; i < count; i++) {
                int found = -1;
                for (int set = 0; set < 3 && found < 0; set++) {
                    const char *at = strchr(sets[set], letters[i]);
                    if (at != NULL)
                        found = (int)(at - sets[set]);
                }
                if (found < 0 || found >= n->width) {
                    fail(p, "bad swizzle '%s'", letters);
                    return n;
                }
                s->swizzle[i] = (unsigned char)found;
            }
            advance(p);
            n = s;
        } else if (is(p, "++") || is(p, "--")) {
            if (!isLvalue(n)) {
                fail(p, "'%s' needs a variable", p->token.text);
                return n;
            }
            Node *s = node(p, N_INCDEC, n->width);
            if (s == NULL)
                return n;
            s->a = n;
            s->delta = is(p, "++") ? 1 : 2;
            advance(p);
            n = s;
        } else if (is(p, "[")) {
            fail(p, "arrays and matrices are not supported");
            return n;
        } else
            break;
    }
    return n;
}

static Node *unary(Parser *p) {
    if (accept(p, "-")) {
        Node *a = unary(p);
        if (p->failed)
            return a;
        Node *n = node(p, N_UNARY, a->width);
        if (n != NULL) {
            n->op = OP_NEG;
            n->a = a;
            n->isInt = a->isInt;
        }
        return n;
    }
    if (accept(p, "+"))
        return unary(p);
    if (accept(p, "!")) {
        Node *a = unary(p);
        if (p->failed)
            return a;
        if (a->width != 1)
            fail(p, "'!' takes a scalar");
        Node *n = node(p, N_UNARY, 1);
        if (n != NULL) {
            n->op = OP_NOT;
            n->a = a;
            n->isInt = 1;
        }
        return n;
    }
    if (is(p, "++") || is(p, "--")) {
        int delta = is(p, "++") ? 1 : 2;
        advance(p);
        Node *a = unary(p);
        if (p->failed)
            return a;
        if (!isLvalue(a)) {
            fail(p, "'++' and '--' need a variable");
            return a;
        }
        Node *n = node(p, N_INCDEC, a->width);
        if (n != NULL) {
            n->a = a;
            n->delta = (unsigned char)delta;
            n->prefix = 1;
        }
        return n;
    }
    return postfix(p);
}

static Node *binary(Parser *p, int op, Node *a, Node *b) {
    if (p->failed)
        return a;
    int width = combined(p, a->width, b->width);
    if (op >= OP_LT && op <= OP_GE && (a->width != 1 || b->width != 1))
        fail(p, "comparisons take scalars");
    if (op == OP_EQ || op == OP_NE) {
        if (a->width != b->width)
            fail(p, "'==' and '!=' take the same widths");
        width = 1;
    } else if (op >= OP_LT)
        width = 1;
    Node *n = node(p, N_BINARY, width);
    if (n != NULL) {
        n->op = (unsigned char)op;
        n->a = a;
        n->b = b;
        n->isInt = (op >= OP_LT) || (a->isInt && b->isInt);
    }
    return n;
}

static Node *multiplicative(Parser *p) {
    Node *n = unary(p);
    for (;;) {
        if (accept(p, "*"))
            n = binary(p, OP_MUL, n, unary(p));
        else if (accept(p, "/"))
            n = binary(p, OP_DIV, n, unary(p));
        else if (is(p, "%")) {
            fail(p, "'%%' is not supported");
            return n;
        } else
            return n;
        if (p->failed)
            return n;
    }
}

static Node *additive(Parser *p) {
    Node *n = multiplicative(p);
    for (;;) {
        if (accept(p, "+"))
            n = binary(p, OP_ADD, n, multiplicative(p));
        else if (accept(p, "-"))
            n = binary(p, OP_SUB, n, multiplicative(p));
        else
            return n;
        if (p->failed)
            return n;
    }
}

static Node *relational(Parser *p) {
    Node *n = additive(p);
    for (;;) {
        if (accept(p, "<"))
            n = binary(p, OP_LT, n, additive(p));
        else if (accept(p, ">"))
            n = binary(p, OP_GT, n, additive(p));
        else if (accept(p, "<="))
            n = binary(p, OP_LE, n, additive(p));
        else if (accept(p, ">="))
            n = binary(p, OP_GE, n, additive(p));
        else
            return n;
        if (p->failed)
            return n;
    }
}

static Node *equality(Parser *p) {
    Node *n = relational(p);
    for (;;) {
        if (accept(p, "=="))
            n = binary(p, OP_EQ, n, relational(p));
        else if (accept(p, "!="))
            n = binary(p, OP_NE, n, relational(p));
        else
            return n;
        if (p->failed)
            return n;
    }
}

static Node *logical(Parser *p, int kind, Node *a, Node *b) {
    if (p->failed)
        return a;
    if (a->width != 1 || b->width != 1)
        fail(p, "'&&' and '||' take scalars");
    Node *n = node(p, kind, 1);
    if (n != NULL) {
        n->a = a;
        n->b = b;
        n->isInt = 1;
    }
    return n;
}

static Node *logicalAnd(Parser *p) {
    Node *n = equality(p);
    while (!p->failed && accept(p, "&&"))
        n = logical(p, N_AND, n, equality(p));
    return n;
}

static Node *logicalOr(Parser *p) {
    Node *n = logicalAnd(p);
    while (!p->failed && accept(p, "||"))
        n = logical(p, N_OR, n, logicalAnd(p));
    return n;
}

static Node *conditional(Parser *p) {
    Node *n = logicalOr(p);
    if (p->failed || !accept(p, "?"))
        return n;
    Node *b = assignment(p);
    expect(p, ":");
    Node *c = assignment(p);
    if (p->failed)
        return n;
    if (n->width != 1)
        fail(p, "a condition is a scalar");
    if (b->width != c->width)
        fail(p, "the two sides of '?:' have different widths");
    Node *s = node(p, N_COND, b->width);
    if (s != NULL) {
        s->a = n;
        s->b = b;
        s->c = c;
        s->isInt = b->isInt && c->isInt;
    }
    return s;
}

static Node *assignment(Parser *p) {
    Node *n = conditional(p);
    int op = 0;

    if (p->failed)
        return n;
    if (is(p, "="))
        op = -1;
    else if (is(p, "+="))
        op = OP_ADD;
    else if (is(p, "-="))
        op = OP_SUB;
    else if (is(p, "*="))
        op = OP_MUL;
    else if (is(p, "/="))
        op = OP_DIV;
    else
        return n;
    advance(p);
    if (!isLvalue(n)) {
        fail(p, "only a variable can be assigned");
        return n;
    }
    Node *value = assignment(p);
    if (p->failed)
        return n;
    if (value->width != n->width && !(value->width == 1 && op > 0))
        fail(p, "a value of %d components assigned to %d", value->width, n->width);
    Node *s = node(p, N_ASSIGN, n->width);
    if (s != NULL) {
        s->op = (unsigned char)(op < 0 ? 0 : op);
        s->a = n;
        s->b = value;
        s->isInt = n->isInt;
    }
    return s;
}

static Node *expression(Parser *p) {
    Node *n = assignment(p);
    if (!p->failed && is(p, ","))
        fail(p, "the comma operator is not supported");
    return n;
}

static Node *statement(Parser *p);

static Node *block(Parser *p) {
    Node *list[1024];
    int count = 0, scope = p->scopeCount;

    expect(p, "{");
    while (!p->failed && !is(p, "}")) {
        if (p->token.kind == T_EOF) {
            fail(p, "'}' expected before the end");
            break;
        }
        if (count == (int)(sizeof(list) / sizeof(list[0]))) {
            fail(p, "a block too long");
            break;
        }
        list[count++] = statement(p);
    }
    expect(p, "}");
    p->scopeCount = scope;
    Node *n = node(p, S_BLOCK, 0);
    if (n != NULL && !p->failed) {
        n->count = count;
        n->list = allocate(p, (count ? count : 1) * sizeof(Node *));
        if (n->list != NULL)
            memcpy(n->list, list, count * sizeof(Node *));
    }
    return n;
}

/* A declaration: one statement per variable, in a block of their own
   with no scope of its own. */
static Node *declaration(Parser *p) {
    Node *list[64];
    int count = 0, isInt = 0, width = parseType(p, &isInt);

    if (p->failed)
        return NULL;
    if (width <= 0) {
        fail(p, width == 0 ? "a sampler variable is not supported" : "a void variable");
        return NULL;
    }
    do {
        if (p->token.kind != T_IDENT) {
            fail(p, "a name expected");
            return NULL;
        }
        char name[64];
        snprintf(name, sizeof(name), "%s", p->token.text);
        advance(p);
        if (is(p, "[")) {
            fail(p, "arrays are not supported");
            return NULL;
        }
        Node *init = NULL;
        if (accept(p, "=")) {
            init = assignment(p);
            if (p->failed)
                return NULL;
            if (init->width != width && init->width != 1)
                fail(p, "'%s' of %d components given %d", name, width, init->width);
        }
        Node *d = node(p, S_DECL, width);
        if (d == NULL)
            return NULL;
        d->slot = declare(p, name, width, isInt);
        d->a = init;
        d->isInt = (unsigned char)isInt;
        if (count < 64)
            list[count++] = d;
    } while (!p->failed && accept(p, ","));
    expect(p, ";");
    Node *n = node(p, S_BLOCK, 0);
    if (n != NULL && !p->failed) {
        n->count = count;
        n->list = allocate(p, count * sizeof(Node *));
        if (n->list != NULL)
            memcpy(n->list, list, count * sizeof(Node *));
    }
    return n;
}

static Node *condition(Parser *p) {
    Node *n = expression(p);
    if (!p->failed && n->width != 1)
        fail(p, "a condition is a scalar");
    return n;
}

static Node *statement(Parser *p) {
    if (is(p, "{"))
        return block(p);
    if (accept(p, ";"))
        return node(p, S_BLOCK, 0);
    if (accept(p, "if")) {
        Node *n = node(p, S_IF, 0);
        expect(p, "(");
        if (n == NULL || p->failed)
            return n;
        n->a = condition(p);
        expect(p, ")");
        if (p->failed)
            return n;
        n->b = statement(p);
        if (!p->failed && accept(p, "else"))
            n->c = statement(p);
        return n;
    }
    if (accept(p, "for") || is(p, "while")) {
        int isWhile = accept(p, "while"), scope = p->scopeCount;
        Node *n = node(p, S_FOR, 0);
        expect(p, "(");
        if (n == NULL || p->failed)
            return n;
        if (!isWhile) {
            if (startsType(p))
                n->a = declaration(p);
            else {
                if (!is(p, ";")) {
                    n->a = node(p, S_EXPR, 0);
                    if (n->a == NULL)
                        return n;
                    n->a->a = expression(p);
                }
                expect(p, ";");
            }
            if (!p->failed && !is(p, ";"))
                n->b = condition(p);
            expect(p, ";");
            if (!p->failed && !is(p, ")"))
                n->c = expression(p);
        } else
            n->b = condition(p);
        expect(p, ")");
        if (p->failed)
            return n;
        p->loopDepth++;
        n->d = statement(p);
        p->loopDepth--;
        p->scopeCount = scope;
        return n;
    }
    if (is(p, "do") || is(p, "switch") || is(p, "discard") || is(p, "goto")) {
        fail(p, "'%s' is not supported", p->token.text);
        return NULL;
    }
    if (is(p, "break") || is(p, "continue")) {
        int kind = is(p, "break") ? S_BREAK : S_CONTINUE;
        if (p->loopDepth == 0)
            fail(p, "'%s' outside a loop", p->token.text);
        advance(p);
        expect(p, ";");
        return node(p, kind, 0);
    }
    if (accept(p, "return")) {
        Node *n = node(p, S_RETURN, 0);
        if (n == NULL)
            return NULL;
        if (!is(p, ";"))
            n->a = expression(p);
        if (!p->failed) {
            int width = n->a != NULL ? n->a->width : -1;
            if (width != p->function->returnWidth && !(width == 1 && p->function->returnWidth > 1))
                fail(p, "'%s' returns %d components", p->function->name, p->function->returnWidth);
        }
        expect(p, ";");
        return n;
    }
    if (is(p, "#")) {
        fail(p, "the preprocessor is not supported");
        return NULL;
    }
    if (startsType(p) && !(p->next.kind == T_PUNCT && strcmp(p->next.text, "(") == 0))
        return declaration(p);
    Node *n = node(p, S_EXPR, 0);
    if (n != NULL)
        n->a = expression(p);
    expect(p, ";");
    return n;
}

static void function(Parser *p) {
    int isKernel = accept(p, "kernel");
    int isInt = 0, returnWidth = parseType(p, &isInt);

    if (p->failed)
        return;
    if (p->token.kind != T_IDENT) {
        fail(p, "a function name expected");
        return;
    }
    if (isKernel && returnWidth != 4) {
        fail(p, "a kernel routine returns a vec4");
        return;
    }
    if (returnWidth == 0) {
        fail(p, "a function cannot return a sampler");
        return;
    }
    Function *grown = realloc(p->program->functions, (p->program->functionCount + 1) * sizeof(Function));
    if (grown == NULL) {
        fail(p, "out of memory");
        return;
    }
    p->program->functions = grown;
    Function *f = &grown[p->program->functionCount];
    memset(f, 0, sizeof(*f));
    snprintf(f->name, sizeof(f->name), "%s", p->token.text);
    f->isKernel = isKernel;
    f->returnWidth = returnWidth;
    advance(p);
    p->function = f;
    p->scopeCount = 0;
    expect(p, "(");
    if (!accept(p, ")")) {
        if (is(p, "void") && p->next.kind == T_PUNCT && strcmp(p->next.text, ")") == 0)
            advance(p);
        else
            do {
                if (f->parameterCount == kMaxParameters) {
                    fail(p, "too many parameters");
                    return;
                }
                int parameterIsInt = 0, width = parseType(p, &parameterIsInt);
                if (p->failed)
                    return;
                if (width < 0 || p->token.kind != T_IDENT) {
                    fail(p, "a parameter expected");
                    return;
                }
                f->parameterWidth[f->parameterCount++] = width;
                if (width == 0) {
                    /* A sampler's slot holds its index. */
                    declare(p, p->token.text, 0, 0);
                } else
                    declare(p, p->token.text, width, parameterIsInt);
                advance(p);
            } while (!p->failed && accept(p, ","));
        expect(p, ")");
    }
    if (p->failed)
        return;
    /* The function is known (to calls in its own body too, which the
       language does not allow: they fail when run, kMaxDepth). Only
       this function adds to the array, so f stays where it is. */
    p->program->functionCount++;
    f->body = block(p);
}

/* ---- The program ---- */

CIKLProgram *CIKLCompile(const char *source, char *error, size_t errorSize) {
    Parser *p = calloc(1, sizeof(Parser));
    CIKLProgram *program = calloc(1, sizeof(CIKLProgram));

    if (error != NULL && errorSize > 0)
        error[0] = '\0';
    if (p == NULL || program == NULL || source == NULL) {
        free(p);
        free(program);
        if (error != NULL && errorSize > 0)
            snprintf(error, errorSize, source == NULL ? "no source" : "out of memory");
        return NULL;
    }
    program->references = 1;
    p->program = program;
    p->source = source;
    p->line = 1;
    p->error = error;
    p->errorSize = errorSize;
    lex(p, &p->next);
    advance(p);
    while (!p->failed && p->token.kind != T_EOF) {
        if (is(p, "#"))
            fail(p, "the preprocessor is not supported");
        else
            function(p);
    }
    if (!p->failed && CIKLKernelCount(program) == 0)
        fail(p, "no kernel routine");
    int failed = p->failed;
    free(p);
    if (failed) {
        CIKLRelease(program);
        return NULL;
    }
    return program;
}

void CIKLRetain(CIKLProgram *program) {
    if (program != NULL)
        __atomic_add_fetch(&program->references, 1, __ATOMIC_RELAXED);
}

void CIKLRelease(CIKLProgram *program) {
    if (program == NULL || __atomic_sub_fetch(&program->references, 1, __ATOMIC_ACQ_REL) != 0)
        return;
    for (size_t i = 0; i < program->allocationCount; i++)
        free(program->allocations[i]);
    free(program->allocations);
    free(program->functions);
    free(program);
}

static const Function *kernelFunction(const CIKLProgram *program, int kernel) {
    for (int f = 0, k = 0; f < program->functionCount; f++)
        if (program->functions[f].isKernel && k++ == kernel)
            return &program->functions[f];
    return NULL;
}

int CIKLKernelCount(const CIKLProgram *program) {
    int count = 0;
    for (int f = 0; f < program->functionCount; f++)
        count += program->functions[f].isKernel;
    return count;
}

const char *CIKLKernelName(const CIKLProgram *program, int kernel) {
    const Function *f = kernelFunction(program, kernel);
    return f != NULL ? f->name : NULL;
}

int CIKLKernelParameterCount(const CIKLProgram *program, int kernel) {
    const Function *f = kernelFunction(program, kernel);
    return f != NULL ? f->parameterCount : 0;
}

int CIKLKernelParameterWidth(const CIKLProgram *program, int kernel, int parameter) {
    const Function *f = kernelFunction(program, kernel);
    return f != NULL && parameter >= 0 && parameter < f->parameterCount ? f->parameterWidth[parameter] : -1;
}

/* ---- The interpreter ---- */

typedef struct {
    const CIKLProgram *program;
    const CIKLSampler *samplers;
    int samplerCount;
    double x, y;
    CIKLValue *frame;
    CIKLValue result;
    int depth;
    int failed;
} Run;

enum { FLOW_NEXT, FLOW_RETURN, FLOW_BREAK, FLOW_CONTINUE };

static inline float component(const CIKLValue *v, int i) {
    return v->n == 1 ? v->v[0] : v->v[i];
}

static void evaluate(Run *r, const Node *n, CIKLValue *out);
static int execute(Run *r, const Node *n);

static const CIKLSampler *samplerOf(Run *r, const CIKLValue *v) {
    if (v->n != 0 || v->sampler < 0 || v->sampler >= r->samplerCount) {
        r->failed = 1;
        return NULL;
    }
    return &r->samplers[v->sampler];
}

static void pixel(const CIKLSampler *s, int column, int row, float out[4]) {
    /* row counts from the bottom. */
    if (s->clampToEdge) {
        double left = ceil(s->extent[0] - s->originX - 0.5), bottom = ceil(s->extent[1] - s->originY - 0.5);
        double right = floor(s->extent[0] + s->extent[2] - s->originX - 0.5);
        double top = floor(s->extent[1] + s->extent[3] - s->originY - 0.5);
        if (left < 0) left = 0;
        if (bottom < 0) bottom = 0;
        if (right > s->width - 1) right = s->width - 1;
        if (top > s->height - 1) top = s->height - 1;
        if (left > right || bottom > top) {
            memset(out, 0, 4 * sizeof(float));
            return;
        }
        column = column < left ? (int)left : column > right ? (int)right : column;
        row = row < bottom ? (int)bottom : row > top ? (int)top : row;
    }
    if (s->pixels == NULL || column < 0 || row < 0 || column >= s->width || row >= s->height) {
        memset(out, 0, 4 * sizeof(float));
        return;
    }
    memcpy(out, s->pixels + ((size_t)(s->height - 1 - row) * s->width + column) * 4, 4 * sizeof(float));
}

static void sample(const CIKLSampler *s, double x, double y, float out[4]) {
    double fx = x - s->originX - 0.5, fy = y - s->originY - 0.5;

    if (s->nearest) {
        pixel(s, (int)floor(fx + 0.5), (int)floor(fy + 0.5), out);
        return;
    }
    double x0 = floor(fx), y0 = floor(fy), tx = fx - x0, ty = fy - y0;
    float a[4], b[4], c[4], d[4];
    pixel(s, (int)x0, (int)y0, a);
    pixel(s, (int)x0 + 1, (int)y0, b);
    pixel(s, (int)x0, (int)y0 + 1, c);
    pixel(s, (int)x0 + 1, (int)y0 + 1, d);
    for (int i = 0; i < 4; i++)
        out[i] = (float)((a[i] * (1 - tx) + b[i] * tx) * (1 - ty) + (c[i] * (1 - tx) + d[i] * tx) * ty);
}

static float apply1(int builtin, float x) {
    switch (builtin) {
    case B_ABS: return fabsf(x);
    case B_SIGN: return x > 0 ? 1.0f : x < 0 ? -1.0f : 0.0f;
    case B_FLOOR: return floorf(x);
    case B_CEIL: return ceilf(x);
    case B_FRACT: return x - floorf(x);
    case B_SIN: case B_SIN_: return sinf(x);
    case B_COS: case B_COS_: return cosf(x);
    case B_TAN: case B_TAN_: return tanf(x);
    case B_ASIN: return asinf(x);
    case B_ACOS: return acosf(x);
    case B_ATAN: return atanf(x);
    case B_EXP: return expf(x);
    case B_EXP2: return exp2f(x);
    case B_LOG: return logf(x);
    case B_LOG2: return log2f(x);
    case B_SQRT: return sqrtf(x);
    case B_INVERSESQRT: return 1.0f / sqrtf(x);
    case B_RADIANS: return x * (float)(M_PI / 180.0);
    case B_DEGREES: return x * (float)(180.0 / M_PI);
    }
    return x;
}

static void builtin(Run *r, const Node *n, CIKLValue *out) {
    CIKLValue a[3];
    int index = n->slot, width = n->width;

    memset(a, 0, sizeof(a));
    for (int i = 0; i < n->count && i < 3; i++)
        evaluate(r, n->list[i], &a[i]);
    memset(out, 0, sizeof(*out));
    out->n = width;
    switch (index) {
    case B_SAMPLE: {
        const CIKLSampler *s = samplerOf(r, &a[0]);
        if (s != NULL)
            sample(s, a[1].v[0], a[1].v[1], out->v);
        return;
    }
    case B_SAMPLERCOORD:
    case B_DESTCOORD:
        if (index == B_SAMPLERCOORD && samplerOf(r, &a[0]) == NULL)
            return;
        out->v[0] = (float)r->x;
        out->v[1] = (float)r->y;
        return;
    case B_SAMPLERTRANSFORM:
        if (samplerOf(r, &a[0]) != NULL) {
            out->v[0] = a[1].v[0];
            out->v[1] = a[1].v[1];
        }
        return;
    case B_SAMPLEREXTENT:
    case B_SAMPLERORIGIN:
    case B_SAMPLERSIZE: {
        const CIKLSampler *s = samplerOf(r, &a[0]);
        if (s == NULL)
            return;
        int first = index == B_SAMPLERSIZE ? 2 : 0;
        for (int i = 0; i < width; i++)
            out->v[i] = (float)s->extent[first + i];
        return;
    }
    case B_PREMULTIPLY:
        for (int i = 0; i < 3; i++)
            out->v[i] = a[0].v[i] * a[0].v[3];
        out->v[3] = a[0].v[3];
        return;
    case B_UNPREMULTIPLY:
        for (int i = 0; i < 3; i++)
            out->v[i] = a[0].v[3] > 0 ? a[0].v[i] / a[0].v[3] : 0;
        out->v[3] = a[0].v[3];
        return;
    case B_DOT:
    case B_LENGTH:
    case B_DISTANCE: {
        float sum = 0;
        for (int i = 0; i < a[0].n; i++) {
            float x = index == B_DISTANCE ? a[0].v[i] - a[1].v[i] : a[0].v[i];
            sum += index == B_DOT ? a[0].v[i] * a[1].v[i] : x * x;
        }
        out->v[0] = index == B_DOT ? sum : sqrtf(sum);
        return;
    }
    case B_NORMALIZE: {
        float sum = 0;
        for (int i = 0; i < a[0].n; i++)
            sum += a[0].v[i] * a[0].v[i];
        float length = sqrtf(sum);
        for (int i = 0; i < width; i++)
            out->v[i] = length > 0 ? a[0].v[i] / length : 0;
        return;
    }
    case B_CROSS:
        out->v[0] = a[0].v[1] * a[1].v[2] - a[0].v[2] * a[1].v[1];
        out->v[1] = a[0].v[2] * a[1].v[0] - a[0].v[0] * a[1].v[2];
        out->v[2] = a[0].v[0] * a[1].v[1] - a[0].v[1] * a[1].v[0];
        return;
    case B_SINCOS:
    case B_COSSIN:
        out->v[index == B_SINCOS ? 0 : 1] = sinf(a[0].v[0]);
        out->v[index == B_SINCOS ? 1 : 0] = cosf(a[0].v[0]);
        return;
    }
    for (int i = 0; i < width; i++) {
        float x = component(&a[0], i), y = n->count > 1 ? component(&a[1], i) : 0,
              z = n->count > 2 ? component(&a[2], i) : 0, v;
        switch (index) {
        case B_COMPARE: v = x < 0 ? y : z; break;
        case B_MIX: v = x + (y - x) * z; break;
        case B_CLAMP: v = fminf(fmaxf(x, y), z); break;
        case B_MIN: v = fminf(x, y); break;
        case B_MAX: v = fmaxf(x, y); break;
        case B_MOD: v = x - y * floorf(x / y); break;
        case B_STEP: v = y < x ? 0.0f : 1.0f; break;
        case B_SMOOTHSTEP: {
            float t = y != x ? (z - x) / (y - x) : (z < x ? 0.0f : 1.0f);
            t = fminf(fmaxf(t, 0), 1);
            v = t * t * (3 - 2 * t);
            break;
        }
        case B_POW: v = powf(x, y); break;
        case B_ATAN: v = n->count == 2 ? atan2f(x, y) : atanf(x); break;
        default: v = apply1(index, x); break;
        }
        out->v[i] = v;
    }
}

static void call(Run *r, const Node *n, CIKLValue *out) {
    const Function *f = &r->program->functions[n->slot];
    CIKLValue *frame = calloc(f->slotCount ? f->slotCount : 1, sizeof(CIKLValue));

    memset(out, 0, sizeof(*out));
    out->n = n->width;
    if (frame == NULL || r->depth >= kMaxDepth) {
        free(frame);
        r->failed = 1;
        return;
    }
    for (int i = 0; i < n->count; i++)
        evaluate(r, n->list[i], &frame[i]);
    CIKLValue *saved = r->frame;
    r->frame = frame;
    r->depth++;
    memset(&r->result, 0, sizeof(r->result));
    execute(r, f->body);
    r->depth--;
    r->frame = saved;
    if (f->returnWidth > 0) {
        for (int i = 0; i < f->returnWidth; i++)
            out->v[i] = component(&r->result, i);
    }
    free(frame);
}

static void store(Run *r, const Node *target, const CIKLValue *value) {
    if (target->kind == N_VAR) {
        CIKLValue *v = &r->frame[target->slot];
        v->n = target->width;
        for (int i = 0; i < target->width; i++)
            v->v[i] = target->isInt ? truncf(component(value, i)) : component(value, i);
    } else {
        CIKLValue *v = &r->frame[target->a->slot];
        for (int i = 0; i < target->swizzleCount; i++)
            v->v[target->swizzle[i]] = component(value, i);
    }
}

static float arithmetic(int op, float x, float y, int isInt) {
    switch (op) {
    case OP_ADD: return x + y;
    case OP_SUB: return x - y;
    case OP_MUL: return x * y;
    case OP_DIV: return isInt ? (y != 0 ? truncf(x / y) : 0) : x / y;
    }
    return 0;
}

static void evaluate(Run *r, const Node *n, CIKLValue *out) {
    CIKLValue a, b;

    if (r->failed) {
        memset(out, 0, sizeof(*out));
        out->n = n->width;
        return;
    }
    switch (n->kind) {
    case N_NUM:
        *out = (CIKLValue){ { n->k[0], n->k[1], n->k[2], n->k[3] }, n->width, 0 };
        return;
    case N_VAR:
        *out = r->frame[n->slot];
        out->n = n->width;
        return;
    case N_SWIZZLE:
        evaluate(r, n->a, &a);
        out->n = n->width;
        out->sampler = 0;
        for (int i = 0; i < n->swizzleCount; i++)
            out->v[i] = a.v[n->swizzle[i]];
        return;
    case N_UNARY:
        evaluate(r, n->a, &a);
        *out = a;
        if (n->op == OP_NEG)
            for (int i = 0; i < a.n; i++)
                out->v[i] = -a.v[i];
        else
            out->v[0] = a.v[0] == 0 ? 1.0f : 0.0f;
        return;
    case N_BINARY:
        evaluate(r, n->a, &a);
        evaluate(r, n->b, &b);
        memset(out, 0, sizeof(*out));
        out->n = n->width;
        if (n->op >= OP_LT) {
            float x = a.v[0], y = b.v[0];
            int t = 0;
            switch (n->op) {
            case OP_LT: t = x < y; break;
            case OP_GT: t = x > y; break;
            case OP_LE: t = x <= y; break;
            case OP_GE: t = x >= y; break;
            case OP_EQ:
            case OP_NE:
                t = 1;
                for (int i = 0; i < a.n; i++)
                    if (a.v[i] != b.v[i])
                        t = 0;
                if (n->op == OP_NE)
                    t = !t;
                break;
            }
            out->v[0] = (float)t;
            return;
        }
        for (int i = 0; i < n->width; i++)
            out->v[i] = arithmetic(n->op, component(&a, i), component(&b, i), n->isInt);
        return;
    case N_AND:
    case N_OR:
        evaluate(r, n->a, &a);
        memset(out, 0, sizeof(*out));
        out->n = 1;
        if ((a.v[0] != 0) == (n->kind == N_OR)) {
            out->v[0] = n->kind == N_OR;
            return;
        }
        evaluate(r, n->b, &b);
        out->v[0] = b.v[0] != 0;
        return;
    case N_COND:
        evaluate(r, n->a, &a);
        evaluate(r, a.v[0] != 0 ? n->b : n->c, out);
        return;
    case N_ASSIGN:
        evaluate(r, n->b, &b);
        if (n->op != 0) {
            evaluate(r, n->a, &a);
            for (int i = 0; i < n->width; i++)
                a.v[i] = arithmetic(n->op, a.v[i], component(&b, i), n->isInt);
            a.n = n->width;
            b = a;
        }
        store(r, n->a, &b);
        evaluate(r, n->a, out);
        return;
    case N_INCDEC:
        evaluate(r, n->a, &a);
        b = a;
        for (int i = 0; i < a.n; i++)
            b.v[i] += n->delta == 1 ? 1.0f : -1.0f;
        store(r, n->a, &b);
        *out = n->prefix ? b : a;
        return;
    case N_BUILTIN:
        builtin(r, n, out);
        return;
    case N_CALL:
        call(r, n, out);
        return;
    case N_CONSTRUCT: {
        int at = 0;
        memset(out, 0, sizeof(*out));
        out->n = n->width;
        for (int i = 0; i < n->count && at < n->width; i++) {
            evaluate(r, n->list[i], &a);
            if (n->count == 1 && a.n == 1) {
                for (; at < n->width; at++)
                    out->v[at] = a.v[0];
                break;
            }
            for (int j = 0; j < a.n && at < n->width; j++)
                out->v[at++] = a.v[j];
        }
        if (n->isInt)
            for (int i = 0; i < n->width; i++)
                out->v[i] = truncf(out->v[i]);
        return;
    }
    }
    r->failed = 1;
}

static int execute(Run *r, const Node *n) {
    CIKLValue v;

    if (n == NULL || r->failed)
        return FLOW_NEXT;
    switch (n->kind) {
    case S_BLOCK:
        for (int i = 0; i < n->count; i++) {
            int flow = execute(r, n->list[i]);
            if (flow != FLOW_NEXT)
                return flow;
            if (r->failed)
                return FLOW_RETURN;
        }
        return FLOW_NEXT;
    case S_DECL:
        memset(&v, 0, sizeof(v));
        v.n = n->width;
        if (n->a != NULL) {
            CIKLValue init;
            evaluate(r, n->a, &init);
            for (int i = 0; i < n->width; i++)
                v.v[i] = n->isInt ? truncf(component(&init, i)) : component(&init, i);
        }
        r->frame[n->slot] = v;
        return FLOW_NEXT;
    case S_EXPR:
        if (n->a != NULL)
            evaluate(r, n->a, &v);
        return FLOW_NEXT;
    case S_IF:
        evaluate(r, n->a, &v);
        return execute(r, v.v[0] != 0 ? n->b : n->c);
    case S_FOR:
        execute(r, n->a);
        for (int iterations = 0;; iterations++) {
            if (iterations == kMaxIterations || r->failed) {
                r->failed = 1;
                return FLOW_RETURN;
            }
            if (n->b != NULL) {
                evaluate(r, n->b, &v);
                if (v.v[0] == 0)
                    break;
            }
            int flow = execute(r, n->d);
            if (flow == FLOW_RETURN)
                return flow;
            if (flow == FLOW_BREAK)
                break;
            if (n->c != NULL)
                evaluate(r, n->c, &v);
        }
        return FLOW_NEXT;
    case S_RETURN:
        if (n->a != NULL)
            evaluate(r, n->a, &r->result);
        return FLOW_RETURN;
    case S_BREAK:
        return FLOW_BREAK;
    case S_CONTINUE:
        return FLOW_CONTINUE;
    }
    r->failed = 1;
    return FLOW_RETURN;
}

int CIKLRun(const CIKLProgram *program, int kernel, const CIKLValue *arguments,
            const CIKLSampler *samplers, int samplerCount, double x, double y, float out[4]) {
    const Function *f = kernelFunction(program, kernel);
    CIKLValue stackFrame[64], *frame;
    Run r;

    memset(out, 0, 4 * sizeof(float));
    if (f == NULL)
        return -1;
    frame = f->slotCount <= 64 ? stackFrame : calloc(f->slotCount, sizeof(CIKLValue));
    if (frame == NULL)
        return -1;
    memset(frame, 0, (f->slotCount <= 64 ? 64 : f->slotCount) * sizeof(CIKLValue));
    memcpy(frame, arguments, f->parameterCount * sizeof(CIKLValue));
    memset(&r, 0, sizeof(r));
    r.program = program;
    r.samplers = samplers;
    r.samplerCount = samplerCount;
    r.x = x;
    r.y = y;
    r.frame = frame;
    execute(&r, f->body);
    if (!r.failed)
        for (int i = 0; i < 4; i++)
            out[i] = component(&r.result, i);
    if (frame != stackFrame)
        free(frame);
    return r.failed ? -1 : 0;
}
