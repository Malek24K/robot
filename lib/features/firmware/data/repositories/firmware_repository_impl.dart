import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';

import 'package:vimo/core/utils.dart';
import 'package:vimo/features/firmware/domain/entities/firmware_models.dart'
    as domain;
import 'package:vimo/features/firmware/domain/repositories/firmware_repository.dart';
import 'package:vimo/features/session/data/datasources/session_data_source.dart';
import 'package:vimo/features/connection/data/datasources/connection_data_source.dart';
import 'package:vimo/features/firmware/data/models/firmware_package.dart';
import 'package:vimo/features/firmware/data/datasources/firmware_update.dart'
    as ota;
import 'package:vimo/features/connection/data/datasources/local_network_access.dart';
import 'package:vimo/features/firmware/data/datasources/update_catalog.dart';

class FirmwareRepositoryImpl implements FirmwareRepository {
  FirmwareRepositoryImpl(
    this._session,
    this._connection, {
    FilePicker? picker,
    UpdateCatalogService Function()? catalogs,
  }) : _picker = picker,
       _catalogs = catalogs ?? UpdateCatalogService.new;
  final SessionDataSource _session;
  final ConnectionDataSource _connection;
  final FilePicker? _picker;
  final UpdateCatalogService Function() _catalogs;
  ota.OtaStatus? _status;
  UpdateListing? _release;
  FirmwarePackage? _package;
  String? _selectionId;
  UpdateCatalogService? _activeCatalog;
  bool _disposed = false, _downloadCancelled = false;

  @override
  bool get feedConfigured => vimoUpdateFeedUrl.isNotEmpty;
  @override
  bool get appBusy => _session.busy;
  @override
  Stream<bool> get busyChanges =>
      _session.sessions.map((s) => s.busy).distinct();

  void _checkOpen() {
    if (_disposed) throw const AppFailure('أُغلق مركز التحديثات.');
  }

  domain.FirmwareDeviceStatus _mapStatus(ota.OtaStatus value) =>
      domain.FirmwareDeviceStatus(
        firmware: value.firmware,
        hardwareId: value.hardwareId,
        available: value.available,
        layoutReady: value.layoutReady,
        signingReady: value.signingReady,
        busy: value.busy,
        robotBusy: value.robotBusy,
      );
  @override
  Future<domain.FirmwareDeviceStatus> loadStatus() async {
    _checkOpen();
    try {
      await LocalNetworkAccess.ensure(request: true);
      final value = await _session.robot.otaStatus();
      _checkOpen();
      _status = value;
      return _mapStatus(value);
    } catch (_) {
      _status = null;
      rethrow;
    }
  }

  @override
  Future<domain.FirmwareRelease> checkOnline() async {
    _checkOpen();
    final client = _catalogs();
    _activeCatalog = client;
    try {
      final feed = configuredUpdateFeed();
      if (feed == null)
        throw const AppFailure(
          'لم يُضف ناشر فيمو رابط التحديثات داخل التطبيق. ما زال خيار ملف .vimo اليدوي يعمل.',
        );
      final listing = await client.check(feed);
      _checkOpen();
      final status = _status;
      if (status == null)
        throw const AppFailure('افحص حالة الروبوت قبل البحث عن تحديث.');
      listing.ensureCompatible(status);
      _release = listing;
      return domain.FirmwareRelease(
        version: listing.version,
        file: listing.file,
        fileSize: listing.fileSize,
        notes: listing.notes,
        newer: listing.newerThan(status),
      );
    } catch (_) {
      _release = null;
      rethrow;
    } finally {
      client.close();
      if (identical(_activeCatalog, client)) _activeCatalog = null;
    }
  }

  domain.SelectedFirmware _select(FirmwarePackage package, String fileName) {
    _checkOpen();
    _package = package;
    _selectionId = newUuid();
    return domain.SelectedFirmware(
      id: _selectionId!,
      fileName: fileName,
      version: package.version,
      imageSize: package.imageSize,
    );
  }

  @override
  Future<domain.SelectedFirmware> download({
    required void Function(int, int) onProgress,
  }) async {
    _checkOpen();
    final listing = _release, status = _status;
    if (listing == null || status == null)
      throw const AppFailure('افحص التحديث المتاح أولًا.');
    _downloadCancelled = false;
    final client = _catalogs();
    _activeCatalog = client;
    try {
      listing.ensureCompatible(status);
      if (!listing.newerThan(status))
        throw const AppFailure(
          'الإصدار المنشور ليس أحدث من الإصدار الموجود على فيمو.',
        );
      final package = await client.download(
        listing,
        cancelled: () => _downloadCancelled || _disposed,
        onProgress: onProgress,
      );
      if (_downloadCancelled) throw const AppFailure('تم إلغاء تنزيل التحديث.');
      return _select(package, listing.file);
    } finally {
      client.close();
      if (identical(_activeCatalog, client)) _activeCatalog = null;
    }
  }

  @override
  void cancelDownload() {
    _downloadCancelled = true;
    _activeCatalog?.close();
  }

  @override
  Future<domain.SelectedFirmware?> pickPackage() async {
    _checkOpen();
    _package = null;
    _selectionId = null;
    // Broad Android picker; strict extension, size, format and digest validation below.
    final result = await (_picker ?? FilePicker.platform).pickFiles(
      type: FileType.any,
      allowMultiple: false,
      withData: false,
      withReadStream: true,
    );
    _checkOpen();
    if (result == null) return null;
    final file = result.files.single;
    if (!file.name.toLowerCase().endsWith('.vimo') ||
        file.size > otaMaxImageBytes + 2060 ||
        file.size < 1036) {
      throw const AppFailure(
        'اختر ملف .vimo الذي وصلك من صاحب المشروع، لا ملف ZIP أو BIN.',
      );
    }
    final builder = BytesBuilder(copy: false);
    if (file.readStream != null) {
      await for (final chunk in file.readStream!.timeout(
        const Duration(seconds: 30),
      )) {
        _checkOpen();
        if (builder.length + chunk.length > otaMaxImageBytes + 2060) {
          throw const AppFailure('الملف أكبر من المساحة المسموحة.');
        }
        builder.add(chunk);
      }
    } else if (file.bytes != null) {
      builder.add(file.bytes!);
    } else {
      throw const AppFailure(
        'تعذّر قراءة الملف. احفظه في تنزيلات الهاتف ثم اختره مجدداً.',
      );
    }
    final package = await FirmwarePackage.parse(builder.takeBytes());
    return _select(package, file.name);
  }

  @override
  Future<domain.FirmwareDeviceStatus?> install(
    domain.SelectedFirmware selected, {
    required String expectedHardwareId,
    required void Function(domain.FirmwareProgress) onProgress,
    required bool Function() cancelled,
  }) async {
    _checkOpen();
    final package = _package;
    if (package == null || selected.id != _selectionId) {
      throw const AppFailure('اختر ملف التحديث وافحصه من جديد قبل التثبيت.');
    }
    await _session.runExclusive<void>(() async {
      await LocalNetworkAccess.ensure(request: true);
      await ota.FirmwareUpdater(
        _session.robot,
        rediscover: _connection.relocateForFirmwareUpdate,
      ).install(
        package,
        expectedHardwareId: expectedHardwareId,
        cancelled: cancelled,
        onProgress: (value) => onProgress(
          domain.FirmwareProgress(
            domain.FirmwareStage.values.byName(value.stage.name),
            value.sent,
            value.total,
          ),
        ),
      );
      // The updater has already verified identity/version/ELF; a refresh failure
      // does not erase that confirmed outcome.
      try {
        await _connection.refreshAfterFirmwareUpdate();
      } catch (_) {}
    });
    try {
      final value = await _session.robot.otaStatus();
      _status = value;
      return _mapStatus(value);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> dispose() async {
    _disposed = true;
    _downloadCancelled = true;
    _activeCatalog?.close();
    _package = null;
    _selectionId = null;
  }
}
