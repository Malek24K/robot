class PairedRobot {
  const PairedRobot({required this.id, required this.key, required this.host});
  final String id, key, host;
}

class SetupNetwork {
  const SetupNetwork(this.ssid, this.rssi, this.open);
  final String ssid;
  final int rssi;
  final bool open;
}
