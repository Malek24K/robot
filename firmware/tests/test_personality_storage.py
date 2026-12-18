"""Execute the actual sketch's NVS saving helper with injected storage failures."""
from pathlib import Path
import subprocess, tempfile
root=Path(__file__).resolve().parents[1]
s=(root/'VIMO_ESP32C3/VIMO_ESP32C3.ino').read_text()
actual=s[s.index('bool savePersonality('):s.index('bool isAsciiMessage(')]
prefix=r'''
#include <string>
#include <cassert>
#include <cstdio>
using String=std::string;
String personality="curious";
bool prefsOk=true;
struct Prefs {
 String stored="curious";int writes=0;bool fail=false,corrupt=false;
 String getString(const char*,const char*){return stored;}
 size_t putString(const char*,const String& value){++writes;if(fail)return 0;stored=corrupt?"wrong":value;return value.size();}
}prefs;
'''
tests=r'''
int main(){
 assert(savePersonality("calm"));assert(personality=="calm" && prefs.stored=="calm" && prefs.writes==1);
 assert(savePersonality("calm"));assert(prefs.writes==1);
 prefs.fail=true;assert(!savePersonality("playful"));assert(personality=="calm" && prefs.stored=="calm");
 prefs.fail=false;prefs.corrupt=true;assert(!savePersonality("playful"));assert(personality=="calm");
 prefs.corrupt=false;assert(savePersonality("playful"));assert(personality=="playful");
 personality="curious";personality=prefs.getString("personality","curious");assert(personality=="playful");
 prefsOk=false;int writes=prefs.writes;assert(!savePersonality("calm"));assert(prefs.writes==writes);
 puts("PASS: persisted personality, idempotent write, restart read, write/readback/unavailable-storage failures.");
}
'''
with tempfile.TemporaryDirectory() as tmp:
 cpp=Path(tmp)/'test.cpp';exe=Path(tmp)/'test';cpp.write_text(prefix+actual+tests)
 subprocess.run(['g++','-std=c++11','-Wall','-Wextra','-Werror',str(cpp),'-o',str(exe)],check=True)
 subprocess.run([str(exe)],check=True)
