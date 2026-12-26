#pragma once

#include <dlfcn.h>
#include <optional>
#include <utility>

extern "C" bool TsumugiSetViewLayoutSize(void *viewport, const void *size, std::optional<double> &&scale, std::optional<double> &&width);
