/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * OpenCL.framework has no OpenCL yet: it defines nothing (decided
 * 16 Dec 2026). LibreOffice's libclewlo links it and imports no symbol
 * from it: clew looks the functions up at run time, finds none and
 * reports no OpenCL platform, as on a machine without one. A first step:
 * a real OpenCL follows. A framework's
 * library is linked from its objects, so it is built from this file.
 */
