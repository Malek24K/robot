import 'package:vimo/core/utils.dart';

class CloudSession {
  const CloudSession({
    required this.accessToken,
    required this.refreshToken,
    required this.expiresAt,
    required this.userId,
    required this.email,
  });
  final String accessToken, refreshToken, userId, email;
  final int expiresAt;
  bool get expiresSoon =>
      DateTime.now().millisecondsSinceEpoch ~/ 1000 > expiresAt - 60;
  factory CloudSession.fromJson(Map<String, dynamic> j) {
    final user = asMap(j['user']);
    return CloudSession(
      accessToken: j['access_token'] as String,
      refreshToken: j['refresh_token'] as String,
      expiresAt: asInt(
        j['expires_at'],
        DateTime.now().millisecondsSinceEpoch ~/ 1000 +
            asInt(j['expires_in'], 3600),
      ),
      userId: (j['user_id'] ?? user['id'] ?? '') as String,
      email: (j['email'] ?? user['email'] ?? '') as String,
    );
  }
  Map<String, dynamic> toJson() => {
    'access_token': accessToken,
    'refresh_token': refreshToken,
    'expires_at': expiresAt,
    'user_id': userId,
    'email': email,
  };
}
