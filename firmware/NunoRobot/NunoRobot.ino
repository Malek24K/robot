/* NUNO v1 — real ESP32 Wi-Fi companion. No simulated transport or readings.
   Libraries: Arduino-ESP32 3.x, ArduinoJson 7.x, U8g2 2.x.
   Cloud network I/O runs in a separate FreeRTOS worker; the OLED/timer loop never
   waits for cloud HTTP. Local configuration routes require a per-device key.
*/
#include <Arduino.h>
#include <WiFi.h>
#include <WebServer.h>
#include <HTTPClient.h>
#include <WiFiClientSecure.h>
#include <Preferences.h>
#include <Wire.h>
#include <U8g2lib.h>
#include <ArduinoJson.h>
#include <esp_timer.h>
#include <esp_system.h>
#include <esp_random.h>
#include <sys/time.h>
#include <time.h>
#include <mbedtls/base64.h>
#include <freertos/FreeRTOS.h>
#include <freertos/queue.h>
#include <freertos/task.h>
#include "Config.h"
#include "RobotCore.h"
#include "CloudRoots.h"

#if NUNO_USE_SH1106
U8G2_SH1106_128X64_NONAME_F_HW_I2C screen(U8G2_R0, U8X8_PIN_NONE, NUNO_SCL, NUNO_SDA);
#else
U8G2_SSD1306_128X64_NONAME_F_HW_I2C screen(U8G2_R0, U8X8_PIN_NONE, NUNO_SCL, NUNO_SDA);
#endif
WebServer server(80);
Preferences prefs;
JsonDocument config;
nuno::FocusEngine focus;
String apiKey, apPassword, apName, hardwareId, sessionId, sessionTitle;
String expression, showingMessageId, showingMessageStyle, pendingAck, lastShown;
uint64_t expressionUntil = 0, messageUntil = 0, lastDraw = 0, lastProbe = 0;
uint64_t lastCloudAttempt = 0, lastCloudSuccess = 0, lastStaSeen = 0, staConnectedAt = 0;
bool displayReady = false, sleeping = false, apEnabled = true, ntpStarted = false;
bool networkPending = false, cloudInFlight = false, cloudWorkerReady = false;
uint32_t cloudGeneration = 1;
int cloudHttpStatus = 0;

struct CloudJob {
  char url[128], key[512], deviceId[37], secret[65], ack[37];
  bool accept;
  uint32_t generation;
};
struct CloudResult {
  char messageId[37], style[12], ack[37];
  int httpStatus;
  bool ok;
  uint32_t generation;
};
QueueHandle_t cloudJobs = nullptr, cloudResults = nullptr;

// Explicit declarations also make this sketch safe with Arduino prototype generation.
void interruptMessage();
void drawSymbol(const String& value);
void cloudWorker(void*);

uint64_t monoMs() { return static_cast<uint64_t>(esp_timer_get_time() / 1000); }
int64_t wallMs() { timeval tv; gettimeofday(&tv, nullptr); return tv.tv_sec * 1000LL + tv.tv_usec / 1000; }
bool clockReady() { return wallMs() >= 1700000000000LL; }
String randomHex(size_t bytes) {
  String value; value.reserve(bytes * 2);
  for (size_t i = 0; i < bytes; ++i) { char b[3]; snprintf(b, sizeof(b), "%02x", static_cast<unsigned>(esp_random() & 255)); value += b; }
  return value;
}
bool validUuid(const String& s) {
  if (s.length() != 36) return false;
  for (size_t i = 0; i < 36; ++i) {
    if (i == 8 || i == 13 || i == 18 || i == 23) { if (s[i] != '-') return false; }
    else if (!isxdigit(static_cast<unsigned char>(s[i]))) return false;
  }
  return true;
}
bool validSecret(const String& s) {
  if (s.length() != 64) return false;
  for (size_t i = 0; i < s.length(); ++i) if (!isxdigit(static_cast<unsigned char>(s[i])) || isupper(static_cast<unsigned char>(s[i]))) return false;
  return true;
}
bool isPublicKey(const String& key) {
  if (key.length() > 500) return false;
  if (key.startsWith("sb_publishable_") && key.length() > 25) return true;
  if (!key.startsWith("eyJ")) return false;
  int a = key.indexOf('.'), b = key.indexOf('.', a + 1);
  if (a < 0 || b <= a + 1) return false;
  String encoded = key.substring(a + 1, b);
  encoded.replace('-', '+'); encoded.replace('_', '/');
  while (encoded.length() % 4) encoded += '=';
  unsigned char decoded[512]; size_t size = 0;
  if (mbedtls_base64_decode(decoded, sizeof(decoded) - 1, &size,
      reinterpret_cast<const unsigned char*>(encoded.c_str()), encoded.length()) != 0) return false;
  decoded[size] = 0;
  JsonDocument payload;
  if (deserializeJson(payload, reinterpret_cast<const char*>(decoded))) return false;
  return String(payload["role"] | "") == "anon";
}
bool validCloudUrl(const String& url) {
  if (!url.startsWith("https://") || !url.endsWith(".supabase.co") || url.length() > 120) return false;
  String host = url.substring(8);
  for (size_t i = 0; i < host.length(); ++i) {
    const char c = host[i];
    if (!(c >= 'a' && c <= 'z') && !(c >= '0' && c <= '9') && c != '-' && c != '.') return false;
  }
  return host.indexOf('.') > 0;
}
void persistConfig() { String encoded; serializeJson(config, encoded); prefs.putString("config", encoded); }
void persistFocus() {
  JsonDocument j;
  j["id"] = sessionId; j["title"] = sessionTitle; j["status"] = focus.statusName(); j["phase"] = focus.phaseName();
  j["focus_seconds"] = focus.focusSeconds; j["break_seconds"] = focus.breakSeconds;
  j["deadline_wall_ms"] = focus.deadlineWallMs; j["remaining_ms"] = focus.remainingMs(monoMs());
  j["completed_total"] = focus.completedTotal; j["focus_minutes_total"] = focus.focusMinutesTotal;
  String data; serializeJson(j, data); prefs.putString("focus", data);
}
void persistDelivery() {
  JsonDocument j; j["last_shown"] = lastShown; j["pending_ack"] = pendingAck;
  String data; serializeJson(j, data); prefs.putString("delivery", data);
}
void loadFocus() {
  JsonDocument j;
  if (deserializeJson(j, prefs.getString("focus", "{}"))) return;
  focus.focusSeconds = j["focus_seconds"] | 1500U; focus.breakSeconds = j["break_seconds"] | 300U;
  if (focus.focusSeconds < 60 || focus.focusSeconds > 10800 || focus.breakSeconds > 1800) return;
  focus.completedTotal = j["completed_total"] | 0U; focus.focusMinutesTotal = j["focus_minutes_total"] | 0U;
  focus.phase = String(j["phase"] | "focus") == "break" ? nuno::FocusPhase::rest : nuno::FocusPhase::focus;
  focus.deadlineWallMs = j["deadline_wall_ms"] | 0LL; focus.pausedRemainingMs = j["remaining_ms"] | 0ULL;
  sessionId = String(j["id"] | ""); sessionTitle = String(j["title"] | "");
  const String status = j["status"] | "idle";
  if (status == "running" || status == "waiting_clock") focus.status = nuno::FocusStatus::waiting_clock;
  else if (status == "paused") focus.status = nuno::FocusStatus::paused;
  else if (status == "completed") focus.status = nuno::FocusStatus::completed;
  else focus.status = nuno::FocusStatus::idle;
}
void sendJson(JsonDocument& doc, int status = 200) {
  String result; serializeJson(doc, result);
  server.sendHeader("Cache-Control", "no-store");
  server.send(status, "application/json; charset=utf-8", result);
}
void sendError(int code, const char* error) { JsonDocument j; j["ok"] = false; j["error"] = error; sendJson(j, code); }
void sendOk() { JsonDocument j; j["ok"] = true; sendJson(j); }
bool authorize() {
  String supplied = server.header("X-Device-Key");
  uint8_t diff = 0;
  if (supplied.length() != apiKey.length()) { sendError(401, "unauthorized"); return false; }
  for (size_t i = 0; i < apiKey.length(); ++i) diff |= supplied[i] ^ apiKey[i];
  if (diff) { sendError(401, "unauthorized"); return false; }
  return true;
}
bool parseBody(JsonDocument& body) {
  const String data = server.arg("plain");
  if (data.length() == 0 || data.length() > NUNO_MAX_BODY_BYTES ||
      deserializeJson(body, data) || !body.is<JsonObject>()) { sendError(400, "invalid_input"); return false; }
  return true;
}

void stateHandler() {
  if (!authorize()) return;
  JsonDocument j;
  j["product"] = "nuno"; j["protocol_version"] = 1; j["firmware"] = "1.0.0"; j["hardware_id"] = hardwareId;
  j["profile"] = config["profile"];
  j["display_ready"] = displayReady; j["clock_ready"] = clockReady(); j["sleeping"] = sleeping;
  j["timezone_offset_minutes"] = config["timezone_offset_minutes"] | 180;
  j["lan_ip"] = WiFi.status() == WL_CONNECTED ? WiFi.localIP().toString() : String("");
  j["rssi"] = WiFi.status() == WL_CONNECTED ? WiFi.RSSI() : 0;
  JsonObject f = j["focus"].to<JsonObject>();
  f["id"] = sessionId; f["title"] = sessionTitle; f["status"] = focus.statusName(); f["phase"] = focus.phaseName();
  f["remaining_seconds"] = focus.remainingSeconds(monoMs()); f["duration_seconds"] = focus.durationSeconds();
  f["completed_total"] = focus.completedTotal; f["focus_minutes_total"] = focus.focusMinutesTotal;
  JsonArray rows = j["routines"].to<JsonArray>();
  for (JsonObject item : config["routines"].as<JsonArray>()) {
    JsonObject r = rows.add<JsonObject>();
    r["id"] = item["id"]; r["title"] = item["title"]; r["minute"] = item["minute"];
    r["days"] = item["days"]; r["action"] = item["action"]; r["enabled"] = item["enabled"];
  }
  JsonObject cloud = j["cloud"].to<JsonObject>();
  cloud["configured"] = String(config["cloud"]["device_id"] | "").length() == 36;
  cloud["http_status"] = cloudHttpStatus;
  cloud["last_success_age_seconds"] = lastCloudSuccess == 0 ? -1 : static_cast<int>((monoMs() - lastCloudSuccess) / 1000);
  sendJson(j);
}

void timeHandler() {
  if (!authorize()) return;
  JsonDocument body; if (!parseBody(body)) return;
  int64_t value = body["epoch_ms"] | 0LL;
  int offset = body["timezone_offset_minutes"] | 9999;
  if (value < 1700000000000LL || value > 4102444800000LL || offset < -720 || offset > 840) { sendError(400, "invalid_input"); return; }
  timeval tv; tv.tv_sec = value / 1000; tv.tv_usec = (value % 1000) * 1000;
  settimeofday(&tv, nullptr);
  if (focus.status == nuno::FocusStatus::waiting_clock) focus.recover(monoMs(), value);
  else focus.rebaseWall(monoMs(), value);
  persistFocus();
  if ((config["timezone_offset_minutes"] | 180) != offset) { config["timezone_offset_minutes"] = offset; persistConfig(); }
  sendOk();
}
void profileHandler() {
  if (!authorize()) return;
  JsonDocument body; if (!parseBody(body)) return;
  String name = body["name"] | "", personality = body["personality"] | "";
  name.trim();
  if (name.isEmpty() || name.length() > 96 ||
      (personality != "calm" && personality != "curious" && personality != "playful")) { sendError(400, "invalid_input"); return; }
  config["profile"]["name"] = name; config["profile"]["personality"] = personality;
  persistConfig(); interruptMessage(); expression = "blink"; expressionUntil = monoMs() + 2500;
  sendOk();
}
void expressionHandler() {
  if (!authorize()) return;
  JsonDocument body; if (!parseBody(body)) return;
  if (!displayReady) { sendError(409, "display_unavailable"); return; }
  String value = body["expression"] | "";
  if (value != "smile" && value != "heart" && value != "blink" && value != "sleep" && value != "wake" && value != "info") {
    sendError(400, "invalid_input"); return; }
  if (focus.active() && value != "info") { sendError(409, "busy"); return; }
  interruptMessage();
  if (value == "sleep" || value == "wake") {
    sleeping = value == "sleep"; config["sleeping"] = sleeping; persistConfig();
    expression = "";
  } else { expression = value; expressionUntil = monoMs() + (value == "info" ? 15000 : 5000); }
  sendOk();
}
void focusHandler() {
  if (!authorize()) return;
  JsonDocument body; if (!parseBody(body)) return;
  String action = body["action"] | "";
  String requestId = body["request_id"] | "";
  if (!validUuid(requestId)) { sendError(400, "invalid_input"); return; }
  if (focus.tick(monoMs(), wallMs())) persistFocus();
  if (action == "start") {
    // Persisted session ID prevents a timed-out/retried start from resetting the timer.
    if (sessionId == requestId) { sendOk(); return; }
    if (focus.active()) { sendError(409, "busy"); return; }
    if (!clockReady()) { sendError(409, "clock_required"); return; }
    if (!displayReady) { sendError(409, "display_unavailable"); return; }
    String title = body["title"] | "";
    uint32_t work = body["focus_seconds"] | 0U, rest = body["break_seconds"] | 0U;
    if (title.length() > 160 || !focus.start(monoMs(), wallMs(), work, rest)) { sendError(400, "invalid_input"); return; }
    sessionId = requestId; sessionTitle = title;
    // Interrupt a partially shown symbol without acknowledging it; it will be offered later.
    showingMessageId = ""; showingMessageStyle = ""; messageUntil = 0;
    expression = ""; sleeping = false; config["sleeping"] = false; persistConfig();
  } else {
    String target = body["session_id"] | "";
    if (!validUuid(target) || target != sessionId) { sendError(409, "session_mismatch"); return; }
    if (action == "pause") {
      if (focus.status != nuno::FocusStatus::paused && !focus.pause(monoMs())) { sendError(409, "bad_transition"); return; }
    } else if (action == "resume") {
      if (!clockReady()) { sendError(409, "clock_required"); return; }
      if (focus.status != nuno::FocusStatus::running && !focus.resume(monoMs(), wallMs())) { sendError(409, "bad_transition"); return; }
    } else if (action == "cancel") {
      focus.cancel(); sessionTitle = "";
      // Keep the last ID so an ambiguous retried start is still idempotent.
    } else { sendError(400, "invalid_input"); return; }
  }
  persistFocus(); sendOk();
}

void routinesHandler() {
  if (!authorize()) return;
  JsonDocument body; if (!parseBody(body)) return;
  JsonArray incoming = body["routines"].as<JsonArray>();
  int offset = body["timezone_offset_minutes"] | 9999;
  if (incoming.isNull() || incoming.size() > 8 || offset < -720 || offset > 840) { sendError(400, "invalid_input"); return; }
  for (size_t i = 0; i < incoming.size(); ++i) {
    JsonObject r = incoming[i].as<JsonObject>();
    String id = r["id"] | "", title = r["title"] | "", action = r["action"] | "";
    int minute = r["minute"] | -1, days = r["days"] | 0;
    if (!validUuid(id) || title.isEmpty() || title.length() > 160 || minute < 0 || minute > 1439 || days < 1 || days > 127 ||
        !r["enabled"].is<bool>() || (action != "wake" && action != "break" && action != "water" && action != "sleep")) {
      sendError(400, "invalid_input"); return; }
    for (size_t k = 0; k < i; ++k) if (String(incoming[k]["id"] | "") == id) { sendError(400, "invalid_input"); return; }
  }
  JsonDocument replacement;
  JsonArray clean = replacement.to<JsonArray>();
  for (JsonObject r : incoming) {
    JsonObject item = clean.add<JsonObject>();
    item["id"] = r["id"]; item["title"] = r["title"]; item["minute"] = r["minute"];
    item["days"] = r["days"]; item["action"] = r["action"]; item["enabled"] = r["enabled"];
    int64_t lastDay = -1;
    for (JsonObject old : config["routines"].as<JsonArray>()) {
      if (String(old["id"] | "") == String(r["id"] | "")) { lastDay = old["last_day"] | -1LL; break; }
    }
    item["last_day"] = lastDay;
  }
  config["routines"] = replacement.as<JsonArray>();
  config["timezone_offset_minutes"] = offset;
  persistConfig(); sendOk();
}
void networkHandler() {
  if (!authorize()) return;
  JsonDocument body; if (!parseBody(body)) return;
  String ssid = body["ssid"] | "", password = body["password"] | "";
  if (ssid.isEmpty() || ssid.length() > 32 || password.length() > 63 || (password.length() > 0 && password.length() < 8)) {
    sendError(400, "invalid_input"); return; }
  config["wifi"]["ssid"] = ssid; config["wifi"]["password"] = password; persistConfig();
  sendOk(); networkPending = true;
}
void cloudHandler() {
  if (!authorize()) return;
  if (server.method() == HTTP_DELETE) {
    interruptMessage(); config.remove("cloud"); ++cloudGeneration; pendingAck = ""; lastShown = "";
    persistDelivery(); persistConfig(); cloudHttpStatus = 0; lastCloudSuccess = 0; sendOk(); return;
  }
  JsonDocument body; if (!parseBody(body)) return;
  String url = body["url"] | "", key = body["public_key"] | "";
  String id = body["device_id"] | "", secret = body["secret"] | "";
  if (!validCloudUrl(url) || !isPublicKey(key) || !validUuid(id) || !validSecret(secret)) { sendError(400, "invalid_input"); return; }
  config["cloud"]["url"] = url; config["cloud"]["public_key"] = key;
  config["cloud"]["device_id"] = id; config["cloud"]["secret"] = secret;
  ++cloudGeneration; cloudHttpStatus = 0; lastCloudSuccess = 0; lastCloudAttempt = 0;
  pendingAck = ""; lastShown = ""; showingMessageId = ""; persistDelivery(); persistConfig(); sendOk();
}

void cloudWorker(void*) {
  CloudJob job;
  while (true) {
    if (xQueueReceive(cloudJobs, &job, portMAX_DELAY) != pdTRUE) continue;
    CloudResult result{}; result.generation = job.generation;
    strlcpy(result.ack, job.ack, sizeof(result.ack));
    result.httpStatus = -1;
    if (WiFi.status() == WL_CONNECTED && clockReady()) {
      WiFiClientSecure tls;
      tls.setCACert(NUNO_CLOUD_ROOTS); // Always verify certificate AND hostname. Never setInsecure().
      tls.setHandshakeTimeout(8);
      HTTPClient http;
      http.setConnectTimeout(6000); http.setTimeout(6000);
      http.setReuse(false); http.setFollowRedirects(HTTPC_DISABLE_FOLLOW_REDIRECTS);
      String target = String(job.url) + "/rest/v1/rpc/nuno_device_poll";
      if (http.begin(tls, target)) {
        http.addHeader("Content-Type", "application/json");
        http.addHeader("apikey", job.key);
        if (String(job.key).startsWith("eyJ")) http.addHeader("Authorization", String("Bearer ") + job.key);
        JsonDocument body;
        body["p_device_id"] = job.deviceId; body["p_secret"] = job.secret;
        if (job.ack[0]) body["p_ack"] = job.ack; else body["p_ack"] = nullptr;
        body["p_accept"] = job.accept;
        String payload; serializeJson(body, payload);
        result.httpStatus = http.POST(payload);
        if (result.httpStatus == 200 && http.getSize() <= 4096) {
          String response = http.getString();
          JsonDocument data;
          if (response.length() <= 4096 && !deserializeJson(data, response) && data["ok"].as<bool>()) {
            result.ok = true;
            String id = data["message"]["id"] | "", style = data["message"]["style"] | "";
            if (validUuid(id) && (style == "heart" || style == "cheer" || style == "letter" || style == "smile")) {
              strlcpy(result.messageId, id.c_str(), sizeof(result.messageId));
              strlcpy(result.style, style.c_str(), sizeof(result.style));
            }
          }
        }
        http.end();
      }
    }
    xQueueSend(cloudResults, &result, portMAX_DELAY);
    // Zero credential copies in the transient worker buffer.
    memset(&job, 0, sizeof(job));
  }
}

void interruptMessage() {
  showingMessageId = ""; showingMessageStyle = ""; messageUntil = 0;
}
bool mayShowMessage() {
  return displayReady && !sleeping && !focus.active() &&
      (expression.isEmpty() || monoMs() >= expressionUntil) && showingMessageId.isEmpty();
}
void handleCloud() {
  if (!cloudWorkerReady) return;
  if (!cloudJobs || !cloudResults) return;
  CloudResult result;
  while (xQueueReceive(cloudResults, &result, 0) == pdTRUE) {
    cloudInFlight = false;
    if (result.generation != cloudGeneration) continue;
    cloudHttpStatus = result.httpStatus;
    if (!result.ok) continue;
    lastCloudSuccess = monoMs();
    if (result.ack[0] && pendingAck == result.ack) { pendingAck = ""; persistDelivery(); }
    if (result.messageId[0]) {
      if (lastShown == result.messageId) {
        pendingAck = lastShown; persistDelivery(); // Re-acknowledge, never re-display a completed symbol.
      } else if (mayShowMessage()) {
        showingMessageId = result.messageId; showingMessageStyle = result.style;
        messageUntil = monoMs() + NUNO_MESSAGE_DISPLAY_MS;
      }
      // If focus/sleep started while the request was in flight, discard this offer.
      // A later poll re-checks friendship/block permissions before offering it again.
    }
  }
  if (!showingMessageId.isEmpty()) {
    if (!displayReady || sleeping || focus.active() || (!expression.isEmpty() && monoMs() < expressionUntil)) {
      interruptMessage(); // No hardware acknowledgement for an interrupted/hidden display.
    } else if (monoMs() >= messageUntil) {
      lastShown = showingMessageId; pendingAck = showingMessageId;
      persistDelivery(); interruptMessage();
    }
  }
  if (cloudInFlight || WiFi.status() != WL_CONNECTED || !clockReady()) return;
  if (lastCloudAttempt && monoMs() - lastCloudAttempt < NUNO_CLOUD_POLL_MS) return;
  String deviceId = config["cloud"]["device_id"] | "";
  if (!validUuid(deviceId)) return;
  CloudJob job{}; job.generation = cloudGeneration; job.accept = mayShowMessage();
  strlcpy(job.url, String(config["cloud"]["url"] | "").c_str(), sizeof(job.url));
  strlcpy(job.key, String(config["cloud"]["public_key"] | "").c_str(), sizeof(job.key));
  strlcpy(job.deviceId, deviceId.c_str(), sizeof(job.deviceId));
  strlcpy(job.secret, String(config["cloud"]["secret"] | "").c_str(), sizeof(job.secret));
  strlcpy(job.ack, pendingAck.c_str(), sizeof(job.ack));
  if (xQueueSend(cloudJobs, &job, 0) == pdTRUE) { cloudInFlight = true; lastCloudAttempt = monoMs(); }
  memset(&job, 0, sizeof(job));
}

void drawHeart(int x, int y, int r) {
  screen.drawDisc(x - r, y, r); screen.drawDisc(x + r, y, r);
  screen.drawTriangle(x - 2*r, y, x + 2*r, y, x, y + 3*r);
}
void drawEyes(bool closed, bool wink = false) {
  String personality = config["profile"]["personality"] | "playful";
  const uint64_t now = monoMs();
  bool blink = now % (personality == "playful" ? 4200 : 6500) < 160;
  if (closed || blink || personality == "calm") {
    screen.drawRBox(22, 27, 29, 5, 2); screen.drawRBox(78, 27, 29, 5, 2);
  } else {
    screen.drawRBox(27, 16, 19, 30, 8);
    if (wink) screen.drawRBox(78, 27, 29, 5, 2);
    else screen.drawRBox(83, personality == "curious" ? 12 : 16, 19, personality == "curious" ? 35 : 30, 8);
  }
  if (!closed) { screen.drawLine(57, 45, 64, 49); screen.drawLine(64, 49, 71, 45); }
  else { screen.setFont(u8g2_font_6x12_tr); screen.drawStr(108, 14, "z"); }
}
void drawSymbol(const String& value) {
  if (value == "heart") { drawHeart(64, 22, 11); }
  else if (value == "letter") {
    screen.drawFrame(28, 15, 72, 40);
    screen.drawLine(28, 15, 64, 36); screen.drawLine(100, 15, 64, 36);
    screen.drawLine(28, 55, 51, 33); screen.drawLine(100, 55, 77, 33);
  } else if (value == "cheer") {
    screen.drawDisc(64, 30, 13); screen.drawTriangle(64, 2, 55, 23, 73, 23);
    screen.drawTriangle(37, 20, 55, 38, 60, 24); screen.drawTriangle(91, 20, 68, 24, 73, 38);
    screen.drawTriangle(47, 54, 63, 41, 55, 33); screen.drawTriangle(81, 54, 73, 33, 65, 41);
  } else if (value == "water") {
    screen.drawTriangle(64, 7, 46, 32, 82, 32); screen.drawDisc(64, 34, 18);
  } else if (value == "break") {
    screen.drawRFrame(35, 20, 47, 31, 5); screen.drawCircle(85, 30, 10);
    screen.drawLine(47, 15, 51, 7); screen.drawLine(63, 15, 67, 7); screen.drawHLine(29, 55, 66);
  } else { drawEyes(false, value == "blink"); }
}
void drawNetworkInfo() {
  screen.setFont(u8g2_font_6x12_tr);
  screen.drawStr(0, 11, apName.c_str());
  if (WiFi.status() == WL_CONNECTED) {
    screen.drawStr(0, 28, "LAN IP:"); screen.drawStr(0, 42, WiFi.localIP().toString().c_str());
    screen.drawStr(0, 60, "Use same Wi-Fi");
  } else {
    screen.drawStr(0, 27, "AP: 192.168.4.1");
    screen.drawStr(0, 42, "Wi-Fi password:"); screen.drawStr(0, 59, apPassword.c_str());
  }
}
void drawDisplay() {
  if (!displayReady || monoMs() - lastDraw < 60) return;
  lastDraw = monoMs(); screen.clearBuffer(); screen.setDrawColor(1);
  if (!expression.isEmpty() && monoMs() >= expressionUntil) expression = "";
  if (expression == "info") drawNetworkInfo();
  else if (!expression.isEmpty()) drawSymbol(expression);
  else if (focus.active()) {
    screen.setFont(u8g2_font_6x12_tr);
    screen.drawStr(0, 11, focus.status == nuno::FocusStatus::waiting_clock ? "SYNC CLOCK" :
      focus.status == nuno::FocusStatus::paused ? "PAUSED" : focus.phase == nuno::FocusPhase::focus ? "FOCUS" : "BREAK");
    const uint32_t left = focus.remainingSeconds(monoMs());
    char text[12]; snprintf(text, sizeof(text), "%02u:%02u", static_cast<unsigned>(left / 60), static_cast<unsigned>(left % 60));
    screen.setFont(u8g2_font_logisoso24_tn); screen.drawStr(13, 43, text);
    screen.drawFrame(9, 53, 110, 7);
    const uint32_t duration = focus.durationSeconds();
    if (duration) screen.drawBox(11, 55, static_cast<uint8_t>((left > duration ? duration : left) * 106 / duration), 3);
  } else if (!showingMessageId.isEmpty()) drawSymbol(showingMessageStyle);
  else if (String(config["wifi"]["ssid"] | "").isEmpty() && monoMs() < 120000) drawNetworkInfo();
  else drawEyes(sleeping);
  screen.sendBuffer();
}
void probeDisplay() {
  if (lastProbe && monoMs() - lastProbe < 2000) return;
  lastProbe = monoMs();
  Wire.beginTransmission(NUNO_OLED_ADDRESS);
  const bool found = Wire.endTransmission() == 0;
  if (found && !displayReady) {
    screen.setI2CAddress(NUNO_OLED_ADDRESS << 1); screen.begin(); screen.setContrast(150);
  }
  displayReady = found;
}
void runRoutines() {
  static int64_t lastMinuteChecked = -1;
  if (!clockReady()) return;
  const int64_t epoch = wallMs() / 1000;
  if (epoch / 60 == lastMinuteChecked) return;
  lastMinuteChecked = epoch / 60;
  const int offset = config["timezone_offset_minutes"] | 180;
  bool changed = false;
  for (JsonObject r : config["routines"].as<JsonArray>()) {
    if (!(r["enabled"] | false)) continue;
    if (!nuno::shouldFireRoutine(epoch, offset, r["minute"] | -1, r["days"] | 0, r["last_day"] | -1LL)) continue;
    const String action = r["action"] | "";
    interruptMessage();
    if (action == "sleep") { sleeping = true; expression = ""; }
    else if (action == "wake") { sleeping = false; expression = "smile"; expressionUntil = monoMs() + 8000; }
    else { expression = action; expressionUntil = monoMs() + 8000; }
    r["last_day"] = (epoch + offset*60LL) / 86400;
    changed = true;
  }
  if (changed) { config["sleeping"] = sleeping; persistConfig(); }
}
void handleNetwork() {
  if (networkPending) {
    networkPending = false;
    WiFi.disconnect(false, false);
    WiFi.begin(String(config["wifi"]["ssid"] | "").c_str(), String(config["wifi"]["password"] | "").c_str());
    staConnectedAt = 0; ntpStarted = false;
  }
  if (WiFi.status() == WL_CONNECTED) {
    lastStaSeen = monoMs();
    if (!staConnectedAt) { staConnectedAt = monoMs(); Serial.print("LAN IP: "); Serial.println(WiFi.localIP()); }
    if (!ntpStarted) { configTime(0, 0, "pool.ntp.org", "time.cloudflare.com"); ntpStarted = true; }
    if (apEnabled && monoMs() - staConnectedAt > NUNO_AP_GRACE_MS && WiFi.softAPgetStationNum() == 0) {
      WiFi.softAPdisconnect(true); apEnabled = false;
    }
  } else {
    staConnectedAt = 0;
    if (!apEnabled && monoMs() - lastStaSeen > 60000) {
      WiFi.mode(WIFI_AP_STA); WiFi.softAP(apName.c_str(), apPassword.c_str()); apEnabled = true;
    }
  }
}
void serialCommands() {
  static String line;
  while (Serial.available()) {
    char ch = Serial.read();
    if (ch == '\n') {
      line.trim();
      if (line == "ERASE NUNO") { Serial.println("Factory reset requested over physical USB."); prefs.clear(); delay(100); ESP.restart(); }
      line = "";
    } else if (line.length() < 64) { line += ch; }
  }
}
void setup() {
  Serial.begin(115200); delay(200);
  prefs.begin("nuno", false);
  if (deserializeJson(config, prefs.getString("config", "{}"))) config.clear();
  if (!config["profile"]["name"].is<String>()) config["profile"]["name"] = "نونو";
  if (!config["profile"]["personality"].is<String>()) config["profile"]["personality"] = "playful";
  if (!config["routines"].is<JsonArray>()) config["routines"].to<JsonArray>();
  if (!config["timezone_offset_minutes"].is<int>()) config["timezone_offset_minutes"] = 180;
  sleeping = config["sleeping"] | false;
  char identity[13]; snprintf(identity, sizeof(identity), "%012llx", static_cast<unsigned long long>(ESP.getEfuseMac())); hardwareId = identity;
  apName = "NUNO-" + hardwareId.substring(8); apName.toUpperCase();
  // Enable a continuous hardware-entropy source BEFORE first-boot key generation.
  // STA mode starts the Wi-Fi radio; disabling modem sleep keeps RF active here.
  // See Espressif's Random Number Generation guide. No open AP is started here.
  WiFi.persistent(false);
  WiFi.setHostname(("nuno-" + hardwareId.substring(8)).c_str());
  if (!WiFi.mode(WIFI_STA) || !WiFi.setSleep(false)) {
    Serial.println("Wi-Fi initialization failed; refusing to generate device keys.");
    delay(1500); ESP.restart();
    while (true) delay(1000);
  }
  apiKey = prefs.getString("api_key", ""); apPassword = prefs.getString("ap_pass", "");
  if (apiKey.isEmpty()) { apiKey = randomHex(32); prefs.putString("api_key", apiKey); }
  if (apPassword.isEmpty()) { apPassword = randomHex(8); prefs.putString("ap_pass", apPassword); }
  JsonDocument delivery;
  if (!deserializeJson(delivery, prefs.getString("delivery", "{}"))) {
    lastShown = String(delivery["last_shown"] | ""); pendingAck = String(delivery["pending_ack"] | "");
  }
  loadFocus();
  Wire.begin(NUNO_SDA, NUNO_SCL); Wire.setClock(400000); Wire.setTimeOut(40); probeDisplay();
  WiFi.mode(WIFI_AP_STA); WiFi.setAutoReconnect(true); WiFi.softAP(apName.c_str(), apPassword.c_str());
  if (!String(config["wifi"]["ssid"] | "").isEmpty()) {
    WiFi.begin(String(config["wifi"]["ssid"] | "").c_str(), String(config["wifi"]["password"] | "").c_str());
  }
  Serial.println("\n--- NUNO v1 pairing: keep these credentials private ---");
  Serial.print("Wi-Fi SSID: "); Serial.println(apName);
  Serial.print("Wi-Fi password: "); Serial.println(apPassword);
  Serial.println("Initial robot IP: 192.168.4.1");
  Serial.print("API KEY: "); Serial.println(apiKey);
  Serial.print("OLED detected: "); Serial.println(displayReady ? "yes" : "NO — check Config.h and wiring");
  Serial.println("Physical reset command: ERASE NUNO followed by newline.");
  const char* headers[] = {"X-Device-Key"}; server.collectHeaders(headers, 1);
  server.on("/", HTTP_GET, []() { JsonDocument j; j["product"] = "nuno"; j["protocol_version"] = 1; j["status"] = "pairing_required"; sendJson(j); });
  server.on("/v1/state", HTTP_GET, stateHandler);
  server.on("/v1/time", HTTP_POST, timeHandler);
  server.on("/v1/profile", HTTP_PUT, profileHandler);
  server.on("/v1/expression", HTTP_POST, expressionHandler);
  server.on("/v1/focus", HTTP_POST, focusHandler);
  server.on("/v1/routines", HTTP_PUT, routinesHandler);
  server.on("/v1/network", HTTP_POST, networkHandler);
  server.on("/v1/cloud", HTTP_PUT, cloudHandler);
  server.on("/v1/cloud", HTTP_DELETE, cloudHandler);
  server.onNotFound([]() { sendError(404, "not_found"); });
  server.begin();
  cloudJobs = xQueueCreate(1, sizeof(CloudJob)); cloudResults = xQueueCreate(1, sizeof(CloudResult));
  cloudWorkerReady = cloudJobs && cloudResults && xTaskCreate(cloudWorker, "nuno-cloud", 12288, nullptr, 1, nullptr) == pdPASS;
  if (!cloudWorkerReady) {
    cloudHttpStatus = -999; Serial.println("Cloud worker allocation failed; local control remains available.");
  }
}
void loop() {
  server.handleClient(); serialCommands(); handleNetwork(); probeDisplay();
  if (focus.status == nuno::FocusStatus::waiting_clock && clockReady()) { focus.recover(monoMs(), wallMs()); persistFocus(); }
  if (focus.tick(monoMs(), wallMs())) {
    persistFocus();
    if (focus.status == nuno::FocusStatus::completed || focus.phase == nuno::FocusPhase::rest) {
      expression = "cheer"; expressionUntil = monoMs() + 2500;
    }
  }
  runRoutines(); handleCloud(); drawDisplay();
  delay(5);
}
