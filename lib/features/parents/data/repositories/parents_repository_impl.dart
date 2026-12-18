import 'dart:async';
import '../../domain/entities/parents_models.dart';
import '../../domain/repositories/parents_repository.dart';
import '../datasources/child_name_renderer.dart';
import '../datasources/parents_device_source.dart';
import '../datasources/parents_remote_data_source.dart';
import '../models/parents_models.dart';

class ParentsRepositoryImpl implements ParentsRepository {
  ParentsRepositoryImpl({
    required this.devices,
    ParentsRemoteDataSource? remote,
    ChildNameRenderer? renderer,
    DateTime Function()? now,
    Future<void> Function(Duration)? pause,
  }) : _remote = remote ?? ParentsRemoteDataSource(),
       _renderer = renderer ?? const OledChildNameRenderer(),
       _now = now ?? DateTime.now,
       _pause = pause ?? Future<void>.delayed {
    _subscription = devices.changes.listen((device) {
      if (_binding != null && device != _binding) {
        _invalidate(ParentsAccessEvent.deviceChanged);
        _binding = null;
      }
    });
  }
  final ParentsDeviceSource devices;
  final ParentsRemoteDataSource _remote;
  final ChildNameRenderer _renderer;
  final DateTime Function() _now;
  final Future<void> Function(Duration) _pause;
  final _events = StreamController<ParentsAccessEvent>.broadcast(sync: true);
  late final StreamSubscription<ParentsDevice?> _subscription;
  ParentsDevice? _binding;
  String? _token;
  DateTime? _expires;
  Timer? _expiry;
  int _generation = 0, _operation = 0;
  bool _disposed = false, _working = false, _locking = false;

  @override
  Stream<ParentsAccessEvent> get accessChanges => _events.stream;

  void _clear() {
    _generation++;
    _working = false;
    _operation++;
    _token = null;
    _expires = null;
    _expiry?.cancel();
    _remote.cancelPending();
  }

  void _invalidate(ParentsAccessEvent event) {
    _clear();
    if (!_disposed) _events.add(event);
  }

  ParentsDevice _device() {
    if (_disposed) throw parentsApiFailure('cancelled');
    final device = devices.current;
    if (device == null) throw parentsApiFailure('disconnected');
    if (_binding != null && device != _binding)
      _invalidate(ParentsAccessEvent.deviceChanged);
    _binding = device;
    return device;
  }

  void _check(ParentsDevice device, int generation) {
    if (_disposed || generation != _generation)
      throw parentsApiFailure('cancelled');
    if (device != devices.current) {
      _invalidate(ParentsAccessEvent.deviceChanged);
      _binding = null;
      throw parentsApiFailure('disconnected');
    }
  }

  String _sessionToken() {
    if (_token == null || _expires == null || !_now().isBefore(_expires!)) {
      _invalidate(ParentsAccessEvent.expired);
      throw parentsApiFailure('parent_login_required');
    }
    return _token!;
  }

  Future<T> _work<T>(
    Future<T> Function(ParentsDevice, int) work, {
    bool exclusive = false,
  }) async {
    if (_working || _locking)
      throw const ParentsFailure('working', 'انتظر اكتمال العملية الحالية.');
    final device = _device(),
        generation = _generation,
        operation = ++_operation;
    _working = true;
    try {
      Future<T> run() async {
        _check(device, generation);
        final value = await work(device, generation);
        _check(device, generation);
        return value;
      }

      return await (exclusive ? devices.exclusive(run) : run());
    } on ParentsFailure catch (e) {
      if (e.code == 'parent_login_required' && generation == _generation) {
        _invalidate(ParentsAccessEvent.expired);
      }
      rethrow;
    } finally {
      if (operation == _operation) _working = false;
    }
  }

  Future<ParentsApiReply> _send(
    ParentsDevice device,
    int generation,
    String method,
    String path, {
    Map<String, Object>? body,
    bool authenticated = false,
    String? requestId,
    Duration timeout = const Duration(seconds: 12),
  }) async {
    _check(device, generation);
    final result = await _remote.request(
      device.host,
      method,
      '/v1/kids/$path',
      body: body,
      token: authenticated ? _sessionToken() : null,
      requestId: requestId,
      timeout: timeout,
    );
    _check(device, generation);
    return result;
  }

  Future<Map<String, dynamic>> _confirmed(
    ParentsDevice device,
    int generation,
    String method,
    String path, {
    Map<String, Object>? body,
    bool authenticated = true,
  }) async {
    final reply = await _send(
      device,
      generation,
      method,
      path,
      body: body,
      authenticated: authenticated,
    );
    if (reply.statusCode != 200 || reply.data['pending'] == true)
      throw parentsApiFailure('invalid_response');
    return reply.data;
  }

  Future<ParentsSnapshot> _settings(
    ParentsDevice device,
    int generation,
  ) async => ParentsMapper.snapshot(
    await _confirmed(device, generation, 'GET', 'settings'),
  );

  @override
  Future<ParentsStatus> status() => _work(
    (device, generation) async => ParentsMapper.status(
      await _confirmed(
        device,
        generation,
        'GET',
        'status',
        authenticated: false,
      ),
    ),
  );

  Duration _authTimeout(DateTime deadline) {
    final remaining = deadline.difference(_now());
    if (remaining <= Duration.zero)
      throw parentsApiFailure('authentication_timeout');
    return remaining < const Duration(seconds: 12)
        ? remaining
        : const Duration(seconds: 12);
  }

  Future<void> _authenticate(
    ParentsDevice device,
    int generation,
    String path,
    Map<String, Object> body, {
    bool authenticated = false,
  }) async {
    final started = _now(), deadline = _now().add(const Duration(seconds: 30));
    // POST exactly once. Retrying a PIN or enrollment mutation can change both
    // the lockout counter and which credential exists on the robot.
    var reply = await _send(
      device,
      generation,
      'POST',
      path,
      body: body,
      authenticated: authenticated,
      timeout: _authTimeout(deadline),
    );
    final ticket = reply.data['request_id'];
    final hex = RegExp(r'^[a-fA-F0-9]{32}$');
    if (reply.statusCode != 202 ||
        reply.data['pending'] != true ||
        ticket is! String ||
        !hex.hasMatch(ticket)) {
      throw parentsApiFailure('invalid_response');
    }
    while (true) {
      _authTimeout(deadline);
      await _pause(const Duration(milliseconds: 300));
      _check(device, generation);
      try {
        reply = await _send(
          device,
          generation,
          'GET',
          'auth',
          requestId: ticket,
          timeout: _authTimeout(deadline),
        );
      } on ParentsFailure catch (e) {
        // Reading the SAME auth result is safe; never repeat the POST.
        if (e.code == 'network' || e.code == 'timeout') continue;
        rethrow;
      }
      if (reply.statusCode == 202 && reply.data['pending'] == true) continue;
      final token = reply.data['token'],
          seconds = reply.data['expires_seconds'];
      if (reply.statusCode != 200 ||
          reply.data['pending'] != false ||
          token is! String ||
          !hex.hasMatch(token) ||
          seconds is! int ||
          seconds < 1 ||
          seconds > 600) {
        throw parentsApiFailure('invalid_response');
      }
      _check(device, generation);
      _token = token;
      // Conservative local expiry: server issuance occurs after this start.
      _expires = started.add(Duration(seconds: seconds));
      _expiry?.cancel();
      _expiry = Timer(
        _expires!.difference(_now()),
        () => _invalidate(ParentsAccessEvent.expired),
      );
      return;
    }
  }

  Map<String, Object> _clock() {
    final now = _now();
    return {
      'epoch_ms': now.millisecondsSinceEpoch,
      'timezone_offset_minutes': now.timeZoneOffset.inMinutes,
    };
  }

  @override
  Future<ParentsSnapshot> login(String pin) =>
      _work((device, generation) async {
        await _authenticate(device, generation, 'login', {'pin': pin});
        return _settings(device, generation);
      }, exclusive: true);
  @override
  Future<ParentsSnapshot> enroll({
    required ChildProfile profile,
    required String code,
    required String pin,
  }) => _work((device, generation) async {
    final bitmap = await _renderer.render(profile.name);
    _check(device, generation);
    await _authenticate(device, generation, 'enroll', {
      ...ParentsMapper.profile(profile, bitmap),
      ..._clock(),
      'code': code,
      'pin': pin,
    });
    return _settings(device, generation);
  }, exclusive: true);
  @override
  Future<ParentsSnapshot> refresh() => _work(_settings);
  @override
  Future<ParentsSnapshot> save(KidsSettings settings) =>
      _work((device, generation) async {
        final bitmap = await _renderer.render(settings.profile.name);
        _check(device, generation);
        await _confirmed(
          device,
          generation,
          'PUT',
          'settings',
          body: ParentsMapper.settings(settings, bitmap),
        );
        return _settings(device, generation);
      }, exclusive: true);
  @override
  Future<ParentsSnapshot> setActive(bool active) =>
      _work((device, generation) async {
        await _confirmed(
          device,
          generation,
          'POST',
          active ? 'enter' : 'exit',
          body: {},
        );
        return _settings(device, generation);
      }, exclusive: true);
  @override
  Future<ParentsSnapshot> syncClock() => _work((device, generation) async {
    await _confirmed(device, generation, 'POST', 'time', body: _clock());
    return _settings(device, generation);
  }, exclusive: true);
  @override
  Future<ParentsSnapshot> changePin(String currentPin, String newPin) =>
      _work((device, generation) async {
        await _authenticate(device, generation, 'pin', {
          'current_pin': currentPin,
          'new_pin': newPin,
        }, authenticated: true);
        return _settings(device, generation);
      }, exclusive: true);

  @override
  Future<void> lock() async {
    if (_locking || _disposed) return;
    _locking = true;
    final token = _token, device = _binding;
    _clear();
    // Local credentials disappear immediately, even if the network is lost.
    try {
      if (token != null && device != null && devices.current == device) {
        try {
          await _remote.request(
            device.host,
            'POST',
            '/v1/kids/logout',
            body: {},
            token: token,
            timeout: const Duration(seconds: 3),
          );
        } on ParentsFailure {
          /* Offline logout still locks this client. */
        }
      }
    } finally {
      _locking = false;
    }
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    final token = _token, device = _binding;
    _disposed = true;
    _clear();
    await _subscription.cancel();
    if (token != null && device != null && devices.current == device) {
      try {
        await _remote.request(
          device.host,
          'POST',
          '/v1/kids/logout',
          body: {},
          token: token,
          timeout: const Duration(seconds: 3),
        );
      } on ParentsFailure {
        /* No token or child data is retained locally. */
      }
    }
    _remote.dispose();
    await _events.close();
  }
}
