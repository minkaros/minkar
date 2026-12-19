// SPDX-License-Identifier: BSD-2-Clause
// Copyright (c) 2026 The Minkar contributors
// Part of Minkar.
//
// NSCloneCommand, NSCreateCommand and NSDeleteCommand, and NSObject's
// scripting methods they call (NSScriptStandardSuiteCommands.h,
// NSObjectScripting.h). Built with ARC.
//
// The argument keys (ToLocation and WithProperties of "duplicate";
// ObjectClass, Location, KeyDictionary and ObjectData of "make") are the
// Cocoa keys the Cocoa Scripting Guide's Standard Suite gives those
// commands' parameters.

#import <Foundation/NSScriptStandardSuiteCommands.h>
#import <Foundation/NSObjectScripting.h>
#import <Foundation/NSScriptObjectSpecifiers.h>
#import <Foundation/NSScriptClassDescription.h>
#import <Foundation/NSScriptSuiteRegistry.h>
#import <Foundation/NSScriptKeyValueCoding.h>
#import <Foundation/Foundation.h>

static NSString *const kToLocation = @"ToLocation";
static NSString *const kWithProperties = @"WithProperties";
static NSString *const kObjectClass = @"ObjectClass";
static NSString *const kLocation = @"Location";
static NSString *const kKeyDictionary = @"KeyDictionary";
static NSString *const kObjectData = @"ObjectData";

/* The top-level container: the application, when there is one. */
static id applicationObject(void) {
    Class application = NSClassFromString(@"NSApplication");
    if (![application respondsToSelector:@selector(sharedApplication)])
        return nil;
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Warc-performSelector-leaks"
    return [application performSelector:@selector(sharedApplication)];
#pragma clang diagnostic pop
}

/* The container of the objects a specifier names. */
static id containerOfSpecifier(NSScriptObjectSpecifier *specifier) {
    NSScriptObjectSpecifier *container = specifier.containerSpecifier;
    return container != nil ? container.objectsByEvaluatingSpecifier : applicationObject();
}

/* The objects a specifier names, as an array. */
static NSArray *objectsOfSpecifier(NSScriptObjectSpecifier *specifier) {
    id objects = specifier.objectsByEvaluatingSpecifier;
    if (objects == nil)
        return nil;
    return [objects isKindOfClass:[NSArray class]] ? objects : @[ objects ];
}

/* A container's value for a key, nil when it has none. */
static id valueOfKey(id container, NSString *key) {
    if (container == nil || key == nil)
        return nil;
    @try {
        return [container valueForKey:key];
    } @catch (NSException *exception) {
        return nil;
    }
}

/* Inserts an object as a positional specifier says (replacing, at an
   index, or at the end of the key). */
static void insertAt(id container, NSString *key, NSInteger index, BOOL replaces, id object) {
    if (replaces && index >= 0)
        [container replaceValueAtIndex:(NSUInteger)index inPropertyWithKey:key withValue:object];
    else if (index >= 0)
        [container insertValue:object atIndex:(NSUInteger)index inPropertyWithKey:key];
    else
        [container insertValue:object inPropertyWithKey:key];
}

/* Properties keyed by Apple event codes (NSNumbers) are given the keys
   the class description has for them; string keys stay. */
static NSDictionary *resolveKeys(NSDictionary *properties, NSScriptClassDescription *description) {
    if (![properties isKindOfClass:[NSDictionary class]])
        return @{};
    NSMutableDictionary *resolved = [NSMutableDictionary dictionary];
    [properties enumerateKeysAndObjectsUsingBlock:^(id key, id value, BOOL *stop) {
        NSString *name = nil;
        if ([key isKindOfClass:[NSString class]])
            name = key;
        else if ([key isKindOfClass:[NSNumber class]])
            name = [description keyWithAppleEventCode:(FourCharCode)[key unsignedIntValue]];
        if (name != nil)
            resolved[name] = value;
    }];
    return resolved;
}

#pragma mark - NSObject (NSScripting)

@implementation NSObject (NSScripting)

- (NSDictionary *)scriptingProperties {
    NSScriptClassDescription *description = [NSScriptClassDescription classDescriptionForClass:[self class]];
    if (description == nil)
        return nil;
    NSMutableDictionary *properties = [NSMutableDictionary dictionary];
    NSMutableArray *keys = [NSMutableArray arrayWithArray:description.attributeKeys ?: @[]];
    [keys addObjectsFromArray:description.toOneRelationshipKeys ?: @[]];
    for (NSString *key in keys) {
        if (![description hasReadablePropertyForKey:key])
            continue;
        id value = valueOfKey(self, key);
        if (value != nil)
            properties[key] = value;
    }
    return properties;
}

- (void)setScriptingProperties:(NSDictionary *)properties {
    [properties enumerateKeysAndObjectsUsingBlock:^(NSString *key, id value, BOOL *stop) {
        [self setValue:[self coerceValue:value forKey:key] forKey:key];
    }];
}

- (id)copyScriptingValue:(id)value forKey:(NSString *)key withProperties:(NSDictionary *)properties {
    if ([value isKindOfClass:[NSArray class]]) {
        NSMutableArray *copies = [NSMutableArray array];
        for (id element in value) {
            id copy = [self copyScriptingValue:element forKey:key withProperties:properties];
            if (copy == nil)
                return nil;
            [copies addObject:copy];
        }
        return copies;
    }
    if (![value conformsToProtocol:@protocol(NSCopying)])
        return nil;
    id copy = [value copy];
    if (properties.count != 0)
        [copy setScriptingProperties:properties];
    return copy;
}

- (id)newScriptingObjectOfClass:(Class)objectClass forValueForKey:(NSString *)key
              withContentsValue:(id)contentsValue properties:(NSDictionary *)properties {
    id object = [[objectClass alloc] init];
    if (object == nil)
        return nil;
    if (contentsValue != nil) {
        NSString *contentsKey =
            [NSScriptClassDescription classDescriptionForClass:objectClass].defaultSubcontainerAttributeKey;
        if (contentsKey != nil)
            [object setValue:[object coerceValue:contentsValue forKey:contentsKey] forKey:contentsKey];
    }
    if (properties.count != 0)
        [object setScriptingProperties:properties];
    return object;
}

@end

#pragma mark - NSCloneCommand

@implementation NSCloneCommand {
    NSScriptObjectSpecifier *_keySpecifier;
}

/* The command goes to the objects' container; the objects stay its key
   specifier. */
- (void)setReceiversSpecifier:(NSScriptObjectSpecifier *)receiversRef {
    _keySpecifier = receiversRef;
    [super setReceiversSpecifier:receiversRef.containerSpecifier];
}

- (NSScriptObjectSpecifier *)keySpecifier {
    return _keySpecifier;
}

- (id)performDefaultImplementation {
    NSScriptObjectSpecifier *specifier = _keySpecifier;
    NSString *key = specifier.key;
    id container = containerOfSpecifier(specifier);
    NSArray *originals = objectsOfSpecifier(specifier);
    if (container == nil || key == nil || originals == nil) {
        self.scriptErrorNumber = NSReceiverEvaluationScriptError;
        return nil;
    }

    NSArray *elements = valueOfKey(container, key);
    id destination = container;
    NSString *destinationKey = key;
    NSInteger index = -1;
    BOOL replaces = NO;
    NSPositionalSpecifier *location = self.evaluatedArguments[kToLocation];
    if ([location isKindOfClass:[NSPositionalSpecifier class]]) {
        [location setInsertionClassDescription:[NSScriptClassDescription classDescriptionForClass:[originals[0] class]]];
        destination = location.insertionContainer;
        destinationKey = location.insertionKey;
        index = location.insertionIndex;
        replaces = location.insertionReplaces;
        if (destination == nil || destinationKey == nil) {
            self.scriptErrorNumber = NSArgumentsWrongScriptError;
            return nil;
        }
    } else if ([elements isKindOfClass:[NSArray class]]) {
        /* No location: right after the last original. */
        for (id original in originals) {
            NSUInteger at = [elements indexOfObjectIdenticalTo:original];
            if (at != NSNotFound && (NSInteger)at + 1 > index)
                index = (NSInteger)at + 1;
        }
    }

    NSDictionary *properties = self.evaluatedArguments[kWithProperties];
    NSScriptClassDescription *description = [NSScriptClassDescription classDescriptionForClass:[originals[0] class]];
    properties = resolveKeys(properties, description);
    id copies = [destination copyScriptingValue:originals forKey:destinationKey withProperties:properties];
    if (![copies isKindOfClass:[NSArray class]] || [copies count] != originals.count) {
        self.scriptErrorNumber = NSOperationNotSupportedForKeyScriptError;
        return nil;
    }

    NSMutableArray *specifiers = [NSMutableArray array];
    for (id copy in copies) {
        if (![valueOfKey(destination, destinationKey) isKindOfClass:[NSArray class]]) {
            /* A to-one key takes the (last) copy. */
            [destination setValue:copy forKey:destinationKey];
        } else {
            insertAt(destination, destinationKey, index, replaces, copy);
            if (index >= 0 && !replaces)
                index++;
            replaces = NO;
        }
        NSScriptObjectSpecifier *copySpecifier = [copy objectSpecifier];
        [specifiers addObject:copySpecifier ?: copy];
    }
    return specifiers.count == 1 ? specifiers[0] : specifiers;
}

@end

#pragma mark - NSCreateCommand

@implementation NSCreateCommand

/* The ObjectClass argument: an Apple event class code, or the name of a
   scriptable class. */
- (NSScriptClassDescription *)createClassDescription {
    id objectClass = self.evaluatedArguments[kObjectClass];
    if ([objectClass isKindOfClass:[NSScriptClassDescription class]])
        return objectClass;
    if ([objectClass isKindOfClass:[NSNumber class]])
        return [[NSScriptSuiteRegistry sharedScriptSuiteRegistry]
            classDescriptionWithAppleEventCode:(FourCharCode)[objectClass unsignedIntValue]];
    if ([objectClass isKindOfClass:[NSString class]]) {
        Class class = NSClassFromString(objectClass);
        return class != Nil ? [NSScriptClassDescription classDescriptionForClass:class] : nil;
    }
    return nil;
}

- (NSDictionary *)resolvedKeyDictionary {
    return resolveKeys(self.evaluatedArguments[kKeyDictionary], self.createClassDescription);
}

- (id)performDefaultImplementation {
    NSScriptClassDescription *description = self.createClassDescription;
    Class objectClass = NSClassFromString(description.implementationClassName ?: description.className);
    if (description == nil || objectClass == Nil) {
        self.scriptErrorNumber = NSArgumentsWrongScriptError;
        return nil;
    }

    id container = nil;
    NSString *key = nil;
    NSInteger index = -1;
    BOOL replaces = NO;
    NSPositionalSpecifier *location = self.evaluatedArguments[kLocation];
    if ([location isKindOfClass:[NSPositionalSpecifier class]]) {
        [location setInsertionClassDescription:description];
        container = location.insertionContainer;
        key = location.insertionKey;
        index = location.insertionIndex;
        replaces = location.insertionReplaces;
    } else {
        /* No location: the end of the application's elements of that
           class. */
        container = applicationObject();
        NSScriptClassDescription *containerDescription =
            [NSScriptClassDescription classDescriptionForClass:[container class]];
        for (NSString *candidate in containerDescription.toManyRelationshipKeys)
            if ([[containerDescription classDescriptionForKey:candidate] isEqual:description]) {
                key = candidate;
                break;
            }
        if (key != nil && [containerDescription isLocationRequiredToCreateForKey:key]) {
            self.scriptErrorNumber = NSRequiredArgumentsMissingScriptError;
            return nil;
        }
    }
    if (container == nil || key == nil) {
        self.scriptErrorNumber = location != nil ? NSArgumentsWrongScriptError : NSRequiredArgumentsMissingScriptError;
        return nil;
    }

    id object = [container newScriptingObjectOfClass:objectClass forValueForKey:key
                                   withContentsValue:self.evaluatedArguments[kObjectData]
                                          properties:self.resolvedKeyDictionary];
    if (object == nil) {
        self.scriptErrorNumber = NSOperationNotSupportedForKeyScriptError;
        return nil;
    }
    if ([valueOfKey(container, key) isKindOfClass:[NSArray class]])
        insertAt(container, key, index, replaces, object);
    else
        [container setValue:object forKey:key];
    return [object objectSpecifier] ?: object;
}

@end

#pragma mark - NSDeleteCommand

@implementation NSDeleteCommand {
    NSScriptObjectSpecifier *_keySpecifier;
}

- (void)setReceiversSpecifier:(NSScriptObjectSpecifier *)receiversRef {
    _keySpecifier = receiversRef;
    [super setReceiversSpecifier:receiversRef.containerSpecifier];
}

- (NSScriptObjectSpecifier *)keySpecifier {
    return _keySpecifier;
}

- (id)performDefaultImplementation {
    NSScriptObjectSpecifier *specifier = _keySpecifier;
    NSString *key = specifier.key;
    id container = containerOfSpecifier(specifier);
    if (container == nil || key == nil) {
        self.scriptErrorNumber = NSReceiverEvaluationScriptError;
        return nil;
    }
    id value = valueOfKey(container, key);
    if (![value isKindOfClass:[NSArray class]]) {
        /* A to-one relationship: emptied. */
        [container setValue:nil forKey:key];
        return nil;
    }

    NSInteger count = 0;
    NSInteger *indices = [specifier indicesOfObjectsByEvaluatingWithContainer:container count:&count];
    NSMutableIndexSet *doomed = [NSMutableIndexSet indexSet];
    if (count == -1)
        [doomed addIndexesInRange:NSMakeRange(0, [value count])];
    else if (indices != NULL) {
        for (NSInteger i = 0; i < count; i++)
            if (indices[i] >= 0 && (NSUInteger)indices[i] < [value count])
                [doomed addIndex:(NSUInteger)indices[i]];
    } else {
        /* A specifier that gives no indices (a name or a unique ID, say):
           the objects it evaluates to. */
        for (id object in objectsOfSpecifier(specifier) ?: @[]) {
            NSUInteger at = [value indexOfObjectIdenticalTo:object];
            if (at != NSNotFound)
                [doomed addIndex:at];
        }
        if (doomed.count == 0) {
            self.scriptErrorNumber = NSReceiverEvaluationScriptError;
            return nil;
        }
    }
    /* From the last, so the indices still hold. */
    [doomed enumerateIndexesWithOptions:NSEnumerationReverse usingBlock:^(NSUInteger index, BOOL *stop) {
        [container removeValueAtIndex:index fromPropertyWithKey:key];
    }];
    return nil;
}

@end
