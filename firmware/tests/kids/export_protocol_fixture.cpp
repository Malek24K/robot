// Build a JSON contract fixture by calling the actual KidsRuntime HTTP routes.
// Existing host adapters provide deterministic clock/NVS/RNG; no physical radio.
#define main existing_runtime_test_main
#include "runtime_host.cpp"
#undef main

static void recordResponse(JsonArray cases, const char* name) {
  JsonDocument body = response();
  JsonObject entry = cases.add<JsonObject>();
  entry["name"] = name;
  entry["status_code"] = server.code;
  entry["body"] = body.as<JsonObjectConst>();
}

int main() {
  try {
    prefs.begin("nuno", false);
    kidsRegisterRoutes();
    kidsBegin();
    JsonDocument trace;
    JsonArray cases = trace["cases"].to<JsonArray>();
    call(HTTP_GET, "/v1/kids/status");
    recordResponse(cases, "unconfigured_status");
    call(HTTP_GET, "/v1/kids/settings");
    recordResponse(cases, "unauthorized_settings");
    JsonDocument empty;
    empty.to<JsonObject>();
    call(HTTP_POST, "/v1/kids/enroll", &empty);
    recordResponse(cases, "physical_setup_required");

    seed();
    call(HTTP_GET, "/v1/kids/status");
    recordResponse(cases, "configured_status");
    tick(1010);
    JsonDocument body = pinBody(kPin);
    call(HTTP_POST, "/v1/kids/login", &body);
    recordResponse(cases, "login_pending");
    const String ticket = response()["request_id"].as<String>();
    check(ticket.length() == 32, "actual fixture auth ticket");
    server.prepare(HTTP_GET, "/v1/kids/auth");
    server.args["request_id"] = ticket;
    server.invoke();
    recordResponse(cases, "auth_pending");
    pumpAuth();
    const String token = pollAuth(ticket);
    recordResponse(cases, "auth_success");
    call(HTTP_GET, "/v1/kids/settings", nullptr, token);
    recordResponse(cases, "parents_settings");

    login("000000", 401);
    recordResponse(cases, "incorrect_pin");
    for (unsigned i = 0; i < 4; ++i) login("000000", 401);
    call(HTTP_POST, "/v1/kids/login", &body);
    recordResponse(cases, "pin_cooldown");
    tick(600001);
    call(HTTP_GET, "/v1/kids/settings", nullptr, token);
    recordResponse(cases, "expired_settings");
    std::string output;
    serializeJson(trace, output);
    printf("%s\n", output.c_str());
    return 0;
  } catch (const std::exception& error) {
    fprintf(stderr, "Fixture generation failed: %s\n", error.what());
    return 1;
  }
}
