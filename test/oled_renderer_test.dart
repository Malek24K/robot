import 'dart:convert';
import 'dart:ui' as ui;
import 'package:flutter_test/flutter_test.dart';
import '../lib/services/oled_renderer.dart';
import '../lib/core/utils.dart';
void main(){
 TestWidgetsFlutterBinding.ensureInitialized();
 test('Arabic shaping direction and Latin first-strong direction',(){
  expect(OledRenderer.direction('أنا معك'),ui.TextDirection.rtl);
  expect(OledRenderer.direction('Keep going'),ui.TextDirection.ltr);
 });
 test('each native symbol is a nonempty 128x42 frame',() async {
  for(final s in ['heart','cheer','letter','smile']){
   final b=base64Decode(await OledRenderer.symbol(s));expect(b.length,672);expect(b.any((n)=>n!=0),isTrue);
  }
 });
 test('explicit newline yields a distinct centered text frame',() async {
  final a=await OledRenderer.textFrames('ONE TWO');final b=await OledRenderer.textFrames('ONE\nTWO');
  expect(a.length,1);expect(b.length,1);expect(b,isNot(equals(a)));
  for(final frame in b){final bytes=base64Decode(frame);expect(bytes.length,672);
   for(var y=0;y<42;y++){for(var x=0;x<128;x++){
    if((bytes[(y*128+x)>>3]&(128>>((y*128+x)&7)))!=0){expect(x,inInclusiveRange(4,123));expect(y,inInclusiveRange(2,39));}
   }}
  }
 });
 test('empty messages are rejected instead of sending blank notification',() async {
  await expectLater(OledRenderer.textFrames('  '),throwsA(isA<AppFailure>()));
 });
}
