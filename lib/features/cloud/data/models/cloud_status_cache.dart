import 'package:vimo/features/cloud/data/datasources/cloud_api.dart';

/// Credential-free account metadata projected from the private HTTP session.
final class CloudStatusCache {
  bool configured = false, signedIn = false, preconfigured = false;
  String url = '', publicKey = '', email = '', userId = '', error = '';
  Map<String, dynamic> dashboard = {};
  void capture(CloudApi api) {
    configured = api.configured;
    signedIn = api.signedIn;
    preconfigured = api.preconfigured;
    url = api.url;
    publicKey = api.publicKey;
    email = api.session?.email ?? '';
    userId = api.session?.userId ?? '';
  }
}
