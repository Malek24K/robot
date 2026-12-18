package dev.nuno.nuno_companion

import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.net.NetworkRequest
import android.net.wifi.WifiManager
import android.location.LocationManager
import android.net.wifi.WifiNetworkSpecifier
import android.os.Build
import android.os.PatternMatcher
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/** No Bluetooth permissions or transport. Setup requests a local-only Wi-Fi
 * network and explicitly releases process binding before home-LAN discovery. */
class MainActivity : FlutterActivity() {
    companion object { const val VIMO_NATIVE_BRIDGE_VERSION = 179 }
    private val permissionCode = 7410
    private var permissionReply: MethodChannel.Result? = null
    private var permissionAction: (() -> Unit)? = null
    private var connectReply: MethodChannel.Result? = null
    private var callback: ConnectivityManager.NetworkCallback? = null
    private var bound: Network? = null
    private var generation = 0
    private val manager: ConnectivityManager
        get() = getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager

    private fun ensurePermissions(
        permissions: Array<String>, request: Boolean,
        result: MethodChannel.Result, allowed: () -> Unit
    ) {
        val missing = permissions.filter { checkSelfPermission(it) != PackageManager.PERMISSION_GRANTED }
        if (missing.isEmpty()) { allowed(); return }
        if (!request || permissionReply != null) { result.success(false); return }
        permissionReply = result
        val permissionGeneration = generation
        // A permission sheet can outlive the Flutter setup route. release must
        // make its late result inert instead of starting a new Wi-Fi binding.
        permissionAction = {
            if (permissionGeneration == generation) allowed()
            else result.success(false)
        }
        requestPermissions(missing.toTypedArray(), permissionCode)
    }

    private fun releaseSetupRoute() {
        generation++
        manager.bindProcessToNetwork(null)
        bound = null
        callback?.let { try { manager.unregisterNetworkCallback(it) } catch (_: IllegalArgumentException) {} }
        callback = null
        connectReply?.error("cancelled", "Wi-Fi request cancelled", null)
        connectReply = null
    }

    private fun startJoin(result: MethodChannel.Result) {
        val wifi = applicationContext.getSystemService(Context.WIFI_SERVICE) as WifiManager
        if (!wifi.isWifiEnabled) {
            result.error("wifi_disabled", "Enable Wi-Fi before selecting VIMO", null)
            return
        }
        if (Build.VERSION.SDK_INT in 29..32) {
            val location = getSystemService(Context.LOCATION_SERVICE) as LocationManager
            if (!location.isLocationEnabled) {
                result.error("location_disabled", "Enable location for the Android Wi-Fi picker", null)
                return
            }
        }
        if (Build.VERSION.SDK_INT < 29) {
            startActivity(Intent(Settings.ACTION_WIFI_SETTINGS))
            result.success(false)
            return
        }
        releaseSetupRoute()
        val currentGeneration = generation
        connectReply = result
        val specifier = WifiNetworkSpecifier.Builder()
            .setSsidPattern(PatternMatcher("VIMO-SETUP-", PatternMatcher.PATTERN_PREFIX))
            .build()
        val request = NetworkRequest.Builder()
            .addTransportType(NetworkCapabilities.TRANSPORT_WIFI)
            .removeCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET)
            .setNetworkSpecifier(specifier)
            .build()
        val cb = object : ConnectivityManager.NetworkCallback() {
            override fun onAvailable(network: Network) {
                runOnUiThread {
                    if (currentGeneration != generation) return@runOnUiThread
                    if (manager.bindProcessToNetwork(network)) {
                        bound = network
                        connectReply?.success(true)
                    } else {
                        connectReply?.error("bind_failed", "Could not route setup traffic over Wi-Fi", null)
                        connectReply = null
                        releaseSetupRoute()
                        return@runOnUiThread
                    }
                    connectReply = null
                }
            }
            override fun onUnavailable() {
                runOnUiThread {
                    if (currentGeneration != generation) return@runOnUiThread
                    connectReply?.error("unavailable", "Wi-Fi selection was cancelled or unavailable", null)
                    connectReply = null
                    releaseSetupRoute()
                }
            }
            override fun onLost(network: Network) {
                runOnUiThread {
                    if (currentGeneration != generation) return@runOnUiThread
                    if (bound == network) {
                        manager.bindProcessToNetwork(null)
                        bound = null
                    }
                }
            }
        }
        callback = cb
        try { manager.requestNetwork(request, cb, 60000) }
        catch (_: Exception) {
            connectReply?.error("request_failed", "Wi-Fi permission or system request failed", null)
            connectReply = null
            releaseSetupRoute()
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "nuno/local_network")
            .setMethodCallHandler { call, result ->
                if (call.method != "ensure") result.notImplemented()
                else if (Build.VERSION.SDK_INT < 37 || applicationInfo.targetSdkVersion < 37) result.success(true)
                else ensurePermissions(arrayOf("android.permission.ACCESS_LOCAL_NETWORK"),
                    call.argument<Boolean>("request") == true, result) { result.success(true) }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "nuno/wifi_setup")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "bridgeInfo" -> result.success(mapOf(
                        "version" to VIMO_NATIVE_BRIDGE_VERSION,
                        "activity" to javaClass.name))
                    "join" -> {
                        if (Build.VERSION.SDK_INT < 29) startJoin(result)
                        else {
                            val permissions = if (Build.VERSION.SDK_INT >= 33)
                                arrayOf("android.permission.NEARBY_WIFI_DEVICES")
                            else arrayOf("android.permission.ACCESS_FINE_LOCATION")
                            ensurePermissions(permissions, true, result) { startJoin(result) }
                        }
                    }
                    "useConnected" -> {
                        // No SSID scan is needed for the manual path. The on-screen
                        // proof verifies the robot before any secret is exchanged.
                        val networks = manager.allNetworks.filter {
                            manager.getNetworkCapabilities(it)?.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) == true
                        }
                        val chosen = networks.firstOrNull { network ->
                            manager.getLinkProperties(network)?.linkAddresses?.any {
                                it.address.hostAddress?.startsWith("192.168.4.") == true
                            } == true
                        } // Never report home Wi-Fi as a successful VIMO setup route.
                        if (chosen == null) result.success(false)
                        else {
                            try {
                                val ok = manager.bindProcessToNetwork(chosen)
                                if (ok) bound = chosen
                                result.success(ok)
                            } catch (_: SecurityException) {
                                result.error("permission_denied", "Cannot route traffic over setup Wi-Fi", null)
                            }
                        }
                    }
                    "release" -> { releaseSetupRoute(); result.success(null) }
                    "settings" -> { startActivity(Intent(Settings.ACTION_WIFI_SETTINGS)); result.success(null) }
                    else -> result.notImplemented()
                }
            }
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != permissionCode) return
        val reply = permissionReply
        val action = permissionAction
        permissionReply = null
        permissionAction = null
        if (grantResults.isNotEmpty() && grantResults.all { it == PackageManager.PERMISSION_GRANTED }) action?.invoke()
        else reply?.success(false)
    }

    override fun onDestroy() {
        permissionReply?.success(false)
        permissionReply = null
        permissionAction = null
        releaseSetupRoute()
        super.onDestroy()
    }
}
