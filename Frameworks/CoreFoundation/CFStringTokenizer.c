/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * CFStringTokenizerCopyBestStringLanguage: a guess of a text's language.
 *
 * The script decides first: kana is Japanese, Hangul Korean, other Han
 * Chinese (zh-Hans; simplified and traditional are not told apart),
 * Cyrillic Russian (Ukrainian with і, ї, є or ґ), and each of the other
 * scripts below its main language. Latin text is scored by its common
 * short words and its letters with diacritics, for English, Spanish,
 * French, German, Italian, Portuguese and Dutch; with neither, there is
 * no guess (NULL), as when the text has no letters at all. Like the
 * reference's, the guess needs a sentence or more to be reliable.
 */

#include <CoreFoundation/CFStringTokenizer.h>
#include <CoreFoundation/CoreFoundation.h>
#include <stdlib.h>
#include <string.h>

enum { kHan, kKana, kHangul, kCyrillic, kUkrainian, kGreek, kArabic, kPersian, kHebrew, kThai, kDevanagari,
       kBengali, kTamil, kArmenian, kGeorgian, kLatin, kScripts };

static const char *const scriptLanguage[kScripts] = {
    [kHan] = "zh-Hans", [kKana] = "ja", [kHangul] = "ko", [kCyrillic] = "ru", [kUkrainian] = "uk",
    [kGreek] = "el", [kArabic] = "ar", [kPersian] = "fa", [kHebrew] = "he", [kThai] = "th",
    [kDevanagari] = "hi", [kBengali] = "bn", [kTamil] = "ta", [kArmenian] = "hy", [kGeorgian] = "ka",
};

static int scriptOf(UniChar c) {
    if ((c >= 0x3040 && c <= 0x30FF) || (c >= 0x31F0 && c <= 0x31FF) || (c >= 0xFF66 && c <= 0xFF9F))
        return kKana;
    if ((c >= 0x4E00 && c <= 0x9FFF) || (c >= 0x3400 && c <= 0x4DBF) || (c >= 0xF900 && c <= 0xFAFF))
        return kHan;
    if ((c >= 0xAC00 && c <= 0xD7AF) || (c >= 0x1100 && c <= 0x11FF) || (c >= 0x3130 && c <= 0x318F))
        return kHangul;
    if (c == 0x0456 || c == 0x0457 || c == 0x0454 || c == 0x0491 || c == 0x0406 || c == 0x0407 || c == 0x0404 ||
        c == 0x0490)
        return kUkrainian;
    if (c >= 0x0400 && c <= 0x052F)
        return kCyrillic;
    if (c >= 0x0370 && c <= 0x03FF)
        return kGreek;
    if (c == 0x067E || c == 0x0686 || c == 0x0698 || c == 0x06AF || c == 0x06CC)
        return kPersian;
    if ((c >= 0x0600 && c <= 0x06FF) || (c >= 0x0750 && c <= 0x077F))
        return kArabic;
    if (c >= 0x0590 && c <= 0x05FF)
        return kHebrew;
    if (c >= 0x0E00 && c <= 0x0E7F)
        return kThai;
    if (c >= 0x0900 && c <= 0x097F)
        return kDevanagari;
    if (c >= 0x0980 && c <= 0x09FF)
        return kBengali;
    if (c >= 0x0B80 && c <= 0x0BFF)
        return kTamil;
    if (c >= 0x0530 && c <= 0x058F)
        return kArmenian;
    if (c >= 0x10A0 && c <= 0x10FF)
        return kGeorgian;
    if ((c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= 0x00C0 && c <= 0x024F && c != 0x00D7 && c != 0x00F7))
        return kLatin;
    return -1;
}

/* The Latin languages: their common short words and their letters. */
typedef struct {
    const char *code;
    const char *words;      /* space-separated, lower case, ASCII or UTF-8 */
    const UniChar *letters; /* letters with diacritics that point to it */
} LatinLanguage;

static const UniChar esLetters[] = { 0x00F1, 0x00BF, 0x00A1, 0x00E1, 0x00ED, 0x00F3, 0x00FA, 0 };
static const UniChar frLetters[] = { 0x00E8, 0x00EA, 0x00E0, 0x00E7, 0x00EB, 0x00EE, 0x00F4, 0x00FB, 0x0153, 0 };
static const UniChar deLetters[] = { 0x00DF, 0x00E4, 0x00F6, 0x00FC, 0 };
static const UniChar itLetters[] = { 0x00F2, 0x00EC, 0x00F9, 0x00E8, 0 };
static const UniChar ptLetters[] = { 0x00E3, 0x00F5, 0x00E7, 0x00E2, 0x00EA, 0x00F4, 0 };
static const UniChar nlLetters[] = { 0x0133, 0 };
static const UniChar noLetters[] = { 0 };

static const LatinLanguage latin[] = {
    { "en", " the and of to is in that it you was for are with this have not be on at by but what from they ", noLetters },
    { "es", " el la los las de que y en un una es por para con no se su lo como pero del al ", esLetters },
    { "fr", " le la les de des et est un une que qui pas pour dans ce il je vous sur au du ", frLetters },
    { "de", " der die das und ist nicht ich ein eine zu den mit sie es auf dem des sich wir ", deLetters },
    { "it", " il la di che e un una non per sono del della lo gli le con si ho ma ", itLetters },
    { "pt", " o a os as de que e um uma não para com por se do da em é mas ", ptLetters },
    { "nl", " de het een en van is dat niet ik je op te zijn met voor maar ", nlLetters },
};
#define kLatinLanguages (sizeof(latin) / sizeof(latin[0]))

static Boolean hasLetter(const UniChar *letters, UniChar c) {
    for (; *letters != 0; letters++)
        if (*letters == c)
            return true;
    return false;
}

/* A word's score for each language: one for each list it is in. */
static void scoreWord(const char *word, int scores[]) {
    size_t n = strlen(word);
    if (n == 0 || n > 16)
        return;
    char needle[20];
    needle[0] = ' ';
    memcpy(needle + 1, word, n);
    needle[n + 1] = ' ';
    needle[n + 2] = '\0';
    for (size_t l = 0; l < kLatinLanguages; l++)
        if (strstr(latin[l].words, needle) != NULL)
            scores[l] += 2;
}

CFStringRef CFStringTokenizerCopyBestStringLanguage(CFStringRef string, CFRange range) {
    if (string == NULL)
        return NULL;
    CFIndex length = CFStringGetLength(string);
    if (range.location < 0 || range.length <= 0 || range.location >= length)
        return NULL;
    if (range.location + range.length > length)
        range.length = length - range.location;

    UniChar *chars = malloc(sizeof(UniChar) * (size_t)range.length);
    if (chars == NULL)
        return NULL;
    CFStringGetCharacters(string, range, chars);

    int counts[kScripts] = { 0 };
    int scores[kLatinLanguages] = { 0 };
    char word[20];
    size_t w = 0;
    Boolean wordTooLong = false;
    for (CFIndex i = 0; i <= range.length; i++) {
        UniChar c = i < range.length ? chars[i] : ' ';
        int script = scriptOf(c);
        if (script >= 0)
            counts[script]++;
        if (script == kLatin) {
            /* Lower case (ASCII and Latin-1 are enough for the lists). */
            UniChar lower = (c >= 'A' && c <= 'Z') || (c >= 0x00C0 && c <= 0x00DE && c != 0x00D7) ? (UniChar)(c + 0x20) : c;
            for (size_t l = 0; l < kLatinLanguages; l++)
                if (hasLetter(latin[l].letters, lower))
                    scores[l]++;
            /* The word, in UTF-8, for the word lists. */
            char utf8[4];
            size_t k = 0;
            if (lower < 0x80)
                utf8[k++] = (char)lower;
            else if (lower < 0x800) {
                utf8[k++] = (char)(0xC0 | (lower >> 6));
                utf8[k++] = (char)(0x80 | (lower & 0x3F));
            } else {
                utf8[k++] = (char)(0xE0 | (lower >> 12));
                utf8[k++] = (char)(0x80 | ((lower >> 6) & 0x3F));
                utf8[k++] = (char)(0x80 | (lower & 0x3F));
            }
            if (w + k < sizeof(word)) {
                memcpy(word + w, utf8, k);
                w += k;
            } else
                wordTooLong = true;
        } else {
            if (w > 0 && !wordTooLong) {
                word[w] = '\0';
                scoreWord(word, scores);
            }
            w = 0;
            wordTooLong = false;
        }
    }
    free(chars);

    /* Kana marks Japanese even among Han; Ukrainian letters mark
       Ukrainian among Cyrillic, and Persian letters Persian among Arabic. */
    if (counts[kKana] > 0)
        return CFStringCreateWithCString(NULL, "ja", kCFStringEncodingASCII);
    if (counts[kUkrainian] > 0)
        counts[kUkrainian] += counts[kCyrillic], counts[kCyrillic] = 0;
    if (counts[kPersian] > 0)
        counts[kPersian] += counts[kArabic], counts[kArabic] = 0;
    int best = -1;
    for (int s = 0; s < kScripts; s++)
        if (counts[s] > 0 && (best < 0 || counts[s] > counts[best]))
            best = s;
    if (best < 0)
        return NULL;
    if (best != kLatin)
        return CFStringCreateWithCString(NULL, scriptLanguage[best], kCFStringEncodingASCII);
    int top = -1;
    for (size_t l = 0; l < kLatinLanguages; l++)
        if (scores[l] > 0 && (top < 0 || scores[l] > scores[top]))
            top = (int)l;
    return top < 0 ? NULL : CFStringCreateWithCString(NULL, latin[top].code, kCFStringEncodingASCII);
}
