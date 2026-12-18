#pragma once
#include "Arduino.h"
class Print {
 public:
  virtual ~Print() {}
  virtual size_t write(uint8_t)=0;
  size_t write(const uint8_t* data,size_t n){size_t count=0;while(n--)count+=write(*data++);return count;}
  size_t print(const char* s){return write(reinterpret_cast<const uint8_t*>(s),strlen(s));}
  size_t print(const String& s){return print(s.c_str());}
};
