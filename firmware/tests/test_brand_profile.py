"""Execute the actual default-name migration block with host storage mocks."""
from pathlib import Path
import subprocess,tempfile
root=Path(__file__).resolve().parents[1]
source=(root/'VIMO_ESP32C3/Connected.h').read_text()
start=source.index(' profileName=prefsOk?')
end=source.index(' staSsid=',start)
block=source[start:end]
harness=r'''
#include <cassert>
#include <cctype>
#include <iostream>
#include <map>
#include <string>
class String : public std::string {
public:
 using std::string::string;
 String(const std::string& s):std::string(s){}
 bool equalsIgnoreCase(const char* value) const {
   std::string other(value); if(size()!=other.size())return false;
   for(size_t i=0;i<size();++i)
     if(std::tolower((unsigned char)(*this)[i])!=std::tolower((unsigned char)other[i]))return false;
   return true;
 }
};
struct Preferences {
 std::map<std::string,String> values;
 int writes=0; bool fail=false;
 String getString(const char* key,const char* fallback) {
  auto it=values.find(key);return it==values.end()?String(fallback):it->second;
 }
 size_t putString(const char* key,const String& value) {
  ++writes;if(fail)return 0;values[key]=value;return value.size();
 }
} prefs;
struct SerialMock { void println(const char*) {} } Serial;
bool prefsOk=true;String profileName;
void migrate(){
__BLOCK__
}
int main(){
 for(const char* name:{"NUNO","nuno","NuNo","نونو"}){
  prefs=Preferences{};prefs.values["profileName"]=name;prefs.values["staPass"]="keep-secret";
  prefs.values["apiKey"]="keep-key";prefsOk=true;migrate();
  assert(profileName=="فيمو"&&prefs.values["profileName"]=="فيمو");
  assert(prefs.values["staPass"]=="keep-secret"&&prefs.values["apiKey"]=="keep-key");
  assert(prefs.writes==1);migrate();assert(prefs.writes==1);
 }
 std::cout<<"PASS former defaults migrate once; saved credentials stay untouched\n";
 for(const char* name:{"VIMO","فيمو","صديقي","Desk robot","NUNO Junior"}){
  prefs=Preferences{};prefs.values["profileName"]=name;prefsOk=true;migrate();
  assert(profileName==name&&prefs.writes==0);
 }
 std::cout<<"PASS custom and already-renamed profile names are preserved\n";
 prefs=Preferences{};prefsOk=false;migrate();assert(profileName=="فيمو"&&prefs.writes==0);
 prefs=Preferences{};prefsOk=true;migrate();assert(profileName=="فيمو");
 std::cout<<"PASS new and unavailable storage use Arabic default\n";
 prefs=Preferences{};prefsOk=true;prefs.values["profileName"]="NUNO";prefs.fail=true;
 migrate();assert(profileName=="فيمو"&&prefs.values["profileName"]=="NUNO");
 prefs.fail=false;migrate();assert(prefs.values["profileName"]=="فيمو");
 std::cout<<"PASS failed write retains old storage and can retry later\n";
}
'''.replace('__BLOCK__',block)
with tempfile.TemporaryDirectory() as d:
 path=Path(d);(path/'test.cpp').write_text(harness)
 subprocess.run(['g++','-std=c++17','-Wall','-Wextra',str(path/'test.cpp'),'-o',str(path/'test')],check=True)
 subprocess.run([str(path/'test')],check=True)
print('Scope: extracted C++ block with mock storage, not an ESP32 SDK build.')
