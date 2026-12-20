/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 *
 * libGL.dylib in OpenGL.framework/Libraries: the OpenGL library by its
 * path. Programs that load GL by dlopen instead of linking the framework
 * (ANGLE's CGL display opens
 * /System/Library/Frameworks/OpenGL.framework/Libraries/libGL.dylib and
 * looks every gl* entry point up with dlsym) find here the framework's
 * own entry points: this library has no code, it re-exports OpenGL.
 */
