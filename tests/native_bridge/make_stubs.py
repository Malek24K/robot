from pathlib import Path
r=Path(__file__).parent
sources={
'context.kt': '''package android.content
import android.net.ConnectivityManager
open class Context {
 companion object { const val CONNECTIVITY_SERVICE = "connectivity" }
 val testManager = ConnectivityManager()
 open fun getSystemService(name: String): Any = testManager
}
class Intent(val action: String)
''',
'pm.kt': '''package android.content.pm
object PackageManager { const val PERMISSION_GRANTED = 0 }
class ApplicationInfo { var targetSdkVersion = 36 }
''',
'net.kt': '''package android.net
import java.net.InetAddress
class Network(val id: Int)
class LinkAddress(val address: InetAddress)
class LinkProperties(val linkAddresses: List<LinkAddress>)
class NetworkCapabilities(private val wifi: Boolean = true) {
 companion object { const val TRANSPORT_WIFI=1; const val NET_CAPABILITY_INTERNET=12 }
 fun hasTransport(transport: Int) = wifi && transport == TRANSPORT_WIFI
}
class NetworkRequest { class Builder {
 fun addTransportType(v: Int) = this
 fun removeCapability(v: Int) = this
 fun setNetworkSpecifier(v: Any) = this
 fun build() = NetworkRequest()
}}
class ConnectivityManager {
 var allNetworks = arrayOf<Network>()
 var bound: Network? = null
 var lastCallback: NetworkCallback? = null
 val properties = mutableMapOf<Network, LinkProperties>()
 val capabilities = mutableMapOf<Network, NetworkCapabilities>()
 fun getNetworkCapabilities(network: Network) = capabilities[network]
 fun getLinkProperties(network: Network) = properties[network]
 fun bindProcessToNetwork(network: Network?): Boolean { bound=network; return true }
 fun unregisterNetworkCallback(callback: NetworkCallback) {}
 fun requestNetwork(request: NetworkRequest, callback: NetworkCallback, timeout: Int) { lastCallback=callback }
 open class NetworkCallback {
 open fun onAvailable(network: Network) {}
 open fun onUnavailable() {}
 open fun onLost(network: Network) {}
 }
}
''',
'wifi.kt': '''package android.net.wifi
import android.os.PatternMatcher
class WifiNetworkSpecifier {
 companion object { var lastPattern: PatternMatcher? = null }
 class Builder {
 fun setSsidPattern(pattern: PatternMatcher): Builder { lastPattern=pattern; return this }
 fun build() = WifiNetworkSpecifier()
}}
''',
'os.kt': '''package android.os
object Build { object VERSION { var SDK_INT = 36 } }
class PatternMatcher(val pattern: String, val kind: Int) {
 companion object { const val PATTERN_PREFIX = 1 }
}
''',
'settings.kt': '''package android.provider
object Settings { const val ACTION_WIFI_SETTINGS = "wifi-settings" }
''',
'activity.kt': '''package io.flutter.embedding.android
import android.content.Context
import android.content.Intent
import android.content.pm.ApplicationInfo
import io.flutter.embedding.engine.FlutterEngine
open class FlutterActivity : Context() {
 val applicationInfo=ApplicationInfo()
 val intents=mutableListOf<Intent>()
 fun checkSelfPermission(permission: String)=0
 fun requestPermissions(permissions: Array<String>, requestCode: Int) {}
 fun startActivity(intent: Intent) { intents.add(intent) }
 fun runOnUiThread(action: () -> Unit) { action() }
 open fun configureFlutterEngine(engine: FlutterEngine) {}
 open fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {}
 open fun onDestroy() {}
}
''',
'engine.kt': '''package io.flutter.embedding.engine
class Executor { val binaryMessenger=Any() }
class FlutterEngine { val dartExecutor=Executor() }
''',
'channel.kt': '''package io.flutter.plugin.common
class MethodCall(val method: String, val args: Map<String, Any?> = mapOf()) {
 @Suppress("UNCHECKED_CAST") fun <T> argument(key: String): T? = args[key] as T?
}
class MethodChannel(messenger: Any, val name: String) {
 companion object { val handlers=mutableMapOf<String, (MethodCall, Result) -> Unit>() }
 interface Result { fun success(value: Any?); fun error(code: String, message: String?, details: Any?); fun notImplemented() }
 fun setMethodCallHandler(handler: (MethodCall, Result) -> Unit) { handlers[name]=handler }
}
''',
'harness.kt': '''import dev.nuno.nuno_companion.MainActivity
import android.net.*
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.*
import java.net.InetAddress
class Reply : MethodChannel.Result {
 var value: Any? = null; var answered=false
 override fun success(value: Any?) { check(!answered); this.value=value; answered=true }
 override fun error(code: String, message: String?, details: Any?) { error("$code $message") }
 override fun notImplemented() { error("Missing implementation") }
}
fun call(method: String, channel: String="nuno/wifi_setup"): Any? {
 val r=Reply(); MethodChannel.handlers.getValue(channel)(MethodCall(method),r); check(r.answered); return r.value
}
fun main() {
 val activity=MainActivity(); activity.configureFlutterEngine(FlutterEngine())
 check((call("bridgeInfo") as Map<*,*>)["version"] == 142)
 println("PASS native channels and bridgeInfo/version")
 call("settings"); check(activity.intents.single().action == "wifi-settings")
 println("PASS settings handler is implemented")
 check(call("ensure", "nuno/local_network") == true)
 println("PASS pre-37 local permission guard")
 check(call("useConnected") == false)
 println("PASS disconnected Wi-Fi fails closed")
 val cm=activity.testManager; val home=Network(1); val robot=Network(2)
 cm.capabilities[home]=NetworkCapabilities(); cm.capabilities[robot]=NetworkCapabilities()
 cm.properties[home]=LinkProperties(listOf(LinkAddress(InetAddress.getByName("192.168.1.15"))))
 cm.properties[robot]=LinkProperties(listOf(LinkAddress(InetAddress.getByName("192.168.4.2"))))
 cm.allNetworks=arrayOf(home)
 check(call("useConnected") == false); check(cm.bound == null)
 println("PASS arbitrary home Wi-Fi is not a setup route")
 cm.allNetworks=arrayOf(home, robot)
 check(call("useConnected") == true); check(cm.bound === robot)
 println("PASS manual setup selects and binds 192.168.4.x Wi-Fi")
 call("release"); check(cm.bound == null)
 println("PASS release clears binding")
 val joinReply=Reply()
 MethodChannel.handlers.getValue("nuno/wifi_setup")(MethodCall("join"),joinReply)
 val pattern=android.net.wifi.WifiNetworkSpecifier.lastPattern
 check(pattern?.pattern == "VIMO-SETUP-")
 check(pattern?.kind == android.os.PatternMatcher.PATTERN_PREFIX)
 check(!joinReply.answered)
 cm.lastCallback!!.onAvailable(robot)
 check(joinReply.value == true && cm.bound === robot)
 println("PASS join requests VIMO-SETUP- and binds the selected network")
 call("release")
 activity.onDestroy(); check(cm.bound == null)
 println("PASS onDestroy cleanup")
}
'''
}
for name,code in sources.items(): (r/name).write_text(code)
