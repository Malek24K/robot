import 'dart:convert';
import 'dart:io';
import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import '../lib/core/utils.dart';
import '../lib/services/firmware_package.dart';
import '../lib/services/firmware_update.dart';
import '../lib/services/update_catalog.dart';

final feed = validateFeedUri('https://example.org/updates/latest.json');
Future<Map<String,dynamic>> listing() async {
  final data = base64Decode((jsonDecode(File('test/fixtures/ota_synthetic.json').readAsStringSync()) as Map)['packet_base64'] as String);
  final pack = await FirmwarePackage.parse(data);
  return {
    'schema':1,'product':'VIMO','board':otaBoard,'layout':otaLayout,
    'version':pack.version,'key_id':pack.keyId,
    'file':'VIMO-${pack.version}-ESP32C3.vimo','file_size':data.length,
    'file_sha256':(await Sha256().hash(data)).bytes.map((v)=>v.toRadixString(16).padLeft(2,'0')).join(),
    'notes':'تحسينات آمنة',
  };
}
Future<List<int>> packet() async => base64Decode((jsonDecode(File('test/fixtures/ota_synthetic.json').readAsStringSync()) as Map)['packet_base64'] as String);
OtaStatus firmwareStatus(String key) => OtaStatus.fromJson({
  'ota_protocol':1,'product':'VIMO','board':otaBoard,'layout':otaLayout,
  'firmware':'1.6.0','hardware_id':'robot-1','key_id':key,'running_elf_sha256':List.filled(64,'0').join(),
  'available':true,'layout_ready':true,'signing_ready':true,'busy':false,'robot_busy':false,'rollback_supported':false,
  'max_image_size':otaMaxImageBytes,'chunk_size':4096,
});
void main() {
  test('feed configuration rejects HTTP and embedded credentials', () {
    for (final url in [
      'http://example.org/updates/latest.json',
      'https://a:b@example.org/updates/latest.json',
      'https://example.org:4040/updates/latest.json',
      'https://example.org/updates/latest.json?token=x',
      'https://example.org/updates/other.json',
    ]) {
      expect(() => validateFeedUri(url), throwsA(isA<AppFailure>()));
    }
  });
  test('version, exact filename, and key must match', () async {
    final good = await listing();
    final parsed = UpdateListing.parse(good,feed);
    expect(parsed.newerThan(firmwareStatus(parsed.keyId)),true);
    expect(parsed.downloadUri.toString(),'https://example.org/updates/${good['file']}');
    parsed.ensureCompatible(firmwareStatus(parsed.keyId));
    expect(() => parsed.ensureCompatible(firmwareStatus(List.filled(16,'f').join())), throwsA(isA<AppFailure>()));
    expect(() => UpdateListing.parse({...good,'file':'../../evil.vimo'},feed),throwsA(isA<AppFailure>()));
    expect(() => UpdateListing.parse({...good,'version':'1.6.0'},feed),throwsA(isA<AppFailure>()));
  });
  test('fetch feed and signed-format package only after SHA256 check', () async {
    final data = await packet();
    final meta = await listing();
    final catalog = UpdateCatalogService(client: MockClient((request) async {
      if (request.url.path.endsWith('latest.json')) return http.Response(jsonEncode(meta),200);
      return http.Response.bytes(data,200);
    }));
    final release = await catalog.check(feed);
    final progress = <int>[];
    final package = await catalog.download(release,onProgress:(sent,total)=>progress.add(sent));
    expect(package.version,'1.6.1');
    expect(package.keyId,release.keyId);
    expect(progress.last,meta['file_size']);
    catalog.close();
  });
  test('redirect rejected, including possible HTTP downgrade', () async {
    final catalog = UpdateCatalogService(client:MockClient((req) async => http.Response('',302,headers:{'location':'http://example.org/updates/latest.json'})));
    await expectLater(catalog.check(feed),throwsA(isA<AppFailure>()));
    catalog.close();
  });
  test('mismatched checksum and unexpected binary are rejected', () async {
    final good = await listing();
    final corrupted = List<int>.from(await packet());
    corrupted[0] = 0;
    final catalog = UpdateCatalogService(client:MockClient((req) async {
      if (req.url.path.endsWith('latest.json')) return http.Response(jsonEncode(good),200);
      return http.Response.bytes(corrupted,200);
    }));
    final release = await catalog.check(feed);
    await expectLater(catalog.download(release),throwsA(isA<AppFailure>()));
    catalog.close();
  });
  test('reject oversized streamed content',() async {
    final good = await listing();
    final catalog = UpdateCatalogService(client:MockClient((req) async {
      if (req.url.path.endsWith('latest.json')) return http.Response(jsonEncode(good),200);
      return http.Response.bytes(List<int>.filled((good['file_size'] as int)+1,1),200);
    }));
    final release = await catalog.check(feed);
    await expectLater(catalog.download(release),throwsA(isA<AppFailure>()));
    catalog.close();
  });
}
