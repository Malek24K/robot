// Host-side test data is NOT an executable firmware release.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import '../lib/core/utils.dart';
import '../lib/services/firmware_package.dart';

Uint8List fixture() => base64Decode((jsonDecode(File('test/fixtures/ota_synthetic.json').readAsStringSync()) as Map)['packet_base64'] as String);
Uint8List replaceHeader(Uint8List input, void Function(Map<String,dynamic>) change) {
 final n=ByteData.sublistView(input,8,12).getUint32(0,Endian.little);
 final m=jsonDecode(utf8.decode(input.sublist(12,12+n))) as Map<String,dynamic>;change(m);
 final header=utf8.encode(jsonEncode(m));final length=ByteData(4)..setUint32(0,header.length,Endian.little);
 return Uint8List.fromList([...ascii.encode('VIMOOTA1'),...length.buffer.asUint8List(),...header,...input.sublist(12+n)]);
}
void main(){
 test('valid package parses version, image, hashes',()async{final p=await FirmwarePackage.parse(fixture());expect(p.version,'1.6.1');expect(p.imageSize,greaterThan(1024));expect(p.keyId.length,16);});
 test('truncated file rejected',()async{final b=fixture();await expectLater(FirmwarePackage.parse(Uint8List.sublistView(b,0,b.length-1)),throwsA(isA<AppFailure>()));});
 test('corrupted image rejected',()async{final b=fixture();b[b.length-1]^=1;await expectLater(FirmwarePackage.parse(b),throwsA(isA<AppFailure>()));});
 test('wrong board rejected',()async{await expectLater(FirmwarePackage.parse(replaceHeader(fixture(),(m)=>m['board']='esp32')),throwsA(isA<AppFailure>()));});
 test('unknown manifest field rejected',()async{await expectLater(FirmwarePackage.parse(replaceHeader(fixture(),(m)=>m['extra']=true)),throwsA(isA<AppFailure>()));});
 test('non-integer format rejected',()async{await expectLater(FirmwarePackage.parse(replaceHeader(fixture(),(m)=>m['format']=1.5)),throwsA(isA<AppFailure>()));});
 test('short signature rejected',()async{await expectLater(FirmwarePackage.parse(replaceHeader(fixture(),(m)=>m['signature']='AAAA')),throwsA(isA<AppFailure>()));});
 test('numeric ordering and canonical versions',(){expect(firmwareVersionCode('1.10.0'),greaterThan(firmwareVersionCode('1.9.999')));for(final v in ['1.2','01.2.3','1.2.3-beta','1000.1.1','1.2.-1']){expect(()=>firmwareVersionCode(v),throwsA(isA<AppFailure>()));}});
}
