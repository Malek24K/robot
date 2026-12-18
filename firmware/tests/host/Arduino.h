#pragma once
#include <stdint.h>
#include <stddef.h>
#include <stdlib.h>
#include <string.h>
#include <string>
#include <math.h>
#define PROGMEM
using String=std::string;
class __FlashStringHelper;
inline float radians(float deg){return deg*0.017453292519943295f;}
#ifndef min
#define min(a,b) ((a)<(b)?(a):(b))
#endif
#ifndef max
#define max(a,b) ((a)>(b)?(a):(b))
#endif
