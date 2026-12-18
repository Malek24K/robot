import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import '../lib/core/utils.dart';
import '../lib/services/robot_api.dart';
import '../lib/services/firmware_package.dart';
import '../lib/services/firmware_update.dart';
void main(){
 const key='0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef';
 test('OTA sends local authenticated nonredirected request',()async{
  final api=RobotApi(otaClientFactory:()=>MockClient((r)async{expect(r.url.path,'/v1/ota/status');expect(r.followRedirects,false);expect(r.headers['X-Device-Key']??r.headers['x-device-key'],key);return http.Response(jsonEncode({'ok':true,'ota_protocol':1,'product':'VIMO','board':otaBoard,'layout':otaLayout,'firmware':'1.6.0','hardware_id':'robot-1','max_image_size':otaMaxImageBytes,'chunk_size':4096}),200);}));
  api.configure('192.168.1.50',key);expect((await api.otaStatus()).hardwareId,'robot-1');api.dispose();
 });
 test('404 explains first USB activation rather than network retry',()async{final api=RobotApi(otaClientFactory:()=>MockClient((_)async=>http.Response('missing',404)))..configure('192.168.1.50',key);await expectLater(api.otaStatus(),throwsA(isA<AppFailure>().having((e)=>e.message,'message',contains('USB'))));api.dispose();});
 test('connection error becomes retryable OTA network failure',()async{final api=RobotApi(otaClientFactory:()=>MockClient((_)async=>throw http.ClientException('offline')))..configure('192.168.1.50',key);await expectLater(api.otaStatus(),throwsA(isA<OtaNetworkFailure>()));api.dispose();});
 test('oversized response rejected',()async{final api=RobotApi(otaClientFactory:()=>MockClient((_)async=>http.Response('x'*4097,200)))..configure('192.168.1.50',key);await expectLater(api.otaStatus(),throwsA(isA<AppFailure>()));api.dispose();});
 test('unknown actions rejected locally',(){final api=RobotApi();expect(()=>api.otaCommand('erase',{}),throwsArgumentError);api.dispose();});
}
