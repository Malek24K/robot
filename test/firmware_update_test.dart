import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import '../lib/core/utils.dart';
import '../lib/services/firmware_package.dart';
import '../lib/services/firmware_update.dart';

Future<FirmwarePackage> package()async=>FirmwarePackage.parse(base64Decode((jsonDecode(File('test/fixtures/ota_synthetic.json').readAsStringSync())as Map)['packet_base64']as String));
Map<String,dynamic> statusMap(FirmwarePackage p)=>{'ok':true,'ota_protocol':1,'product':'VIMO','board':otaBoard,'layout':otaLayout,'firmware':'1.6.0','hardware_id':'robot-1','key_id':p.keyId,'running_elf_sha256':'0'*64,'available':true,'layout_ready':true,'signing_ready':true,'busy':false,'robot_busy':false,'rollback_supported':false,'max_image_size':otaMaxImageBytes,'chunk_size':4096};
class FakeOta implements OtaTransport{
 FakeOta(this.p):state=statusMap(p);
 final FirmwarePackage p;final Map<String,dynamic> state;
 final actions=<String>[];int received=0;bool committed=false,lostChunk=false,lostCommit=false,badAck=false,wrongBootDevice=false,wrongBootHash=false;String id='';
 @override Future<OtaStatus> otaStatus()async=>OtaStatus.fromJson({...state,if(committed)...{'firmware':p.version,'running_elf_sha256':wrongBootHash?'f'*64:p.elfSha256,'hardware_id':wrongBootDevice?'other-robot':'robot-1'}});
 @override Future<Map<String,dynamic>> otaCommand(String action,Map<String,dynamic> body)async{
  actions.add(action);id=body['upload_id']as String;var phase='receiving';
  switch(action){
   case 'start': received=0;break;
   case 'chunk':
    final offset=body['offset']as int;final size=base64Decode(body['data']as String).length;
    if(offset==received)received+=size;
    if(lostChunk){lostChunk=false;throw const OtaNetworkFailure();}break;
   case 'finish':phase='verified';break;
   case 'commit':committed=true;phase='rebooting';if(lostCommit)throw const OtaNetworkFailure();break;
   case 'cancel':return {'ok':true};
  }
  return {'ok':true,'upload_id':id,'received':badAck&&action=='chunk'?received+1:received,'total':p.imageSize,'phase':phase};
 }
}
Future<void> noDelay(Duration _)async{}
void main(){
 test('acknowledged transfer then same-device/version/ELF confirmation',()async{final p=await package();final t=FakeOta(p);final events=<FirmwareProgress>[];await FirmwareUpdater(t,delay:noDelay).install(p,expectedHardwareId:'robot-1',onProgress:events.add);expect(events.last.stage,FirmwareStage.confirmed);expect(t.received,p.imageSize);expect(t.actions.contains('cancel'),false);});
 test('lost chunk reply retries safely',()async{final p=await package();final t=FakeOta(p)..lostChunk=true;await FirmwareUpdater(t,delay:noDelay).install(p,expectedHardwareId:'robot-1',onProgress:(_){});expect(t.actions.where((a)=>a=='chunk').length,(p.imageSize+4095)~/4096+1);});
 test('lost commit reply is confirmed without repeating commit',()async{final p=await package();final t=FakeOta(p)..lostCommit=true;await FirmwareUpdater(t,delay:noDelay).install(p,expectedHardwareId:'robot-1',onProgress:(_){});expect(t.actions.where((a)=>a=='commit').length,1);});
 test('wrong chunk ACK cancels before commit',()async{final p=await package();final t=FakeOta(p)..badAck=true;await expectLater(FirmwareUpdater(t,delay:noDelay).install(p,expectedHardwareId:'robot-1',onProgress:(_){}),throwsA(isA<AppFailure>()));expect(t.actions.last,'cancel');expect(t.committed,false);});
 test('cancel after start never commits',()async{final p=await package();final t=FakeOta(p);await expectLater(FirmwareUpdater(t,delay:noDelay).install(p,expectedHardwareId:'robot-1',onProgress:(_){},cancelled:()=>t.actions.contains('start')),throwsA(isA<AppFailure>()));expect(t.actions.last,'cancel');expect(t.committed,false);});
 for(final field in ['hardware_id','layout_ready','signing_ready','key_id','firmware','robot_busy']){
  test('preflight rejects $field without flash request',()async{final p=await package();final t=FakeOta(p);t.state[field]={'hardware_id':'other','layout_ready':false,'signing_ready':false,'key_id':'0'*16,'firmware':'1.6.1','robot_busy':true}[field];await expectLater(FirmwareUpdater(t,delay:noDelay).install(p,expectedHardwareId:'robot-1',onProgress:(_){}),throwsA(isA<AppFailure>()));expect(t.actions,isEmpty);});
 }
 test('wrong device after reboot is not success',()async{final p=await package();final t=FakeOta(p)..wrongBootDevice=true;final stages=<FirmwareStage>[];await expectLater(FirmwareUpdater(t,delay:noDelay).install(p,expectedHardwareId:'robot-1',onProgress:(v)=>stages.add(v.stage)),throwsA(isA<AppFailure>()));expect(stages.contains(FirmwareStage.confirmed),false);});
 test('missing confirmation is not success and never cancels committed image',()async{final p=await package();final t=FakeOta(p)..wrongBootHash=true;final stages=<FirmwareStage>[];await expectLater(FirmwareUpdater(t,delay:noDelay,confirmationTimeout:Duration.zero).install(p,expectedHardwareId:'robot-1',onProgress:(v)=>stages.add(v.stage)),throwsA(isA<AppFailure>()));expect(stages.contains(FirmwareStage.confirmed),false);expect(t.actions.contains('cancel'),false);});
}
